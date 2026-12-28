import 'dart:async';

import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'memory_note.dart';

/// One that a browser does not let the page have.
class _NoNote implements SharedNote {
  _NoNote(this.answer);

  final Future<void> Function() answer;

  @override
  Future<void> change(String Function(String? text) write) => answer();
}

void main() {
  late MemoryNote note;
  late DateTime now;
  setUp(() => (note, now) = (MemoryNote(), DateTime(2026)));

  ChannelSeats newSut() => ChannelSeats(note: note, now: () => now);

  /// Of a copy of the app that has just begun.
  Future<int> takeNew() => newSut().take();

  test('gives each copy of the app a seat of its own', () async {
    expect([for (var copy = 0; copy < 3; copy++) await takeNew()], [1, 2, 3]);
  });

  test('gives each a seat of its own also when they open a channel at the same moment', () async {
    expect(await Future.wait([takeNew(), takeNew(), takeNew()]), [1, 2, 3]);
  });

  test('gives one away again as soon as the server has the channel back', () async {
    final (first, second) = (newSut(), newSut());
    await first.take();
    await second.take();

    first.free();

    expect(await takeNew(), 1);
    second.free();
    expect(await takeNew(), 2);
  });

  test('keeps one taken that was left, for as long as the server may count it', () async {
    final left = newSut();
    await left.take();

    left.leave();
    now = now.add(unheardViewerLimit - const Duration(seconds: 1));
    expect(await takeNew(), 2);

    now = now.add(const Duration(seconds: 1));
    expect(await takeNew(), 1);
  });

  test('gives nobody the seat of a page that died, for as long as servers were seen to count one', () async {
    await takeNew();

    now = now.add(const Duration(minutes: 11, seconds: 33));

    expect(await takeNew(), 2);
  });

  test('keeps the one of a copy that goes on telling the server', () async {
    final sut = newSut();
    await sut.take();

    for (var span = 0; span < 5; span++) {
      now = now.add(unheardViewerLimit ~/ 2);
      sut.keep();
    }

    expect(await takeNew(), 2);
  });

  test('has nothing to keep once it was left', () async {
    final sut = newSut();
    await sut.take();
    sut.leave();

    now = now.add(unheardViewerLimit);
    sut.keep();

    expect(await takeNew(), 1);
  });

  for (final (name, act) in <(String, void Function(ChannelSeats))>[
    ('goes on', (sut) => sut.keep()),
    ('gives back what it had', (sut) => sut.free()),
  ]) {
    test('leaves a seat to whoever has it now, when a copy $name that was silent for too long', () async {
      final [silent, next] = [newSut(), newSut()];
      await silent.take();
      now = now.add(unheardViewerLimit);
      await next.take();
      final before = note.text;
      now = now.add(const Duration(minutes: 1));

      act(silent);
      await pumpEventQueue();

      expect(note.text, before);
    });
  }

  test('is not confused by a clock that was put back', () async {
    await takeNew();

    now = now.subtract(const Duration(days: 1));

    expect(await takeNew(), 1);
  });

  for (final (reason, answer) in <(String, Future<void> Function())>[
    ('is refused', () => Future.error(StateError('no database'))),
    ('never comes', () => Completer<void>().future),
  ]) {
    test('is one that nobody else has when an answer about the others $reason', () async {
      final timers = HeldTimers();
      ChannelSeats newSut() => ChannelSeats(note: _NoNote(answer), now: () => now);

      final taking = timers.run(() => Future.wait([newSut().take(), newSut().take()]));
      await timers.elapse(seatLimit);
      final seats = await taking;

      expect(seats.toSet(), hasLength(2));
      expect(seats, everyElement(greaterThan(1)));
    });
  }
}
