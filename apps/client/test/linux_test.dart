@TestOn('!windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:client/i18n.dart';
import 'package:client/platform/linux/linux_discovery.dart';
import 'package:client/platform/linux/linux_platform.dart';
import 'package:client/platform/linux/sound_outputs.dart';
import 'package:client/platform/platform.dart';
import 'package:client/platform/shared/lan_cast_search.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'pretend_computer.dart';

/// Of a disk that has no locks.
class _FileWithoutLock extends Fake implements File, RandomAccessFile {
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async => this;

  @override
  Future<RandomAccessFile> lock([FileLock mode = FileLock.exclusive, int start = 0, int end = -1]) =>
      throw const FileSystemException('', '', OSError('', _notSupported));

  static const _notSupported = 95;

  @override
  Future<void> close() async {}
}

void main() {
  group('findSoundOutputs', () {
    late Directory home;

    setUp(() => home = Directory.systemTemp.createTempSync('sound'));
    tearDown(() => home.deleteSync(recursive: true));

    Future<Set<String>> find({Map<String, String> environment = const {}}) =>
        findSoundOutputs(environment: {'XDG_RUNTIME_DIR': home.path, ...environment}, devices: '${home.path}/snd');

    test('finds nothing where there is nothing', () async {
      expect(await find(), isEmpty);
      expect(await find(environment: const {'PULSE_SERVER': 'tcp:elsewhere'}), isEmpty);
    });

    test('finds a loudspeaker, and takes no microphone for one', () async {
      for (final name in const ['pcmC0D3p', 'pcmC0D0c', 'controlC0']) {
        File('${home.path}/snd/$name').createSync(recursive: true);
      }

      expect(await find(), {'${home.path}/snd/pcmC0D3p'});
    });

    for (final (place, environment) in [
      ('pulse/native', const <String, String>{}),
      ('chosen', const {'PULSE_SERVER': '{1f}unix:%/chosen tcp:elsewhere'}),
      ('folder/native', const {'PULSE_RUNTIME_PATH': '%/folder'}),
    ]) {
      test('finds the sound service at $place, as long as it answers', () async {
        final path = (File('${home.path}/$place')..parent.createSync(recursive: true)).path;
        final service = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
        final own = environment.map((name, value) => MapEntry(name, value.replaceAll('%', home.path)));

        expect(await find(environment: own), {path});
        await service.close();
        File(path).createSync();

        expect(await find(environment: own), isEmpty);
      });
    }
  });

  test('offers the download page unless the package manager brings new versions', () async {
    PretendComputer();
    final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);
    final folder = Directory.systemTemp.createTempSync('everyfin');
    addTearDown(() => folder.deleteSync(recursive: true));
    final marker = File('${folder.path}/managed');
    final besideProgram = '${File(Platform.resolvedExecutable).parent.path}/managed';

    await IOOverrides.runZoned(() async {
      expect(await sut.findVersionWay(), isA<VersionOnPage>());
      await marker.create();
      expect(await sut.findVersionWay(), isNull);
    }, createFile: (path) => path == besideProgram ? marker : Zone.root.run(() => File(path)));
  });

  for (final console in [false, true]) {
    test(
      console ? 'Game Mode has no way out of full screen' : 'Linux on the desktop can still change windows',
      () async {
        thisDevice = console ? DeviceKind.console : DeviceKind.computer;
        addTearDown(() => thisDevice = DeviceKind.other);
        PretendComputer(answers: {'windowManager': 'KWin'});
        final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);

        expect(sut.fullScreen == null, console);
        expect(sut.needsGamepadKeyboard, isTrue);
        expect(sut.needsScreensaver, console);
        expect(sut.canDock, console);
        expect(sut.iconChoice == null, console);
      },
    );
  }

  test('says that nothing plays where there is no mpv', () async {
    PretendComputer();
    final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);

    await expectLater(sut.player.open(Uri.parse('http://server/video')), throwsA(isA<PlayerMissing>()));
    expect(sut.capabilities.video, isNotEmpty, reason: 'the server is asked all the same');
  });

  test('is nobody else to a server when it cannot see whether there is another copy', () async {
    PretendComputer();
    final sut = await IOOverrides.runZoned(
      () => LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null),
      createFile: (path) => path.endsWith('/lock') ? _FileWithoutLock() : Zone.root.run(() => File(path)),
    );

    final seats = [for (var copy = 0; copy < 2; copy++) await ChannelSeats(note: sut.sharedNote!).take()];

    expect(seats.toSet(), hasLength(2));
    expect(seats, everyElement(greaterThan(1)));
  });

  test('finds servers behind a firewall', () async {
    PretendComputer();
    final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);

    expect(sut.discovery, isA<LinuxDiscovery>());
  });

  test('can look for Chromecasts', () async {
    PretendComputer();
    final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);

    expect(sut.castSearch, isA<LanCastSearch>());
  });

  for (final (place, manager, reach) in [
    ('a desktop that shows the icon of a window', 'KWin', IconReach.onWindow),
    ('GNOME, which shows only what is installed', 'GNOME Shell', null),
    ('Wayland, where a window has none', null, null),
  ]) {
    test('${reach == null ? 'offers no' : 'offers a'} choice of the icon on $place', () async {
      PretendComputer(answers: {'windowManager': manager});
      final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);

      expect(sut.iconChoice?.reach, reach);
    });
  }

  test('closes its window to end the app', () async {
    final computer = PretendComputer();
    final sut = await LinuxPlatform.load(MemoryLogger(), http: HttpClient(), openMpv: (_) async => null);

    await sut.exit();

    expect(computer.calls.last.method, 'close');
  });
}
