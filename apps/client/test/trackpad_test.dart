import 'dart:math';

import 'package:client/input/trackpad.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final axis in Axis.values) {
    Offset along(double primary, [double other = 0]) =>
        axis == Axis.vertical ? Offset(other, primary) : Offset(primary, other);

    test('two stray pixels do not choose the way before a slow $axis scroll', () {
      final pad = Trackpad();
      expect(pad.move(along(0, 1)), Offset.zero);
      expect(pad.move(along(0, 1)), Offset.zero);
      var total = Offset.zero;
      for (var i = 0; i < 8; i++) {
        total += pad.move(along(0.5));
      }
      expect(total, along(4));
      expect(pad.axis, axis);
    });

    for (final degrees in [10, 20, 30]) {
      test('a $axis scroll stays there even $degrees degrees off course', () {
        final pad = Trackpad();
        final by = along(6, 6 * tan(degrees * pi / 180));
        for (var i = 0; i < 30; i++) {
          expect(pad.move(by), along(6));
        }
      });
    }

    test('a turn from $axis takes more than a nudge, and so does turning back', () {
      final pad = Trackpad();
      expect(pad.move(along(5)), along(5));
      expect(pad.move(along(0, 20)), Offset.zero);
      expect(pad.move(along(5)), along(5));
      expect(pad.axis, axis);
      expect(pad.move(along(0, -6)), Offset.zero);
      expect(pad.move(along(0, -6)), along(0, -12));
      expect(pad.move(along(-6)), Offset.zero);
      expect(pad.move(along(-6)), along(-12));
    });
  }

  test('in doubt the page moves, and a row can only take over where it goes on', () {
    final pad = Trackpad();
    expect(pad.move(const Offset(5, 4)), const Offset(0, 4));
    for (var i = 0; i < 10; i++) {
      expect(pad.move(const Offset(-8, 1), canMove: (_, by) => by > 0), const Offset(0, 1));
    }
    expect(pad.move(const Offset(8, 0)), Offset.zero);
    expect(pad.move(const Offset(8, 0)), const Offset(16, 0));
  });

  test('nudges a moment apart do not add up to a turn', () {
    final pad = Trackpad();
    pad.move(const Offset(0, 8));
    pad.move(const Offset(8, 0));
    expect(pad.move(const Offset(8, 0), at: const Duration(milliseconds: 300)), Offset.zero);
    expect(pad.axis, Axis.vertical);
  });

  test('even the last fraction of a short movement counts', () {
    final pad = Trackpad();
    pad.move(const Offset(0, 0.5));
    expect(pad.finish(), const Offset(0, 0.5));
  });

  test('a tail of smaller and smaller browser events cannot turn a page into a row', () {
    final pad = Trackpad(isBrowser: true);
    for (final by in const [
      Offset(14, 30),
      Offset(12, 20),
      Offset(10, 9),
      Offset(8, 2),
      Offset(6, 1),
      Offset(6, 1),
      Offset(6, 1),
    ]) {
      expect(pad.move(by), Offset(0, by.dy));
    }
  });

  test('even sideways steps do not take over when the browser slows the page down', () {
    final pad = Trackpad(isBrowser: true);
    for (final down in [24.0, 12.0, 6.0, 2.0, 1.0, 0.0]) {
      expect(pad.move(Offset(6, down)), Offset(0, down));
    }
  });

  test('a new sideways pull in a browser can turn even with uneven steps', () {
    final pad = Trackpad(isBrowser: true);
    expect(pad.move(const Offset(1, 10)), const Offset(0, 10));
    expect(pad.move(const Offset(8, 0)), Offset.zero);
    expect(pad.move(const Offset(7, 1)), const Offset(15, 0));
  });

  test('the guide in all directions leaves out drift, and takes a diagonal at once', () {
    final pad = Trackpad(isFree: true);
    for (var i = 0; i < 10; i++) {
      expect(pad.move(const Offset(1, 8)), const Offset(0, 8));
    }
    expect(pad.move(const Offset(5, 5)), const Offset(5, 5));
    expect(pad.move(const Offset(-6, 0)), const Offset(-6, 0));
  });
}
