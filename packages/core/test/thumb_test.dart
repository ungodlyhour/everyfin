import 'package:core/core.dart';
import 'package:test/test.dart';

/// How far a thumb on the touch surface of a remote takes the mark.
void main() {
  const film = Duration(hours: 2);

  double sweep(double speed, {Duration length = film}) => sweepAt(speed, length: length).inMilliseconds / 1000;

  test('a slow thumb goes half a minute for one width of the surface, a fast one a quarter of the film', () {
    expect(sweep(0.1), 30);
    expect(sweep(slowThumb), 30);
    expect(sweep(fastThumb), closeTo(30 * 60, 0.01));
    expect(sweep(12), closeTo(30 * 60, 0.01));
    expect(sweep(-fastThumb), sweep(fastThumb));
  });

  test('in between, twice as fast is always the same step more', () {
    expect(sweep(2) / sweep(1), closeTo(sweep(1) / sweep(0.5), 0.001));
    expect(sweep(4) / sweep(2), closeTo(sweep(1) / sweep(0.5), 0.001));
  });

  test('something short is never rushed through', () {
    expect(sweep(fastThumb, length: const Duration(minutes: 1)), 30);
  });

  group('a touch', () {
    ThumbTouch newTouch() => ThumbTouch((x: 0, y: 0), at: Duration.zero);

    for (final (spot, meant) in const <(ThumbSpot, ThumbSwipe?)>[
      ((x: 0.19, y: 0), null),
      ((x: 0.2, y: 0), ThumbSwipe.along),
      ((x: -0.2, y: 0.1), ThumbSwipe.along),
      ((x: 0.1, y: 0.19), null),
      ((x: 0.1, y: 0.2), ThumbSwipe.down),
      ((x: 0.21, y: -0.3), ThumbSwipe.up),
    ]) {
      test('that gets to $spot means ${meant?.name ?? 'nothing yet'}', () {
        expect((newTouch()..moveTo(spot, at: const Duration(milliseconds: 100))).swipe(grip: thumbGrip), meant);
      });
    }

    test('up and down take the whole grip, also where to the side less is enough', () {
      final sut = newTouch()..moveTo((x: 0, y: 0.1), at: const Duration(milliseconds: 100));

      expect(sut.swipe(grip: thumbRest), isNull);
      sut.moveTo((x: 0.09, y: 0.085), at: const Duration(milliseconds: 120));
      expect(sut.swipe(grip: thumbRest), ThumbSwipe.along);
    });

    test('is as fast as in the last moments, and no longer once it rests', () {
      final sut = newTouch();
      for (var time = 16; time <= 160; time += 16) {
        sut.moveTo((x: time < 90 ? 0 : (time - 90) / 1000 * 3, y: 0), at: Duration(milliseconds: time));
      }

      expect(sut.speedAt(const Duration(milliseconds: 160)), closeTo(3, 0.01));
      expect(sut.speedAt(const Duration(milliseconds: 400)), lessThan(glideStart));
    });

    test('is no longer fast once nothing is heard of it for a moment, however far it went before', () {
      final sut = newTouch()..moveTo((x: 0.4, y: 0), at: const Duration(milliseconds: 50));

      expect(sut.speedAt(const Duration(milliseconds: 66)), greaterThan(fastThumb));
      expect(sut.speedAt(const Duration(milliseconds: 50) + thumbWindow), 0);
      expect(sut.speedAt(const Duration(milliseconds: 300)), 0);
    });
  });

  group('a glide', () {
    ThumbGlide newGlide(double speed) =>
        ThumbGlide(from: Duration.zero, speed: speed, since: const Duration(seconds: 5), length: film);

    /// The same in many small steps, each by the rule for a thumb that is there.
    double walk(double speed) {
      var place = 0.0;
      const step = 0.0001;
      for (var now = speed; now > slowThumb; now -= now * step / (thumbGlide.inMilliseconds / 1000)) {
        place += now * step * sweep(now);
      }
      return place;
    }

    for (final speed in [1.2, 2.5, 4.0]) {
      test('from $speed widths a second goes by the rule for a thumb, ever slower', () {
        final sut = newGlide(speed);

        expect(sut.at(sut.end).inMilliseconds / 1000, closeTo(walk(speed), walk(speed) * 0.01));
        expect(sut.at(sut.end + const Duration(seconds: 1)), sut.at(sut.end));
        expect(sut.at(sut.since), Duration.zero);
      });
    }

    test('goes to the other side as far, and a thumb can be too fast to count', () {
      final sut = newGlide(-4);

      expect(sut.at(sut.end), -newGlide(4).at(newGlide(4).end));
      expect(sut.at(sut.end), newGlide(-9).at(newGlide(-9).end));
    });
  });
}
