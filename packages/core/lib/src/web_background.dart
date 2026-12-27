import 'dart:async';

import 'ports.dart';

/// Does all of it in the page, because no other place in a browser takes work as Dart has it.
class PageBackground implements Background {
  const PageBackground();

  @override
  Future<T> run<T>(FutureOr<T> Function() work) async => work();
}
