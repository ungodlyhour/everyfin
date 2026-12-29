@TestOn('linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:client/platform/linux/linux_launchers.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_releases.dart';
import 'harness.dart';

/// Another program takes the public name between the exchange and the first look at the result.
class _ContestedImage extends Fake implements File {
  _ContestedImage(this.image, this.other, this.size);

  final File image;
  final File other;
  final int size;

  @override
  String get path {
    if (other.existsSync() && image.lengthSync() == size) other.renameSync(image.path);
    return image.path;
  }

  @override
  Directory get parent => image.parent;

  @override
  FileStat statSync() => image.statSync();

  @override
  Stream<List<int>> openRead([int? start, int? end]) => image.openRead(start, end);
}

class _FullDisk extends Fake implements File {
  _FullDisk(this.parent);

  @override
  final Directory parent;

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async =>
      throw const FileSystemException('full', '', OSError('', 28));
}

// Only the port travels with the operation, never the test fixture.
bool Function(File, File) _reportTo(SendPort port) => (_, _) {
  port.send(Isolate.current.controlPort);
  return false;
};

void main() {
  late Directory home;
  late File image;
  late MemoryStore store;
  late LinuxLaunchers device;
  late FakeReleases page;
  late Completer<void> restarting;
  late NewVersions versions;
  const sum = '0a9983ae8af08419f684b2dd8acca2937c17ee3f9af742ecb08de6c052d35eca';
  final bytes = [127, 69, 76, 70, 2, 1, 1, 0, 65, 73, 2, 0, 0, 0, 0, 0, 3, 0, 62, 0, ...List.filled(44, 0)];
  final old = [...bytes, 1];

  LinuxLaunchers start() => LinuxLaunchers(
    mounts: '${home.path}/mounts',
    executable: '${home.path}/mount/usr/everyfin',
    environment: {
      'APPIMAGE': image.path,
      'APPDIR': '${home.path}/mount',
      'HOME': home.path,
      'XDG_DATA_DIRS': '${home.path}/system',
    },
  );

  Release offer({int size = 64, String sha256 = sum}) => Release(
    version: const VersionNumber(1, 2, 3),
    files: {'everyfin-1.2.3-x86_64.AppImage': ReleaseFile(size: size, sha256: sha256)},
  );

  void chmod(FileSystemEntity file, String mode) => expect(Process.runSync('chmod', [mode, file.path]).exitCode, 0);

  File staged() => image.parent.listSync().whereType<Directory>().single.listSync().single as File;

  setUp(() async {
    home = Directory.systemTemp.createTempSync('update');
    image = File('${home.path}/My applications/Films with friends')
      ..createSync(recursive: true)
      ..writeAsBytesSync(old);
    chmod(image, '700');
    File('${home.path}/mount/usr/share/applications/org.everyfin.desktop')
      ..createSync(recursive: true)
      ..writeAsStringSync('Name=Everyfin\nExec=everyfin %u\nIcon=org.everyfin\n');
    store = MemoryStore();
    File('${home.path}/mounts').writeAsStringSync('image ${home.path}/mount fuse.AppImage ro 0 0\n');
    device = start();
    page = FakeReleases(offer())..bytes = () => Stream.value(bytes);
    restarting = Completer();
    versions = NewVersions(
      running: '1.2.2',
      store: store,
      page: page,
      findWay: () => LinuxInstaller.findWay(device, store, restart: () async => restarting.complete()),
      now: () => DateTime.utc(2026),
      logger: MemoryLogger(),
    );
  });

  tearDown(() => home.deleteSync(recursive: true));

  Future<void> fetch() async {
    expect(await versions.turn(), isTrue);
    await versions.install();
  }

  Future<void> ready() async {
    await fetch();
    expect(versions.step.value, isA<VersionReady>());
  }

  void leftAlone(InstallProblem problem) {
    expect((versions.step.value! as VersionFailed).problem, problem);
    expect(image.readAsBytesSync(), old);
    expect(image.parent.listSync(), hasLength(1));
    expect(restarting.isCompleted, isFalse);
  }

  // On some disks every directory is readable by everyone, whatever mode was requested.
  Future<T> withoutPrivacy<T>(Future<T> Function() run) => IOOverrides.runZoned(
    run,
    createFile: (path) {
      final file = Zone.root.run(() => File(path));
      if (path.contains('/.everyfin-update-')) chmod(file.parent, '755');
      return file;
    },
  );

  test('the window does not do the exchange that tries the disk', () async {
    final where = ReceivePort();
    addTearDown(where.close);
    final way = await LinuxInstaller.findWay(device, store, exchange: _reportTo(where.sendPort));
    expect(way, isA<VersionOnPage>());
    expect(await where.first, isNot(Isolate.current.controlPort));
    expect(image.parent.listSync(), hasLength(1));
  });

  test('a failed worker leaves the offer to the page and no files behind', () async {
    final way = await LinuxInstaller.findWay(device, store, exchange: (_, _) => throw StateError('exchange failed'));
    expect(way, isA<VersionOnPage>());
    expect(image.parent.listSync(), hasLength(1));
  });

  test('a slow disk leaves the offer to the page and tidies up even after the wait ends', () async {
    final begin = Completer<void>();
    final done = Completer<bool>();
    final way = await LinuxInstaller.findWay(
      device,
      store,
      limit: Duration.zero,
      run: (work) async {
        await begin.future;
        done.complete(await Isolate.run(work));
        return done.future;
      },
    );
    expect(way, isA<VersionOnPage>());
    begin.complete();
    expect(await done.future, isTrue);
    expect(image.parent.listSync(), hasLength(1));
    expect(image.readAsBytesSync(), old);
  });

  test('a disk without private folders offers the page and leaves no folder', () async {
    final way = await LinuxInstaller.findWay(device, store, run: withoutPrivacy);
    expect(way, isA<VersionOnPage>());
    expect(image.parent.listSync(), hasLength(1));
  });

  test('a file system that refuses to exchange names offers the page and leaves no files', () async {
    final way = await LinuxInstaller.findWay(device, store, exchange: (_, _) => false);
    expect(way, isA<VersionOnPage>());
    expect(image.parent.listSync(), hasLength(1));
    expect(image.readAsBytesSync(), old);
  });

  test('a disk that runs out of room when opening the download keeps no empty folder', () async {
    final installer = (await LinuxInstaller.findWay(device, store) as VersionRestart).installer;
    final loading = IOOverrides.runZoned(
      () => installer.keep(Stream.value(bytes)),
      createFile: (path) => Zone.root.run(() {
        final file = File(path);
        return path.contains('/.everyfin-update-') ? _FullDisk(file.parent) : file;
      }),
    );
    await expectLater(loading, throwsA(isA<NoRoomLeft>()));
    expect(image.parent.listSync(), hasLength(1));
  });

  test('a disk that ignores the exchange flag leaves updates to the page', () async {
    final way = await LinuxInstaller.findWay(device, store, exchange: (_, _) => true);
    expect(way, isA<VersionOnPage>());
    expect(image.parent.listSync(), hasLength(1));
  });

  test('a failed preparation leaves no empty folder beside the app', () async {
    final installer = (await LinuxInstaller.findWay(device, store) as VersionRestart).installer;
    await expectLater(withoutPrivacy(() => installer.keep(Stream.value(bytes))), throwsA(isA<FileSystemException>()));
    await installer.clear();
    expect(image.parent.listSync(), hasLength(1));
  });

  test('the new executable takes the same name and only its first page lets the previous one go', () async {
    final running = image.openSync();
    addTearDown(running.closeSync);
    await ready();
    expect(page.opened, ['everyfin-1.2.3-x86_64.AppImage']);
    expect(staged().parent.statSync().mode & 0x1ff, 0x1c0);
    expect(staged().statSync().mode & 0x40, isNot(0));
    expect(image.readAsBytesSync(), old);

    final installer = (versions.state.value.way! as VersionRestart).installer;
    unawaited(installer.install().then((problem) => fail('$problem')));
    await restarting.future;
    expect(image.readAsBytesSync(), bytes);
    expect(running.readSync(old.length), old);
    expect(staged().readAsBytesSync(), old);
    await installer.clear();
    await LinuxInstaller.opened(device, store);
    expect(staged().readAsBytesSync(), old);
    await LinuxInstaller.opened(start(), store);
    expect(image.parent.listSync(), hasLength(1));
    expect(image.readAsBytesSync(), bytes);
  });

  test('a replacement just after the exchange stays in place and the old version stays beside it', () async {
    final other = File('${home.path}/other')..writeAsStringSync('theirs');
    final contested = _ContestedImage(image, other, bytes.length);
    device = IOOverrides.runZoned(
      start,
      createFile: (path) => path == image.path ? contested : Zone.root.run(() => File(path)),
    );
    await ready();
    await versions.finish();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.changed);
    expect(image.readAsStringSync(), 'theirs');
    await LinuxInstaller.opened(start(), store);
    expect(staged().readAsBytesSync(), old);
  });

  test('clearing a failed update leaves a replacement in the private folder alone', () async {
    await ready();
    final download = staged();
    (File('${home.path}/other')..writeAsStringSync('theirs')).renameSync(download.path);
    await versions.finish();
    expect(download.readAsStringSync(), 'theirs');
    expect(image.readAsBytesSync(), old);
  });

  test('an unpacked copy with the AppImage environment offers the page', () async {
    File('${home.path}/mounts').writeAsStringSync('disk / ext4 rw 0 0\n');
    expect(await LinuxInstaller.findWay(start(), store), isA<VersionOnPage>());
  });

  test('a runner that cannot restart gets the earlier file back', () async {
    final way = await LinuxInstaller.findWay(
      device,
      store,
      restart: () => throw const FileSystemException('cannot close'),
    );
    final installer = (way as VersionRestart).installer;
    for (var attempt = 0; attempt < 2; attempt++) {
      await installer.keep(Stream.value(bytes));
      await installer.inspect();
      expect(await installer.install(), InstallProblem.failed);
      await installer.clear();
      expect(image.readAsBytesSync(), old);
      expect(image.parent.listSync(), hasLength(1));
    }
  });

  test('Steam keeps its process and libraries, without the old mount or the address already opened', () async {
    final mount = '${home.path}/mount';
    final runner = File('$mount/usr/everyfin')..writeAsStringSync('#!/bin/sh\nexit 75\n');
    chmod(runner, '700');
    final appRun = File('linux/AppRun').copySync('$mount/AppRun');
    image.writeAsStringSync(r'''#!/bin/sh
test ! -e /proc/self/fd/1023 || exit 1
test -z "$APPIMAGE$APPDIR$ARGV0$OWD" || exit 2
echo "$$ $SteamGamepadUI $LD_LIBRARY_PATH $*"
''');
    final app = await Process.start(
      '/bin/bash',
      ['-c', r'exec "$@" 1023<"$APPDIR"', 'start', appRun.path, '--display=:1', 'everyfin://film'],
      environment: {
        'APPIMAGE': image.path,
        'APPDIR': mount,
        'ARGV0': './Films',
        'OWD': home.path,
        'LD_LIBRARY_PATH': '/steam:$mount/usr/lib:/more',
        'SteamGamepadUI': '1',
      },
    );
    expect(await app.exitCode, 0);
    expect((await utf8.decodeStream(app.stdout)).trim(), '${app.pid} 1 /steam:/more --display=:1');
  });

  test('a different sum leaves the running file alone', () async {
    page.newest = offer(sha256: '0' * 64);
    await fetch();
    leftAlone(InstallProblem.wrongFile);
  });

  test('a short answer leaves the running file alone', () async {
    page.bytes = () => Stream.value(bytes.sublist(1));
    await fetch();
    leftAlone(InstallProblem.noLine);
  });

  test('where there is no room the file is never requested', () async {
    page.newest = offer(size: 1 << 60);
    await fetch();
    leftAlone(InstallProblem.noRoom);
    expect(page.opened, isEmpty);
  });

  test('a full disk during the download clears the part that did arrive', () async {
    page.bytes = () async* {
      yield bytes.sublist(0, 5);
      throw const FileSystemException('full', '', OSError('', 28));
    };
    await fetch();
    leftAlone(InstallProblem.noRoom);
  });

  for (final (name, offset) in [('another processor', 18), ('32 bits', 4), ('no AppImage mark', 8), ('no ELF', 0)]) {
    test('the file is rejected with $name even before comparing sums', () async {
      final way = await LinuxInstaller.findWay(device, store);
      final installer = (way as VersionRestart).installer;
      await installer.keep(Stream.value([...bytes]..[offset] = 0));
      expect(await installer.inspect(), isNull);
      expect(await installer.install(), InstallProblem.wrongFile);
      await installer.clear();
      expect(image.readAsBytesSync(), old);
    });
  }

  test('an interruption before the exchange leaves only the running file on the next start', () async {
    await ready();
    expect(staged().existsSync(), isTrue);
    await LinuxInstaller.opened(start(), store);
    expect(image.readAsBytesSync(), old);
    expect(image.parent.listSync(), hasLength(1));
  });

  test('a partial download goes away without removing anything someone else put beside it', () async {
    final installer = (await LinuxInstaller.findWay(device, store) as VersionRestart).installer;
    await installer.keep(Stream.value(bytes.take(6).toList()));
    final part = staged();
    final other = File('${part.parent.path}/other')..writeAsStringSync('mine');
    await LinuxInstaller.opened(start(), store);
    expect(part.existsSync(), isFalse);
    expect(other.readAsStringSync(), 'mine');
    expect(image.readAsBytesSync(), old);
  });

  test('nobody replaces a file that has changed while the new one was on its way', () async {
    await ready();
    final other = File('${image.path}.other')..writeAsBytesSync(old);
    other.renameSync(image.path);
    await versions.finish();
    leftAlone(InstallProblem.changed);
  });

  test('a change after the sum was taken stops the installation', () async {
    await ready();
    staged().writeAsStringSync('another file');
    await versions.finish();
    leftAlone(InstallProblem.wrongFile);
  });

  for (final what in ['folder', 'file']) {
    test('a read-only $what leaves the offer to the browser', () async {
      final target = what == 'folder' ? image.parent : image;
      chmod(target, '500');
      try {
        expect(await LinuxInstaller.findWay(start(), store), isA<VersionOnPage>());
      } finally {
        chmod(target, '700');
      }
    });
  }

  for (final name in ['gearlever-everyfin', 'appimagekit-everyfin']) {
    test('an entry made by $name leaves the offer to the browser', () async {
      File('${home.path}/.local/share/applications/$name.desktop')
        ..createSync(recursive: true)
        ..writeAsStringSync('Name=Everyfin\n');
      expect(await LinuxInstaller.findWay(device, store), isA<VersionOnPage>());
    });
  }
}
