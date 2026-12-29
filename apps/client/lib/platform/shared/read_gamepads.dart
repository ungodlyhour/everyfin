import 'dart:async';
import 'dart:isolate';

import '../../input/gamepad.dart';

typedef _Start = void Function() Function(void Function(PadReading) send, Stream<void> changes);

/// Asking a driver, even whether a device is there, can take a while.
Stream<PadReading> readGamepads(_Start start, {Stream<void>? changes}) async* {
  final readings = ReceivePort();
  final ready = ReceivePort();
  final port = ready.cast<SendPort>().first;
  // An arrival while the driver is making its first scan must also get through.
  final subscription = changes?.listen((_) async => (await port).send(true));
  await Isolate.spawn(_listen, (start, readings.sendPort, ready.sendPort));
  final stop = await port;
  try {
    yield* readings.cast<PadReading>();
  } finally {
    await subscription?.cancel();
    stop.send(null);
    readings.close();
  }
}

Future<void> _listen((_Start, SendPort, SendPort) request) async {
  final (start, readings, ready) = request;
  final stop = ReceivePort();
  ready.send(stop.sendPort);
  final changes = StreamController<void>();
  final close = start(readings.send, changes.stream);
  await for (final message in stop) {
    if (message == null) break;
    changes.add(null);
  }
  close();
  unawaited(changes.close());
}
