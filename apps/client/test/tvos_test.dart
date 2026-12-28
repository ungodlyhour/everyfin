import 'dart:io';
import 'dart:ui';

import 'package:client/platform/platform.dart';
import 'package:client/platform/shared/computer.dart';
import 'package:client/platform/tvos/kept_store.dart';
import 'package:client/platform/tvos/tvos_keyboard.dart';
import 'package:client/platform/tvos/tvos_platform.dart';
import 'package:client/platform/shared/system_cast_search.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _kept = MethodChannel('client/kept');
const _keyboard = MethodChannel('client/keyboard');

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  Set<String?> find(String pattern, List<String> files) => {
    for (final file in files)
      for (final match in RegExp(pattern).allMatches(File(file).readAsStringSync())) match[1],
  };

  test('the program around the app answers all that a device is asked', () {
    final asked = find(r"channel\s*\.invoke\w+(?:<.+>)?\('(\w+)'", [
      'lib/platform/shared/computer.dart',
      'lib/platform/tvos/tvos_device.dart',
    ]);

    // There is no browser, and it says with everything else where the only folder is.
    expect(find(r'case \("(\w+)"', ['tvos/Runner/Device.swift']), asked.difference({'folders', 'open'}));
  });

  for (final (swift, dart) in [('Kept', 'kept_store'), ('Keyboard', 'tvos_keyboard')]) {
    test('$swift.swift answers what $dart.dart asks', () {
      final asked = find(r"_channel\s*\.invoke\w+(?:<.+>)?\(\s*'(\w+)'", ['lib/platform/tvos/$dart.dart']);

      expect(asked, isNotEmpty);
      expect(find(r'case \("(\w+)"', ['tvos/Runner/$swift.swift']), asked);
    });
  }

  test('the keyboard is told all that Keyboard.swift reads', () async {
    MethodCall? asked;
    messenger.setMockMethodCallHandler(_keyboard, (call) async {
      asked = call;
      return 'Ada';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_keyboard, null));

    expect(await const TvosKeyboard().type(title: 'Name', detail: 'Yours', initial: 'A'), 'Ada');
    expect(asked!.arguments, {'title': 'Name', 'detail': 'Yours', 'text': 'A', 'isSecret': false, 'isAddress': false});
    expect(
      find(r'line\["(\w+)"\]', ['tvos/Runner/Keyboard.swift']),
      (asked!.arguments as Map<Object?, Object?>).keys.toSet(),
    );
  });

  group('KeptStore', () {
    late Map<Object?, Object?> kept;
    setUp(() {
      kept = {'a/1': 'one'};
      messenger.setMockMethodCallHandler(_kept, (call) async {
        if (call.method == 'keep') {
          kept = call.arguments as Map<Object?, Object?>;
        }
        return call.method == 'recall' ? kept : null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(_kept, null));

    test('has what was kept before', () async {
      final sut = await KeptStore.open();

      expect([sut.read('a/1'), sut.read('a/2')], ['one', null]);
    });

    test('keeps the last of several quick writes, and forgets', () async {
      final sut = await KeptStore.open();
      await Future.wait([sut.write('b', '1'), sut.write('b', '2'), sut.write('c', '3'), sut.write('c', null)]);
      expect(kept, {'a/1': 'one', 'b': '2'});

      await sut.removeAll('a/');
      expect(kept, {'b': '2'});
      expect((await KeptStore.open()).read('b'), '2');
    });

    test('is through with everything once it is flushed, also when something could not be kept', () async {
      final sut = await KeptStore.open();
      messenger.setMockMethodCallHandler(_kept, (_) async => throw PlatformException(code: 'failed'));
      final failed = expectLater(sut.write('b', '1'), throwsA(isA<PlatformException>()));

      await sut.flush();

      await failed;
    });

    test('refuses only what tvOS would end the app for, and keeps what comes after', () async {
      final sut = await KeptStore.open();
      await sut.write('b', 'x' * (300 << 10));

      for (final (key, length) in [('b', 500 << 10), ('c', 200 << 10)]) {
        await expectLater(sut.write(key, 'y' * length), throwsA(isA<PlatformException>()), reason: key);
      }
      expect((sut.read('b')!.length, sut.read('c')), (300 << 10, null));

      await sut.write('b', 'x' * (350 << 10));
      await sut.write('d', 'little');
      final again = await KeptStore.open();
      expect(
        [again.read('a/1'), again.read('b')!.length, again.read('c'), again.read('d')],
        ['one', 350 << 10, null, 'little'],
      );
    });
  });

  group('TvosPlatform', () {
    late List<MethodCall> calls;
    var isSimulated = false;

    setUp(() {
      calls = [];
      isSimulated = false;
      messenger
        ..setMockMethodCallHandler(Computer.channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'describe' => {
              'kind': 'Apple TV',
              'system': 'tvOS 26.5',
              'memory': 3 << 30,
              'cache': '/caches',
              'isComingBack': true,
              'isSimulated': isSimulated,
            },
            _ => null,
          };
        })
        ..setMockMethodCallHandler(_kept, (_) async => {'who': 'Ada'})
        ..setMockMethodCallHandler(
          const MethodChannel('client/abilities'),
          (_) async => {'plays': <String>[], 'chips': <String>[], 'hdr': <String>[], 'hasScreenRates': false},
        );
    });

    Future<TvosPlatform> load() => TvosPlatform.load(MemoryLogger(), http: HttpClient());

    test('a refused FCast search can open the settings of the TV', () async {
      const channel = EventChannel('client/cast_search');
      messenger.setMockStreamHandler(
        channel,
        MockStreamHandler.inline(onListen: (_, sink) => sink.error(code: 'refused')),
      );
      addTearDown(() => messenger.setMockStreamHandler(channel, null));
      final sut = await load();
      try {
        await sut.castSearch.search(onlyFCast: true).first;
        fail('The refusal was lost');
      } on SearchRefused catch (refused) {
        await refused.openSettings();
      }
      expect(calls.last.method, 'openSettings');
    });

    test('says what it is, and has its settings from tvOS', () async {
      final sut = await load();

      expect([sut.deviceName, sut.software, sut.isComingBack], ['Apple TV', 'tvOS 26.5', true]);
      expect(sut.store.read('who'), 'Ada');
    });

    test('has only its own highlight in the simulator, where tvOS moves one too', () async {
      final dispatcher = PlatformDispatcher.instance;
      final onAction = dispatcher.onSemanticsActionEvent;
      addTearDown(() => dispatcher.onSemanticsActionEvent = onAction);

      await load();
      expect(dispatcher.onSemanticsActionEvent, onAction);

      isSimulated = true;
      await load();
      expect(dispatcher.onSemanticsActionEvent, isNull);
    });

    test('is a TV, with nothing that only a hand or a desk has', () async {
      final sut = await load();

      expect([sut.isNear, sut.isPointedAt, sut.hasTextInput], [false, false, false]);
      expect(sut.use, DeviceUse.shared);
      expect(sut.atHand.value, nothingInHand);
      expect(sut.castSearch, isA<SystemCastSearch>());
      expect([
        sut.screenCare,
        sut.smallWindow,
        sut.codeReader,
        sut.pictureChooser,
        sut.titles,
        sut.network,
        sut.startPage,
      ], everyElement(isNull));
    });

    test('keeps the screen on while something plays', () async {
      final sut = await load();

      await sut.keepScreenOn(isOn: true);

      expect(calls.last, isMethodCall('keepScreenOn', arguments: true));
    });

    test('leaves it to tvOS to lead out of the app, and says beforehand when Back does', () async {
      final sut = await load();
      expect((sut.backAtStart, sut.wayOut.value), (BackAtStart.hides, true));

      sut.wayOut.value = false;
      sut.wayOut.value = true;
      await sut.exit();

      expect(calls.skip(1), [isMethodCall('setWayOut', arguments: false), isMethodCall('setWayOut', arguments: true)]);
    });
  });
}
