import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

/// Files in the database that a browser has for the page. That is there over plain HTTP too, where its folders for files are not.
class BrowserFiles implements SpareFiles {
  /// For [name], see `nameOfStore`.
  BrowserFiles(this._logger, {required String name}) : _name = name;

  static const _files = 'files';

  final Logger _logger;
  final String _name;
  late final Future<web.IDBDatabase> _open = _openDatabase();

  Future<web.IDBDatabase> _openDatabase() async {
    final asked = web.window.indexedDB.open(_name, 1);
    asked.addEventListener(
      'upgradeneeded',
      ((web.Event _) => (asked.result! as web.IDBDatabase).createObjectStore(_files)).toJS,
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

  /// Null as well when the browser lets the page have none. Then everything comes from the server again.
  Future<JSAny?> _ask(web.IDBRequest Function(web.IDBObjectStore files) ask, {String mode = 'readonly'}) async {
    try {
      final files = (await _open).transaction(_files.toJS, mode).objectStore(_files);
      return await _answerOf(ask(files));
    } on Object catch (error) {
      _logger.debug('The browser keeps no files: $error');
      return null;
    }
  }

  @override
  Future<Uint8List?> read(String name) async =>
      (await _ask((files) => files.get(name.toJS)) as JSArrayBuffer?)?.toDart.asUint8List();

  @override
  Future<void> write(String name, Uint8List bytes) =>
      _ask((files) => files.put(Uint8List.fromList(bytes).buffer.toJS, name.toJS), mode: 'readwrite');

  @override
  Future<void> keepOnly(Set<String> names) async {
    final all = await _ask((files) => files.getAllKeys()) as JSArray<JSString>?;
    for (final name in all?.toDart ?? const <JSString>[]) {
      if (!names.contains(name.toDart)) {
        await _ask((files) => files.delete(name), mode: 'readwrite');
      }
    }
  }
}
