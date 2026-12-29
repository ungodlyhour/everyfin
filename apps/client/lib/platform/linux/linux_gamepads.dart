import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import '../../input/gamepad.dart';
import '../shared/c_library.dart';
import 'evdev.dart';

final _open = cLibrary.lookupFunction<Int Function(Pointer<Uint8>, Int), int Function(Pointer<Uint8>, int)>('open');
final _close = cLibrary.lookupFunction<Int Function(Int), int Function(int)>('close');
final _read = cLibrary.lookupFunction<Long Function(Int, Pointer<Uint8>, Size), int Function(int, Pointer<Uint8>, int)>(
  'read',
);
final _ioctl = cLibrary
    .lookupFunction<Int Function(Int, UnsignedLong, Pointer<Uint8>), int Function(int, int, Pointer<Uint8>)>('ioctl');
final _poll = cLibrary
    .lookupFunction<Int Function(Pointer<Uint8>, UnsignedLong, Int), int Function(Pointer<Uint8>, int, int)>('poll');

/// Ask again on the opened node in case its number has been reused. Nothing is read before that.
Evdev? _describe(int id, int fd, String? driver) => withBytes(64, (bytes) {
  // EVIOCGBIT(EV_KEY, 64), EVIOCGID and EVIOCGABS from linux/input.h.
  final data = ByteData.sublistView(bytes.asTypedList(64));
  if (_ioctl(fd, 0x80404521, bytes) < 40 ||
      !hasPadButtons(data.getUint64(0, Endian.host), data.getUint64(32, Endian.host))) {
    return null;
  }
  final hasId = driver == null && _ioctl(fd, 0x80084502, bytes) == 0;
  return Evdev(
    id,
    driver: driver,
    vendor: hasId ? data.getUint16(2, Endian.host) : 0,
    product: hasId ? data.getUint16(4, Endian.host) : 0,
    axis: (code) {
      if (_ioctl(fd, 0x80184540 + code, bytes) != 0) return null;
      return (
        value: data.getInt32(0, Endian.host),
        min: data.getInt32(4, Endian.host),
        max: data.getInt32(8, Endian.host),
      );
    },
  );
});

/// Runs off the drawing thread. With no controller, only inotify is left, waiting for a new device.
void Function() listenLinuxGamepads(
  void Function(PadReading) send, {
  String devices = '/dev/input',
  String inputs = '/sys/class/input',
  Evdev? Function(int id, int fd, String? driver) describe = _describe,
}) {
  final directory = Directory(devices);
  final opened = <String, ({int fd, Evdev pad})>{};
  Timer? timer;

  void remove(String path) {
    final device = opened.remove(path);
    if (device != null) {
      _close(device.fd);
      send(PadReading.gone(device.pad.id));
    }
    if (opened.isEmpty) {
      timer?.cancel();
      timer = null;
    }
  }

  void read(Timer _) {
    const size = 24 * 64;
    // One pollfd per controller, then room for the events of one of them.
    final paths = opened.keys.toList();
    final offset = paths.length * 8;
    withBytes(offset + size, (memory) {
      final poll = ByteData.sublistView(memory.asTypedList(offset));
      for (final (index, path) in paths.indexed) {
        poll.setInt32(index * 8, opened[path]!.fd, Endian.host);
        poll.setInt16(index * 8 + 4, 1, Endian.host); // POLLIN
      }
      if (_poll(memory, paths.length, 0) <= 0) {
        return;
      }
      final bytes = memory + offset;
      for (final (index, path) in paths.indexed) {
        final ready = poll.getInt16(index * 8 + 6, Endian.host);
        if (ready == 0) {
          continue;
        }
        final device = opened[path]!;
        final length = ready == 1 ? _read(device.fd, bytes, size) : 0;
        if (length > 0) {
          device.pad.add(ByteData.sublistView(bytes.asTypedList(length)), send);
        } else {
          remove(path);
        }
      }
    });
  }

  void add(String path) {
    final name = path.split('/').last;
    if (opened.containsKey(path) || !RegExp(r'^event[0-9]+$').hasMatch(name)) {
      return;
    }
    try {
      if (!hasGamepad(File('$inputs/$name/device/capabilities/key').readAsStringSync())) {
        return;
      }
    } on FileSystemException {
      // Without sysfs only the question on the device itself remains.
    }
    const flags = 0x80000 | 0x20000 | 0x800; // O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK, read only.
    final fd = withText(path, (text) => _open(text, flags));
    if (fd < 0) {
      return;
    }
    String? driver;
    try {
      driver = Link('$inputs/$name/device/device/driver').targetSync().split('/').last;
    } on FileSystemException {
      // Virtual controllers have no driver link.
    }
    final pad = describe(int.parse(name.substring(5)), fd, driver);
    if (pad == null) {
      _close(fd);
      return;
    }
    opened[path] = (fd: fd, pad: pad);
    if (pad.initial case final PadReading initial) send(initial);
    timer ??= Timer.periodic(const Duration(milliseconds: 12), read);
  }

  // The desktop may grant access after the device first appeared.
  final watch = directory.watch().listen((event) {
    if (event is FileSystemDeleteEvent || event is FileSystemMoveEvent) {
      remove(event.path);
      if (event is FileSystemMoveEvent && event.destination != null) {
        add(event.destination!);
      }
    } else {
      add(event.path);
    }
  }, onError: (Object _) {});
  try {
    for (final entry in directory.listSync(followLinks: false)) {
      add(entry.path);
    }
  } on FileSystemException {
    // Some desktops give the app no access to input devices.
  }

  return () {
    unawaited(watch.cancel());
    timer?.cancel();
    for (final device in opened.values) {
      _close(device.fd);
    }
  };
}
