import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../playback/night_wish.dart';
import '../playback/stream_facts.dart';
import '../plugin/plugin_answer.dart';
import '../ports.dart';
import '../same_json.dart';

/// How it stands with a film that the server makes while nobody watches, by the word of our plugin there.
enum NightState {
  /// The server has not heard of it yet.
  untold(''),
  waiting('waiting'),
  making('making'),
  made('made'),

  /// Not enough on the server. It goes on by itself.
  noRoom('no_room'),

  /// Twice.
  failed('failed'),

  /// The file is another one than when it was ordered.
  changed('changed'),

  /// The title is not there, or not for this person.
  gone('gone'),

  /// They lack a right for it.
  notForYou('not_for_you'),

  /// The server does not make that of the file.
  impossible('impossible'),

  /// This person has as many orders as they may.
  tooMany('too_many');

  const NightState(this.word);

  final String word;

  /// Whether nothing comes of it by itself.
  bool get isStuck => switch (this) {
    failed || gone || notForYou || impossible || tooMany => true,
    untold || waiting || making || made || noRoom || changed => false,
  };

  /// Whether the server could still make it while it is loaded. The rights for that are the same.
  bool get hasWayOut => this != gone && this != notForYou;
}

/// What the server has said about one of them.
class NightOrder {
  const NightOrder(this.json);

  static const untold = NightOrder({});

  final Map<String, Object?> json;

  /// Null for one that the server has not taken.
  String? get id => json['id'] as String?;

  /// A word of a later time than this app is no reason to give up.
  NightState get state => switch (json['state']) {
    null => NightState.untold,
    final word => NightState.values.where((state) => state.word == word).firstOrNull ?? NightState.waiting,
  };

  /// How much of it is made, in percent.
  int get progress => json['progress'] as int? ?? 0;

  /// When it is about ready. Null while nobody can say.
  DateTime? get readyAt => switch (json['readyAt']) {
    final String time => DateTime.tryParse(time),
    _ => null,
  };

  /// How many bytes it has. That is a guess until it is made.
  int? get size => json['size'] as int?;

  /// Which one it is of all that were made for this order: what the server has lost it makes anew. Null until it is made.
  String? get edition => json['edition'] as String?;

  /// Everything about it that is another once there is another file to load.
  (String?, NightState, int?, String?) get file => (id, state, state == NightState.made ? size : null, edition);

  /// What comes of it.
  StreamFacts get facts => StreamFacts(
    codec: json['codec'] as String?,
    width: json['width'] as int?,
    height: json['height'] as int?,
    bitrate: json['bitrate'] as int?,
  );
}

/// The server makes nothing while nobody watches: that is off by now, or our plugin is gone.
class NightsOver implements Exception {
  const NightsOver();
}

/// The codecs in which a server makes films for somebody while nobody watches, by what our plugin has told them. Empty
/// where it does not.
Set<String> readNightCodecs(PluginAnswer? answer) => switch (answer?.offer(PluginFeature.downloads)?.values) {
  // An administrator hears that it is on also when it is not for them.
  {'state': 'on', 'codecs': final List<Object?> codecs} => {...codecs.whereType<String>()},
  _ => const {},
};

/// The films that the server is to make for one person on this device while nobody watches, by the names of their files here.
class NightOrders {
  NightOrders({
    required KeyValueStore store,
    required String accountId,
    required bool Function() isKnown,
    required JellyfinClient? Function() newClient,
  }) : _store = store,
       _key = '$accountId/night_orders',
       _isKnown = isKnown,
       _newClient = newClient;

  static const _address = '/everyfin/api/downloads/1';

  final KeyValueStore _store;
  final String _key;

  /// Whether the person is still on this device. If not, nothing of theirs may come back to it.
  final bool Function() _isKnown;
  final JellyfinClient? Function() _newClient;
  late var _orders = _recall();

  /// All that the server has from this device by its last word, wanted or not.
  var _there = const <String>{};

  /// Where the film is once it is made. The server hands out no other one there that it has made meanwhile.
  static Uri locate(JellyfinClient client, NightOrder order) =>
      client.resolve('$_address/orders/${order.id}/file', {'edition': order.edition});

  bool get isEmpty => _orders.isEmpty;

  /// Null for a file of which the server is to hear nothing.
  NightOrder? operator [](String name) => _orders[name];

  /// Whether the server is to hear that something else is [wanted] by now.
  bool isDue(Set<String> wanted) => wanted.length != _orders.length || !_orders.keys.every(wanted.contains);

  /// Asks how it stands with all of them. Throws [NightsOver] and [ApiException].
  Future<void> hear() async {
    final all = switch (await _ask('GET', '/orders')) {
      {'orders': final List<Object?> all} => {
        for (final json in all.whereType<Map<String, Object?>>())
          if (json['id'] case final String id) id: NightOrder(json),
      },
      _ => throw const FormatException('No list of orders'),
    };
    _there = {...all.keys};
    // One that nobody has fetched for two weeks is forgotten there, and is ordered anew.
    await _write({
      for (final MapEntry(key: name, value: order) in _orders.entries)
        name: order.id == null ? order : all[order.id] ?? NightOrder.untold,
    });
  }

