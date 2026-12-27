import 'dart:convert';
import 'dart:io';

import 'package:client/constants.dart';
import 'package:client/platform/tizen/onlooker.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_time.dart';

void main() {
  late Directory folder;
  late File note;
  late HttpServer bridge;
  late List<String> received;
  late bool answers;
  late List<String> leftOpen;
  late Onlooker sut;

  Future<Onlooker> start() => Onlooker.begin(
    note: note,
    bridge: Uri.parse('http://${bridge.address.host}:${bridge.port}'),
    onLeftOpen: leftOpen.add,
  );

  Future<void> waitFor(bool Function() isThere, {bool blockDrawing = false}) async {
    final watch = Stopwatch()..start();
    while (!isThere()) {
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
      const step = Duration(milliseconds: 10);
      if (blockDrawing) {
        sleep(step);
      } else {
        await Future<void>.delayed(step);
      }
    }
  }

  bool isNoted(String words) => note.existsSync() && note.readAsStringSync().contains(words);

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('onlooker');
    note = File('${folder.path}/note');
    received = [];
    answers = true;
    leftOpen = [];
    bridge = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    bridge.listen((request) async {
      received.add(await utf8.decodeStream(request));
      if (answers) {
        await request.response.close();
      }
    });
    sut = await start();
  });

  tearDown(() async {
    await sut.end();
    await bridge.close(force: true);
    await folder.delete(recursive: true);
  });

  test('tells after the next start what went on last, when nobody has left the app', () async {
    sut.lines
      ..send('Something of long ago')
      ..send('A player goes. Free: 212000 kB');
    for (var line = 1; line <= 20; line++) {
      sut.lines.send('Line $line');
    }
    await waitFor(() => isNoted('Line 20'));
    await sut.end();
    expect(leftOpen, isEmpty);

    sut = await start();

    expect(leftOpen.single, contains('A player goes. Free: 212000 kB'));
    expect(leftOpen.single, endsWith('Line 20'));
    expect(leftOpen.single, isNot(contains('long ago')));
    expect(leftOpen.single, isNot(contains('Line 10\n')));
  });

  test('has nothing to tell once somebody has left the app', () async {
    await waitFor(note.existsSync);
    await sut.leave();
    await waitFor(() => !note.existsSync() && received.contains('Somebody left the app'));
    sut.lines.send('A player goes');
    await sut.end();

    sut = await start();

    expect(leftOpen, isEmpty);
  });

  test('leaves the app at once although the PC does not answer', () async {
    answers = false;
    await waitFor(note.existsSync);

    final time = FakeTime();
    await time.run(() async {
      final leaving = sut.leave().timeout(longPulse * 3);
      await time.pass(longPulse * 3);
      await leaving;
    });

    await waitFor(() => !note.existsSync() && received.contains('Somebody left the app'));
  });

  test('keeps a note again once somebody is back', () async {
    await waitFor(note.existsSync);
    await sut.leave();
    await waitFor(() => !note.existsSync());

    sut.comeBack();

    await waitFor(() => isNoted('Somebody came back'));
  });

  test('notes what the device does while the thread that draws stands still', () async {
    await waitFor(note.existsSync);
    sut.beat();

    await waitFor(() => isNoted('stands still for'), blockDrawing: true);

    expect(note.readAsStringSync(), contains('stands still for'));
    await waitFor(() => received.any((line) => line.startsWith('Looked on: ') && line.contains('stands still for')));
  });

  test('looks closely while a player closes, and lets it be when nothing plays', () async {
    sut
      ..beat()
      ..rest()
      ..look();

    await waitFor(() => received.any((line) => line.startsWith('Looked on: ')));
    final looked = received.firstWhere((line) => line.startsWith('Looked on: '));
    expect(looked, contains(RegExp(r'free \d+, swap free \d+, taken [1-9]\d*, own [1-9]\d*, files \d+, swapped \d+')));
    expect(looked, isNot(contains('stands still')));
  });
}
