import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'held_keys.dart';
import 'line_mark_test.dart' show FakeLine;
import 'thumbs.dart';

/// A thumb on the touch surface of a remote, with a line that has the focus. The film is two hours long, and at 20:00.
void main() {
  const from = 20 * 60;
  final jerk = ThumbRecording.through('a jerk', const [(0, 0, 0), (16, 0.12, 0), (33, 0.26, 0), (50, 0.4, 0)]);
  late HeldTimers timers;
  late FakeLine sut;
  late HeldKey key;

  void inTime(void Function() body) => timers.run(body);

  void rest(Duration duration) => timers.pass(duration);

  List<ThumbSwipe> feel(ThumbRecording thumb, {bool isOnLine = true, bool isLifted = true}) =>
      thumb.play(sut, pass: timers.pass, isOnLine: isOnLine, isLifted: isLifted);

  double? seconds() => switch (sut.target.value) {
    final Duration target => target.inMilliseconds / 1000,
    null => null,
  };

  double moved() => seconds()! - from;

  setUp(() {
    timers = HeldTimers();
    sut = FakeLine(steady: () => timers.elapsed);
    key = HeldKey(sut, timers);
  });

  for (final thumb in [ThumbRecording.resting, ThumbRecording.brushing]) {
    test('${thumb.of} moves nothing', () {
      inTime(() {
        expect(feel(thumb), isEmpty);
        expect(sut.target.value, isNull);
        rest(const Duration(seconds: 20));
        expect(sut.jumps, isEmpty);
      });
    });
  }

  for (final (thumb, least, most) in [
    (ThumbRecording.slow, 8, 25),
    (ThumbRecording.fast, 300, 900),
    (ThumbRecording.flick, 600, 1200),
  ]) {
    test('${thumb.of} takes the mark $least to $most seconds of the film', () {
      inTime(() {
        expect(feel(thumb), isEmpty);
        rest(const Duration(seconds: 1));
        expect(moved(), inInclusiveRange(least, most));
        sut.cancel();
        feel(thumb.mirrored);
        rest(const Duration(seconds: 1));
        expect(-moved(), inInclusiveRange(least, most));
      });
    });
  }

  test('after a flick the mark glides on, and a touch stops it', () {
    inTime(() {
      feel(ThumbRecording.flick);
      final atLift = sut.running!;
      rest(const Duration(milliseconds: 150));
      final onItsWay = sut.running!;
      expect(onItsWay, greaterThan(atLift + const Duration(minutes: 1)));
      expect(sut.steps, isNull);

      sut.touch((x: 0, y: 0));
      expect(sut.running, isNull);
      expect(sut.target.value, onItsWay);
      rest(const Duration(seconds: 2));
      expect(sut.target.value, onItsWay);
      expect(sut.isSwept.value, isFalse);
    });
  });

  test('a glide ends at the end of the film', () {
    inTime(() {
      sut.position = const Duration(hours: 1, minutes: 58);
      feel(ThumbRecording.flick);
      rest(const Duration(seconds: 2));
      expect(sut.target.value, sut.last);
    });
  });

  test('a thumb that rests before it is lifted leaves the mark there', () {
    inTime(() {
      feel(ThumbRecording.fast);
      final place = sut.target.value;
      expect(sut.isSwept.value, isFalse);
      rest(const Duration(seconds: 1));
      expect(sut.target.value, place);
    });
  });

  test('nor does one glide on that stopped at once, of which nothing was heard since', () {
    inTime(() {
      feel(jerk, isLifted: false);
      rest(const Duration(milliseconds: 250));
      expect(sut.isSwept.value, isFalse);
      final place = sut.target.value;

      sut.lift();
      rest(const Duration(seconds: 1));
      expect(sut.isSwept.value, isFalse);
      expect(sut.target.value, place);
    });
  });

  test('the mark is told now and then while it moves, and once more when it stands', () {
    inTime(() {
      final told = <Duration?>[];
      final swept = <bool>[];
      sut.target.listen(told.add);
      sut.isSwept.listen(swept.add);
      feel(ThumbRecording.fast);

      expect(told.length, lessThan(12));
      expect(swept, [true, false]);
      expect(sut.running, isNull);
      expect(sut.sign.value, isNull);
    });
  });

  test('once a thumb has the mark, the next touch needs less', () {
    inTime(() {
      feel(ThumbRecording.slow);
      final place = moved();
      feel(ThumbRecording('a small step', const [(0, 0, 0), (500, 0.17, 0)]));
      expect(moved() - place, inInclusiveRange(1.5, 5));
    });
  });

  test('the film waits for OK, and goes there once', () {
    inTime(() {
      feel(ThumbRecording.fast);
      rest(const Duration(seconds: 9));
      expect(sut.jumps, isEmpty);
      final place = seconds()!.floor();
      sut.confirm();
      expect(sut.jumps, [place]);
      expect(sut.target.value, isNull);
      rest(const Duration(seconds: 20));
      expect(sut.jumps, hasLength(1));
    });
  });

  test('without OK the mark is forgotten while the film plays, and stays in a pause', () {
    inTime(() {
      feel(ThumbRecording.fast);
      sut.isPlaying = false;
      rest(const Duration(minutes: 5));
      expect(sut.isByThumb, isTrue);
      sut.isPlaying = true;
      rest(thumbPatience);
      expect(sut.target.value, isNull);
      expect(sut.isByThumb, isFalse);
      expect(sut.jumps, isEmpty);
    });
  });

  for (final paused in const [Duration(milliseconds: 9900), Duration(minutes: 5, milliseconds: 9900)]) {
    test('time in a pause does not count for that, here ${paused.inSeconds} s', () {
      inTime(() {
        feel(ThumbRecording.fast);
        rest(const Duration(seconds: 8));
        sut.isPlaying = false;
        rest(paused);
        sut.isPlaying = true;
        rest(thumbPatience - thumbPatienceTick);
        expect(sut.isByThumb, isTrue);
        rest(thumbPatienceTick);
        expect(sut.target.value, isNull);
      });
    });
  }

  group('pressing', () {
    /// A thumb that lies still on the line, and slips in the moment in which it presses.
    double slip() {
      feel(ThumbRecording.slow, isLifted: false);
      final place = seconds()!;
      sut.slide((x: 0.6, y: 0.04), isOnLine: true);
      rest(const Duration(milliseconds: 40));
      sut.slide((x: 0.68, y: 0.05), isOnLine: true);
      expect(sut.running!.inMilliseconds / 1000, greaterThan(place + 1));
      return place;
    }

    test('OK does not count how the thumb slips for it', () {
      inTime(() {
        final place = slip();
        sut.confirm();
        expect(sut.jumps, [place.floor()]);
      });
    });

    test('nor does the ring, which goes ten seconds from there, and less with each turn', () {
      inTime(() {
        final place = slip();
        expect(sut.steps, isNull);
        key.press(1);
        expect(seconds(), closeTo(place + 10, 0.01));
        expect(sut.steps!.on.place - sut.target.value!, const Duration(seconds: 10));
        key.press(1);
        key.press(-1);
        expect(seconds(), closeTo(place + 15, 0.01));
        key.press(1);
        expect(seconds(), closeTo(place + 17, 0.01));
        rest(const Duration(seconds: 9));
        expect(sut.jumps, isEmpty);
        sut.confirm();
        expect(sut.jumps, hasLength(1));
      });
    });

    test('ends that touch', () {
      inTime(() {
        slip();
        key.press(1);
        final place = seconds();
        sut.slide((x: 0.2, y: 0), isOnLine: true);
        rest(const Duration(milliseconds: 100));
        expect(seconds(), place);
        sut.lift();
        expect(sut.isSwept.value, isFalse);
        feel(ThumbRecording.slow);
        expect(seconds(), greaterThan(place! + 5));
      });
    });

    test('the ring for long runs on from the mark, which still waits for OK', () {
      inTime(() {
        feel(ThumbRecording.slow);
        final place = seconds()!;
        key.hold(1, const Duration(seconds: 2));
        expect(seconds(), greaterThan(place + 60));
        rest(const Duration(seconds: 9));
        expect(sut.jumps, isEmpty);
        expect(sut.isByThumb, isTrue);
      });
    });

    test('a thumb that drifts on the ring while that is down does nothing', () {
      inTime(() {
        sut
          ..touch((x: 0, y: 0))
          ..press(1);
        for (var time = 0; time < 400; time += 20) {
          rest(const Duration(milliseconds: 20));
          sut.slide((x: time / 1000, y: 0), isOnLine: true);
        }
        expect(moved(), 30);
        sut
          ..release(1)
          ..touch((x: 0, y: 0));
        rest(fileScrubDelay);
        expect(sut.jumps, [from + 30]);
        // The film went there while the thumb was on the surface already.
        for (var step = 1; step <= 20; step++) {
          rest(const Duration(milliseconds: 16));
          sut.slide((x: step / 40, y: 0), isOnLine: true);
        }
        expect(sut.isByThumb, isTrue);
      });
    });

    test('a thumb that comes down while the ring is held does nothing either', () {
      inTime(() {
        key.hold(1, const Duration(milliseconds: 700), isLetGo: false);
        feel(ThumbRecording('a drift', const [(0, 0, 0), (100, 0.4, 0)]));
        expect(sut.isByThumb, isFalse);
      });
    });
  });

  group('a ring of which nobody says that it was let go', () {
    const moment = Duration(milliseconds: 90);

    test('keeps no thumb from the line once the film has gone there', () {
      inTime(() {
        key.hold(1, moment, isLetGo: false);
        rest(firstRepeatTimeout);
        expect(sut.jumps, [from + 30]);

        expect(feel(ThumbRecording.fast, isOnLine: false), [ThumbSwipe.along]);
        feel(ThumbRecording.slow);
        expect(sut.isByThumb, isTrue);
      });
    });

    test('nor from a mark that waits for OK', () {
      inTime(() {
        sut.isPlaying = false;
        feel(ThumbRecording.slow);
        key.hold(1, moment, isLetGo: false);
        rest(firstRepeatTimeout);
        final place = seconds()!;

        feel(ThumbRecording.slow);
        expect(seconds(), greaterThan(place + 5));
      });
    });

    test('nor after a run, as soon as that is over', () {
      inTime(() {
        key.hold(1, const Duration(seconds: 1), isLetGo: false);
        rest(keyRepeatTimeout + scrubTelling * 2);
        expect(sut.sign.value, isNull);
        final place = seconds()!;

        feel(ThumbRecording.slow);
        expect(seconds(), greaterThan(place + 5));
      });
    });

    test('ends its run by itself, and a thumb that comes before that does nothing', () {
      inTime(() {
        key.hold(1, const Duration(seconds: 1), isLetGo: false);
        rest(keyRepeatTimeout);
        expect(sut.sign.value, isNotNull);

        feel(jerk);
        rest(scrubTelling * 2);
        expect(sut.isByThumb, isFalse);
        expect((sut.sign.value, sut.running), (null, null));
        rest(heldScrubDelay);
        expect(sut.jumps, hasLength(1));
      });
    });

    test('moves nothing any more when it is heard of after all', () {
      inTime(() {
        key.hold(1, moment, isLetGo: false);
        rest(firstRepeatTimeout);
        feel(ThumbRecording.slow);
        final place = seconds();

        sut.repeat(1);
        rest(const Duration(milliseconds: 400));
        expect(sut.sign.value, isNull);
        expect(seconds(), place);
      });
    });
  });

  test('Back forgets the mark, and that touch does not bring it again', () {
    inTime(() {
      feel(ThumbRecording.slow, isLifted: false);
      sut.cancel();
      expect(sut.target.value, isNull);
      sut.slide((x: 0.9, y: 0), isOnLine: true);
      sut.lift();
      rest(const Duration(seconds: 1));
      expect(sut.target.value, isNull);
    });
  });

  for (final (thumb, swipe) in [(ThumbRecording.up, ThumbSwipe.up), (ThumbRecording.down, ThumbSwipe.down)]) {
    test('${thumb.of} is an arrow, once, and moves no mark', () {
      inTime(() {
        expect(feel(thumb), [swipe]);
        expect(sut.target.value, isNull);
      });
    });
  }

  test('without the focus on the line a thumb only says what it means, once', () {
    inTime(() {
      for (final (thumb, swipe) in [
        (ThumbRecording.fast, ThumbSwipe.along),
        (ThumbRecording.flick, ThumbSwipe.along),
        (ThumbRecording.up, ThumbSwipe.up),
        (ThumbRecording.circle, ThumbSwipe.along),
      ]) {
        expect(feel(thumb, isOnLine: false), [swipe], reason: thumb.of);
      }
      expect(sut.target.value, isNull);
    });
  });

  test('a circle on the ring goes on and back again, and nothing jumps', () {
    inTime(() {
      expect(feel(ThumbRecording.circle), isEmpty);
      rest(const Duration(seconds: 1));
      expect(moved().abs(), lessThan(60));
      rest(thumbPatience);
      expect(sut.jumps, isEmpty);
      expect(sut.target.value, isNull);
    });
  });

  test('the end of a touch can be missing: the mark stands, and the next one begins anew', () {
    inTime(() {
      feel(ThumbRecording.slow, isLifted: false);
      rest(const Duration(seconds: 1));
      expect(sut.isSwept.value, isFalse);
      final place = seconds()!;
      sut.touch((x: 0, y: 0));
      sut.slide((x: 0.05, y: 0), isOnLine: true);
      expect(seconds(), place);
    });
  });

  test('the mark that a press has moved goes along, and then waits for OK too', () {
    inTime(() {
      key.press(1);
      feel(ThumbRecording('at once', const [(0, 0, 0), (300, 0.3, 0)]));
      expect(moved(), greaterThan(30));
      rest(const Duration(seconds: 5));
      expect(sut.jumps, isEmpty);
    });
  });

  test('takes no mark along where nobody can go, or knows how long it is', () {
    inTime(() {
      sut.canSeek = false;
      expect(feel(ThumbRecording.fast), [ThumbSwipe.along]);
      sut
        ..canSeek = true
        ..length = Duration.zero;
      expect(feel(ThumbRecording.fast), [ThumbSwipe.along]);
      expect(sut.target.value, isNull);
    });
  });

  test('a mark in one film is none in the next, nor is the thumb that moves it', () {
    inTime(() {
      feel(ThumbRecording.flick);
      sut.itemId = 'next';
      rest(const Duration(milliseconds: 100));
      expect(sut.target.value, isNull);
      expect(sut.isSwept.value, isFalse);
      expect(sut.jumps, isEmpty);
    });
  });

  test('a mouse that takes hold of the line ends it', () {
    inTime(() {
      feel(ThumbRecording.flick);
      sut.hold((place: const Duration(minutes: 5), isLive: false));
      rest(const Duration(seconds: 1));
      expect(sut.target.value, const Duration(minutes: 5));
      expect(sut.isByThumb, isFalse);
      expect(feel(ThumbRecording.fast), [ThumbSwipe.along]);
      expect(sut.target.value, const Duration(minutes: 5));
    });
  });

  group('while more comes in', () {
    setUp(() {
      sut
        ..isComingIn = true
        ..length = const Duration(minutes: 30);
    });

    test('a thumb gets to live, where nothing is given back', () {
      inTime(() {
        for (var i = 0; i < 4; i++) {
          feel(ThumbRecording.fast);
        }
        expect(sut.isAtLive, isTrue);
        sut.confirm();
        expect(sut.jumps, [-1]);
      });
    });

    test('and away from it, also a little with each touch', () {
      inTime(() {
        sut.position = sut.length;
        sut.touch((x: 0, y: 0));
        sut.slide((x: -0.25, y: 0), isOnLine: true);
        expect(sut.isAtLive, isTrue);
        final little = ThumbRecording('a little back', const [(0, 0, 0), (1500, -0.4, 0)]);
        feel(little);
        feel(little);
        expect(sut.isAtLive, isTrue, reason: 'nobody is less behind than that');
        feel(little);
        expect(sut.isAtLive, isFalse);
        expect(sut.target.value, lessThan(sut.length - liveLag));
      });
    });
  });
}
