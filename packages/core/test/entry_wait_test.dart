import 'dart:convert';

import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fake_letter_boxes.dart';
import 'fake_time.dart';
import 'fakes.dart';

final _answer = EntryAnswer(serverId: 's1', addresses: [Uri.parse('http://10.0.0.2:8096')], secrets: const ['a', 'b']);

class _Context {
  _Context({DateTime Function() now = DateTime.now}) : _now = now;

  final DateTime Function() _now;
  final boxes = FakeLetterBoxes();
  final answers = <EntryWord>[];

  /// The key that came with the last of them.
  LetterKey? friend;
  int outdated = 0;
  late final sut = EntryWait(
    deviceId: 'tv',
    device: 'Living room',
    boxes: boxes,
    meeting: boxes,
    logger: MemoryLogger(),
    now: _now,
    onAnswer: (word, key) {
      answers.add(word);
      friend = key;
    },
    onOutdated: () => outdated++,
  );

  EntryCode get code => sut.code.value!;
  EntryVisitor? get visitor => sut.visitor.value;

  Future<EntryVisit?> begin([EntryCode? code]) => EntryVisit.begin(code ?? this.code, boxes: boxes);
}

void main() {
  group('EntryWait', () {
    test('shows a code with which a phone says where the server is and who may be in', () async {
      final ctx = _Context();
      await ctx.sut.start();
      expect((ctx.code.deviceId, ctx.code.device, ctx.visitor), ('tv', 'Living room', null));

      final phone = (await ctx.begin())!;
      expect(ctx.visitor, (number: phone.number, isSure: false));
      expect(await phone.tell(const EntryMatch(isSame: true)), isTrue);
      expect(ctx.visitor, (number: phone.number, isSure: true));

      expect(await phone.tell(_answer), isTrue);
      expect(ctx.answers, isEmpty);
      await pumpEventQueue();

      expect(ctx.answers.single.toText(), _answer.toText());
      expect((ctx.sut.code.value, ctx.visitor), (null, null));
      expect(ctx.boxes.boxes, isEmpty);
      expect(ctx.outdated, 0);
    });

    test('begins with a new code when somebody does not see the same number', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final before = ctx.code;
      final phone = (await ctx.begin())!;

      expect(await phone.tell(const EntryMatch(isSame: false)), isTrue);
      await pumpEventQueue();

      expect(ctx.visitor, isNull);
      expect(ctx.code.key.name, isNot(before.key.name));
      expect(await phone.tell(_answer), isFalse);
      expect(ctx.answers, isEmpty);
    });

    test('says that no phone can come where the network has gone with the code before', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final phone = (await ctx.begin())!;
      ctx.boxes.failure = const LetterBoxFailed('No network');

      await phone.tell(const EntryMatch(isSame: false));
      await pumpEventQueue();

      expect((ctx.sut.code.value, ctx.sut.hasWay.value), (null, false));
      ctx.sut.stop();
    });

    test('shows no more what somebody has stopped just then', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final phone = (await ctx.begin())!;

      await phone.tell(const EntryMatch(isSame: false));
      ctx.sut.stop();
      await pumpEventQueue();

      expect(ctx.sut.code.value, isNull);
    });

    test('believes the phone whose number is on the screen, and none before it', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final one = await visit(ctx.code, boxes: ctx.boxes);

      final other = (await ctx.begin())!;

      expect(ctx.visitor, (number: other.number, isSure: false));
      expect(await one.tell(_answer), isFalse);
      expect(await other.tell(_answer), isTrue);
    });

    test('forgets a phone that never says who may be in', () async {
      final ctx = _Context();
      final time = FakeTime();
      await time.run(ctx.sut.start);
      final before = ctx.code;
      final phone = (await time.run(() => ctx.begin()))!;

      await time.pass(pairLimit);

      expect(ctx.visitor, isNull);
      expect(ctx.code.key.name, isNot(before.key.name));
      expect(await phone.tell(_answer), isFalse);
      ctx.sut.stop();
    });

    test('gives nobody many tries to get at the same number', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      final before = ctx.code;
      Future<EntryWord?> greet() =>
          sayAsPage(before.key, EntryPromise(EntryPair.promise(before.key, LetterKey.draw())), boxes: ctx.boxes);

      for (var i = 0; i < mostGreetings; i++) {
        expect(await greet(), isA<EntryHalf>());
      }
      expect(await greet(), isNull);
      await pumpEventQueue();

      expect(ctx.code.key.name, isNot(before.key.name));
      expect(ctx.visitor, isNull);
    });

    test('says its half once for the same promise, and shows a number only for the half that was promised', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      final key = ctx.code.key;
      final half = LetterKey.draw();
      final promise = EntryPromise(EntryPair.promise(key, half));
      Future<EntryHalf?> greet() async => await sayAsPage(key, promise, boxes: ctx.boxes) as EntryHalf?;

      final one = await greet();
      expect((await greet())!.half, one!.half);
      await sayAsPage(key, EntryHalf(LetterKey.draw()), boxes: ctx.boxes);
      expect(ctx.visitor, isNull);
      await sayAsPage(key, EntryHalf(half), boxes: ctx.boxes);

      expect(ctx.visitor?.number, EntryPair(key, ofPhone: half, ofDevice: one.half).number);
    });

    test('tells a phone with an older version nothing, and says so here', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();

      for (final word in [_answer, const EntryAddress('10.0.0.5')]) {
        expect(await ctx.boxes.deliver(ctx.boxes.met.keys.single, ctx.code.key.seal(word.toText())), isNull);
      }
      await pumpEventQueue();

      expect(ctx.answers, isEmpty);
      expect(ctx.outdated, 2);
    });

    test('hears where the server is from our page on the web, which can try again without another number', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      final before = ctx.code.key;
      final key = await meetAsPage(before, boxes: ctx.boxes);
      await sayAsPage(key, const EntryAddress('10.0.0.5'), boxes: ctx.boxes, place: before.name);
      await pumpEventQueue();
      expect(ctx.answers.single, isA<EntryAddress>().having((word) => word.address, 'address', '10.0.0.5'));
      expect(ctx.friend!.name, key.name);

      await ctx.sut.start(friend: ctx.friend);
      expect(ctx.visitor, isNull);
      await sayAsPage(key, const EntryAddress('10.0.0.6'), boxes: ctx.boxes, place: ctx.code.key.name);
      await pumpEventQueue();

      expect(ctx.answers, hasLength(2));
      ctx.sut.stop();
    });

    group('hears nothing more from our page once its number is ten minutes old', () {
      final time = FakeTime();
      late _Context ctx;
      late LetterKey key;
      Future<void> say(String address) async {
        await time.run(() => ctx.boxes.deliver(ctx.boxes.met.keys.single, key.seal(EntryAddress(address).toText())));
        await time.pass(Duration.zero);
      }

      setUp(() async {
        ctx = _Context(now: time.now)..boxes.hasMeeting = true;
        await time.run(ctx.sut.start);
        key = await time.run(() => meetAsPage(ctx.code.key, boxes: ctx.boxes));
        await time.pass(pairLimit * 0.4);
        await say('10.0.0.5');
      });
      tearDown(() => ctx.sut.stop());

      test('however often it has tried again', () async {
        await time.run(() => ctx.sut.start(friend: ctx.friend));
        await time.pass(pairLimit * 0.4);
        await say('10.0.0.6');
        await time.run(() => ctx.sut.start(friend: ctx.friend));
        final before = ctx.code.key;

        await time.pass(pairLimit * 0.2);
        await say('10.0.0.7');

        expect(ctx.answers, hasLength(2));
        expect(ctx.code.key.name, isNot(before.name));
      });

      test('also when this device was out of sight meanwhile', () async {
        await time.pass(pairLimit);
        await time.run(() => ctx.sut.start(friend: ctx.friend));

        await say('10.0.0.6');

        expect(ctx.answers, hasLength(1));
      });
    });

    group('our page', () {
      final key = LetterKey.random();
      final request = DeviceRequest(server: Uri.parse('http://10.0.0.5:8096'), codes: const ['123456'], device: 'TV');

      test('is led on to the server once, as soon as it waits for that', () async {
        final boxes = FakeLetterBoxes()..hasMeeting = true;
        final time = FakeTime();
        await time.run(() async => EntryPage(key, boxes: boxes).leadOn(request));
        await time.pass(pageAgainDelay * 2.5);
        final words = await hearAsPage(key, boxes: boxes);

        await time.pass(pageAgainDelay * pageTries);

        expect(words, [
          {'link': '${request.getAddress()}'},
        ]);
      });

      test('gets the key of the next code when there was no server', () async {
        final boxes = FakeLetterBoxes()..hasMeeting = true;
        final next = LetterKey.random();
        final words = await hearAsPage(key, boxes: boxes);

        EntryPage(key, boxes: boxes).askAgain(next);
        await pumpEventQueue();

        expect(words, [
          {'place': next.name},
        ]);
      });

      for (final (name, end) in <(String, void Function(EntryPage))>[
        ('is told nothing more once that is over', (page) => page.stop()),
        ('that never comes back is given up', (_) {}),
      ]) {
        test(name, () async {
          final boxes = FakeLetterBoxes()..hasMeeting = true;
          final time = FakeTime();
          final page = EntryPage(key, boxes: boxes);
          await time.run(() async => page.leadOn(request));
          await time.settle();
          end(page);
          await time.pass(pageAgainDelay * pageTries);
          final words = await hearAsPage(key, boxes: boxes);

          await time.pass(pageAgainDelay * pageTries);

          expect(words, isEmpty);
        });
      }
    });

    test('takes nothing that was written without the code, and waits on', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final Uri(:authority, :path) = ctx.boxes.boxes.keys.single;
      final others = LetterKey.random();

      expect(await ctx.boxes.deliver(Uri.parse('http://$authority$path'), others.seal(_answer.toText())), isNull);
      expect(await ctx.boxes.deliver(Uri.parse('http://$authority$path'), ctx.code.key.seal('{}')), isNull);
      await pumpEventQueue();

      expect(ctx.answers, isEmpty);
      expect(ctx.outdated, 0);
      expect(await ctx.begin(), isNotNull);
    });

    test('has a new code each time, and the one before is worth nothing', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final before = ctx.code;
      ctx.sut.stop();
      expect(await ctx.begin(before), isNull);

      await ctx.sut.start();

      expect(ctx.code.key.name, isNot(before.key.name));
      expect(await ctx.begin(before), isNull);
    });

    test('closes a box that opens only after it has stopped', () async {
      final ctx = _Context();
      final opening = ctx.sut.start();
      ctx.sut.stop();
      await opening;

      expect(ctx.sut.code.value, isNull);
      expect(ctx.boxes.boxes, isEmpty);
    });

    for (final (name, boxes) in [
      ('no box', FakeLetterBoxes()..failure = const LetterBoxFailed('Not allowed')),
      ('no address', FakeLetterBoxes()..addresses = const []),
      ('nothing of the kind', null),
    ]) {
      for (final hasMeeting in [true, false]) {
        test('shows ${hasMeeting ? 'a' : 'no'} code where the device has $name and the meeting point is '
            '${hasMeeting ? 'there' : 'away'}', () async {
          final meeting = FakeLetterBoxes()..hasMeeting = hasMeeting;
          final sut = EntryWait(
            deviceId: 'tv',
            device: '',
            boxes: boxes,
            meeting: meeting,
            logger: MemoryLogger(),
            now: DateTime.now,
            onAnswer: (_, _) {},
            onOutdated: () {},
          );

          await sut.start();

          expect(sut.hasWay.value, hasMeeting);
          expect(sut.code.value?.addresses, hasMeeting ? isEmpty : isNull);
          sut.stop();
          expect(meeting.met, isEmpty);
        });
      }
    }

    test('counts a letter once that comes to two addresses at the same time', () async {
      final ctx = _Context()..boxes.addresses = ['192.168.1.5:1', '192.168.1.6:1'];
      await ctx.sut.start();
      final phone = await visit(ctx.code, boxes: ctx.boxes);

      expect(await phone.tell(_answer), isTrue);
      await pumpEventQueue();

      expect(ctx.answers, hasLength(1));
    });

    test('has a code by itself once the network is there', () async {
      final ctx = _Context()..boxes.failure = const LetterBoxFailed('No network');
      final time = FakeTime();
      await time.run(ctx.sut.start);
      expect(ctx.sut.hasWay.value, isFalse);

      ctx.boxes.failure = null;
      await time.pass(waitAgainDelay);

      expect(ctx.sut.hasWay.value, isTrue);
      expect(ctx.code.addresses, ['192.168.1.5:1']);
      ctx.sut.stop();
      expect(ctx.boxes.boxes, isEmpty);
    });

    test('says with the same key where it is at home, when only the meeting point was there', () async {
      final ctx = _Context()
        ..boxes.failure = const LetterBoxFailed('No network')
        ..boxes.hasMeeting = true;
      final time = FakeTime();
      await time.run(ctx.sut.start);
      expect(ctx.sut.hasWay.value, isTrue);
      final before = ctx.code;
      expect(before.addresses, isEmpty);

      ctx.boxes.failure = null;
      await time.pass(waitAgainDelay);

      expect(ctx.code.addresses, ['192.168.1.5:1']);
      expect(ctx.code.key.name, before.key.name);
      ctx.sut.stop();
    });

    test('has a code by itself once the meeting point is there', () async {
      final boxes = FakeLetterBoxes();
      final sut = EntryWait(
        deviceId: 'tv',
        device: '',
        boxes: null,
        meeting: boxes,
        logger: MemoryLogger(),
        now: DateTime.now,
        onAnswer: (_, _) {},
        onOutdated: () {},
      );
      final time = FakeTime();
      await time.run(sut.start);
      expect(sut.hasWay.value, isFalse);

      boxes.hasMeeting = true;
      await time.pass(waitAgainDelay);

      expect(sut.code.value, isNotNull);
      expect(boxes.ping, meetingPing);
      sut.stop();
    });

    test('comes back to the meeting point after the line broke', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      final time = FakeTime();
      await time.run(ctx.sut.start);
      ctx.boxes.met.values.single.breakOff();
      await time.settle();
      expect(ctx.boxes.met, isEmpty);

      await time.pass(waitAgainDelay);

      expect(ctx.boxes.met, hasLength(1));
      ctx.sut.stop();
      await time.pass(waitAgainDelay);
      expect(ctx.boxes.met, isEmpty);
    });

    test('comes back at once where the line was good for a while, because the code is still on the screen', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      final time = FakeTime();
      await time.run(ctx.sut.start);
      final before = ctx.code;
      await time.pass(waitAgainDelay);

      ctx.boxes.met.values.single.breakOff();
      await time.pass(Duration.zero);

      expect(ctx.boxes.met, hasLength(1));
      expect(ctx.code, same(before));
      ctx.boxes.met.values.single.breakOff();
      await time.pass(waitAgainDelay ~/ 2);
      expect(ctx.boxes.met, isEmpty, reason: 'one that breaks each time is not tried without a rest');
      ctx.sut.stop();
    });
  });

  group('EntryVisit', () {
    test('needs one of the addresses only', () async {
      final ctx = _Context();
      ctx.boxes.addresses = ['10.8.0.1:1', '192.168.1.5:1'];
      await ctx.sut.start();
      ctx.boxes.silent.add('10.8.0.1');

      final phone = await visit(ctx.code, boxes: ctx.boxes);

      expect(await phone.tell(_answer), isTrue);
    });

    test('goes straight to a device at home, and the meeting point hears nothing', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();

      final phone = await visit(ctx.code, boxes: ctx.boxes);
      await phone.tell(_answer);

      expect(ctx.boxes.handedOn, 0);
    });

    test('goes by the meeting point where the device cannot be reached', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      final time = FakeTime();
      await time.run(ctx.sut.start);
      ctx.boxes.silent.add('192.168.1.5');

      final coming = time.run(ctx.begin);
      await time.pass(letterLimitAtHome);
      final phone = (await coming)!;
      expect(ctx.visitor?.number, phone.number);
      expect(await time.run(() => phone.tell(_answer)), isTrue);
      await time.pass(Duration.zero);

      expect(ctx.answers.single.toText(), _answer.toText());
      expect(ctx.boxes.met, isEmpty);
    });

    test('goes there also where something else answers at the address of the device', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      ctx.boxes.boxes.updateAll(
        (_, _) =>
            (_) => utf8.encode('<html>Sign in to the Wi-Fi</html>'),
      );

      final phone = (await ctx.begin())!;

      expect(ctx.visitor?.number, phone.number);
      expect(await phone.tell(_answer), isTrue);
      expect(ctx.boxes.handedOn, 3);
    });

    test('is not heard by something else in the network that the phone has gone to', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      final phone = await visit(ctx.code, boxes: ctx.boxes);
      ctx.boxes.boxes.updateAll(
        (_, _) =>
            (_) => utf8.encode('<html>Sign in to the Wi-Fi</html>'),
      );

      expect(await phone.tell(_answer), isTrue);
      await pumpEventQueue();

      expect(ctx.answers, hasLength(1));
    });

    test('goes there also once the phone has left the network at home', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      final phone = await visit(ctx.code, boxes: ctx.boxes);
      ctx.boxes.boxes.clear();

      expect(await phone.tell(_answer), isTrue);
      expect(ctx.boxes.handedOn, 1);
    });

    test('ends where nobody answers in time', () async {
      final ctx = _Context();
      final time = FakeTime();
      await time.run(ctx.sut.start);
      ctx.boxes.silent.add('192.168.1.5');

      final coming = time.run(ctx.begin);
      await time.pass(letterLimitAtHome + letterLimit);

      expect(await coming, isNull);
      expect(ctx.visitor, isNull);
      ctx.sut.stop();
    });

    test('knows at once that a device is not at home whose code has no address', () async {
      final ctx = _Context()
        ..boxes.hasMeeting = true
        ..boxes.addresses = const [];
      await ctx.sut.start();

      expect(await ctx.begin(), isNotNull);
      ctx.sut.stop();
    });

    test('shows another number than the device where somebody stands between the two', () async {
      final (tv, trap) = (_Context(), _Context());
      await tv.sut.start();
      await trap.sut.start();

      final victim = (await trap.begin())!;
      final thief = (await tv.begin())!;

      expect(trap.visitor?.number, victim.number);
      expect(tv.visitor?.number, thief.number);
      expect(await victim.tell(_answer), isTrue);
      await pumpEventQueue();
      expect(tv.answers, isEmpty);
    });
  });
}
