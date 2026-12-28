import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fakes.dart';

void main() {
  late MemoryStore store;
  late DateTime now;
  setUp(() => (store, now) = (MemoryStore(), DateTime(2026)));

  ChannelSeats newSut() => ChannelSeats(store: store, now: () => now);

  test('gives each copy of the app a seat of its own', () {
    expect([for (var copy = 0; copy < 3; copy++) newSut().take()], [1, 2, 3]);
  });

  test('gives one away again as soon as the server has the channel back', () {
    final (first, second) = (newSut()..take(), newSut()..take());

    first.free();

    expect(newSut().take(), 1);
    second.free();
    expect(newSut().take(), 2);
  });

  test('keeps one taken that was left, until the server has the channel back by itself', () {
    final left = newSut()..take();

    left.leave();
    now = now.add(leftConversionLimit ~/ 2);
    expect(newSut().take(), 2);

    now = now.add(leftConversionLimit ~/ 2);
    expect(newSut().take(), 1);
  });

  test('keeps the one of a copy that goes on telling the server', () {
    final sut = newSut()..take();

    for (var span = 0; span < 5; span++) {
      now = now.add(leftConversionLimit ~/ 2);
      sut.keep();
    }

    expect(newSut().take(), 2);
  });

  test('has nothing to keep once it was left', () {
    final sut = newSut()
      ..take()
      ..leave();

    now = now.add(leftConversionLimit);
    sut.keep();

    expect(newSut().take(), 1);
  });

  test('is not confused by a clock that was put back', () {
    newSut().take();

    now = now.subtract(const Duration(days: 1));

    expect(newSut().take(), 1);
  });
}
