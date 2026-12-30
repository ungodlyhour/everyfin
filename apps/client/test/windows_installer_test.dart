import 'dart:async';
import 'dart:io';

import 'package:client/platform/windows/windows_installer.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_releases.dart';
import 'harness.dart';

class _Setup implements HeldSetup {
  @override
  String originalName = 'org.everyfin-inno-setup.exe';
  @override
  String version = '1.2.3';
  @override
  String sha256 = 'a' * 64;

  final starting = Completer<void>();
  bool stopped = false;
  bool refuses = false;

  @override
  Future<void> start() async {
    if (refuses) throw const ProcessException('Setup', []);
    starting.complete();
  }

  @override
  Future<void> cancel() async => stopped = true;
}

void main() {
  late Directory program;
  late MemoryStore store;
  late FakeReleases page;
  late NewVersions versions;
  late WindowsInstaller installer;
  late _Setup setup;
  late List<int> bytes;
  late File held;
  late int room;
  late bool private;
  late Map<String, String> registry;
  late VersionNumber? uninstallerVersion;
  late File uninstaller;
  late File helper;
  late bool canHold;

  WindowsInstaller start() => WindowsInstaller(
    program,
    store,
    registry: (key) => registry[key],
    productVersion: (file) {
      expect(file.path, uninstaller.path);
      return uninstallerVersion;
    },
    room: (folder) => room,
    protect: (folder) {
      expect(folder.listSync(), isEmpty);
      return private;
    },
    hold: (file) async {
      held = file;
      return canHold ? setup : null;
    },
  );

  setUp(() {
    program = Directory.systemTemp.createTempSync('My programs ');
    uninstaller = File('${program.path}/unins000.exe')..createSync();
    helper = File('${program.path}/data/everyfin-update.exe')..createSync(recursive: true);
    uninstallerVersion = const VersionNumber(1, 2, 2);
    registry = {
      'InstallLocation': '${program.path.toUpperCase()}\\',
      'UninstallString': '"${uninstaller.path}"',
      'DisplayVersion': '1.2.2',
    };
    store = MemoryStore();
    room = 1024;
    private = true;
    canHold = true;
    setup = _Setup();
    bytes = List.filled(128, 0)
      ..setAll(0, [77, 90])
      ..[60] = 64
      ..setAll(64, [80, 69, 0, 0, 0x64, 0x86])
      ..setAll(86, [2, 0, 11, 2]);
    page = FakeReleases(
      Release(
        version: const VersionNumber(1, 2, 3),
        files: {'everyfin-1.2.3-windows-x64-setup.exe': ReleaseFile(size: bytes.length, sha256: setup.sha256)},
      ),
    )..bytes = () => Stream.fromIterable([bytes.sublist(0, 64), bytes.sublist(64)]);
    installer = start();
    versions = NewVersions(
      running: '1.2.2',
      store: store,
      page: page,
      findWay: installer.findWay,
      now: () => DateTime.utc(2026),
      logger: MemoryLogger(),
    );
  });

  tearDown(() => program.deleteSync(recursive: true));

  Future<void> fetch() async {
    expect(await versions.turn(), isTrue);
    await versions.install();
  }

  Iterable<FileSystemEntity> updates() => program.listSync().where((item) => item.path.contains('.everyfin-update-'));

  void failed(InstallProblem problem) {
    expect((versions.step.value! as VersionFailed).problem, problem);
    expect(setup.starting.isCompleted, isFalse);
    expect(updates(), isEmpty);
  }

  test('a zip only offers the page, even beside an installation', () async {
    for (final path in ['', '${program.path}-other', program.parent.path]) {
      registry['InstallLocation'] = path;
      expect(await installer.findWay(), isA<VersionOnPage>());
    }
  });

  test('a zip in the former installation folder still opens the page', () async {
    uninstaller.deleteSync();
    expect(await installer.findWay(), isA<VersionOnPage>());
    uninstaller.createSync();
    helper.deleteSync();
    expect(await installer.findWay(), isA<VersionOnPage>());
  });

  test('the uninstall command must name the uninstaller in this very folder', () async {
    for (final command in ['', '"${program.parent.path}/unins000.exe"', '"${uninstaller.path}" /other']) {
      registry['UninstallString'] = command;
      expect(await installer.findWay(), isA<VersionOnPage>());
    }
    registry['UninstallString'] = uninstaller.path.toUpperCase();
    expect(await installer.findWay(), isA<VersionRestart>());
  });

  test('a missing, unreadable or older version of the uninstaller leaves the update to the page', () async {
    registry.remove('DisplayVersion');
    expect(await installer.findWay(), isA<VersionOnPage>());
    registry['DisplayVersion'] = '1.2.10';
    expect(await installer.findWay(), isA<VersionOnPage>());
    uninstallerVersion = null;
    expect(await installer.findWay(), isA<VersionOnPage>());
    uninstallerVersion = const VersionNumber(1, 3, 0);
    expect(await installer.findWay(), isA<VersionRestart>());
  });

  test('a missing helper at the last moment leaves the old copy open', () async {
    await fetch();
    helper.deleteSync();
    await versions.finish();
    failed(InstallProblem.changed);
  });

  test('Scoop never looks, even with an uninstall key left behind', () async {
    File('${program.path}/managed').createSync();
    expect(await versions.turn(), isFalse);
    expect(page.questions, 0);
    expect(versions.state.value.way, isNull);
  });

  test('a release with only the zip is not offered to an installed copy', () async {
    page.newest = newRelease('1.2.3', endings: ['-windows-x64.zip']);
    expect(await versions.turn(), isFalse);
    expect(versions.canHave, isFalse);
  });

  test(
    'Install shows progress and keeps Setup locked until this computer is free and somebody presses again',
    () async {
      final progress = <int>[];
      versions.step.listen((step) {
        if (step case VersionLoading(:final percent)) progress.add(percent);
      });
      await fetch();
      expect(versions.state.value.way, isA<VersionRestart>());
      expect(page.opened, ['everyfin-1.2.3-windows-x64-setup.exe']);
      expect(progress, [0, 50, 100]);
      expect(held.readAsBytesSync(), bytes);
      await versions.finish(canRestart: () => false);
      expect(versions.step.value, isA<VersionReady>());
      expect(setup.starting.isCompleted, isFalse);
      expect(setup.stopped, isFalse);
      unawaited(versions.finish(canRestart: () => true));
      await setup.starting.future;
      expect(versions.step.value, isA<VersionInstalling>());
      expect(setup.stopped, isFalse);
      expect(versions.isUnderWay, isTrue);
    },
  );

  test('Later releases the lock and removes the download', () async {
    await fetch();
    await versions.dismiss();
    expect(setup.stopped, isTrue);
    expect(updates(), isEmpty);
  });

  test('space for the installer alone is not enough to start a download', () async {
    room = bytes.length;
    await fetch();
    failed(InstallProblem.noRoom);
    expect(page.opened, isEmpty);
  });

  test('when somebody fills the disk while Setup waits, the app stays open', () async {
    await fetch();
    room = 0;
    await versions.finish();
    failed(InstallProblem.noRoom);
    expect(setup.stopped, isTrue);
  });

  test('a folder that others can write to never gets a file', () async {
    private = false;
    page.bytes = () async* {
      fail('Started the download');
    };
    await fetch();
    failed(InstallProblem.failed);
  });

  for (final (reason, error, problem) in [
    ('a break in the line', const ReleasesUnavailable('gone'), InstallProblem.noLine),
    ('an early end', null, InstallProblem.noLine),
    ('a full disk', const FileSystemException('full', '', OSError('', 112)), InstallProblem.noRoom),
  ]) {
    test('nothing is left after $reason', () async {
      page.bytes = () async* {
        yield bytes.sublist(0, 64);
        if (error != null) throw error;
      };
      await fetch();
      failed(problem);
    });
  }

  for (final (name, offset, value) in [
    ('no DOS header', 0, 0),
    ('an invalid offset', 60, 125),
    ('no PE signature', 64, 0),
    ('another processor', 68, 0),
    ('a DLL', 87, 32),
    ('32 bits', 89, 1),
  ]) {
    test('even with the right checksum a file with $name cannot run', () async {
      bytes[offset] = value;
      await fetch();
      failed(InstallProblem.wrongFile);
      expect(setup.stopped, isTrue);
    });
  }

  for (final (name, change) in <(String, void Function())>[
    ('another app', () => setup.originalName = 'other-inno-setup.exe'),
    ('the app itself', () => setup.originalName = 'everyfin.exe'),
    ('another version', () => setup.version = '1.2.4'),
    ('the wrong sum', () => setup.sha256 = 'b' * 64),
    ('more than was promised', () => page.bytes = () => Stream.value([...bytes, 0])),
    ('a file that is open for writing', () => canHold = false),
  ]) {
    test('nothing starts with $name', () async {
      change();
      await fetch();
      failed(InstallProblem.wrongFile);
    });
  }

  test('the download has gone by the time it should start', () async {
    await fetch();
    held.deleteSync();
    await versions.finish();
    failed(InstallProblem.wrongFile);
  });

  test('a different file on disk is refused before the app closes', () async {
    await fetch();
    held.writeAsStringSync('not the installer');
    await versions.finish();
    failed(InstallProblem.wrongFile);
    expect(setup.stopped, isTrue);
  });

  test('Setup leaves an installation that moved meanwhile alone', () async {
    await fetch();
    registry.clear();
    await versions.finish();
    failed(InstallProblem.changed);
  });

  test('failure to hand over keeps the app open and lets somebody try again', () async {
    await fetch();
    setup.refuses = true;
    await versions.finish();
    failed(InstallProblem.failed);
    expect(setup.stopped, isTrue);
    expect(versions.canHave, isTrue);
  });

  test('the earlier version offers it anew after Setup failed, without running it again', () async {
    await fetch();
    unawaited(versions.finish());
    await setup.starting.future;
    final next = start();
    final reopened = NewVersions(
      running: '1.2.2',
      store: store,
      page: page,
      findWay: next.findWay,
      now: () => DateTime.utc(2026),
      logger: MemoryLogger(),
    );
    await next.opened();
    expect(await reopened.turn(), isTrue);
    expect(reopened.wasInterrupted, isTrue);
    expect(reopened.step.value, isNull);
    expect(updates(), isEmpty);
  });

  test('only the next copy removes the earlier files, and never during repair', () async {
    await fetch();
    final previous = File('${held.parent.path}/previous/everyfin.exe')..createSync(recursive: true);
    await installer.opened();
    expect(previous.existsSync(), isTrue);
    final marker = File('${held.parent.path}/restoring')..createSync();
    await start().opened();
    expect(previous.existsSync(), isTrue);
    marker.deleteSync();
    await start().opened();
    expect(updates(), isEmpty);
  });

  test('the interrupted repair keeps its name and all its files when somebody tries again', () async {
    await installer.keep(Stream.value(bytes));
    final folder = updates().single;
    final marker = File('${folder.path}/restoring')..createSync();
    final earlier = File('${folder.path}/previous/everyfin.exe')..createSync(recursive: true);
    await installer.clear();
    await installer.opened();
    await fetch();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.failed);
    expect(updates().single.path, folder.path);
    expect(earlier.existsSync(), isTrue);
    marker.deleteSync();
    await installer.clear();
    expect(updates(), isEmpty);
  });

  test('a failed removal is retried before a new download can take its place', () async {
    await installer.keep(Stream.value(bytes));
    final folder = updates().single;
    final old = File('${folder.path}/restoring')..createSync();
    await installer.clear();
    old.deleteSync();
    await installer.keep(Stream.value(bytes));
    expect(updates().single.path, isNot(folder.path));
    await installer.clear();
    expect(updates(), isEmpty);
  });

  test('an unexpected file in place of a folder is left alone and the name is kept until it goes', () async {
    await installer.keep(Stream.value(bytes));
    final folder = updates().single..deleteSync(recursive: true);
    final file = File(folder.path)..createSync();
    final next = start();
    await next.opened();
    await expectLater(next.keep(Stream.value(bytes)), throwsA(isA<FileSystemException>()));
    expect(updates().single.path, file.path);
    file.deleteSync();
    await next.keep(Stream.value(bytes));
    expect(updates().single.path, isNot(file.path));
  });

  test('losing access to the installation cannot make a pending repair disappear', () async {
    await installer.keep(Stream.value(bytes));
    final folder = updates().single;
    final marker = File('${folder.path}/restoring')..createSync();
    final away = program.renameSync('${program.path}-away');
    try {
      await installer.clear();
      await start().opened();
    } finally {
      away.renameSync(program.path);
    }
    await expectLater(installer.keep(Stream.value(bytes)), throwsA(isA<FileSystemException>()));
    expect(updates().single.path, folder.path);
    marker.deleteSync();
    await installer.opened();
    expect(updates(), isEmpty);
  });

  test('a folder still in the listing blocks a new download even when Windows reports it missing', () async {
    await installer.keep(Stream.value(bytes));
    final folder = updates().single;
    final next = start();
    await IOOverrides.runZoned(() async {
      await next.opened();
      await expectLater(next.keep(Stream.value(bytes)), throwsA(isA<FileSystemException>()));
    }, fseGetType: (_, _) async => FileSystemEntityType.notFound);
    expect(updates().single.path, folder.path);
    await next.clear();
    expect(updates(), isEmpty);
  });

  for (final name in ['previous', 'installing']) {
    test('checking before the first working page leaves the backup in $name intact', () async {
      await installer.keep(Stream.value(bytes));
      final backup = File('${updates().single.path}/$name/everyfin.exe')..createSync(recursive: true);
      final next = start();
      await next.clear();
      expect(backup.existsSync(), isTrue);
      await next.opened();
      expect(updates(), isEmpty);
    });
  }

  test('the next start removes an interrupted download and leaves neighbouring folders alone', () async {
    await installer.keep(Stream.value(bytes.take(10).toList()));
    final other = program.createTempSync('.everyfin-update-');
    await start().opened();
    expect(updates().single.path, other.path);
  });
}
