import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'held_keys.dart';

/// A film of two hours, at 20:00.
class FakeLine extends LineMark {
  FakeLine({required super.steady});

  final jumps = <int>[];

  @override
  String? itemId = 'film';
  @override
  bool canSeek = true;
  @override
  Duration position = const Duration(minutes: 20);
  @override
  bool isPlaying = true;
  @override
  Duration length = const Duration(hours: 2);
  @override
  bool isComingIn = false;
  @override
  List<Duration> edges = const [];
  @override
  Duration rest = fileScrubDelay;

  @override
  Duration get last => isComingIn ? length : length - scrubMargin;

  @override
  Duration skipOf(int direction) => Duration(seconds: direction > 0 ? 30 : 10);

  @override
  Duration landingFor(Duration place) => place;

  @override
  void jumpTo(Duration place) {
    jumps.add(place.inSeconds);
    position = place;
  }

  @override
  void jumpToLive() => jumps.add(-1);
}

void main() {
  const from = 20 * 60;
  late HeldTimers timers;
  late FakeLine sut;
  late HeldKey key;

  /// Everything happens in the zone in which time only passes when told to.
  void inTime(void Function() body) => timers.run(body);

  /// Where the next press leads, back and on.
  ({Duration back, Duration on})? steps() => switch (sut.steps) {
    (:final back, :final on) => (back: back.place, on: on.place),
    null => null,
  };

  void rest(int milliseconds) => timers.pass(Duration(milliseconds: milliseconds));

  void hold(int direction, int milliseconds, {bool isLetGo = true}) =>
      key.hold(direction, Duration(milliseconds: milliseconds), isLetGo: isLetGo);

  double? seconds() => switch (sut.target.value) {
    final Duration target => target.inMilliseconds / 1000,
    null => null,
  };

  setUp(() {
    timers = HeldTimers();
    sut = FakeLine(steady: () => timers.elapsed);
    key = HeldKey(sut, timers);
  });

  group('a press', () {
    test('is one skip, and the film goes there once the hand rests', () {
      inTime(() {
        key.press(1);
        expect(seconds(), from + 30);
        rest(fileScrubDelay.inMilliseconds - 90 - 1);
        expect(sut.jumps, isEmpty);
        rest(1);
        expect(sut.jumps, [from + 30]);
        expect(seconds(), isNull);
      });
    });

    test('adds to the one before, whichever way', () {
      inTime(() {
        for (final direction in [1, 1, -1]) {
          key.press(direction);
          rest(150);
        }
        expect(seconds(), from + 50);
        rest(1000);
        expect(sut.jumps, [from + 50]);
      });
    });

    for (final (what, held) in [('short', 90), ('longer than the film waits', 650)]) {
      test('has the film wait while the key is down, also when that is $what', () {
        inTime(() {
          sut.press(1);
          rest(held);
          expect(sut.jumps, isEmpty, reason: 'it may be held');
          sut.release(1);
          rest(fileScrubDelay.inMilliseconds);
          expect(sut.jumps, [from + 30]);
        });
      });
    }

    test('goes there although nobody says that the key was let go', () {
      inTime(() {
        sut.press(1);
        rest(firstRepeatTimeout.inMilliseconds - 1);
        expect(sut.jumps, isEmpty, reason: 'it may still be held');
        rest(1);
        expect(sut.jumps, [from + 30]);
        rest(5000);
        sut.release(1);
        expect(sut.jumps, [from + 30]);
      });
    });

    test('is still one skip when the key was held a little too long', () {
      inTime(() {
        hold(1, 640);
        expect((seconds(), sut.steps, sut.isSought), (from + 30, null, false));
        rest(fileScrubDelay.inMilliseconds);
        expect(sut.jumps, [from + 30]);
      });
    });

    test('seeks at once where nobody knows how long it is', () {
      inTime(() {
        sut.length = Duration.zero;
        key.press(1);
        expect(sut.jumps, [from + 30]);
        expect(seconds(), isNull);
      });
    });

    test('of a button is a skip as well, also after a held key', () {
      inTime(() {
        hold(1, 2500);
        final before = seconds()!;
        sut.move(-1);
        expect((seconds(), sut.steps, sut.isSought), (before - 10, null, false));
        rest(fileScrubDelay.inMilliseconds);
        expect(sut.jumps, hasLength(1));
      });
    });

    test('does nothing where nothing can be sought', () {
      inTime(() {
        sut.canSeek = false;
        hold(1, 2000);
        rest(2000);
        expect(sut.jumps, isEmpty);
        expect(seconds(), isNull);
      });
    });
  });

  group('a held key', () {
    /// Where a run of that many milliseconds gets to.
    double placeAfter(int milliseconds, {int direction = 1}) =>
        from +
        (direction > 0 ? 30 : -10) +
        HeldRun(
              from: Duration.zero,
              direction: direction,
              since: Duration.zero,
              length: sut.length,
            ).at(Duration(milliseconds: milliseconds)).place.inMilliseconds /
            1000;

    for (final repeats in keyRepeats) {
      for (final (length, name) in const [(Duration(minutes: 25), 'an episode'), (Duration(hours: 2), 'a film')]) {
        test('goes as far through $name with ${repeats.of} as with any other', () {
          inTime(() {
            sut
              ..length = length
              ..position = Duration.zero;
            key = HeldKey(sut, timers, repeats: repeats);
            hold(1, repeats.first + 1500);

            final speed = HeldRun(
              from: Duration.zero,
              direction: 1,
              since: Duration.zero,
              length: length,
            ).at(const Duration(milliseconds: 1500)).speed;
            final told = placeAfter(1250) - from;
            expect(seconds(), inInclusiveRange(told - speed * 0.05, told + 0.001));
            rest(heldScrubDelay.inMilliseconds - 1);
            expect(sut.jumps, isEmpty);
            rest(1);
            expect(sut.jumps, hasLength(1));
          });
        });
      }
    }

    test('moves the mark with every frame, and tells of it now and then', () {
      inTime(() {
        final told = <Duration?>[];
        sut.target.listen(told.add);
        sut.press(1);
        rest(400);
        sut.repeat(1);
        told.clear();
        var last = sut.running!;
        for (var frame = 0; frame < 25; frame++) {
          rest(16);
          expect(sut.running, greaterThan(last));
          last = sut.running!;
        }
        expect(told, hasLength(8));
        sut.release(1);
        expect(sut.running, isNull);
      });
    });

    test('says which way it goes, and how fast', () {
      inTime(() {
        final said = <RunSign?>[];
        sut.sign.listen(said.add);
        hold(-1, 3000);
        expect(said, [for (final pace in RunPace.values) (direction: -1, pace: pace), null]);
      });
    });

    test('stands at what was to be seen a moment before it was let go', () {
      inTime(() {
        final seen = <int, double>{};
        sut.press(1);
        rest(400);
        sut.repeat(1);
        for (var time = 0; time < 1800; time++) {
          seen[time] = seconds()!;
          if (time % 100 == 0) {
            sut.repeat(1);
          }
          rest(1);
        }
        sut.release(1);
        expect(seconds(), closeTo(seen[1800 - handDelay.inMilliseconds]!, 0.001));
      });
    });

    test('goes no further back than to where it began', () {
      inTime(() {
        hold(-1, 600);
        expect(seconds(), from - 10);
      });
    });

    for (final (direction, end, name) in [(1, 7198, 'end'), (-1, 0, 'start')]) {
      test('stays at the $name of the video, and gives nothing back there', () {
        inTime(() {
          hold(direction, 9000);
          expect(seconds(), end);
        });
      });
    }

    test('lands on a chapter that is as near as a hand can tell', () {
      inTime(() {
        // At this speed of 24 minutes in a second, 50 milliseconds are 72 seconds.
        final there = placeAfter(2750);
        for (final (away, isHit) in [(60, true), (-1, true), (150, false)]) {
          sut
            ..cancel()
            ..position = const Duration(seconds: from)
            ..edges = [Duration.zero, Duration(milliseconds: ((there - away) * 1000).round())];
          hold(1, 3400);
          expect(seconds() == sut.edges.last.inMilliseconds / 1000, isHit, reason: '$away');
        }
      });
    });

    test('never lands on a chapter behind the place where it began', () {
      inTime(() {
        sut.edges = const [Duration.zero, Duration(milliseconds: from * 1000 + 29900)];
        hold(1, 700);
        expect(seconds(), from + 30);
      });
    });

    test('ends where the last repeat was when nobody says that it was let go', () {
      inTime(() {
        hold(1, 2400, isLetGo: false);
        rest(keyRepeatTimeout.inMilliseconds + 2 * scrubTelling.inMilliseconds);
        expect(seconds(), closeTo(placeAfter(2000), 0.001));
        expect(sut.running, isNull);
        rest(heldScrubDelay.inMilliseconds);
        expect(sut.jumps, hasLength(1));
      });
    });

    test('goes on when the remote is only heard of again after a while', () {
      inTime(() {
        hold(1, 1400, isLetGo: false);
        rest(700);
        final before = seconds()!;
        sut.repeat(1);
        rest(300);
        expect(sut.running!.inSeconds, greaterThan(before));
      });
    });

    test('is not over because the app was busy for a moment', () {
      inTime(() {
        hold(1, 1400, isLetGo: false);
        // One leap of the clock, in which nothing was heard.
        timers.pass(const Duration(milliseconds: 900), step: const Duration(milliseconds: 900));
        expect(sut.running, isNotNull);
        sut.repeat(1);
        rest(200);
        expect(sut.running, isNotNull);
      });
    });

    for (final (what, end, jumps) in [
      ('OK goes there', () => sut.confirm(), 1),
      ('Back forgets it', () => sut.cancel(), 0),
    ]) {
      test('ends when $what, and then does nothing until it is pressed again', () {
        inTime(() {
          hold(1, 2000, isLetGo: false);
          end();
          expect((sut.jumps.length, seconds(), sut.sign.value), (jumps, null, null));
          for (var i = 0; i < 5; i++) {
            rest(100);
            sut.repeat(1);
          }
          expect((seconds(), sut.running), (null, null));
          sut.release(1);
          key.press(1);
          expect(sut.target.value, sut.position + defaultSkipForward);
        });
      });
    }

    test('OK goes to where the mark is, and gives nothing back', () {
      inTime(() {
        hold(1, 2000, isLetGo: false);
        sut.confirm();
        expect(sut.jumps.single, closeTo(placeAfter(1600), 1));
      });
    });

    test('takes no place in one title for a place in the next', () {
      inTime(() {
        hold(1, 2000, isLetGo: false);
        sut.itemId = 'next';
        rest(100);
        expect((seconds(), sut.running), (null, null));
        expect(sut.jumps, isEmpty);
      });
    });

    for (final (moment, act) in <(String, void Function())>[
      ('the first repeat', () => sut.repeat(1)),
      ('it is let go', () => sut.release(1)),
      ('OK', () => sut.confirm()),
      ('the next press', () => sut.press(1)),
    ]) {
      for (final (state, held) in [('is down', 90), ('runs', 1500)]) {
        test('that $state does nothing to a title that began just before $moment', () {
          inTime(() {
            sut.position = sut.length - const Duration(minutes: 1);
            hold(1, held, isLetGo: false);
            sut
              ..itemId = 'next'
              ..position = Duration.zero;
            act();
            expect(seconds(), moment == 'the next press' ? 30 : null);
            expect((sut.running, sut.sign.value), (null, null));
            sut
              ..repeat(-1)
              ..release(-1)
              ..cancel();
            rest(5000);
            expect(sut.jumps, isEmpty);
          });
        });
      }
    }

    test('stops at live, and says so', () {
      inTime(() {
        sut.isComingIn = true;
        hold(1, 9000);
        expect((seconds(), sut.isAtLive), (7200, true));
        rest(heldScrubDelay.inMilliseconds);
        expect(sut.jumps, [-1]);
      });
    });

    test('seeks again and again where nobody knows how long it is', () {
      inTime(() {
        sut.length = Duration.zero;
        hold(1, 610);
        expect(sut.jumps, [for (var i = 1; i <= 4; i++) from + 30 * i]);
      });
    });
  });

  group('after a held key', () {
    List<int> takeSteps(List<int> directions) {
      final steps = <int>[];
      for (final direction in directions) {
        final before = seconds()!;
        key.press(direction);
        steps.add((seconds()! - before).round());
        rest(100);
      }
      return steps;
    }

    for (final (name, length, first) in const [
      ('a film', Duration(hours: 2), 60),
      ('an episode', Duration(minutes: 25), 30),
      ('a clip', Duration(minutes: 8), 10),
    ]) {
      test('presses begin with $first seconds in $name, and get shorter with each turn', () {
        inTime(() {
          sut
            ..length = length
            ..position = Duration.zero;
          hold(1, 2900);
          final all = [60, 30, 10, 5, 2];
          final smaller = all.sublist(all.indexOf(first) + 1);
          expect(takeSteps([1, for (var i = 0; i < 6; i++) i.isEven ? -1 : 1]), [
            first,
            for (var i = 0; i < 6; i++) (i.isEven ? -1 : 1) * (i < smaller.length ? smaller[i] : 2),
          ]);
        });
      });
    }

    test('presses are short when it was not fast yet', () {
      inTime(() {
        hold(1, 900);
        expect(takeSteps([1, 1, -1]), [10, 10, -5]);
      });
    });

    test('says where the next press leads', () {
      inTime(() {
        hold(1, 3000);
        final there = sut.target.value!;
        expect(steps(), (back: there - scrubSteps[1], on: there + scrubSteps[0]));
        key.press(-1);
        expect(steps(), (back: there - scrubSteps[1] * 2, on: there - scrubSteps[1] + scrubSteps[2]));
        hold(1, 9000);
        expect(steps()!.on, sut.last, reason: 'there is nothing after that');
      });
    });

    test('says when the next press leads to live', () {
      inTime(() {
        sut.isComingIn = true;
        for (final (seconds, isLive) in [(110, true), (30, false)]) {
          sut
            ..cancel()
            ..position = Duration(minutes: 118, seconds: seconds);
          hold(-1, 700);
          final (:back, :on) = sut.steps!;
          expect((back.isLive, on.isLive), (false, isLive));
          expect(on.place == sut.length, isLive);
        }
      });
    });

    test('says nothing of that while the key is held, or a hand has the mark', () {
      inTime(() {
        hold(1, 3000, isLetGo: false);
        expect((sut.steps, sut.isSought), (null, true));
        sut.release(1);
        expect(sut.steps, isNotNull);
        expect(sut.isSought, isTrue);
        sut.hold((place: Duration.zero, isLive: false));
        expect((sut.steps, sut.isSought), (null, false));
      });
    });

    test('the film waits longer after each press, and then a press is a skip again', () {
      inTime(() {
        hold(1, 3000);
        rest(1400);
        key.press(-1);
        rest(heldScrubDelay.inMilliseconds - 90 - 1);
        expect(sut.jumps, isEmpty);
        rest(1);
        expect(sut.jumps, hasLength(1));
        expect((sut.steps, sut.isSought), (null, false));
        key.press(1);
        expect(sut.target.value, sut.position + defaultSkipForward);
      });
    });

    test('the other arrow ends the run, and is the first turn', () {
      inTime(() {
        hold(1, 3000, isLetGo: false);
        sut.press(-1);
        final there = sut.target.value!;
        sut
          ..release(1)
          ..release(-1);
        expect(steps(), (back: there - scrubSteps[1], on: there + scrubSteps[2]));
      });
    });

    test('holding again runs again, from there', () {
      inTime(() {
        hold(1, 3000);
        final there = seconds()!;
        hold(-1, 1000);
        expect(seconds(), lessThan(there - 30));
        expect(seconds(), greaterThan(there - 60));
      });
    });
  });

  group('a line whose keys have a length and a rest of their own', () {
    const skip = Duration(seconds: 10);

    void press(int direction, int milliseconds) {
      sut.press(direction, skip: skip, rest: Duration.zero);
      rest(milliseconds);
      sut.release(direction);
    }

    test('goes there as soon as the key is let go', () {
      inTime(() {
        sut.press(1, skip: skip, rest: Duration.zero);
        rest(90);
        expect(seconds(), from + 10);
        expect(sut.jumps, isEmpty);
        sut.release(1);
        expect(sut.target.value, isNull);
        expect(sut.jumps, [from + 10]);
        press(-1, 90);
        expect(sut.jumps, [from + 10, from]);
      });
    });

    test('goes there at once after a key that was held only a little too long', () {
      inTime(() {
        sut.press(1, skip: skip, rest: Duration.zero);
        rest(400);
        sut.repeat(1);
        rest(100);
        sut.release(1);
        expect(sut.jumps, [from + 10]);
      });
    });

    for (final repeats in keyRepeats) {
      test('goes there once after ${repeats.of} was held', () {
        inTime(() {
          HeldKey(
            sut,
            timers,
            repeats: repeats,
            skip: skip,
            rest: Duration.zero,
          ).hold(1, Duration(milliseconds: repeats.first + 1500));
          expect(sut.jumps, isEmpty);
          rest(heldScrubDelay.inMilliseconds);
          expect(sut.jumps, hasLength(1));
        });
      });
    }

    test('goes nowhere in between when the other arrow follows a key that was held a little too long', () {
      inTime(() {
        sut.press(1, skip: skip, rest: Duration.zero);
        rest(400);
        sut.repeat(1);
        rest(100);
        sut.press(-1, skip: skip, rest: Duration.zero);
        expect((seconds(), sut.sign.value), (from, null));
        expect(sut.jumps, isEmpty);
        sut.release(1);
        rest(90);
        sut.release(-1);
        expect(sut.jumps, [from]);
      });
    });

    test('runs as any other, and rests as long after that', () {
      inTime(() {
        sut.press(1, skip: skip, rest: Duration.zero);
        for (var i = 0; i < 20; i++) {
          rest(100);
          sut.repeat(1);
        }
        sut.release(1);
        final there = seconds()!;
        expect(there, greaterThan(from + 120));
        press(-1, 90);
        expect(sut.jumps, isEmpty);
        rest(heldScrubDelay.inMilliseconds);
        expect(sut.jumps.single, lessThan(there));
      });
    });
  });

  test('what plays is sent there before the mark is gone, so that nobody hears of a place in between', () {
    inTime(() {
      final seen = <String>[];
      sut.target.listen((target) => seen.add('${target?.inSeconds} ${sut.jumps}'));
      hold(1, 90);
      rest(fileScrubDelay.inMilliseconds);
      expect(seen, ['${from + 30} []', 'null [${from + 30}]']);
    });
  });

  group('a hand that has the mark', () {
    test('ends a held key', () {
      inTime(() {
        hold(1, 2000, isLetGo: false);
        sut.hold((place: const Duration(minutes: 3), isLive: false));
        rest(3000);
        sut
          ..repeat(1)
          ..release(1);
        expect((seconds(), sut.isHeld, sut.running), (180.0, true, null));
        expect(sut.jumps, isEmpty);
        sut.confirm();
        expect(sut.jumps, [180]);
      });
    });

    test('keeps it, whatever the keys say', () {
      inTime(() {
        sut.hold((place: const Duration(minutes: 3), isLive: false));
        hold(1, 2000);
        expect(seconds(), 180);
      });
    });
  });
}
