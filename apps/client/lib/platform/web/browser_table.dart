import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// The one table of a database that a browser has for the page. That is there over plain HTTP too, where its folders for files
/// and its locks are not.
class BrowserTable {
  BrowserTable(this._name);

  static const _table = 'files';

  final String _name;
  late final Future<web.IDBDatabase> _open = _openDatabase();

  Future<web.IDBDatabase> _openDatabase() async {
    final asked = web.window.indexedDB.open(_name, 1);
    asked.addEventListener(
      'upgradeneeded',
      ((web.Event _) => (asked.result! as web.IDBDatabase).createObjectStore(_table)).toJS,
    );
    return await _answerOf(asked) as web.IDBDatabase;
  }

  static Future<JSAny?> _answerOf(web.IDBRequest asked) {
    final answer = Completer<JSAny?>();
    asked
      ..addEventListener('success', ((web.Event _) => answer.complete(asked.result)).toJS)
      ..addEventListener('error', ((web.Event _) => answer.completeError(StateError('${asked.error}'))).toJS);
    return answer.future;
  }

  /// Throws when the browser lets the page have none, or has no room.
  Future<JSAny?> ask(web.IDBRequest Function(web.IDBObjectStore rows) ask, {String mode = 'readonly'}) async =>
      _answerOf(ask((await _open).transaction(_table.toJS, mode).objectStore(_table)));
}
