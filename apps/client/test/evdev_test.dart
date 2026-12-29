@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:client/input/gamepad.dart';
import 'package:client/platform/linux/evdev.dart';
import 'package:client/platform/linux/linux_gamepads.dart';
import 'package:client/platform/shared/read_gamepads.dart';
import 'package:flutter_test/flutter_test.dart';

/// 64-bit timeval, type, code, signed value. Linux on Intel and AMD, least significant byte first.
Uint8List _events(List<List<int>> events) => Uint8List.fromList([
  for (final event in events) ...[0x52, 0x24, 0x01, 0, 0, 0, 0, 0, 0x40, 0x06, 0x01, 0, 0, 0, 0, 0, ...event],
]);

const _report = [0, 0, 0, 0, 0, 0, 0, 0];

final _xbox = _events([
  [1, 0, 0x30, 1, 1, 0, 0, 0], // A
  [1, 0, 0x33, 1, 1, 0, 0, 0], // X
  [3, 0, 16, 0, 255, 255, 255, 255], // Cross left
  [3, 0, 0, 0, 0, 128, 255, 255], // Stick left
  [3, 0, 5, 0, 255, 0, 0, 0], // Right trigger
  _report,
  [1, 0, 0x30, 1, 0, 0, 0, 0],
  [3, 0, 16, 0, 0, 0, 0, 0],
  _report,
]);

final _dualSense = _events([
  [1, 0, 0x31, 1, 1, 0, 0, 0], // Circle
  [1, 0, 0x34, 1, 1, 0, 0, 0], // Square
  [3, 0, 17, 0, 1, 0, 0, 0], // Cross down
  [3, 0, 0, 0, 128, 0, 0, 0],
  [3, 0, 1, 0, 0, 0, 0, 0], // Stick up
  [3, 0, 2, 0, 255, 0, 0, 0],
  _report,
]);

Evdev _describe(int id, int fd, [String? driver]) {
  const byte = (min: 0, max: 255, value: 0);
  const hat = (min: -1, max: 1, value: 0);
  final stick = id == 1 ? (min: -32768, max: 32767, value: 0) : (min: 0, max: 255, value: 128);
  final axes = {0: stick, 1: stick, 2: byte, 5: byte, 16: hat, 17: hat};
  return Evdev(id, driver: driver, vendor: 0x0e6f, product: 0x0113, axis: (code) => axes[code]);
}

void _change(Evdev device, void Function(PadReading) send, int type, int code, int value) {
  final data = ByteData(48)
    ..setUint16(16, type, Endian.host)
    ..setUint16(18, code, Endian.host)
    ..setInt32(20, value, Endian.host);
  device.add(data, send);
}

