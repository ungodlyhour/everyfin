@TestOn('linux || mac-os')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:client/platform/macos/mac_installer.dart';
import 'package:client/platform/shared/computer.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_releases.dart';
import 'harness.dart';

bool _exchange(Directory first, Directory second) {
  final temporary = first.renameSync('${first.path}.aside');
  second.renameSync(first.path);
  temporary.renameSync(second.path);
  return true;
}

File _program(Directory app) => File('${app.path}/Contents/MacOS/Everyfin');

void _put(Directory app, String version) {
  _program(app)
    ..createSync(recursive: true)
    ..writeAsStringSync(version);
  File('${app.path}/Contents/Info.plist').writeAsStringSync(version);
}

class _Store extends MemoryStore {
  void Function()? onRecord;

  @override
  Future<void> write(String key, String? value) async {
    await super.write(key, value);
    if (key.startsWith('mac_update:') && value != null) onRecord?.call();
  }
}

class _Mac {
  _Mac(this.app);
  final Directory app;
  final calls = <String>[];
  final info = {
    'CFBundleIdentifier': 'org.everyfin',
    'CFBundleExecutable': 'Everyfin',
    'CFBundleShortVersionString': '1.2.3',
    'LSMinimumSystemVersion': '12.0',
  };
  String? failAt;
  String? mounted;
  String? attached;
  Directory? mount;
  void Function()? onPublished;
  List<Map<String, Object>> get images => [
    {
      'image-path': '/elsewhere/everyfin.dmg',
      'system-entities': [
        {'dev-entry': '/dev/disk3', if (mounted != null) 'mount-point': mounted},
      ],
    },
    if (attached != null)
      {
        'image-path': attached!,
        'system-entities': [
          {'dev-entry': '/dev/disk8s1', if (mount != null) 'mount-point': mount!.path},
          {'dev-entry': '/dev/disk8'},
        ],
      },
  ];
  int free = 10;
  bool trying = false;
  void Function()? onCopy;
  static const rule = 'identifier "org.everyfin" and anchor H"0123456789abcdef"';

  Future<ProcessResult> run(String program, List<String> args) async {
    ProcessResult answer(String name, [String output = '', String error = '']) {
      calls.add(name);
      return ProcessResult(1, name == failAt ? 1 : 0, output, error);
    }

    switch (program) {
      case '/usr/bin/hdiutil':
        switch (args.first) {
          case 'info':
            expect(args, ['info', '-plist']);
            return answer('images', jsonEncode(images));
          case 'attach':
            expect(args, containsAll(['-readonly', '-nobrowse', '-noautoopen']));
            final where = args[args.indexOf('-mountpoint') + 1];
            expect(Directory(where).parent.path, File(args.last).parent.path);
            attached = args.last;
            if (failAt == 'interrupted') throw const ProcessException('hdiutil', ['attach']);
            mount = Directory(where);
            _put(Directory('$where/Everyfin.app'), 'new');
            return answer('attach');
          case 'detach':
            expect(args.last, '/dev/disk8');
            if (failAt != 'detach') {
              mount?.deleteSync(recursive: true);
              mount = null;
              attached = null;
            }
            return answer('detach');
        }
      case '/usr/bin/codesign':
        if (args.contains('-r-')) return answer('rule', '', '# designated => $rule\n');
        if (args.contains('--display')) {
          expect(args, containsAll(['--architecture', 'arm64']));
          return answer('processor');
        }
        expect(args, containsAll(['--verify', '--deep', '--strict']));
        final check = args.singleWhere((a) => a.startsWith('-R='));
        expect(check.contains('anchor apple generic'), !trying);
        expect(check, contains('certificate leaf[subject.OU]'));
        final old = args.last == app.path && !check.contains('($rule)');
        if (!old) expect(check, contains('($rule)'));
        if (!old && args.last == app.path) {
          onPublished?.call();
          return answer('published');
        }
        final result = answer(old ? 'original' : 'signature');
        return !old && failAt == 'other key' ? ProcessResult(1, 3, '', '') : result;
      case '/bin/df':
        return answer(
          'space',
          'Filesystem 1024-blocks Used Available Capacity Mounted on\n/dev/disk1 20 10 $free 50% /',
        );
      case '/usr/bin/du':
        return answer('size', '${args.last == app.path ? 2 : 4}\t${args.last}');
      case '/usr/bin/shasum':
        calls.add('sum');
        return Process.run(program, args);
      case '/usr/bin/ditto':
        _put(Directory(args.last), _program(Directory(args.first)).readAsStringSync());
        onCopy?.call();
        return answer('copy', '', 'No space left on device');
      case '/usr/bin/plutil':
        return answer('info', jsonEncode(info));
      case '/usr/bin/sw_vers':
        return answer('system', '12.6.1');
      case '/usr/sbin/spctl':
        return answer('gatekeeper');
    }
    throw StateError('$program $args');
  }
}

