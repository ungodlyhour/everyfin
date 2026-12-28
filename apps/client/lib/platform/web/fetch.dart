import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:web/web.dart' as web;

import '../../constants.dart';
import '../platform.dart';

/// Has the browser fetch something, and gives up when nothing more of it comes for as long as [patience]. Throws
/// [ServerUnreachable].
Future<T> fetchInPage<T>(
  Uri uri, {
  required Duration patience,
  required Future<T> Function(web.Response response, void Function() onBytes) read,
  Map<String, String> headers = const {},
  String cache = 'default',
}) async {
  final ending = web.AbortController();
  Timer wait() => Timer(patience, () => ending.abort());
  var silence = wait();
  void hear() {
    silence.cancel();
    silence = wait();
  }

  try {
    final sent = web.Headers();
    headers.forEach((name, value) => sent.set(name, value));
    final response = await web.window
        .fetch('$uri'.toJS, web.RequestInit(headers: sent, cache: cache, signal: ending.signal))
        .toDart;
    hear();
    return await read(response, hear);
  } on Object catch (error) {
    if (error is ApiException || error is NetworkImageLoadException || error is FileTooLarge) {
      rethrow;
    }

    throw ServerUnreachable(ending.signal.aborted ? 'No answer in time' : '$error');
  } finally {
    silence.cancel();
  }
}

/// Has [read] take the body as it comes. Nothing more of it does once that throws.
Future<void> readParts(web.Response response, void Function(JSUint8Array part) read) async {
  final reader = response.body?.getReader() as web.ReadableStreamDefaultReader?;
  while (reader != null) {
    final next = await reader.read().toDart;
    if (next.done) {
      return;
    }

    try {
      read(next.value! as JSUint8Array);
    } on Object {
      await reader.cancel().toDart;
      rethrow;
    }
  }
}

Future<Uint8List> _readAll(web.Response response) async => (await response.arrayBuffer().toDart).toDart.asUint8List();

/// Pictures by way of the browser, which keeps them as long as the server says and there is room.
class BrowserPictures implements PictureStore {
  BrowserPictures({required this.addressesOf, this.patience = pictureLimit});

  final KnownAddresses? Function(String serverId) addressesOf;
  final Duration patience;

  /// Those that somebody has changed. The browser asks for each of them anew once.
  final _dropped = <String>{};

  @override
  Future<Uint8List> load(
    Uri uri, {
    required String serverId,
    String? authorization,
    bool isOutside = false,
    bool isKept = true,
  }) {
    Future<Uint8List> ask(Uri uri) => _load(uri, authorization: authorization, isKept: isKept);
    return (isOutside ? null : addressesOf(serverId))?.fetch(uri, ask) ?? ask(uri);
  }

  Future<Uint8List> _load(Uri uri, {required String? authorization, required bool isKept}) => fetchInPage(
    uri,
    patience: patience,
    headers: {'Authorization': ?authorization},
    cache: switch (isKept) {
      false => 'no-store',
      true when _dropped.remove(_nameOf(uri)) => 'reload',
      true => 'default',
    },
    read: (response, _) async {
      if (response.status == 200) {
        return _readAll(response);
      }

      throw ApiException.fromStatus(response.status, uri.path) is ServerUnreachable
          ? ServerUnreachable('${response.status} for a picture')
          : NetworkImageLoadException(statusCode: response.status, uri: uri);
    },
  );

  /// The same at every address of the server.
  static String _nameOf(Uri uri) => '${uri.path}?${uri.query}';

  /// Nobody knows whether the browser has it.
  @override
  Future<bool> drop(Uri uri, {required String serverId}) async => _dropped.add(_nameOf(uri));

  /// They stay in the browser, which lets no page take single ones out. Another page cannot get at them there.
  @override
  Future<void> removeServer(String serverId) async {}
}

/// Parts of files by way of the browser.
class BrowserFileReader implements FileReader {
  BrowserFileReader({this.patience = const Duration(seconds: 20)});

  final Duration patience;

  /// How long the files are whose parts do not say so.
  final _lengths = <Uri, int>{};

  @override
  bool isHere(Uri uri) => false;

  @override
  Future<FilePart> read(
    Uri uri, {
    required String authorization,
    required int start,
    required int end,
    int wholeLimit = wholeFileLimit,
  }) async {
    Future<T> ask<T>(
      Future<T> Function(web.Response response, void Function() onBytes) read, {
      Map<String, String> more = const {},
    }) => fetchInPage(
      uri,
      patience: patience,
      // Parts of a file would only fill the room that the browser has for pictures.
      cache: 'no-store',
      headers: {'Authorization': authorization, ...more},
      read: read,
    );

    Future<FilePart> readWhole(web.Response response, void Function() onBytes) async {
      final bytes = await _collect(response, limit: wholeLimit, onBytes: onBytes);
      return FilePart(bytes: bytes, start: 0, total: bytes.length);
    }

    final (:bytes, :part) = await ask(more: {'Range': 'bytes=$start-${end - 1}'}, (response, onBytes) async {
      switch (response.status) {
        case 206:
          final bytes = await _collect(response, limit: end - start, onBytes: onBytes);
          final range = _range.firstMatch(response.headers.get('Content-Range') ?? '');
          return (
            bytes: bytes,
            part: range == null
                ? null
                : FilePart(bytes: bytes, start: int.parse(range[1]!), total: int.parse(range[2]!)),
          );
        case 200:
          return (bytes: null, part: await readWhole(response, onBytes));
        case 416 when start == 0:
          return (bytes: null, part: FilePart(bytes: Uint8List(0), start: 0, total: 0));
        case final int status:
          throw ApiException.fromStatus(status, uri.path);
      }
    });
    if (part != null) {
      return part;
    }

    // A server at another address has to allow that the page sees which part it is. The length of a whole file it always sees,
    // unless the server does not know that itself.
    if (_lengths[uri] case final int total when start > 0) {
      return FilePart(bytes: bytes!, start: start, total: total);
    }

    return ask((response, onBytes) async {
      if (response.status != 200) {
        throw ApiException.fromStatus(response.status, uri.path);
      }

      final total = int.tryParse(response.headers.get('Content-Length') ?? '');
      if (total == null) {
        return readWhole(response, onBytes);
      }

      await response.body?.cancel().toDart;
      _lengths[uri] = total;
      return FilePart(bytes: bytes!, start: start, total: total);
    });
  }

  static final _range = RegExp(r'^bytes (\d+)-\d+/(\d+)$');

  static Future<Uint8List> _collect(
    web.Response response, {
    required int limit,
    required void Function() onBytes,
  }) async {
    final bytes = BytesBuilder(copy: false);
    await readParts(response, (part) {
      onBytes();
      bytes.add(part.toDart);
      if (bytes.length > limit) {
        throw const FileTooLarge();
      }
    });
    return bytes.takeBytes();
  }
}
