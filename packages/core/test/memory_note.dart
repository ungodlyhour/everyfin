import 'package:core/core.dart';

/// Like a real one it takes a moment, during which others can want to write as well.
class MemoryNote implements SharedNote {
  String? text;

  @override
  Future<void> change(String Function(String? text) write) async {
    await Future<void>.delayed(Duration.zero);
    text = write(text);
  }
}
