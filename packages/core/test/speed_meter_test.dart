import 'dart:math';

import 'package:core/core.dart';
import 'package:test/test.dart';

const _mbit = 1000000;

/// What a line brings that carries [speed] bits per second at most. A connection begins with ten packets, and sends twice as
/// many each time the answer to them is back. [stops] is when nothing came for how long.
({int speed, Duration spent, int bytes}) _measure(
  SpeedTest test, {
  required int speed,
  Duration way = const Duration(milliseconds: 40),
  ({Duration from, Duration length})? stops,
}) {
  const step = Duration(milliseconds: 5);
  final start = DateTime.utc(2026);
  var spent = Duration.zero;
  final sut = SpeedMeter(test, now: () => start.add(spent));
  // The question itself, on a connection that has yet to be made.
  spent = way * 3;
  var bytes = 0;
  while (bytes < test.size) {
    spent += step;
    if (stops != null && spent >= stops.from && spent < stops.from + stops.length) {
      continue;
    }

    final rounds = (spent - way * 3).inMicroseconds / way.inMicroseconds;
    final sent = 14600 * pow(2, min(rounds, 30)) / way.inMicroseconds * step.inMicroseconds;
    final count = min(sent, speed / 8 * step.inMicroseconds / Duration.microsecondsPerSecond).round();
    bytes += count;
    if (sut.add(count)) {
      break;
    }
  }
  return (speed: sut.speed, spent: spent, bytes: bytes);
}

void main() {
  group('SpeedMeter', () {
    for (final kind in [briefSpeedTest, thoroughSpeedTest]) {
      final length = '${kind.span.inMilliseconds} ms';
      for (final speed in [1 * _mbit, 5 * _mbit, 40 * _mbit, 150 * _mbit]) {
        for (final way in [10, 40, 120]) {
          test('finds ${speed ~/ _mbit} Mbit/s over $length on a way of $way ms', () {
            final found = _measure(
              kind,
              speed: speed,
              way: Duration(milliseconds: way),
            );

            expect(found.speed, closeTo(speed, speed * .1));
            expect(found.spent, lessThan(kind.limit));
          });
        }
      }

      test('says that a very fast line is one, over $length', () {
        expect(_measure(kind, speed: 1000 * _mbit).speed, greaterThan(qualitySteps.first / usableSpeed));
      });
    }

    test('keeps a video waiting for about a second', () {
      expect(_measure(briefSpeedTest, speed: 40 * _mbit).spent, lessThan(const Duration(milliseconds: 1300)));
    });

    test('does not take a short break for the speed', () {
      const pause = (from: Duration(milliseconds: 900), length: Duration(milliseconds: 250));

      expect(_measure(briefSpeedTest, speed: 40 * _mbit, stops: pause).speed, closeTo(40 * _mbit, 4 * _mbit));
    });
  });
}
