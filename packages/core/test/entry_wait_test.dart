import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fake_letter_boxes.dart';
import 'fake_time.dart';
import 'fakes.dart';

final _answer = EntryAnswer(serverId: 's1', addresses: [Uri.parse('http://10.0.0.2:8096')], secrets: const ['a', 'b']);

class _Context {
  final boxes = FakeLetterBoxes();
  final answers = <EntryWord>[];
  late final sut = EntryWait(
    deviceId: 'tv',
    device: 'Living room',
    boxes: boxes,
    meeting: boxes,
    logger: MemoryLogger(),
    onAnswer: (word, _) => answers.add(word),
  );

  EntryCode get code => sut.code.value!;
}

void main() {
  group('EntryWait', () {
    test('shows a code with which a phone says where the server is and who may be in', () async {
      final ctx = _Context();
      await ctx.sut.start();
      expect((ctx.code.deviceId, ctx.code.device), ('tv', 'Living room'));

      expect(await sendHome(ctx.code, _answer, boxes: ctx.boxes), isTrue);
      expect(ctx.answers, isEmpty);
      await pumpEventQueue();

      expect(ctx.answers.single.toText(), _answer.toText());
      expect(ctx.sut.code.value, isNull);
      expect(ctx.boxes.boxes, isEmpty);
    });

    test('hears where the server is from our page on the web too', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      final letter = ctx.code.key.seal(const EntryAddress('10.0.0.5').toText());

      expect(await ctx.boxes.deliver(ctx.boxes.met.keys.single, letter), isTrue);
      await pumpEventQueue();

      expect(ctx.answers.single, isA<EntryAddress>().having((word) => word.address, 'address', '10.0.0.5'));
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
          {'key': '$next'},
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

      expect(await ctx.boxes.deliver(Uri.parse('http://$authority$path'), others.seal(_answer.toText())), isFalse);
      expect(await ctx.boxes.deliver(Uri.parse('http://$authority$path'), ctx.code.key.seal('{}')), isFalse);
      await pumpEventQueue();

      expect(ctx.answers, isEmpty);
      expect(await sendHome(ctx.code, _answer, boxes: ctx.boxes), isTrue);
    });

    test('has a new code each time, and the one before is worth nothing', () async {
      final ctx = _Context();
      await ctx.sut.start();
      final before = ctx.code;
      ctx.sut.stop();
      expect(await sendHome(before, _answer, boxes: ctx.boxes), isFalse);

      await ctx.sut.start();

      expect(ctx.code.key.name, isNot(before.key.name));
      expect(await sendHome(before, _answer, boxes: ctx.boxes), isFalse);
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
            onAnswer: (_, _) {},
          );

          expect(await sut.start(), hasMeeting);

          expect(sut.code.value?.addresses, hasMeeting ? isEmpty : isNull);
          sut.stop();
          expect(meeting.met, isEmpty);
        });
      }
    }

    test('counts a letter once that comes to two addresses at the same time', () async {
      final ctx = _Context()..boxes.addresses = ['192.168.1.5:1', '192.168.1.6:1'];
      await ctx.sut.start();

      expect(await sendHome(ctx.code, _answer, boxes: ctx.boxes), isTrue);
      await pumpEventQueue();

      expect(ctx.answers, hasLength(1));
    });

    test('has a code by itself once the network is there', () async {
      final ctx = _Context()..boxes.failure = const LetterBoxFailed('No network');
      final time = FakeTime();
      expect(await time.run(ctx.sut.start), isFalse);

      ctx.boxes.failure = null;
      await time.pass(waitAgainDelay);

      expect(ctx.code.addresses, ['192.168.1.5:1']);
      ctx.sut.stop();
      expect(ctx.boxes.boxes, isEmpty);
    });

    test('says with the same key where it is at home, when only the meeting point was there', () async {
      final ctx = _Context()
        ..boxes.failure = const LetterBoxFailed('No network')
        ..boxes.hasMeeting = true;
      final time = FakeTime();
      expect(await time.run(ctx.sut.start), isTrue);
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
        onAnswer: (_, _) {},
      );
      final time = FakeTime();
      expect(await time.run(sut.start), isFalse);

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

  group('sendHome', () {
    test('needs one of the addresses only', () async {
      final ctx = _Context();
      ctx.boxes.addresses = ['10.8.0.1:1', '192.168.1.5:1'];
      await ctx.sut.start();
      ctx.boxes.silent.add('10.8.0.1');

      expect(await sendHome(ctx.code, _answer, boxes: ctx.boxes), isTrue);
    });

    test('says so when nobody takes it in time, and leaves nothing at the meeting point', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      ctx.boxes.silent.add('192.168.1.5');
      final time = FakeTime();

      final sent = time.run(() => sendHome(ctx.code, _answer, boxes: ctx.boxes));
      await time.pass(letterLimitAtHome);

      expect(await sent, isFalse);
      await pumpEventQueue();
      expect(ctx.answers, isEmpty);
      ctx.sut.stop();
    });

    test('knows at once that a device is not at home whose code has no address', () async {
      final ctx = _Context()
        ..boxes.hasMeeting = true
        ..boxes.addresses = const [];
      final time = FakeTime();
      await time.run(ctx.sut.start);

      expect(await sendHome(ctx.code, _answer, boxes: ctx.boxes), isFalse);
      ctx.sut.stop();
    });
  });

  group('sendAnywhere', () {
    test('goes by the meeting point where the device cannot be reached, and is read there', () async {
      final ctx = _Context()..boxes.hasMeeting = true;
      await ctx.sut.start();
      ctx.boxes.silent.add('192.168.1.5');

      expect(await sendAnywhere(ctx.code, _answer, boxes: ctx.boxes), isTrue);
      await pumpEventQueue();

      expect(ctx.answers.single.toText(), _answer.toText());
      expect(ctx.boxes.met, isEmpty);
    });

    test('takes the way at home where that works by now', () async {
      final ctx = _Context();
      await ctx.sut.start();

      expect(await sendAnywhere(ctx.code, _answer, boxes: ctx.boxes), isTrue);
      await pumpEventQueue();

      expect(ctx.answers, hasLength(1));
    });

    test('says so when nobody takes it in time', () async {
      final ctx = _Context();
      await ctx.sut.start();
      ctx.boxes.silent.add('192.168.1.5');
      final time = FakeTime();

      final sent = time.run(() => sendAnywhere(ctx.code, _answer, boxes: ctx.boxes));
      await time.pass(letterLimit);

      expect(await sent, isFalse);
      ctx.sut.stop();
    });
  });
}
