import 'dart:developer';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../platform.dart';

/// Hears from `FirstSight.kt` that nothing comes on the screen for somebody who came back. The app is about to end then, and
/// to be opened once more. To everything here that is a device that falls asleep: what is on has to be put away first. It
/// wakes up when the app goes on after all, because somebody has left meanwhile or the picture has come.
class AndroidSight implements SleepWatch {
  AndroidSight() {
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'explain':
          return _explain();
        case 'putAway':
          await [for (final (:onSleep, onWake: _) in _listeners) onSleep()].wait;
        case 'goOn':
          for (final (onSleep: _, :onWake) in _listeners) {
            onWake();
          }
      }
      return null;
    });
  }

  static const channel = MethodChannel('client/sight');

  final _listeners = <({Future<void> Function() onSleep, void Function() onWake})>{};

  @override
  void Function() listen({required Future<void> Function() onSleep, required void Function() onWake}) {
    final listener = (onSleep: onSleep, onWake: onWake);
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  /// Whether a picture is asked for, and when one was last begun.
  static String _explain() {
    final SchedulerBinding(:lifecycleState, :framesEnabled, :hasScheduledFrame, :currentSystemFrameTimeStamp) =
        SchedulerBinding.instance;
    final sinceLast = Duration(microseconds: Timeline.now) - currentSystemFrameTimeStamp;
    return '${lifecycleState?.name}, ${framesEnabled ? 'may' : 'may not'} draw, '
        '${hasScheduledFrame ? 'has asked' : 'has not asked'}, last ${sinceLast.inMilliseconds} ms ago';
  }
}
