import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'seerr_server.dart';

/// Someone's wish for the film of that [number], or for a series when it is about [seasons]. [status] is one of the
/// numbers of the service: 1 waits, 2 is approved, 3 declined, 4 failed, 5 has arrived.
class Wish {
  Wish(
    this.number, {
    this.status = 1,
    this.askerId = 2,
    String? askerName,
    this.askerMail,
    this.seasons = const [],
    this.is4k = false,
    this.ordinaryStatus = 1,
    int? mediaStatus,
    this.serverId,
    this.downloads = const [],
    this.release = '2010-03-01',
  }) : askerName = askerName ?? (askerId == 1 ? 'Zed' : 'Ann $askerId'),
       mediaStatus = mediaStatus ?? (status == 5 ? 5 : status);

  final int number;
  int status;

  /// How it stands with the title.
  int mediaStatus;
  final int askerId;
  final String askerName;
  final String? askerMail;
  final List<int> seasons;
  final bool is4k;

  /// How it stands with the ordinary version, for a wish for the one in 4K.
  final int ordinaryStatus;

  /// On our own server.
  final String? serverId;

  /// What Radarr or Sonarr load of it.
  List<Map<String, Object?>> downloads;

  final String release;

  /// As the test begins, on the first of January 2015.
  DateTime _askedAt = DateTime(2014, 12, 30, 12).toUtc();

  /// When it was decided.
  DateTime? _changedAt;

  void arrive(DateTime when) {
    _changedAt = when.toUtc();
    status = mediaStatus = 5;
    downloads = const [];
  }

  void askedLongAgo() => _askedAt = DateTime(2014).toUtc();

  bool get isFilm => seasons.isEmpty;

  /// The higher the number, the older it is.
  int get id => 100 - number;

  Map<String, Object?> get _media => {
    'tmdbId': number,
    'mediaType': isFilm ? 'movie' : 'tv',
    'status': is4k ? ordinaryStatus : mediaStatus,
    'status4k': is4k ? mediaStatus : 1,
    is4k ? 'jellyfinMediaId4k' : 'jellyfinMediaId': serverId,
    is4k ? 'downloadStatus4k' : 'downloadStatus': downloads,
  };

  Map<String, Object?> get _json => {
    'id': id,
    'type': isFilm ? 'movie' : 'tv',
    'status': status,
    'is4k': is4k,
    'createdAt': '$_askedAt',
    'updatedAt': '${_changedAt ?? _askedAt}',
    'requestedBy': {'id': askerId, 'displayName': askerName, 'email': askerMail},
    'seasons': [
      for (final season in seasons) {'seasonNumber': season, 'status': status},
    ],
  };

  Map<String, Object?> get answer => {..._json, 'media': _media};

  Map<String, Object?> get title => {
    'id': number,
    isFilm ? 'title' : 'name': '${isFilm ? 'Wish' : 'Serial'} $number',
    isFilm ? 'releaseDate' : 'firstAirDate': release,
    'overview': 'What $number is about.',
    'externalIds': {'tvdbId': number},
    'seasons': [
      for (var season = 1; season <= 4; season++)
        {'seasonNumber': season, 'name': 'Season $season', 'episodeCount': 10},
    ],
    'mediaInfo': {
      ..._media,
      'requests': [_json],
    },
  };
}

/// The service with rows its owner set up, and what several people asked for there. Zed may decide unless told
/// otherwise, and is the one with the number 1.
class DiscoverServer {
  DiscoverServer(this.wishes, {this.permissions = 2, this.rows = const [4, 6, 5]});

  final List<Wish> wishes;
  final int permissions;

  /// The kinds of the rows.
  final List<int> rows;

  /// Takes the place of the answer to a decision.
  Object? refusal;

  Object? _list(ApiRequest request) {
    final query = request.uri.queryParameters;
    final isOwn = request.uri.path.contains('/user/1/');
    final found = wishes.where((wish) => isOwn ? wish.askerId == 1 : query['filter'] == 'all' || wish.status == 1);
    final (skip, take) = (int.parse(query['skip']!), int.parse(query['take']!));
    return {
      'pageInfo': {'results': found.length},
      'results': [for (final wish in found.skip(skip).take(take)) wish.answer],
    };
  }

  Object? _decide(Wish wish, int status) {
    if (refusal case final Object refusal) {
      return refusal;
    }

    wish
      ..status = status
      ..mediaStatus = status
      .._changedAt = DateTime(2015).toUtc();
    return wish.answer;
  }

  Map<String, Object?> get answers => {
    ...newSeerrAnswers(permissions: permissions),
    'GET /api/v1/settings/discover': [
      for (final type in rows) {'id': type, 'type': type, 'enabled': true},
    ],
    'GET /api/v1/request/count': (ApiRequest _) => {'pending': wishes.where((wish) => wish.status == 1).length},
    'GET /api/v1/request': _list,
    'GET /api/v1/user/1/requests': _list,
    'GET /api/v1/user/1/quota': const <String, Object?>{},
    'GET /api/v1/genres/movie': const [
      {'id': 28, 'name': 'Action'},
      {'id': 35, 'name': 'Comedy'},
    ],
    'GET /api/v1/discover/movies/genre/28': _newCards(900, count: 3),
    'GET /api/v1/discover/trending': _newCards(500, count: 20),
    'GET /api/v1/discover/movies': _newCards(700, count: 5, available: true),
    'GET /Items': newPage(const []),
    'GET /Movies/Recommendations': const [],
    for (final wish in wishes) ...{
      'GET /api/v1/${wish.isFilm ? 'movie' : 'tv'}/${wish.number}': (ApiRequest _) => {
        ...wish.title,
        if (!wishes.contains(wish)) 'mediaInfo': null,
      },
      'GET /api/v1/${wish.isFilm ? 'movie' : 'tv'}/${wish.number}/recommendations': const {'results': <Object?>[]},
      'POST /api/v1/request/${wish.id}/approve': (ApiRequest _) => _decide(wish, 2),
      'POST /api/v1/request/${wish.id}/decline': (ApiRequest _) => _decide(wish, 3),
      'DELETE /api/v1/request/${wish.id}': (ApiRequest _) {
        wishes.remove(wish);
        return const ApiResponse(204, null);
      },
    },
  };

  static Map<String, Object?> _newCards(int first, {required int count, bool available = false}) => {
    'totalPages': max(1, count ~/ 10),
    'results': [
      for (var number = first; number < first + count; number++)
        {
          'id': number,
          'mediaType': 'movie',
          'title': 'Outside $number',
          'releaseDate': '2012-05-01',
          if (available) 'mediaInfo': {'mediaType': 'movie', 'status': 5},
        },
    ],
  };
}

/// Signs in where [server] is connected.
Future<TestContext> startWith(
  WidgetTester tester,
  DiscoverServer server, {
  Map<String, Object?> answers = const {},
  Size? phone,
  double textScale = 1,
}) async {
  final ctx = TestContext(tester, {...server.answers, ...answers});
  await ctx.connectSeerr();
  await ctx.start(phone: phone, textScale: textScale);
  return ctx;
}

/// From the home screen to the page Discover, which is the first of its rows, or the message there.
Future<TestContext> openDiscover(
  WidgetTester tester,
  DiscoverServer server, {
  Map<String, Object?> answers = const {},
}) async {
  final ctx = await startWith(tester, server, answers: answers);
  await ctx.press([up, right, select]);
  return ctx;
}
