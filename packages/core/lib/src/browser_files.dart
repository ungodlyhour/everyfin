import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'browser_table.dart';
import 'ports.dart';

/// Files in a database of the browser.
class BrowserFiles implements SpareFiles {
  /// The [name] sets them apart from what other pages keep at the same address.
  BrowserFiles(this._logger, {required String name}) : _table = BrowserTable(name);

  final Logger _logger;
  final BrowserTable _table;

  /// Null as well when the browser lets the page have none. Then everything comes from the server again.
  Future<JSAny?> _ask(web.IDBRequest Function(web.IDBObjectStore files) ask, {String mode = 'readonly'}) async {
    try {
      return await _table.ask(ask, mode: mode);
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
