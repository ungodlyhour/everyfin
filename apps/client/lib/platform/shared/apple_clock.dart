import 'dart:ffi';

import 'c_library.dart';
import 'posix_clock.dart';

class AppleClock extends PosixClock {
  AppleClock() : super(sinceBoot: _monotonicRaw);

  /// `CLOCK_MONOTONIC_RAW`, which also counts the time that a Mac, an iPhone or an iPad sleeps.
  static const _monotonicRaw = 4;

  static const _name = 'kern.bootsessionuuid';

  /// It is a UUID as text.
  static const _room = 64;
  static final _ask = cLibrary
      .lookupFunction<
        Int Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Size>, Pointer<Void>, Size),
        int Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Size>, Pointer<Void>, int)
      >('sysctlbyname');

  /// Null where the system tells it to nobody.
  @override
  late final String? start = withText(
    _name,
    (name) => withBytes(_room + sizeOf<Size>(), (memory) {
      final size = (memory + _room).cast<Size>()..value = _room;
      return _ask(name, memory, size, nullptr, 0) == 0 && size.value > 1 ? readText(memory) : null;
    }),
  );
}
