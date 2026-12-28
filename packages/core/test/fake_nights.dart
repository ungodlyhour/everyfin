import 'package:jellyfin_api/jellyfin_api.dart';

import 'adapters.dart';
import 'fake_folder.dart';

/// Our plugin on a server, as far as it makes films while nobody watches. It answers as its README.md says, and what it
/// has made is among the files of the [source].
class FakeNights {
  FakeNights(this.source);

  static const root = '/everyfin/api/downloads/1';

  /// What an app is told that asks what the plugin can do, for the key under which it keeps that.
  static final about = readFile('../../plugin/examples/about/with-downloads.json');

  final FakeSource source;

  /// Whether an administrator has turned it on.
  bool isOn = true;

  /// By their IDs, in the order in which they came.
  final orders = <String, Map<String, Object?>>{};

  /// What it says to somebody who orders something, instead of taking it.
  String? refusal;

  /// When it says that things are ready.
  var readyAt = DateTime.utc(2026, 1, 1, 4, 10);

  /// How many it takes from somebody.
  int most = 500;

  /// It takes the next order, and nobody hears that.
  bool isUnheard = false;

  /// The line breaks whenever somebody says that they need something no more.
  bool isDeaf = false;
  int _count = 0;
  int _madeCount = 0;

  /// `METHOD /path` of all that it was asked, without the first part that is always the same.
  final asked = <String>[];

  List<Map<String, Object?>> get wishes => [for (final order in orders.values) order['wish']! as Map<String, Object?>];

  /// What somebody wanted to hear about before they ordered anything.
  final foretold = <Map<String, Object?>>[];

  Iterable<Map<String, Object?>> _of(String token) => orders.values.where((order) => order['by'] == token);

  /// Nothing else is ever about to be ready.
  void say(String id, String state) =>
      orders[id]!.addAll({'state': state, if (state != 'waiting' && state != 'making') 'readyAt': null});

  /// The film is there, with so many [bytes]. Each time that is another one.
  void make(String id, int bytes, {int seed = 7}) {
    final (path, edition) = ('$root/orders/$id/file', 'made${++_madeCount}');
    orders[id]!.addAll({'state': 'made', 'size': bytes, 'progress': 100, 'readyAt': null, 'edition': edition});
    source.files[path] = bytesOf(bytes, seed: seed);
    source.editions[path] = edition;
  }

  void makeAll(int bytes) => orders.keys.toList().forEach((id) => make(id, bytes));

  ApiResponse answer(ApiRequest request, String token) {
    final ApiRequest(:method, :uri, :body) = request;
    final path = uri.path.replaceFirst(root, '');
    asked.add('$method $path');
    if (!isOn) {
      return const ApiResponse(404, {'state': 'off'});
    }

    return switch ((method, path)) {
      ('GET', '/orders') => _list(token),
      ('POST', '/orders') => _take(body! as Map<String, Object?>, token),
      ('POST', '/forecast') => _foretell(body! as Map<String, Object?>),
      ('DELETE', final path) => _drop(path.split('/').last, token),
      _ => const ApiResponse(404),
    };
  }

  ApiResponse _foretell(Map<String, Object?> wish) {
    foretold.add(wish);
    return _refuse(refusal) ?? ApiResponse(200, _describe(wish));
  }

  ApiResponse _list(String token) => ApiResponse(200, {
    'orders': [
      for (final order in _of(token)) {...order}..removeWhere((key, _) => key == 'by' || key == 'wish'),
    ],
  });

  static ApiResponse? _refuse(String? state) => switch (state) {
    null => null,
    'impossible' => ApiResponse(400, {'state': state}),
    _ => ApiResponse(403, {'state': state}),
  };

  ApiResponse _take(Map<String, Object?> wish, String token) {
    final known = _of(token).where((order) => '${order['wish']}' == '$wish' && order['state'] != 'changed').firstOrNull;
    final refused = _refuse(known == null && _of(token).length >= most ? 'too_many' : refusal);
    if (refused != null) {
      return refused;
    }

    final id = known?['id'] as String? ?? 'order${++_count}';
    if (known == null || known['state'] == 'failed') {
      orders[id] = {..._describe(wish), 'id': id, 'by': token, 'wish': wish};
    }
    if (isUnheard) {
      isUnheard = false;
      throw const ServerUnreachable('cut');
    }

    return ApiResponse(200, {...orders[id]!}..removeWhere((key, _) => key == 'by' || key == 'wish'));
  }

  ApiResponse _drop(String id, String token) {
    if (isDeaf) {
      throw const ServerUnreachable('cut');
    }

    if (orders[id]?['by'] == token) {
      orders.remove(id);
      source.files.remove('$root/orders/$id/file');
    }
    return _list(token);
  }

  Map<String, Object?> _describe(Map<String, Object?> wish) => {
    'source': wish['source'],
    'codec': wish['codec'],
    'width': wish['width'] ?? 1920,
    'height': wish['height'] ?? 1080,
    'bitrate': wish['bitrate'],
    'size': 5000,
    'state': 'waiting',
    'progress': 0,
    'readyAt': readyAt.toIso8601String(),
  };
}
