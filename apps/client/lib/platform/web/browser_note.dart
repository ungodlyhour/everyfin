import 'package:core/core.dart';
import 'package:core/web.dart';

/// What the tabs of a browser tell each other. In the other store of a browser each of them would find for a moment what stood
/// there before, and nobody could keep the others from writing.
class BrowserNote implements SharedNote {
  /// It has a table of its own, because one with files loses all that is no file. For [name], see `nameOfStore`.
  BrowserNote({required String name}) : _table = BrowserTable('$name:shared');

  static const _key = 'channel_seats';

  final BrowserTable _table;

  @override
  Future<void> change(String Function(String? text) write) => _table.change(_key, write);
}
