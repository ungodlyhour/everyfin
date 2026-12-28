import 'dart:convert';

import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fake_device.dart';

void main() {
  final noon = DateTime.utc(2026, 12, 27, 12);
  const minute = Duration(minutes: 1);
  const hour = Duration(hours: 1);
  const day = Duration(days: 1);

  /// As after an end of the app, with all that was written down.
  AwayClock reopen(AwayClock clock, FakeDevice device) => AwayClock(device, kept: jsonDecode(jsonEncode(clock.json)));

  test('says what the device does until the server has said anything', () {
    final sut = AwayClock(FakeDevice(noon));

    expect((sut.now(), sut.isKnown, sut.json), (noon, false, null));
    expect(AwayClock(FakeDevice(noon), kept: 'something else').isKnown, isFalse);
  });

  test('an impossible timestamp or uptime cannot start a clock', () {
    final device = FakeDevice(noon);
    for (final bad in [
      {'time': 9000000000000000000, 'uptime': 0, 'start': null},
      {'time': noon.microsecondsSinceEpoch, 'uptime': -1, 'start': null},
      {'time': noon.microsecondsSinceEpoch, 'uptime': 9000000000000000000, 'start': null},
    ]) {
      expect(AwayClock(device, kept: bad).isKnown, isFalse);
    }
  });

  for (final (what, set) in [
    ('forward', const Duration(days: 3)),
    ('back', const Duration(days: -3)),
    ('by a little', const Duration(minutes: 10)),
  ]) {
    for (final saysStart in [true, false]) {
      test('goes on evenly when the clock is set $what${saysStart ? '' : ' and nothing says when it was started'}', () {
        final device = FakeDevice(noon, uptime: const Duration(hours: 1))..saysStart = saysStart;
        final sut = AwayClock(device)..learn(noon);
        device
          ..time = device.time.add(set)
          ..pass(hour);
        expect(sut.now(), noon.add(hour));

        device.pass(hour);
        expect(reopen(sut, device).now(), noon.add(hour * 2));
      });
    }
  }

  for (final saysStart in [true, false]) {
    for (final since in [minute, hour * 2]) {
      test('after a restart with uptime $since and identifier $saysStart a new date gives nobody time', () {
        final device = FakeDevice(noon, uptime: hour)..saysStart = saysStart;
        final sut = AwayClock(device)..learn(noon);
        final saved = sut.json;
        device.restart(off: day * 3, since: since);
        final next = AwayClock(device, kept: saved);
        expect(next.now(), noon.add(saysStart || since < hour ? since : since - hour));
        device.time = device.time.add(day);
        expect(reopen(next, device).now(), next.now());
      });
    }
  }

  test('takes what the server says at any time', () {
    final device = FakeDevice(noon);
    final sut = AwayClock(device)..learn(noon.add(day));
    expect(sut.now(), noon.add(day));

    sut.learn(noon);
    expect(sut.now(), noon);
  });
}
