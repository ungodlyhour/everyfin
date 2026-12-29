import 'dart:async';
import 'dart:ffi';
import 'dart:typed_data';

import '../../input/gamepad.dart';
import 'win32.dart';

final _xinput = DynamicLibrary.open('xinput1_4.dll');
final _state = _xinput.lookupFunction<Uint32 Function(Uint32, Pointer<Void>), int Function(int, Pointer<Void>)>(
  'XInputGetState',
);

/// XINPUT_STATE, including the packet number before XINPUT_GAMEPAD.
PadReading xinputReading(int id, ByteData state, {bool initial = false}) {
  const buttons = {
    0x0001: PadButton.up,
    0x0002: PadButton.down,
    0x0004: PadButton.left,
    0x0008: PadButton.right,
    0x0010: PadButton.start,
    0x0020: PadButton.view,
    0x0100: PadButton.l1,
    0x0200: PadButton.r1,
    0x1000: PadButton.south,
    0x2000: PadButton.east,
    0x4000: PadButton.west,
    0x8000: PadButton.north,
  };
  final pressed = state.getUint16(4, Endian.little);
  return PadReading(
    id,
    {
      for (final entry in buttons.entries)
        if (pressed & entry.key != 0) entry.value,
    },
    isInitial: initial,
    leftTrigger: state.getUint8(6) / 255,
    rightTrigger: state.getUint8(7) / 255,
    x: state.getInt16(8, Endian.little) / 32768,
    y: -state.getInt16(10, Endian.little) / 32768,
  );
}

ByteData? _query(int slot) => withMemory(16, (memory) {
  if (_state(slot, memory) != 0) return null;
  return ByteData.sublistView(Uint8List.fromList(memory.cast<Uint8>().asTypedList(16)));
});

/// XInput has four slots. Asking about an empty one is expensive.
void Function() listenWindowsGamepads(
  void Function(PadReading) send,
  Stream<void> changes, {
  ByteData? Function(int) query = _query,
}) {
  final packets = <int, int>{};
  Timer? poll;

  void read(Iterable<int> slots, {bool initial = false}) {
    for (final id in slots) {
      final state = query(id);
      if (state == null) {
        if (packets.remove(id) != null) {
          send(PadReading.gone(id));
        }
      } else {
        final packet = state.getUint32(0, Endian.little);
        if (packet != packets[id]) {
          packets[id] = packet;
          send(xinputReading(id, state, initial: initial));
        }
      }
    }
    if (packets.isEmpty) {
      poll?.cancel();
      poll = null;
    } else {
      poll ??= Timer.periodic(const Duration(milliseconds: 12), (_) => read(packets.keys.toList()));
    }
  }

  const slots = [0, 1, 2, 3];
  // The device tree can change a little before XInput has assigned a slot.
  const delays = [100, 200, 400, 800];
  Timer? retry;
  void look(int attempt) {
    retry?.cancel();
    read(slots.where((id) => !packets.containsKey(id)));
    if (packets.length < slots.length && attempt < delays.length) {
      retry = Timer(Duration(milliseconds: delays[attempt]), () => look(attempt + 1));
    }
  }

  final search = changes.listen((_) => look(0));
  read(slots, initial: true);
  return () {
    unawaited(search.cancel());
    retry?.cancel();
    poll?.cancel();
  };
}
