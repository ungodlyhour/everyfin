import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

/// What titles were asked for, and for whom: `anna ben`.
typedef PicksQuestion = ({String people, String kind, int? minutes, int from});

/// "Pick for us" of a server, as `plugin/Everyfin/Picks/README.md` describes it. People are known by their tokens. What it
/// answers goes into whatever stands in for a server in a test.
class PicksServer {
  PicksServer({int films = 12}) {
    titles['film'] = [for (var number = 1; number <= films; number++) newTitle('f$number')];
    titles['series'] = [
      for (var number = 1; number <= 3; number++) newTitle('s$number', start: 'e$number', genre: null, rating: null),
    ];
  }

  static const _address = '/everyfin/api/picks/1';
  static const _limits = 'GET /everyfin/api/limits/1/me';

  /// So many titles go out together.
  int atOnce = 10;

  /// By their kind, as they go out.
  final titles = <String, List<Map<String, Object?>>>{};

  /// What does not suit somebody, by their token.
  final unsuited = <String, Set<String>>{};

  /// In seconds, by the token of whoever has a limit.
  final left = <String, int>{};

  /// Whose sign-in is over.
  final refused = <String>{};

  /// Those that are open, with the tokens of whoever is in them.
  final rounds = <String, Set<String>>{};
  final asked = <PicksQuestion>[];
  final played = <({String round, String title, String people})>[];

  /// Holds back the titles.
  Completer<void>? held;

  /// Holds back the answer to "play", though it was heard.
  Completer<void>? heldPlay;

  /// Whose coming or going is heard once without an answer, by their token.
  final unanswered = <String>{};

  /// What every question fails with.
  Object? fault;
  int _opened = 0;

  static Map<String, Object?> newTitle(
    String id, {
    String? start,
    List<String>? versions,
    String? genre = 'Crime',
    double? rating = 8.1,
  }) => {
    'id': id,
    'start': start ?? id,
    'versions': versions ?? [start ?? id],
    'why': {'genre': genre, 'rating': rating},
  };

  /// For the first few rounds.
  Map<String, Object?> get answers => {
    'POST $_address': _of((who, _) {
      final id = 'r${++_opened}';
      rounds[id] = {who};
      return _say(id);
    }),
    for (final id in ['r1', 'r2', 'r3']) ...{
      'POST $_address/$id/people': _of((who, _) => _change(id, who, (people) => people.add(who))),
      'DELETE $_address/$id/people': _of((who, _) => _change(id, who, (people) => people.remove(who))),
      'GET $_address/$id/titles': _of((who, request) => _choose(id, who, request.uri.queryParameters)),
      'POST $_address/$id/play': _of((who, request) => _play(id, who, (request.body! as Map)['title'] as String)),
    },
    _limits: _of(
      (who, _) => switch (left[who]) {
        final int left => {'state': left == 0 ? 'over' : 'on', 'minutes': 120, 'left': left, 'next': null},
        null => const {'state': 'off', 'minutes': null, 'left': null, 'next': null},
      },
    ),
  };

  Object? Function(ApiRequest request) _of(Object? Function(String who, ApiRequest request) answer) => (request) {
    final who = RegExp('Token="([^"]*)"').firstMatch(request.headers['Authorization']!)![1]!;
    if (refused.contains(who)) {
      return const ApiResponse(401);
    }

    return switch (fault) {
      final Exception fault => throw fault,
      final int status => ApiResponse(status),
      _ => answer(who, request),
    };
  };

  static String _nameAll(Set<String> people) => (people.toList()..sort()).join(' ');

  Object _say(String id) => {'state': 'ready', 'id': id, 'people': rounds[id]!.length};

  static const _gone = {'state': 'gone'};

  Object _change(String id, String who, void Function(Set<String> people) change) {
    if (rounds[id] case final Set<String> people) {
      change(people);
      return unanswered.remove(who) ? throw const ServerUnreachable('away') : _say(id);
    }
    return _gone;
  }

  bool _suits(Map<String, Object?> title, Set<String> people) =>
      !people.any((who) => unsuited[who]?.contains(title['id']) ?? false);

  Future<Object> _choose(String id, String who, Map<String, String> query) async {
    final people = {...?rounds[id]};
    asked.add((
      people: _nameAll(people),
      kind: query['kind']!,
      minutes: int.tryParse(query['minutes'] ?? ''),
      from: int.parse(query['from']!),
    ));
    await held?.future;
    if (!people.contains(who)) {
      return _gone;
    }

    final all = titles[query['kind']]!;
    final from = int.parse(query['from']!);
    final end = from + atOnce;
    return {
      'state': 'ready',
      'titles': [...all.skip(from).take(atOnce).where((title) => _suits(title, people))],
      'next': end < all.length ? end : null,
    };
  }

  Future<Object> _play(String id, String who, String title) async {
    final said = _begin(id, who, title);
    await heldPlay?.future;
    return said;
  }

  Object _begin(String id, String who, String title) {
    final people = {...?rounds[id]};
    if (!people.contains(who)) {
      return _gone;
    }

    final found = titles.values
        .expand((all) => all)
        .where((one) => one['id'] == title && _suits(one, people))
        .firstOrNull;
    if (found == null) {
      return const {'state': 'not_for_you'};
    }

    played.add((round: id, title: title, people: _nameAll(people)));
    return {'state': 'ready', 'start': found['start'], 'versions': found['versions']};
  }
}
