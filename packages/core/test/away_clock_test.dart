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
    sut.keep();
    expect(sut.isKnown, isFalse);
    expect(AwayClock(FakeDevice(noon), kept: 'something else').isKnown, isFalse);
  });

  for (final (what, set) in [
    ('forward', const Duration(days: 3)),
    ('back', const Duration(days: -3)),
    ('by a little', const Duration(minutes: 10)),
  ]) {
    for (final saysStart in [true, false]) {
      test('goes on evenly when the clock is set $what${saysStart ? '' : ' and nothing says when it was started'}', () {
        // It has been on for longer than the clock moves.
        final device = FakeDevice(noon, uptime: const Duration(days: 9))..saysStart = saysStart;
        final sut = AwayClock(device)..learn(noon);
        device
          ..time = device.time.add(set)
          ..pass(hour);
        expect(sut.now(), noon.add(hour));

        sut.keep();
        device.pass(hour);
        expect(reopen(sut, device).now(), noon.add(hour * 2));
      });
    }
  }

  test('goes by the clock after a start, and by how wrong that was before', () {
    // The device is a year behind.
    final device = FakeDevice(noon.subtract(const Duration(days: 365)), uptime: hour);
    final sut = AwayClock(device)..learn(noon);
    device.restart(off: day, since: minute);
    expect(reopen(sut, device).now(), noon.add(day + minute));

    // Somebody has set it right in the meantime.
    device.time = noon.add(day + minute);
    expect(reopen(sut, device).now(), noon.add(day + minute));
  });

  test('knows how wrong a clock is that was set before a start', () {
    final device = FakeDevice(noon, uptime: hour);
    final sut = AwayClock(device)..learn(noon);
    device.time = device.time.add(day);
    final seen = reopen(sut, device)..keep();
    device.restart(off: hour, since: minute);

    expect(reopen(seen, device).now(), noon.add(hour + minute));
  });

  test('never goes back, whatever the clock says after a start', () {
    final device = FakeDevice(noon, uptime: hour);
    final sut = AwayClock(device)..learn(noon);
    device
      ..restart()
      ..time = DateTime.utc(2010);
    final next = reopen(sut, device);
    expect(next.now(), noon.add(minute));

    next.keep();
    device
      ..restart(since: hour)
      ..time = DateTime.utc(2010);
    expect(reopen(next, device).now(), noon.add(minute + hour));
  });

  test('finds the time again with a clock that had lost it', () {
    final device = FakeDevice(noon, uptime: hour);
    final sut = AwayClock(device)..learn(noon);
    device
      ..restart(off: day)
      ..time = DateTime.utc(2010);
    final next = reopen(sut, device)..keep();
    device
      ..time = noon.add(day + hour)
      ..uptime += minute;
    expect(next.now(), noon.add(day + hour));

    // From then on it is known, and nobody changes it any more.
    next.keep();
    device.time = device.time.add(day);
    expect(next.now(), noon.add(day + hour));
  });

  test('takes a clock that has moved by more than the device was on for a start where nothing says so', () {
    final device = FakeDevice(noon, uptime: hour)..saysStart = false;
    final sut = AwayClock(device)..learn(noon);
    device.restart(off: day, since: const Duration(hours: 2));

    expect(reopen(sut, device).now(), noon.add(day + const Duration(hours: 2)));
  });

  test('takes what the server says at any time', () {
    final device = FakeDevice(noon);
    final sut = AwayClock(device)..learn(noon.add(day));
    expect(sut.now(), noon.add(day));

    sut.learn(noon);
    expect(sut.now(), noon);
  });
}
