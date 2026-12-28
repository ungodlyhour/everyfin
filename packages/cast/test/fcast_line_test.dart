import 'dart:typed_data';

import 'package:cast/fcast.dart';
import 'package:cast/src/flat.dart';
import 'package:test/test.dart';

import '../../core/test/fake_time.dart';
import 'pretended_fcast.dart';

void main() {
  late FakeTime time;
  late PretendedFCast receiver;
  setUp(() {
    time = FakeTime();
    receiver = PretendedFCast();
  });

  Future<FCastLine> open({String? key}) => time.run(() => FCastLine.open(receiver, fingerprint: key));
  void play(FCastLine line) => line.play(
    url: 'film',
    container: 'video/mp4',
    title: 'März',
    headers: {'key': 'value'},
    from: const Duration(milliseconds: 1250),
  );

  test('a known version waits for its greeting and never falls back to an address with a token', () async {
    receiver.answers = false;
    final opening = time.run(() => FCastLine.open(receiver, advertisedVersion: 3));
    await time.pass(const Duration(seconds: 2));
    receiver
      ..say(11, {'version': 3})
      ..say(14, {});
    expect((await opening).version, 3);
    receiver = PretendedFCast(version: 1);
    final missing = expectLater(
      time.run(() => FCastLine.open(receiver, advertisedVersion: 2)),
      throwsA(isA<CastUnanswered>()),
    );
    await time.pass(openLimit);
    await missing;
    receiver = PretendedFCast(version: 2);
    await expectLater(FCastLine.open(receiver, advertisedVersion: 3), throwsA(isA<CastLineOver>()));
  });

  test('a version in pieces is never mistaken for a first-generation receiver', () async {
    receiver.answers = false;
    var ready = false;
    final opening = open()..then((_) => ready = true);
    receiver.send([14, 0, 0, 0, 11]);
    await time.pass(const Duration(seconds: 2));
    expect(ready, false);
    receiver.send('{"version":3}'.codeUnits);
    receiver.say(14, {});
    expect((await opening).version, 3);
  });

  test('an Android greeting may begin with the film before the version', () async {
    receiver.answers = false;
    var ready = false;
    final opening = open()..then((_) => ready = true);
    receiver.say(14, {
      'playData': {'url': 'already on'},
    });
    receiver.say(11, {'version': 3});
    await time.settle();
    expect(ready, true);
    expect((await opening).media!.url, 'already on');
  });

  test('an unencrypted introduction cannot precede a secure greeting', () async {
    receiver = PretendedFCast(version: 4, fingerprint: 'key', answers: false);
    final opening = expectLater(open(key: 'key'), throwsA(isA<CastLineOver>()));
    receiver.say(14, {});
    await time.settle();
    expect(receiver.cutOff, true);
    await opening;
    expect(receiver.cutOff, true);
  });

  test('a delayed end cannot clear the next film', () async {
    final line = await open();
    receiver.say(15, {
      'playData': {'url': 'second'},
    });
    receiver.say(19, {
      'event': {
        'type': 1,
        'item': {'url': 'first'},
      },
    });
    await time.settle();
    expect(line.media?.url, 'second');
  });

  test('a receiver that only pings after a stop is lost despite answering us', () async {
    final line = await open();
    play(line);
    receiver.say(6, {'state': 1, 'time': 1});
    await time.pass(const Duration(seconds: 12));
    expect(receiver.cutOff, false);
    await time.pass(const Duration(seconds: 4));
    expect(receiver.cutOff, true);
    expect(await line.ended, LineEnd.silent);
  });

  test('selections follow insertions and removals in a receiver queue', () async {
    receiver = PretendedFCast(version: 4, fingerprint: 'key');
    final line = await open(key: 'key');
    play(line);
    final item = Flat([
      Flat(['video/mp4', 'other']),
    ]);
    receiver
      ..flat(11, [item, 2, Flat([])])
      ..flat(15, [
        1,
        Flat([1]),
      ]);
    await time.settle();
    expect(line.media?.url, 'film');
    receiver
      ..flat(12, [2, Flat([])])
      ..flat(11, [item, 3, Flat([])])
      ..flat(15, [3, Flat([])]);
    await time.settle();
    expect(line.media?.url, 'other');
    receiver.flat(15, [
      1,
      Flat([99]),
    ]);
    await time.settle();
    expect(line.media?.url, '');
  });

  test('an unknown queue change makes a later selection uncertain', () async {
    receiver = PretendedFCast(version: 4, fingerprint: 'key');
    final line = await open(key: 'key');
    for (final code in [11, 12]) {
      play(line);
      receiver
        ..flat(code, [
          if (code == 11)
            Flat([
              Flat(['video/mp4', 'other']),
            ]),
          1,
          Flat([7]),
        ])
        ..flat(15, [2, Flat([])]);
      await time.settle();
      expect(line.media?.url, '');
    }
  });

  test('an incoming queue names the title that is actually on', () async {
    receiver = PretendedFCast(version: 4, fingerprint: 'key');
    final line = await open(key: 'key');
    receiver.flat(1, [
      2,
      Flat([
        [
          Flat([
            Flat(['video/mp4', 'first']),
          ]),
          Flat([
            Flat(['video/mp4', 'second']),
          ]),
        ],
        1,
      ]),
    ]);
    await time.settle();
    expect(line.media?.url, 'second');
    line.play(url: 'plain', container: 'video/mp4', title: 'Plain');
    expect(FlatReader(Uint8List.sublistView(receiver.sent.last, 5)).table(1)!.byte(0), 1);
  });

  test('a silent first-generation player is lost only while it should be playing', () async {
    receiver = PretendedFCast(version: 1);
    final opening = open();
    await time.pass(const Duration(seconds: 2));
    final line = await opening;
    receiver.say(6, {'state': 2});
    await time.pass(const Duration(minutes: 1));
    expect(receiver.cutOff, false);
    line.resume();
    await time.pass(const Duration(seconds: 12));
    receiver.say(6, {'state': 1});
    await time.pass(const Duration(seconds: 14));
    expect(receiver.cutOff, false);
    await time.pass(const Duration(seconds: 1));
    expect(receiver.cutOff, true);
    expect(await line.ended, LineEnd.silent);
    expect(receiver.codes, isNot(contains(12)));
  });

  test('a receiver without a greeting gets only the original instructions', () async {
    receiver = PretendedFCast(version: 1);
    final waiting = open();
    await time.pass(const Duration(seconds: 1));
    final line = await waiting;
    play(line);
    line
      ..setSpeed(2)
      ..pause()
      ..resume()
      ..seek(const Duration(milliseconds: 750))
      ..setVolume(0.5)
      ..stop();
    expect(receiver.codes, [11, 1, 2, 3, 5, 8, 4]);
    expect(receiver.words(1), {'url': 'film', 'container': 'video/mp4', 'time': 1.25});
    expect(receiver.words(5), {'time': 0.75});
    expect(receiver.words(8), {'volume': 0.5});
    await time.pass(const Duration(seconds: 10));
    expect(receiver.cutOff, isFalse);
    receiver.send([2, 0, 0, 0, 7]);
    await time.pass(answerLimit);
    expect(await line.ended, LineEnd.silent);
  });

  test('version two gets headers and speed, and can report an error', () async {
    receiver = PretendedFCast(version: 2);
    final line = await open();
    play(line);
    line.setSpeed(1.5);
    expect(receiver.codes, [11, 1, 10]);
    expect(receiver.words(1)['headers'], {'key': 'value'});
    expect(receiver.words(1), isNot(contains('metadata')));
    final error = line.heard.first;
    receiver.say(9, {'message': 'refused'});
    expect((await error).failed, isTrue);
  });

  test('the greeting tells what is on and a change and an end are heard', () async {
    receiver = PretendedFCast(playing: {'url': 'other'});
    final line = await open();
    expect(line.media!.url, 'other');
    expect(receiver.codes, [11, 14, 17]);
    play(line);
    expect(receiver.words(1)['metadata'], {'title': 'März', 'type': 0});
    receiver.say(15, {'playData': receiver.words(1)});
    receiver.say(6, {'state': 2, 'time': 1.25, 'duration': 2, 'speed': 1});
    receiver.say(7, {'volume': 0.75});
    await time.settle();
    expect(line.media!.title, 'März');
    expect(line.playback!.position, const Duration(milliseconds: 1250));
    expect(line.playback!.state, FCastState.paused);
    expect(line.volume, 0.75);
    receiver.say(19, {
      'event': {'type': 1, 'item': receiver.words(1)},
    });
    await time.settle();
    expect(line.playback!.state, FCastState.ended);
    expect(line.media, isNull);
  });

  test('the new receiver gets the introduction and film only after the key matches', () async {
    receiver = PretendedFCast(
      version: 4,
      fingerprint: 'key',
      formats: Flat([
        null,
        ['mp4', 'hls'],
        ['h264'],
        ['aac'],
      ]),
    );
    final line = await open(key: 'key');
    expect(receiver.secured, isTrue);
    expect(line.formats!.containers, {'mp4', 'hls'});
    play(line);
    line
      ..pause()
      ..resume()
      ..setSpeed(1.5)
      ..setVolume(0.75)
      ..seek(const Duration(seconds: 3))
      ..stop();
    final packets = receiver.sent.skip(1).map((packet) => FlatReader(Uint8List.sublistView(packet, 5))).toList();
    expect(packets.map((packet) => packet.byte(0)), [6, 1, 4, 4, 5, 3, 2, 8]);
    final load = packets[1].table(1)!;
    expect(load.byte(0), 2, reason: 'The desktop receiver only keeps headers on queued items');
    final queue = load.table(1)!;
    expect(queue.element(0, 1), isNull);
    final item = queue.element(0, 0)!.table(0)!;
    final header = item.element(5, 0)!;
    expect(header.text(0), 'key');
    expect(header.text(1), 'value');
    expect(item.text(6), 'März');
    expect(item.text(1), 'film');
    expect(item.micros(2), 1250000);
    expect(packets[6].table(1)!.micros(0), 3000000);
    final heard = <FCastUpdate>[];
    line.heard.listen(heard.add);
    receiver
      ..flat(1, [
        1,
        Flat(['video/mp4', 'film']),
      ])
      ..flat(2, [const Duration(seconds: 1)])
      ..flat(3, [0.5])
      ..flat(4, [2])
      ..flat(5, [1.5])
      ..flat(23, [2])
      ..flat(23, [5])
      ..flat(8, []);
    await time.settle();
    expect(heard.map((u) => u.url).first, 'film');
    expect(heard[1].position, const Duration(seconds: 1));
    expect(heard[2].volume, 0.5);
    expect(heard[3].state, FCastState.playing);
    expect(heard[4].speed, 1.5);
    expect(heard[5].failed, isTrue);
    expect(heard.last.state, FCastState.idle);
  });

  for (final version in [3, 4]) {
    test('a wrong key or downgrade ends the line after the version ($version)', () async {
      receiver = PretendedFCast(version: version);
      await expectLater(open(key: 'key'), throwsA(isA<CastLineOver>()));
      expect(receiver.codes, [11]);
      expect(receiver.cutOff, isTrue);
    });
  }

  test('the greeting cannot wait for ever', () async {
    receiver.answers = false;
    final check = expectLater(open(key: 'key'), throwsA(isA<CastUnanswered>()));
    await time.pass(openLimit);
    await check;
    expect(receiver.cutOff, isTrue);
  });

  test('a packet can come in pieces and beside the next, and silence ends the line', () async {
    final line = await open();
    receiver
      ..answers = false
      ..send([1, 0])
      ..send([0, 0, 12, 1, 0, 0, 0, 13]);
    await time.pass(const Duration(seconds: 3));
    expect(receiver.codes.sublist(3), [13, 12]);
    receiver.send([1]);
    await time.pass(const Duration(seconds: 3));
    expect(await line.ended, LineEnd.silent);
  });

  for (final bytes in [
    [0, 0, 0, 0],
    [1, 125, 0, 0],
    [2, 0, 0, 0, 6, 255],
    [1, 0, 0, 0, 11],
  ]) {
    test('bad packet $bytes ends only this connection', () async {
      final line = await open();
      receiver.send(bytes);
      expect(await line.ended, LineEnd.damaged);
    });
  }

  test('a place more than an hour into a film uses both words in little-endian order', () {
    const time = Duration(microseconds: 0x0102030405);
    final packet = Flat([time]).write();
    expect(packet.sublist(packet.length - 8), [5, 4, 3, 2, 1, 0, 0, 0]);
    expect(FlatReader(packet).micros(0), time.inMicroseconds);
  });

  test('a flood of tiny messages and a ping with a body both end the line', () async {
    final first = await open();
    receiver.send([
      for (var i = 0; i < 257; i++) ...[1, 0, 0, 0, 13],
    ]);
    expect(await first.ended, LineEnd.damaged);
    receiver = PretendedFCast();
    final second = await open();
    receiver.say(12, {'bad': true});
    expect(await second.ended, LineEnd.damaged);
  });

  test('a body over the limit never goes to a receiver and bad volume ends its line', () async {
    final line = await open();
    expect(() => line.play(url: 'a' * 32000, container: 'video/mp4', title: 'a'), throwsFormatException);
    expect(receiver.codes, isNot(contains(1)));
    receiver.say(7, {'volume': 2});
    expect(await line.ended, LineEnd.damaged);
  });

  test('no message can follow the version in plaintext on a secure connection', () async {
    receiver = PretendedFCast(version: 4, fingerprint: 'key', answers: false);
    final check = expectLater(open(key: 'key'), throwsA(isA<CastLineOver>()));
    receiver.send([14, 0, 0, 0, 11, ...'{"version":4}'.codeUnits, 1, 0, 0, 0, 12]);
    await check;
    expect(receiver.codes, [11]);
  });

  test('a broken table cannot keep the connection open', () async {
    receiver = PretendedFCast(version: 4, fingerprint: 'key');
    final line = await open(key: 'key');
    receiver.send([5, 0, 0, 0, 20, 255, 255, 255, 255]);
    expect(await line.ended, LineEnd.damaged);
  });

  test('leaving and losing the receiver both end the updates', () async {
    final line = await open();
    receiver.hangUp();
    expect(await line.ended, LineEnd.closed);
    receiver = PretendedFCast();
    final second = await open();
    second.cut();
    expect(await second.ended, LineEnd.left);
  });
}
