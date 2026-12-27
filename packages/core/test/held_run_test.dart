import 'package:core/core.dart';
import 'package:test/test.dart';

/// How fast the mark goes while a key is held.
void main() {
  const start = Duration(minutes: 10);

  HeldRun newRun(Duration length, {int direction = 1}) =>
      HeldRun(from: Duration.zero, direction: direction, since: start, length: length);

  double secondsAfter(HeldRun run, int milliseconds) =>
      run.at(start + Duration(milliseconds: milliseconds)).place.inMilliseconds / 1000;

  test('begins with half a minute in a second, and doubles that every 0.4 seconds', () {
    final sut = newRun(const Duration(hours: 2));

    for (final (milliseconds, speed) in [(0, 30), (400, 60), (800, 120), (1600, 480)]) {
      expect(sut.at(start + Duration(milliseconds: milliseconds)).speed, closeTo(speed, 0.001));
    }
    expect(secondsAfter(sut, 400), closeTo(17.3, 0.1));
    expect(secondsAfter(sut, 1600), closeTo(259.7, 0.1));
  });

  for (final (what, length) in const [
    ('an episode', Duration(minutes: 25)),
    ('a film', Duration(hours: 2)),
    ('a long recording', Duration(hours: 6)),
    ('a clip', Duration(minutes: 1)),
  ]) {
    test('crosses $what in five seconds once it is at full speed', () {
      final sut = newRun(length);
      const late = 6000;

      expect(secondsAfter(sut, late + 5000) - secondsAfter(sut, late), closeTo(length.inSeconds, 0.01));
      expect(secondsAfter(sut, 7700), greaterThanOrEqualTo(length.inSeconds));
    });
  }

  test('goes on without a leap where it gets to full speed', () {
    final sut = newRun(const Duration(hours: 2));

    for (var time = 0; time < 4000; time += 10) {
      final step = secondsAfter(sut, time + 10) - secondsAfter(sut, time);
      expect(step, inInclusiveRange(0.29, 14.41));
    }
  });

  test('goes back as fast as it goes on', () {
    final back = newRun(const Duration(hours: 2), direction: -1);

    expect(secondsAfter(back, 1000), -secondsAfter(newRun(const Duration(hours: 2)), 1000));
  });

  test('says how fast it is', () {
    final sut = newRun(const Duration(hours: 2));

    expect(
      [
        for (final after in [0, 790, 810, 2200, 2300]) sut.paceAt(start + Duration(milliseconds: after)),
      ],
      [RunPace.slow, RunPace.slow, RunPace.fast, RunPace.fast, RunPace.full],
    );
    expect(newRun(const Duration(minutes: 1)).paceAt(start), RunPace.full);
  });
}
