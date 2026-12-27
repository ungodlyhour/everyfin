import 'dart:async';
import 'dart:isolate';

import 'ports.dart';

class IsolateBackground implements Background {
  const IsolateBackground();

  @override
  Future<T> run<T>(FutureOr<T> Function() work) => Isolate.run(work);
}