  /// Has the server make what is [wanted], and forget all else. What it did not take before it is asked for only [again]
  /// when somebody may have changed something. Throws as [hear] does.
  Future<void> order(Map<String, NightWish> wanted, {bool again = false}) async {
    // What nobody wants any more is known here until the server has forgotten it, in case the line breaks before that.
    await _write({..._orders, for (final name in wanted.keys) name: _orders[name] ?? NightOrder.untold});
    final asked = [
      for (final name in wanted.keys)
        if (_isToTell(_orders[name]!, again: again)) name,
    ];
    // One after the other, because that is how it makes them.
    for (final name in asked) {
      final order = await _tell('/orders', wanted[name]!);
      await _write({..._orders, name: order});
      _there = {..._there, ?order.id};
      if (order.state == NightState.tooMany) {
        break;
      }
    }
    final all = {..._there, for (final order in _orders.values) ?order.id};
    final ids = {for (final name in wanted.keys) ?_orders[name]?.id};
    for (final id in all.difference(ids)) {
      await _ask('DELETE', '/orders/$id');
      _there = {..._there}..remove(id);
    }
    await _write({for (final name in wanted.keys) name: ?_orders[name]});
  }

  /// Has the server forget all of them, those as well that it took without anybody hearing of it. Throws as [hear] does.
  Future<void> takeBack() async {
    if (_orders.values.any((order) => order.state == NightState.untold)) {
      await hear();
    }
    await order(const {});
  }

  static bool _isToTell(NightOrder order, {required bool again}) => switch (order) {
    NightOrder(state: NightState.untold || NightState.changed) => true,
    NightOrder(:final id) => id == null && again,
  };

  /// What would come of a [wish] that nobody has yet, and when. Throws as [hear] does.
  Future<NightOrder> foretell(NightWish wish) => _tell('/forecast', wish);

  /// Has those that came to nothing told once more, so that the server tries them again.
  Future<void> forgetState(Set<String> names) => _write({
    for (final MapEntry(key: name, value: order) in _orders.entries)
      name: names.contains(name) ? NightOrder.untold : order,
  });

  /// The server has forgotten them all.
  Future<void> clear() {
    _there = const {};
    return _write(const {});
  }

  Future<NightOrder> _tell(String path, NightWish wish) async {
    try {
      return switch (await _ask('POST', path, body: wish.toJson())) {
        final Map<String, Object?> json => NightOrder(json),
        _ => throw const FormatException('No order'),
      };
    } on RequestRejected catch (error) {
      return switch (error) {
        RequestRejected(said: {'state': final String state}) => NightOrder({'state': state}),
        // It does not even understand that.
        RequestRejected(statusCode: 400) => NightOrder({'state': NightState.impossible.word}),
        _ => throw error,
      };
    }
  }

  Future<Object?> _ask(String method, String path, {Object? body}) async {
    final client = _newClient() ?? (throw const ServerUnreachable('Nobody is signed in', wasHeard: false));
    try {
      return await _send(client, () => client.send(method, '$_address$path', body: body));
    } on RequestRejected catch (error) {
      throw switch (error.statusCode) {
        404 => const NightsOver(),
        // The feature fails, which may pass.
        424 => const ServerUnreachable('Our plugin failed there'),
        _ => error,
      };
    }
  }

  /// Some proxies say 404 as well, while the server behind them starts. So a bare one counts only when it comes again after
  /// the server has said something else.
  static Future<Object?> _send(JellyfinClient client, Future<Object?> Function() ask) async {
    try {
      return await ask();
    } on RequestRejected catch (error) {
      if (error case RequestRejected(statusCode: != 404) || RequestRejected(said: _?)) {
        rethrow;
      }
    }

    try {
      await client.user.getCurrentUser();
    } on RequestRejected {
      throw const ServerUnreachable('Nobody there knows anything');
    }
    return ask();
  }

  Map<String, NightOrder> _recall() {
    try {
      return switch (jsonDecode(_store.read(_key) ?? '{}')) {
        final Map<String, Object?> orders => {
          for (final MapEntry(key: name, value: json) in orders.entries)
            if (json is Map<String, Object?>) name: NightOrder(json),
        },
        _ => {},
      };
    } on FormatException {
      return {};
    }
  }

  /// It is written down before the server hears of it, so that nothing is made there that nobody knows of any more.
  Future<void> _write(Map<String, NightOrder> orders) async {
    final isSame = isSameJson(_toJson(orders), _toJson(_orders));
    _orders = orders;
    if (!isSame && _isKnown()) {
      await _store.write(_key, orders.isEmpty ? null : jsonEncode(_toJson(orders)));
    }
  }

  static Map<String, Object?> _toJson(Map<String, NightOrder> orders) => {
    for (final MapEntry(key: name, value: order) in orders.entries) name: order.json,
  };
}