void main() {
  test('the first game button identifies a controller in the kernel list, even with more buttons after it', () {
    expect(hasGamepad('7fff000000000000 0 0 0 0\n'), isTrue);
    expect(hasGamepad('1 8001000000000000 0 0 0 0\n'), isTrue);
    expect(hasGamepad('fffeffffffffffff 0 0 0 0'), isFalse);
    expect(hasGamepad('70000 0 0 0 0'), isFalse);
    expect(hasGamepad(''), isFalse);
    expect(hasGamepad('7fff000000000000 0 0 0 40000000'), isFalse);
    expect(hasGamepad('7fff000000010000 0 0 0 0'), isFalse);
  });

  test('the Xbox emulated by Steam and a wired Xbox pad put X in the same place', () {
    expect(usesXboxButtons(null, 0x28de, 0x11ff), isTrue);
    expect(usesXboxButtons(null, 0x045e, 0x028e), isTrue);
    expect(usesXboxButtons(null, 0x054c, 0x0ce6), isFalse);
    expect(usesXboxButtons(null, 0x28de, 0x1205), isFalse);
  });

  test('the left button of an Afterglow AX.1 using xpad plays and pauses', () {
    for (final driver in ['xpad', 'xpadneo', 'xone-gip-gamepad', 'hid-steam']) {
      expect(usesXboxButtons(driver, 0x0e6f, 0x0113), isTrue);
    }
    expect(usesXboxButtons('playstation', 0x045e, 0x028e), isFalse);
    expect(usesXboxButtons(null, 0x045e, 0x1234), isFalse);
  });

  test('on a Deck touching either pad leaves the cross and shoulders alone', () {
    const signed = (min: -32767, max: 32767, value: 0);
    const trigger = (min: 0, max: 32767, value: 0);
    final axes = {0: signed, 1: signed, 16: signed, 17: signed, 18: signed, 19: signed, 20: trigger, 21: trigger};
    final device = Evdev(1, driver: 'hid-steam', axis: (code) => axes[code]);
    expect(device.initial!.buttons, isEmpty);
    final events = <PadReading>[];
    for (var code = 16; code <= 19; code++) {
      _change(device, events.add, 3, code, 18000);
    }
    expect(events, isEmpty);
    _change(device, events.add, 1, 0x220, 1);
    _change(device, events.add, 1, 0x136, 1);
    _change(device, events.add, 1, 0x137, 1);
    expect(events.last.buttons, {PadButton.up, PadButton.l1, PadButton.r1});
    _change(device, events.add, 3, 21, 32767);
    expect(events.last.leftTrigger, 1);
    expect(events.last.rightTrigger, 0);
    _change(device, events.add, 3, 20, 32767);
    expect(events.last.rightTrigger, 1);
  });

  // ABS_RX/RY = 3/4, ABS_Z/RZ = 2/5, ABS_GAS/BRAKE = 9/10. The Switch has digital ZL and ZR.
  const signed = (min: -32768, max: 32767, value: 0);
  const unsigned = (min: 0, max: 65535, value: 32768);
  const byte = (min: 0, max: 255, value: 128);
  for (final (name, stick, rx, ry, left, right, high) in [
    ('Xbox Series USB', signed, 3, 4, 2, 5, 1023),
    ('Xbox Series Bluetooth', unsigned, 2, 5, 10, 9, 1023),
    ('Xbox with xpadneo', signed, 3, 4, 2, 5, 1023),
    ('DualShock 4', byte, 3, 4, 2, 5, 255),
    ('DualSense', byte, 3, 4, 2, 5, 255),
    ('Switch Pro', signed, 3, 4, 0x138, 0x139, 1),
    ('8BitDo Xbox One SN30 Pro Bluetooth', unsigned, 2, 5, 10, 9, 1023),
  ]) {
    test('only the triggers of $name go to the previous and next titles', () {
      final digital = high == 1;
      final range = (min: 0, max: high, value: 0);
      final axes = {0: stick, 1: stick, rx: stick, ry: stick, if (!digital) left: range, if (!digital) right: range};
      final device = Evdev(1, axis: (code) => axes[code]);
      final actions = <PadAction>[];
      final rules = Gamepads(
        now: () => Duration.zero,
        send: (key, change) {
          if (change == PadChange.down) actions.add(key);
        },
      );
      void read(PadReading report) => rules.read(report, PadUse.video);
      read(device.initial!);
      for (final value in [stick.min, stick.max, stick.value]) {
        _change(device, read, 3, rx, value);
        _change(device, read, 3, ry, value);
      }
      expect(actions, isEmpty);
      _change(device, read, digital ? 1 : 3, left, high);
      expect(actions, [PadAction.previous]);
      _change(device, read, digital ? 1 : 3, right, high);
      expect(actions, [PadAction.previous, PadAction.next]);
    });
  }

  test('a stick already tilted when the window returns can move again once centred', () {
    final device = Evdev(1, axis: (code) => code == 0 ? (min: -32768, max: 32767, value: -32768) : null);
    final sent = <PadAction>[];
    final pads = Gamepads(now: () => Duration.zero, send: (key, _) => sent.add(key));
    void read(PadReading reading) => pads.read(reading, PadUse.browsing);
    void tilt(int high) => device.add(
      ByteData.sublistView(
        _events([
          [3, 0, 0, 0, 0, high, 0, 0],
          _report,
        ]),
      ),
      read,
    );

    read(device.initial!);
    tilt(127);
    expect(sent, isEmpty);
    tilt(0);
    tilt(127);
    expect(sent, [PadAction.right]);
  });

  test('a report can straddle reads, and lost events release everything', () {
    final sent = <PadReading>[];
    final device = _describe(1, 0, 'xpad');
    device.add(ByteData.sublistView(_xbox, 0, 48), sent.add);
    expect(sent, isEmpty);
    device.add(ByteData.sublistView(_xbox, 48), sent.add);
    device.add(
      ByteData.sublistView(
        _events([
          [0, 0, 3, 0, 0, 0, 0, 0],
          [1, 0, 0x30, 1, 1, 0, 0, 0],
          _report,
          [1, 0, 0x20, 2, 1, 0, 0, 0],
          _report,
        ]),
      ),
      sent.add,
    );
    expect(sent, hasLength(4));
    expect(sent[2].isGone, isTrue);
    expect(sent.last.buttons, {PadButton.up});
    expect(sent.last.x, 0);
  });

  test('only controllers are opened, both at the start and when plugged in later', () async {
    final home = Directory.systemTemp.createTempSync('gamepads');
    addTearDown(() => home.deleteSync(recursive: true));
    final devices = Directory('${home.path}/input')..createSync();
    final inputs = '${home.path}/sys';
    void add(int id, String keys, Uint8List bytes) {
      File('$inputs/event$id/device/capabilities/key')
        ..createSync(recursive: true)
        ..writeAsStringSync(keys);
      final driver = id == 1 ? 'xpad' : 'playstation';
      Link('$inputs/event$id/device/device/driver').createSync('../../drivers/$driver', recursive: true);
      File('${devices.path}/event$id').writeAsBytesSync(bytes);
    }

    const gamepad = '7fff000000000000 0 0 0 0';
    add(0, 'ffff ffff ffff ffff', _xbox);
    add(1, gamepad, _xbox);
    final opened = <int>[];
    final events = StreamController<PadReading>();
    final stop = listenLinuxGamepads(
      events.add,
      devices: devices.path,
      inputs: inputs,
      describe: (id, fd, driver) {
        opened.add(id);
        return _describe(id, fd, driver);
      },
    );
    addTearDown(stop);
    final stream = StreamIterator(events.stream);
    addTearDown(stream.cancel);
    Future<PadReading> next() async {
      expect(await stream.moveNext(), isTrue);
      return stream.current;
    }

    expect((await next()).isInitial, isTrue);
    final first = await next();
    expect(first.id, 1);
    expect(first.buttons, {PadButton.south, PadButton.west, PadButton.left});
    expect(first.x, -1);
    expect(first.rightTrigger, 1);
    expect((await next()).buttons, {PadButton.west});
    expect((await next()).isGone, isTrue);

    add(2, '70000 0 0 0 0', _dualSense);
    add(3, gamepad, _dualSense);
    expect((await next()).isInitial, isTrue);
    final last = await next();
    expect(last.id, 3);
    expect(last.buttons, {PadButton.east, PadButton.west, PadButton.down});
    expect(last.y, -1);
    expect(last.x, closeTo(0, 0.01));
    expect(last.leftTrigger, 1);
    expect((await next()).isGone, isTrue);
    expect(opened, [1, 3]);
  });

  test('the worker hears a device change and stops listening on close', () async {
    final changes = StreamController<void>.broadcast();
    final reports = StreamIterator(readGamepads(_oneReading, changes: changes.stream));
    expect(await reports.moveNext(), isTrue);
    expect(reports.current.id, 1);
    changes.add(null);
    expect(await reports.moveNext(), isTrue);
    expect(reports.current.id, 2);
    await reports.cancel();
    expect(changes.hasListener, isFalse);
  });

  test('the reader can stop as soon as the window loses focus', () async {
    final event = await readGamepads(_oneReading).first;
    expect(event.buttons, {PadButton.south});
  });
}

void Function() _oneReading(void Function(PadReading) send, Stream<void> changes) {
  send(const PadReading(1, {PadButton.south}));
  final subscription = changes.listen((_) => send(const PadReading(2, {})));
  return () => unawaited(subscription.cancel());
}
