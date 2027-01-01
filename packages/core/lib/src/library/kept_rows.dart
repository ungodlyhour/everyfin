import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../background.dart';
import '../constants.dart';
import '../ports.dart';
import 'home.dart';
import 'shelf.dart';

/// What rows hold, by [Shelf.id]. Null for one of which only the place is known.
typedef RowItems = Map<String, List<BaseItemDto>?>;

final _encoder = JsonUtf8Encoder();
final _decoder = utf8.decoder.fuse(json.decoder);
final _lineEnd = utf8.encode('\n');

/// What stood on somebody's home screen last time, on this device, so that it is there while a slow server has yet to say
/// what belongs there now.
///
/// What is on TV is never kept. Of all else, the server says first what this person may still see.
class KeptRows {
  KeptRows({
    required JellyfinClient client,
    required SpareFiles files,
    required String accountId,
    required Profile profile,
    required Background background,
    required bool Function() isKnown,
    required Logger logger,
    Duration askAfter = keptRowsHope,
  }) : _askAfter = askAfter,
       _client = client,
       _files = files,
       _file = fileOf(accountId),
       _profile = profile,
       _background = background,
       _isKnown = isKnown,
       _logger = logger;

  /// How long it hopes that the server needs none of this, out of [keptRowsPatience].
  final Duration _askAfter;
  final JellyfinClient _client;
  final SpareFiles _files;
  final String _file;
  final Profile _profile;
  final Background _background;

  /// Whether the person is still on this device. If not, nothing of theirs may come back to it.
  final bool Function() _isKnown;
  final Logger _logger;

  /// What the file has.
  RowItems? _written;
  Future<void> _writing = Future.value();

  /// A recall in progress may have read the old file already. Fresh rows always come straight from Jellyfin.
  final _outOfRecall = <String>{};

  Shelves? _rows;

  /// What decides what this person sees, from before the rows were asked for.
  String? _limit;
  bool Function()? _isBusy;
  Timer? _timer;
  Timer? _patience;

  /// Whether nothing else needs the device, and this person is here.
  bool get _isFree => !(_isBusy?.call() ?? true);

  static String fileOf(String accountId) => 'home-${accountId.replaceAll('/', '-')}';

  /// For a server that takes long, so it has them only after [keptRowsPatience]. It gets them ready before that, and only
  /// if they are still [isNeeded] then. Null when they are not, or when there are none that may be shown.
  Future<RowsBefore?> recall({required bool Function() isNeeded}) async {
    await _wait(_askAfter);
    if (!isNeeded()) {
      return null;
    }

    final patience = _wait(keptRowsPatience - _askAfter);
    final before = await _recall();
    await patience;
    return before;
  }

  /// Goes on for as long as this person is here.
  Future<void> _wait(Duration time) {
    final end = Completer<void>();
    _patience = Timer(time, end.complete);
    return end.future;
  }

  /// Reads them, and asks the server meanwhile which of the titles may be shown.
  Future<RowsBefore?> _recall() async {
    final watch = Stopwatch()..start();
    final bytes = await _files.read(_file);
    final header = bytes == null ? null : _Header.read(bytes);
    if (header == null || header.ids.isEmpty) {
      return null;
    }

    final read = watch.elapsedMilliseconds;
    final answer = _findSeen(header);
    final unpackedRows = _written = await _unpack(bytes!, header);
    final unpacked = watch.elapsedMilliseconds;
    final seen = await answer;
    _logger.debug('Rows from last time in ms: read $read, unpacked $unpacked, allowed ${watch.elapsedMilliseconds}');
    return switch ((unpackedRows, seen)) {
      (final RowItems rows, final Set<String> seen) => RowsBefore._(header.limit, rows, seen, _outOfRecall),
      _ => null,
    };
  }

  Future<RowItems?> _unpack(Uint8List bytes, _Header header) =>
      _background.runHeavy(bytes.length, () => header.readRows(bytes));

  /// Which titles are there for this person. The server lists those from libraries that they do not see all the same, so
  /// that is up to [PolicyFacts.limit].
  Future<Set<String>?> _findSeen(_Header header) async {
    try {
      final answer = await _client.library.getItems(
        ids: header.ids,
        enableImages: false,
        enableUserData: false,
        enableTotalRecordCount: false,
      );
      return {for (final item in answer.items) item.id!};
    } on Exception catch (error) {
      _logger.debug('The rows from last time stay out: $error');
      return null;
    }
  }