void main() {
  late Directory home, app;
  late _Mac mac;
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late _Store store;
  late MacInstaller installer;
  late NewVersions versions;
  late FakeReleases page;
  late Completer<String> restarted;
  const bytes = [97, 98, 99];
  const sum = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

  Release offer({int size = 3, String sha256 = sum}) => Release(
    version: const VersionNumber(1, 2, 3),
    files: {'everyfin-1.2.3.dmg': ReleaseFile(size: size, sha256: sha256)},
  );

  MacInstaller start({bool Function(Directory, Directory) exchange = _exchange}) => MacInstaller(
    app,
    store,
    run: mac.run,
    trying: mac.trying,
    exchange: exchange,
    restart: (path) async {
      if (mac.failAt == 'restart') throw const FileSystemException();
      restarted.complete(path);
    },
  );

  Directory private() =>
      app.parent.listSync().whereType<Directory>().singleWhere((dir) => dir.path.contains('/.everyfin-update-'));
  Directory staged() => Directory('${private().path}/Everyfin.app');

  setUp(() {
    home = Directory.systemTemp.createTempSync('mac');
    app = Directory('${home.path}/My programs/Our films.app');
    _put(app, 'old');
    mac = _Mac(app);
    messenger.setMockMethodCallHandler(Computer.channel, (call) async {
      expect(call.method, 'diskImages');
      return jsonDecode(call.arguments as String);
    });
    store = _Store();
    restarted = Completer();
    installer = start();
    page = FakeReleases(offer())..bytes = () => Stream.value(bytes);
    versions = NewVersions(
      running: '1.2.2',
      store: store,
      page: page,
      findWay: () => installer.findWay(),
      now: () => DateTime.utc(2026),
      logger: MemoryLogger(),
    );
  });
  tearDown(() => home.deleteSync(recursive: true));

  Future<void> fetch() async {
    expect(await versions.turn(), isTrue);
    expect(versions.state.value.way, isA<VersionRestart>());
    await versions.install();
  }

  Future<void> rejected(InstallProblem problem) async {
    await fetch();
    await Future.any([versions.finish(), restarted.future.then((_) => fail('Restarted despite $problem'))]);
    expect((versions.step.value! as VersionFailed).problem, problem);
    expect(_program(app).readAsStringSync(), 'old');
    expect(restarted.isCompleted, isFalse);
    expect(app.parent.listSync(), hasLength(1));
  }

  for (final trial in [false, true]) {
    test('the first page alone lets go of the old app with ${trial ? "a trial" : "the release"} certificate', () async {
      mac.trying = trial;
      installer = start();
      await fetch();
      expect(page.opened, ['everyfin-1.2.3.dmg']);
      expect(versions.step.value, isA<VersionReady>());
      expect(private().statSync().mode & 0x1ff, 0x1c0);
      expect(mac.calls, isNot(contains('attach')));
      expect(await installer.prepare('1.2.3'), isNull);
      expect(mac.calls, containsAllInOrder(['sum', 'attach', 'copy', 'detach', 'signature']));
      expect(mac.calls.contains('gatekeeper'), !trial);
      unawaited(installer.install().then((problem) => fail('$problem')));
      expect(await restarted.future, app.path);
      expect(mac.calls.last, 'published');
      expect(_program(app).readAsStringSync(), 'new');
      await installer.clear();
      await installer.opened();
      expect(_program(staged()).readAsStringSync(), 'old');
      final next = start();
      expect(_program(staged()).readAsStringSync(), 'old');
      expect(await next.findWay(), isA<VersionOnPage>());
      await next.opened();
      expect(await next.findWay(), isA<VersionRestart>());
      expect(app.parent.listSync(), hasLength(1));
    });
  }

  for (final mode in ['755', '775']) {
    test('the updated app keeps the image permissions $mode inside a private working folder', () async {
      mac.onCopy = () {
        final source = '${mac.mount!.path}/Everyfin.app';
        expect(Process.runSync('chmod', [mode, source]).exitCode, 0);
      };
      await fetch();
      await Future.any([versions.finish(), restarted.future]);
      expect(restarted.isCompleted, isTrue);
      expect(app.statSync().mode & 0x1ff, int.parse(mode, radix: 8));
      expect(private().statSync().mode & 0x1ff, 0x1c0);
    });
  }

  test('a film starting during the copy needs another press and the signature is checked again', () async {
    var free = true;
    mac.onCopy = () => free = false;
    await fetch();
    await versions.finish(canRestart: () => free);
    expect(versions.step.value, isA<VersionReady>());
    expect(_program(app).readAsStringSync(), 'old');
    mac.failAt = 'other key';
    await versions.finish(canRestart: () => true);
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.otherKey);
    expect(mac.calls.where((call) => call == 'signature'), hasLength(2));
    expect(restarted.isCompleted, isFalse);
  });

  for (final (name, problem) in [
    ('attach', InstallProblem.wrongFile),
    ('copy', InstallProblem.noRoom),
    ('info', InstallProblem.wrongFile),
    ('processor', InstallProblem.wrongFile),
    ('signature', InstallProblem.wrongFile),
    ('other key', InstallProblem.otherKey),
    ('gatekeeper', InstallProblem.wrongFile),
    ('restart', InstallProblem.failed),
  ]) {
    test('a failure at $name leaves the old app in place and the image detached', () async {
      mac.failAt = name;
      await rejected(problem);
      expect(mac.calls, contains('detach'));
    });
  }

  for (final (key, value, problem) in [
    ('CFBundleIdentifier', 'some.other.app', InstallProblem.wrongFile),
    ('CFBundleShortVersionString', '1.2.4', InstallProblem.wrongFile),
    ('LSMinimumSystemVersion', '12.10', InstallProblem.tooOld),
    ('LSMinimumSystemVersion', '12.x', InstallProblem.wrongFile),
  ]) {
    test('the running app stays in place with $key set to $value', () async {
      mac.info[key] = value;
      await rejected(problem);
    });
  }

  for (final (what, problem) in [
    ('short', InstallProblem.noLine),
    ('broken line', InstallProblem.noLine),
    ('too long', InstallProblem.wrongFile),
    ('wrong sum', InstallProblem.wrongFile),
    ('full disk', InstallProblem.noRoom),
  ]) {
    test('a download with $what is gone without ever opening the image', () async {
      switch (what) {
        case 'short':
          page.newest = offer(size: 4);
        case 'too long':
          page.newest = offer(size: 2);
        case 'wrong sum':
          page.newest = offer(sha256: '0' * 64);
        case 'broken line':
          page.bytes = () => Stream.error(const ReleasesUnavailable('broken'));
        case 'full disk':
          page.bytes = () => Stream.error(const FileSystemException('full', '', OSError('', 28)));
      }
      await rejected(problem);
      expect(mac.calls, isNot(contains('attach')));
    });
  }

  test('there must be room beside the image even before fetching it', () async {
    mac.free = 2;
    await rejected(InstallProblem.noRoom);
    expect(page.opened, isEmpty);
  });

  test('a larger app must fit beside the image before copying it', () async {
    mac.free = 3;
    await rejected(InstallProblem.noRoom);
    expect(mac.calls, contains('detach'));
    expect(mac.calls, isNot(contains('copy')));
  });

  test('a changed image is never mounted', () async {
    await fetch();
    File('${private().path}/everyfin.dmg').writeAsStringSync('different');
    await versions.finish();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.wrongFile);
    expect(mac.calls, isNot(contains('attach')));
  });

  test('a change before the exchange leaves the replacement alone', () async {
    mac.onCopy = () {
      app.renameSync('${home.path}/earlier');
      _put(app, 'replacement');
    };
    await fetch();
    await versions.finish();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.changed);
    expect(_program(app).readAsStringSync(), 'replacement');
    expect(app.parent.listSync(), hasLength(1));
  });

  test('a disk that refuses the final exchange leaves the running app and no download', () async {
    installer = start(exchange: (first, second) => !second.path.endsWith('.app') && _exchange(first, second));
    await rejected(InstallProblem.failed);
  });

  test('a replacement at the moment of exchange gets its name back even if it is another app', () async {
    installer = start(
      exchange: (first, second) {
        if (second.path.endsWith('.app') && _program(second).readAsStringSync() == 'old') {
          second.renameSync('${second.path}.moved');
          second.createSync();
          File('${second.path}/other').writeAsStringSync('mine');
        }
        return _exchange(first, second);
      },
    );
    await fetch();
    await versions.finish();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.changed);
    expect(File('${app.path}/other').readAsStringSync(), 'mine');
    expect(restarted.isCompleted, isFalse);
  });

  test('a changed executable in the private copy can never take the public name', () async {
    await fetch();
    expect(await installer.prepare('1.2.3'), isNull);
    _program(staged()).writeAsStringSync('tampered');
    expect(await installer.install(), InstallProblem.wrongFile);
    expect(_program(app).readAsStringSync(), 'old');
    await installer.clear();
  });

  test('a replacement after the exchange stays in place and the earlier copy stays beside it', () async {
    installer = start(
      exchange: (first, second) {
        _exchange(first, second);
        if (second.path.endsWith('.app')) {
          second.renameSync('${second.path}.moved');
          _put(second, 'replacement');
        }
        return true;
      },
    );
    await fetch();
    await versions.finish();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.changed);
    final next = start();
    await next.opened();
    expect(store.read('mac_update:${app.path}'), isNull);
    final earlier = staged();
    await next.keep(Stream.value(bytes));
    expect((await next.inspect())?.sha256, sum);
    expect(_program(earlier).readAsStringSync(), 'old');
    await next.clear();
    expect(_program(app).readAsStringSync(), 'replacement');
    expect(_program(staged()).readAsStringSync(), 'old');
  });

  for (final file in ['MacOS/Everyfin', 'Info.plist']) {
    test('a replacement of $file during the last check keeps both apps and the record', () async {
      final replacement = File('${app.path}/Contents/$file');
      mac.onPublished = () {
        replacement.writeAsStringSync('replacement');
        if (file == 'Info.plist') mac.failAt = 'published';
      };
      await fetch();
      final key = 'mac_update:${app.path}';
      await versions.finish();
      expect((versions.step.value! as VersionFailed).problem, InstallProblem.changed);
      expect(restarted.isCompleted, isFalse);
      await installer.opened();
      expect(replacement.readAsStringSync(), 'replacement');
      expect(_program(staged()).readAsStringSync(), 'old');
      expect(store.read(key), isNotNull);
      await expectLater(installer.keep(Stream.value(bytes)), throwsA(isA<FileSystemException>()));
      final next = start();
      await next.opened();
      expect(_program(staged()).readAsStringSync(), 'old');
      expect(store.read(key), isNotNull);
      expect(await next.findWay(), isA<VersionOnPage>());
    });
  }

  test('a second press cannot lose a busy disk, even after a restart', () async {
    await fetch();
    mac.failAt = 'detach';
    await versions.finish();
    final key = 'mac_update:${app.path}';
    final record = store.read(key);
    final image = mac.attached;
    expect(record, isNotNull);
    expect(image, isNotNull);
    final attempts = mac.calls.where((call) => call == 'detach').length;
    await versions.install();
    expect((versions.step.value! as VersionFailed).problem, InstallProblem.failed);
    expect(mac.calls.where((call) => call == 'detach').length, greaterThan(attempts));
    expect(store.read(key), record);
    expect(mac.attached, image);
    final next = start();
    await next.opened();
    await expectLater(next.keep(Stream.value(bytes)), throwsA(isA<FileSystemException>()));
    expect(store.read(key), record);
    mac.failAt = null;
    await start().opened();
    expect(mac.attached, isNull);
    expect(store.read(key), isNull);
    expect(app.parent.listSync(), hasLength(1));
  });

  test('a second press releases the disk before recording a fresh download', () async {
    await fetch();
    mac.failAt = 'detach';
    await versions.finish();
    final folder = private();
    mac.failAt = null;
    store.onRecord = () {
      expect(mac.attached, isNull);
      expect(folder.existsSync(), isFalse);
    };
    await versions.install();
    expect(versions.step.value, isA<VersionReady>());
    await installer.clear();
    expect(app.parent.listSync(), hasLength(1));
  });

  test('after a crash the next start detaches the image and forgets the interrupted copy', () async {
    await fetch();
    mac.failAt = 'detach';
    await versions.finish();
    expect(_program(app).readAsStringSync(), 'old');
    expect(Directory('${private().path}/mounted').existsSync(), isTrue);
    mac.failAt = null;
    final next = start();
    await next.opened();
    expect(mac.attached, isNull);
    expect(app.parent.listSync(), hasLength(1));
  });

  test('a damaged record and an unrecognised folder both allow a fresh download', () async {
    final key = 'mac_update:${app.path}';
    await store.write(key, 'damaged');
    final next = start();
    await next.opened();
    expect(store.read(key), isNull);
    await next.keep(Stream.value(bytes));
    final folder = private();
    folder.renameSync('${home.path}/moved');
    folder.createSync();
    final mine = File('${folder.path}/my file')..writeAsStringSync('mine');
    final later = start();
    await later.opened();
    expect(store.read(key), isNull);
    await later.keep(Stream.value(bytes));
    expect((await later.inspect())?.sha256, sum);
    await later.clear();
    expect(mine.readAsStringSync(), 'mine');
  });

  test('an extra file and a failed settings write cannot block the next download', () async {
    await fetch();
    final other = File('${private().path}/mine')..writeAsStringSync('mine');
    store.isFull = true;
    final next = start();
    await next.opened();
    store.isFull = false;
    expect(await next.findWay(), isA<VersionRestart>());
    await next.keep(Stream.value(bytes));
    expect((await next.inspect())?.sha256, sum);
    await next.clear();
    expect(other.readAsStringSync(), 'mine');
  });

  test('only inode numbers survive a restart with a new device number', () async {
    await fetch();
    final key = 'mac_update:${app.path}';
    final record = jsonDecode(store.read(key)!) as List;
    expect(record.skip(1), everyElement(isA<int>()));
    // An earlier copy also wrote down the device number it saw.
    await store.write(key, jsonEncode([record.first, for (final inode in record.skip(1)) '999999:$inode']));
    await start().opened();
    expect(app.parent.listSync(), hasLength(1));
    expect(store.read(key), isNull);
  });

  test('a killed attach leaves a device but no mount point', () async {
    mac.failAt = 'interrupted';
    await rejected(InstallProblem.failed);
    expect(mac.calls, contains('detach'));
    expect(mac.attached, isNull);
  });

  test('the next start finds the attached image even without a mount point', () async {
    await fetch();
    mac.attached = '${private().path}/everyfin.dmg';
    await start().opened();
    expect(mac.attached, isNull);
    expect(app.parent.listSync(), hasLength(1));
  });

  test('a new name for the download cannot redirect the open writer', () async {
    final other = File('${home.path}/other')..writeAsStringSync('mine');
    final moved = File('${home.path}/moved');
    store.onRecord = () {
      final image = File('${private().path}/everyfin.dmg');
      image.renameSync(moved.path);
      Link(image.path).createSync(other.path);
    };
    await installer.keep(Stream.value(bytes));
    expect(other.readAsStringSync(), 'mine');
    expect(moved.readAsBytesSync(), bytes);
    expect(await installer.inspect(), isNull);
    await installer.clear();
    expect(Link('${private().path}/everyfin.dmg').existsSync(), isTrue);
  });

  test('an unexpected file during creation is never removed with its folder', () async {
    var first = true;
    final zone = Zone.current;
    await IOOverrides.runZoned(
      () async {
        await expectLater(installer.keep(Stream.value(bytes)), throwsA(isA<FileSystemException>()));
      },
      createFile: (path) {
        final file = zone.run(() => File(path));
        if (first && path.endsWith('/everyfin.dmg')) {
          first = false;
          file.writeAsStringSync('mine');
        }
        return file;
      },
    );
    expect(File('${private().path}/everyfin.dmg').readAsStringSync(), 'mine');
  });

  test('a framework changed after preparation fails verification at the public path and rolls back', () async {
    await fetch();
    expect(await installer.prepare('1.2.3'), isNull);
    File('${staged().path}/Contents/framework').writeAsStringSync('changed');
    mac.onPublished = () {
      expect(File('${app.path}/Contents/framework').readAsStringSync(), 'changed');
      mac.failAt = 'published';
    };
    expect(await Future.any([installer.install(), restarted.future]), InstallProblem.wrongFile);
    expect(mac.calls.last, 'published');
    expect(_program(app).readAsStringSync(), 'old');
    expect(restarted.isCompleted, isFalse);
    await installer.clear();
    expect(app.parent.listSync(), hasLength(1));
  });

  test('a film starting during the public check puts the old app back until the next press', () async {
    var free = true;
    mac.onPublished = () => free = false;
    await fetch();
    await Future.any([versions.finish(canRestart: () => free), restarted.future]);
    expect(versions.step.value, isA<VersionReady>());
    expect(_program(app).readAsStringSync(), 'old');
    expect(restarted.isCompleted, isFalse);
    await Future.any([versions.finish(canRestart: () => true), restarted.future]);
    expect(restarted.isCompleted, isTrue);
    expect(_program(app).readAsStringSync(), 'new');
  });

  test('a replacement of the private folder is never followed', () async {
    await fetch();
    final folder = private();
    final elsewhere = folder.renameSync('${home.path}/moved');
    Link(folder.path).createSync(elsewhere.path);
    await start().opened();
    expect(elsewhere.listSync(), hasLength(2));
  });

  for (final reason in ['original', 'rule', 'images', 'mounted', 'translocated', 'read-only', 'exchange', 'ignored']) {
    test('a copy with $reason unavailable or unsafe offers the download page', () async {
      mac.failAt = reason;
      switch (reason) {
        case 'mounted':
          mac.mounted = app.parent.path;
        case 'translocated':
          app = Directory('${home.path}/AppTranslocation/random/d/Everyfin.app');
          _put(app, 'old');
          installer = start();
        case 'read-only':
          Process.runSync('chmod', ['500', app.path]);
        case 'exchange':
          installer = start(exchange: (_, _) => false);
        case 'ignored':
          installer = start(exchange: (_, _) => true);
      }
      try {
        expect(await installer.findWay(), isA<VersionOnPage>());
        expect(app.parent.listSync(), hasLength(1));
      } finally {
        if (reason == 'read-only') Process.runSync('chmod', ['700', app.path]);
      }
    });
  }
}
