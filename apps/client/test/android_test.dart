import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:client/app_icon.dart';
import 'package:client/i18n.dart';
import 'package:client/input/gamepad.dart';
import 'package:client/platform/android/android_platform.dart';
import 'package:client/platform/platform.dart';
import 'package:client/platform/shared/system_cast_search.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  const channel = MethodChannel('client/device');
  const abilities = MethodChannel('client/abilities');
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late Directory home;
  late List<MethodCall> calls;
  late Map<String, Object?> description;
  setUp(() {
    home = Directory.systemTemp.createTempSync('android');
    calls = [];
    description = {
      'givenName': 'Living room',
      'maker': 'NVIDIA',
      'model': 'SHIELD Android TV',
      'version': '11',
      'build': 'NVIDIA/mdarcy/mdarcy:11/RQ1A.210105.003/7825230:user/release-keys',
      'memory': 3 << 30,
      'data': '${home.path}/no_backup',
      'cache': '${home.path}/cache',
      'hasYouTube': true,
      'hasSmallWindow': true,
      'hasCamera': true,
      'hasStartPage': true,
      'hasGoogleCast': false,
      'car': null,
      'isComingBack': false,
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'describe' => description,
        'icon' => description['icon'],
        'openInYouTube' => call.arguments == 'https://www.youtube.com/watch?v=known',
        _ => null,
      };
    });
    messenger.setMockMethodCallHandler(abilities, (_) => throw PlatformException(code: 'failed'));
  });
  tearDown(() {
    messenger
      ..setMockMethodCallHandler(channel, null)
      ..setMockMethodCallHandler(abilities, null);
    home.deleteSync(recursive: true);
  });

  Future<AndroidPlatform> load() => AndroidPlatform.load(MemoryLogger(), http: HttpClient(), kind: DeviceKind.tv);

  group('game controllers on Android TV', () {
    const pads = MethodChannel('client/gamepads');
    final sent = <(PadAction, PadChange)>[];
    late Gamepads rules;
    late Stream<PadReading> readings;
    late StreamSubscription<PadReading> subscription;

    void listen() {
      subscription = readings.listen((reading) => rules.read(reading, PadUse.browsing));
    }

    setUp(() async {
      sent.clear();
      rules = Gamepads(now: () => Duration.zero, send: (key, change) => sent.add((key, change)));
      readings = (await load()).gamepads;
      listen();
      addTearDown(() => subscription.cancel());
    });

    Future<void> send(String method, Object value) async {
      await messenger.handlePlatformMessage(pads.name, pads.codec.encodeMethodCall(MethodCall(method, value)), (_) {});
      // One message can put several readings on the stream.
      await pumpEventQueue();
    }

    Future<void> motion(int id, double x, double y, {double hat = 0, double right = 0}) =>
        send('motion', [id, x, y, hat, 0.0, 0.0, right]);

    test('returning keeps held axes quiet but hears the first new cross press', () async {
      await motion(4, 0.9, 0, right: 0.9);
      await motion(5, 0, 0, hat: 1);
      await subscription.cancel();
      rules.clear();
      sent.clear();
      listen();
      await motion(4, 0.8, 0, hat: -1, right: 0.8);
      expect(sent, [(PadAction.left, PadChange.down)]);
      await motion(5, 0, 0, hat: 1, right: 1);
      expect(sent, [(PadAction.left, PadChange.down), (PadAction.next, PadChange.down)]);
      await motion(4, 0, 0);
      await motion(5, 0, 0);
      expect(rules.nextRepeat, isNull);
      sent.clear();
      await motion(4, 1, 0, right: 1);
      expect(sent, [(PadAction.right, PadChange.down), (PadAction.next, PadChange.down)]);
    });

    test('a release while away lets the same hat direction act on the first report back', () async {
      await motion(4, 0, 0, hat: -1);
      await subscription.cancel();
      rules.clear();
      sent.clear();
      await motion(4, 0, 0);
      listen();
      await motion(4, 0, 0, hat: -1);
      expect(sent, [(PadAction.left, PadChange.down)]);
    });

    test('a pad removed out of focus leaves its number free for a fresh press', () async {
      await motion(4, 0.8, 0);
      await subscription.cancel();
      rules.clear();
      sent.clear();
      await send('cancel', 4);
      listen();
      await motion(4, 1, 0);
      expect(sent, [(PadAction.right, PadChange.down)]);
    });

    test('one Android batch keeps a hat tap and a second press after a release', () async {
      const down = [0.0, 0.0, 0.0, 1.0, 0.0, 0.0];
      const neutral = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
      await send('motion', [4, ...down, ...neutral, ...down, ...down, ...neutral]);
      expect(sent, [
        (PadAction.down, PadChange.down),
        (PadAction.down, PadChange.up),
        (PadAction.down, PadChange.down),
        (PadAction.down, PadChange.up),
      ]);
      expect(rules.nextRepeat, isNull);
    });

    test('a trigger that only moves an axis counts, and once where the pad sends a key as well', () async {
      await motion(4, 0, 0, right: 0.9);
      await send('down', [4, 105]);
      await send('up', [4, 105]);
      await motion(4, 0, 0);
      expect(sent, [(PadAction.next, PadChange.down), (PadAction.next, PadChange.up)]);
    });

    test('each stick and hat belongs to its pad, even while a button stays down', () async {
      await motion(4, 0.8, 0);
      await motion(5, 0, -1);
      await send('down', [4, 96]);
      await motion(4, 0, 0);
      await motion(5, 0, -1, hat: -1);
      await send('up', [4, 96]);
      await send('cancel', 5);
      expect(sent, [
        (PadAction.right, PadChange.down),
        (PadAction.up, PadChange.down),
        (PadAction.select, PadChange.down),
        (PadAction.right, PadChange.up),
        (PadAction.left, PadChange.down),
        (PadAction.select, PadChange.up),
        (PadAction.up, PadChange.cancel),
        (PadAction.left, PadChange.cancel),
      ]);
    });

    test('an Android cancellation before the ordinary release cancels OK', () async {
      await send('down', [4, 96]);
      await send('cancel', 4);
      await send('up', [4, 96]);
      expect(sent, [(PadAction.select, PadChange.down), (PadAction.select, PadChange.cancel)]);
    });

    test('two controllers hold OK independently and only the removed one lets go', () async {
      await send('down', [4, 96]);
      await send('down', [5, 96]);
      await send('up', [4, 96]);
      await send('down', [4, 109]);
      await send('cancel', 4);
      expect(sent, [
        (PadAction.select, PadChange.down),
        (PadAction.tab, PadChange.down),
        (PadAction.tab, PadChange.cancel),
      ]);
      await send('up', [5, 96]);
      expect(sent.last, (PadAction.select, PadChange.up));
    });
  });

  test('keeps what it knows where the system never copies it from', () async {
    final sut = await load();
    await sut.store.write('token', 'secret');

    expect(jsonDecode(File('${home.path}/no_backup/settings.json').readAsStringSync()), {'token': 'secret'});
  });

  for (final (given, maker, model, name) in [
    ('Living room', 'NVIDIA', 'SHIELD Android TV', 'Living room'),
    (null, 'NVIDIA', 'SHIELD Android TV', 'NVIDIA SHIELD Android TV'),
    (' ', 'Sony', 'BRAVIA 4K VH2', 'Sony BRAVIA 4K VH2'),
    (null, 'Google', 'google tv streamer', 'google tv streamer'),
  ]) {
    test('calls a $maker $model that its owner named "$given" $name', () async {
      description.addAll({'givenName': given, 'maker': maker, 'model': model});

      expect((await load()).deviceName, name);
    });
  }

  test('counts every update of the device as another one', () async {
    final before = (await load()).software;
    description['build'] = 'NVIDIA/mdarcy/mdarcy:11/RQ1A.210105.003/7999999:user/release-keys';

    expect((await load()).software, isNot(before));
  });

  for (final (memory, share) in [(900, 40), (1920, 80), (2880, 120), (8192, 128)]) {
    test('has $share MB for pictures where there are $memory MB', () async {
      description['memory'] = memory << 20;

      expect((await load()).pictureMemory >> 20, share);
    });
  }

  test('has the screen stay on, and lets it go', () async {
    final sut = await load();
    await sut.keepScreenOn(isOn: true);
    await sut.keepScreenOn(isOn: false);

    expect(calls.skip(1).map((call) => (call.method, call.arguments)), [
      ('keepScreenOn', true),
      ('keepScreenOn', false),
    ]);
  });

  for (final (id, isOpen) in [('known', true), ('other', false)]) {
    test('says that the YouTube app ${isOpen ? 'opened' : 'did not open'}', () async {
      final sut = await load();

      expect(await sut.otherApps!.open(YouTubeVideo(id).page), isOpen);
    });
  }

  test('opens nothing without the YouTube app', () async {
    description['hasYouTube'] = false;

    expect((await load()).otherApps, isNull);
  });

  for (final isComingBack in [true, false]) {
    test('knows that it was ${isComingBack ? '' : 'not '}ended behind the back of whoever opens it', () async {
      description['isComingBack'] = isComingBack;

      expect((await load()).isComingBack, isComingBack);
    });
  }

  group('when nothing came on the screen', () {
    test('writes down why it had to begin anew', () async {
      description['missed'] = 'resumed, may draw, has asked, last 4312 ms ago';
      final logger = MemoryLogger();
      await AndroidPlatform.load(logger, http: HttpClient(), kind: DeviceKind.tv);

      expect(logger.errors, contains(allOf(contains('began anew'), contains('has asked, last 4312 ms ago'))));
    });

    test('writes down nothing at any other start', () async {
      final logger = MemoryLogger();
      await AndroidPlatform.load(logger, http: HttpClient(), kind: DeviceKind.tv);

      expect(logger.errors, isNot(contains(contains('began anew'))));
    });

    Future<String?> ask(String what) async {
      const codec = StandardMethodCodec();
      late final ByteData answer;
      await messenger.handlePlatformMessage(
        'client/sight',
        codec.encodeMethodCall(MethodCall(what)),
        (data) => answer = data!,
      );
      return codec.decodeEnvelope(answer) as String?;
    }

    testWidgets('has what is on put away, and says at once what it was waiting for', (tester) async {
      final sut = (await tester.runAsync(load))!;
      final isAway = Completer<void>();
      sut.sleep.listen(onSleep: () => isAway.future, onWake: () {});
      var hasAnswered = false;
      final answer = ask('putAway').whenComplete(() => hasAnswered = true);
      expect(await ask('explain'), contains('draw'));
      await tester.pump();
      expect(hasAnswered, isFalse);

      isAway.complete();
      await answer;
    });

    testWidgets('wakes up what was put away when the app goes on after all', (tester) async {
      final sut = (await tester.runAsync(load))!;
      final heard = <String>[];
      final stop = sut.sleep.listen(onSleep: () async => heard.add('sleep'), onWake: () => heard.add('wake'));
      await ask('putAway');
      await ask('goOn');
      stop();
      await ask('goOn');

      expect(heard, ['sleep', 'wake']);
    });

    testWidgets('says what it was waiting for', (tester) async {
      await tester.runAsync(load);
      await tester.pumpWidget(const SizedBox());
      expect(await ask('explain'), contains('may draw, has not asked'));

      tester.binding.scheduleFrame();
      expect(await ask('explain'), allOf(contains('may draw, has asked'), matches(r'last -?\d+ ms ago')));
    });
  });

  test('asks a TV for nothing that only a device in a hand has', () async {
    final sut = await load();

    expect(sut.castSearch, isA<SystemCastSearch>());
    expect([sut.screenCare, sut.smallWindow, sut.network, sut.hasWindow, sut.car], everyElement(isNull));
    expect(sut.isNear, isFalse);
    expect(sut.use, DeviceUse.shared);
    expect(sut.atHand.value, (touch: false, pointer: false, keyboard: false));
  });

  for (final has in [true, false]) {
    test('has ${has ? 'a' : 'no'} start page where the TV has ${has ? 'one' : 'none'} for apps', () async {
      description['hasStartPage'] = has;

      expect((await load()).startPage, has ? isNotNull : isNull);
    });
  }

  test('asks the system which icon it shows, and has it show another one', () async {
    description['icon'] = 'moonlight';
    final sut = (await load()).iconChoice!;
    await pumpEventQueue();
    expect((sut.icon.value, sut.reach), (AppIcon.moonlight, IconReach.everywhere));

    expect(await sut.choose(AppIcon.seaGreen), isTrue);

    expect((calls.last.method, calls.last.arguments), ('showIcon', 'seaGreen'));
  });

  test('has one icon in the app for the screen of a car, which nobody changes', () async {
    isCarApp = true;
    addTearDown(() => isCarApp = false);

    expect((await load()).iconChoice, isNull);
  });

  test('asks for no icon while it starts', () async {
    await load();
    await pumpEventQueue();

    expect(calls.map((call) => call.method), isNot(contains('icon')));
  });

  test('asks for the sound of the device before it plays', () async {
    const videos = MethodChannel('client/video');
    const sound = MethodChannel('client/sound');
    messenger
      ..setMockMethodCallHandler(videos, (call) async => calls.add(call))
      ..setMockMethodCallHandler(sound, (call) async {
        calls.add(call);
        return 'ours';
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(videos, null)
        ..setMockMethodCallHandler(sound, null);
    });

    final session = await (await load()).player.open(Uri.parse('http://server/video'));
    await session.play();

    expect(calls.map((call) => call.method).skip(1).take(3), ['open', 'claim', 'play']);
  });
}