  /// From now on writes down what is in the rows whenever that has changed, but not while the app [isBusy] with a video.
  void start({required bool Function() isBusy}) {
    _isBusy = isBusy;
    _plan();
  }

  void stop() {
    _isBusy = null;
    _timer?.cancel();
    _patience?.cancel();
  }

  /// These rows are about to load what this person sees.
  void follow(Shelves rows) {
    _limit ??= _profile.policy?.limit;
    if (_rows == null) {
      _rows = rows..revision.listen((_) => _plan());
    }
  }

  /// Waits until nothing has come for a while, because then the start is over.
  void _plan() {
    _timer?.cancel();
    if (_isBusy != null) {
      _timer = Timer(keptRowsDelay, () => unawaited(_keep()));
    }
  }

  Future<void> _keep() async {
    if (!_isFree) {
      return _plan();
    }

    final rows = _find();
    // With another limit than before, some of it may be from when this person could see more.
    if (rows == null || _isWritten(rows) || _limit == null || _limit != _profile.policy?.limit) {
      return;
    }

    _written = rows;
    final bytes = await _pack(rows, _limit!, isFree: () => _isFree);
    if (!identical(rows, _written)) {
      return;
    }

    if (bytes == null) {
      _written = null;
      return _plan();
    }

    await (_writing = _writing.then((_) => _write(bytes)));
  }

  Future<void> _write(Uint8List? bytes) async {
    if (bytes != null && _isKnown()) {
      await _files.write(_file, bytes);
    }
  }

  /// Change the saved rows before the app can close, even when some of today's rows have yet to answer.
  Future<void> takeOut(String id) {
    _outOfRecall.add(id);
    _written = null;
    return _writing = _writing.then((_) => _takeOut(id));
  }

  Future<void> _takeOut(String id) async {
    final bytes = await _files.read(_file);
    if (bytes != null) {
      await _write(await _background.runHeavy(bytes.length, () => _without(bytes, id)));
    }
  }

  static Future<Uint8List?> _without(Uint8List bytes, String id) async {
    final header = _Header.read(bytes);
    final rows = header?.readRows(bytes);
    if (rows == null || !_exclude(rows, {id})) {
      return null;
    }
    return _pack(rows, header!.limit);
  }

  static bool _exclude(RowItems rows, Set<String> removed) {
    var changed = false;
    for (final row in Home.watchingIds) {
      if (rows[row] case final List<BaseItemDto> items) {
        final left = items.where((item) => !removed.contains(item.id) && !removed.contains(item.seriesId)).toList();
        if (left.length != items.length) {
          rows[row] = left;
          changed = true;
        }
      }
    }
    return changed;
  }

  /// The first rows, with no more titles than one question can be about. Null while some may still get their answer.
  RowItems? _find() {
    final found = <String, List<BaseItemDto>?>{};
    final ids = <String?>{};
    for (final shelf in _rows?.all ?? const <Shelf>[]) {
      final items = shelf.items.value;
      final failure = shelf.failure.value;
      if (items == null || failure is ServerUnreachable) {
        return null;
      }

      if (failure == null && (items.isEmpty || _isLasting(shelf))) {
        ids.addAll(items.map((item) => item.id));
        if (ids.length > idsPerRequest) {
          break;
        }

        found[shelf.id] = items;
      } else if (failure == null && shelf.kind == ShelfKind.onNow) {
        found[shelf.id] = null;
      }
    }
    return found.isEmpty ? null : found;
  }

  /// Whether the same is in it the next time, unless something happens. A genre shows others each time.
  static bool _isLasting(Shelf shelf) => switch (shelf.kind) {
    ShelfKind.continueWatching ||
    ShelfKind.keepWatching ||
    ShelfKind.continueListening ||
    ShelfKind.continueReading ||
    ShelfKind.nextUp ||
    ShelfKind.latest => true,
    ShelfKind.pinned => !const {BaseItemKind.genre, BaseItemKind.musicGenre}.contains(shelf.subject?.type),
    _ => false,
  };

