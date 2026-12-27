import 'package:flutter/services.dart';

import 'harness.dart';

const frame = Duration(milliseconds: 16);

/// Lets that much time pass, frame by frame.
Future<void> passFrames(TestContext ctx, Duration duration, {void Function()? onFrame}) async {
  for (var left = duration; left > Duration.zero; left -= frame) {
    await ctx.tester.pump(left < frame ? left : frame);
    onFrame?.call();
  }
}

/// Has a key down for as long as that, as on an Android TV: it repeats after 0.4 seconds, and then every 0.1. Letting go
/// of it is up to the caller.
Future<void> holdDown(TestContext ctx, LogicalKeyboardKey key, Duration duration, {void Function()? onFrame}) async {
  await ctx.tester.sendKeyDownEvent(key);
  var passed = Duration.zero;
  for (var next = const Duration(milliseconds: 400); next <= duration; next += const Duration(milliseconds: 100)) {
    await passFrames(ctx, next - passed, onFrame: onFrame);
    await ctx.tester.sendKeyRepeatEvent(key);
    passed = next;
  }
  await passFrames(ctx, duration - passed, onFrame: onFrame);
}
