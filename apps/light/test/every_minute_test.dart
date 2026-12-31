import 'dart:async';

import 'package:core/core.dart';
import 'package:light/src/every_minute.dart';
import 'package:test/test.dart';

import '../../../packages/core/test/fake_device.dart';

class _Waiting implements Timer {
  _Waiting(this.duration, this._end);

  final Duration duration;
  final void Function() _end;
  @override
  bool isActive = true;
  @override
  int get tick => 0;
  @override
  void cancel() => isActive = false;

  void end() {
    isActive = false;
    _end();
  }
}

class _Context {
  _Context() {
    pretend(() => sut = EveryMinute(clock, () => runs++));
  }

  late final _zone = Zone.current.fork(
    specification: ZoneSpecification(
      createTimer: (self, parent, zone, duration, work) {
        final timer = _Waiting(duration, () => zone.run(work));
        timers.add(timer);
        return timer;
      },
    ),
  );

  final device = FakeDevice(DateTime(2026, 12, 31, 22, 19, 35));
  late final clock = AppClock(device);
  final timers = <_Waiting>[];
  int runs = 0;
  late final EveryMinute sut;

  /// Whatever waits in there does so until the test ends it.
  void pretend(void Function() work) => _zone.run(work);

  _Waiting get waiting => timers.singleWhere((timer) => timer.isActive);
}

void main() {
  test('It waits for the next minute, and then for the one after', () {
    final ctx = _Context();
    expect(ctx.waiting.duration, const Duration(seconds: 25));
    expect(ctx.runs, 0);
    ctx.device.pass(const Duration(seconds: 25));
    ctx.waiting.end();
    expect(ctx.runs, 1);
    expect(ctx.waiting.duration, const Duration(minutes: 1));
  });

  test('Another time counts at once', () {
    final ctx = _Context();
    ctx.pretend(() => ctx.clock.learn(DateTime(2026, 12, 31, 23, 40, 50)));
    expect(ctx.runs, 1);
    expect(ctx.waiting.duration, const Duration(seconds: 10));
  });

  test('Whoever comes back finds the time as it is', () {
    final ctx = _Context();
    ctx.device.pass(const Duration(hours: 5, seconds: 5));
    ctx.pretend(ctx.sut.run);
    expect(ctx.runs, 1);
    expect(ctx.waiting.duration, const Duration(seconds: 20));
  });

  test('Nothing comes after the page has gone', () {
    final ctx = _Context();
    ctx.sut.stop();
    ctx.pretend(() => ctx.clock.learn(DateTime(2027)));
    expect(ctx.runs, 0);
    expect(ctx.timers.any((timer) => timer.isActive), isFalse);
  });
}