  /// A row that got the same answer as before still has the same list.
  bool _isWritten(RowItems rows) =>
      rows.length == _written?.length &&
      rows.entries.every((row) => _written!.containsKey(row.key) && identical(row.value, _written![row.key]));

  /// One title after the other, because the TV may have something to draw meanwhile. Null once it has a video to play.
  static Future<Uint8List?> _pack(RowItems rows, String limit, {bool Function()? isFree}) async {
    final header = _Header(
      limit: limit,
      rows: rows.map((id, items) => MapEntry(id, items == null ? null : [for (final item in items) item.id!])),
    );
    final packed = BytesBuilder()
      ..add(_encoder.convert(header.toJson()))
      ..add(_lineEnd);
    var separator = '[';
    for (final item in rows.values.nonNulls.expand((items) => items)) {
      packed
        ..add(utf8.encode(separator))
        ..add(_encoder.convert(item.json));
      separator = ',';
      if (isFree != null) {
        await Future<void>.delayed(Duration.zero);
        if (!isFree()) {
          return null;
        }
      }
    }
    packed.add(utf8.encode(separator == '[' ? '[]' : ']'));
    return packed.takeBytes();
  }
}

/// The rows from last time, until it is known who sees them.
class RowsBefore {
  const RowsBefore._(this._limit, this._rows, this._seen, this._outOfRecall);

  final String _limit;
  final RowItems _rows;
  final Set<String> _seen;
  final Set<String> _outOfRecall;

  /// What there still is of them for somebody with this [policy]. Null when that is nothing, or [policy] is another one
  /// than last time.
  RowItems? shownTo(UserPolicy? policy) {
    if (policy?.limit != _limit) {
      return null;
    }

    if (_outOfRecall.isNotEmpty) {
      KeptRows._exclude(_rows, _outOfRecall);
    }
    final shown = <String, List<BaseItemDto>?>{};
    for (final MapEntry(key: row, value: items) in _rows.entries) {
      final left = items == null || items.every((item) => _seen.contains(item.id))
          ? items
          : [...items.where((item) => _seen.contains(item.id))];
      // Where all have gone, something else may have come.
      if (left == items || left!.isNotEmpty) {
        shown[row] = left;
      }
    }
    return shown.values.any((items) => items?.isNotEmpty ?? false) ? shown : null;
  }
}

/// The first line of the file, which is all it takes to ask about the rest.
class _Header {
  const _Header({required this.limit, required this.rows, this.length = 0});

  final String limit;

  /// The titles in each row, by their IDs.
  final Map<String, List<String>?> rows;

  /// How many bytes it takes.
  final int length;

  List<String> get ids => [
    ...{for (final ids in rows.values) ...?ids},
  ];

  Map<String, Object?> toJson() => {'limit': limit, 'rows': rows};

  /// Null when it makes no sense.
  static _Header? read(Uint8List bytes) {
    final end = bytes.indexOf(_lineEnd.single);
    return switch (_decode(bytes, 0, end)) {
      {'limit': final String limit, 'rows': final Map<String, Object?> rows} when rows.values.every(_areIds) => _Header(
        limit: limit,
        rows: rows.map((row, ids) => MapEntry(row, (ids as List<Object?>?)?.cast())),
        length: end + 1,
      ),
      _ => null,
    };
  }

  static bool _areIds(Object? list) => list == null || list is List<Object?> && list.every((id) => id is String);

  static Object? _decode(Uint8List bytes, int start, int end) {
    try {
      return end < start ? null : _decoder.convert(Uint8List.sublistView(bytes, start, end));
    } on FormatException {
      return null;
    }
  }

  /// All that is behind it in the file. Null when that is something else than it says.
  RowItems? readRows(Uint8List bytes) {
    final items = _decode(bytes, length, bytes.length);
    final count = rows.values.nonNulls.fold(0, (sum, ids) => sum + ids.length);
    if (items is! List<Object?> || items.length != count || items.any((item) => item is! Map<String, Object?>)) {
      return null;
    }

    final next = items.cast<Map<String, Object?>>().iterator;
    return {
      for (final MapEntry(key: row, value: ids) in rows.entries)
        row: ids == null ? null : [for (final _ in ids) BaseItemDto((next..moveNext()).current)],
    };
  }
}
