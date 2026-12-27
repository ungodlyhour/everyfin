import 'dart:async';

import 'ports.dart';

/// Above this size, work on the UI thread would drop frames on a TV. Below it, starting an isolate takes longer.
const _backgroundBytes = 32 * 1024;

extension HeavyWork on Background {
  /// Does [work] elsewhere when it has a lot to go through. [work] may hold only plain data.
  Future<T> runHeavy<T>(int bytes, FutureOr<T> Function() work) async => bytes < _backgroundBytes ? work() : run(work);
}

/// For where nothing can be done elsewhere.
class WorkInPlace implements Background {
  const WorkInPlace();

  @override
  Future<T> run<T>(FutureOr<T> Function() work) async => work();
}
