import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'seerr_recordings.dart';
import 'seerr_server.dart';

const _count = 'GET /api/v1/request/count';
const _ask = 'POST /api/v1/request';

/// Someone who does not see what others asked for.
const withTags = {
  'BlockedTags': ['ann'],
};
const withoutLibrary = {
  'EnableAllFolders': false,
  'EnabledFolders': ['shows'],
};

Matcher refuses(Refusal reason) => throwsA(isA<SeerrRefused>().having((error) => error.reason, 'reason', reason));

/// As it is on a card.
Map<String, Object?> newCard(int number, {String type = 'movie', int? status, String? name, String? serverId}) => {
  'id': number,
  'mediaType': type,
  type == 'movie' ? 'title' : 'name': name ?? 'Title $number',
  if (status != null) 'mediaInfo': {'mediaType': type, 'tmdbId': number, 'status': status, 'jellyfinMediaId': serverId},
};

Map<String, Object?> newPage(Iterable<Map<String, Object?>> cards, {int pages = 1}) => {
  'totalPages': pages,
  'results': [...cards],
};

Map<String, Object?> newRequest(
  int id, {
  int status = 1,
  int asker = 2,
  bool is4k = false,
  List<int> seasons = const [],
  int number = 9,
  DateTime? askedAt,
}) => {
  'id': id,
  'status': status,
  'type': seasons.isEmpty ? 'movie' : 'tv',
  'is4k': is4k,
  'createdAt': '${askedAt ?? DateTime.utc(2026, 12, id)}',
  'requestedBy': {'id': asker, 'displayName': 'someone'},
  'media': {'tmdbId': number, 'status': 2},
  'seasons': [
    for (final season in seasons) {'seasonNumber': season, 'status': status},
  ],
};

/// As it is on its own page.
Map<String, Object?> newTitle(int number, {int? status, List<Map<String, Object?>> requests = const []}) => {
  'id': number,
  'title': 'Title $number',
  'name': 'Title $number',
  'externalIds': {'tvdbId': 1},
  'seasons': [
    for (var season = 1; season <= 4; season++) {'seasonNumber': season, 'episodeCount': 10},
  ],
  if (status != null) 'mediaInfo': {'status': status, 'requests': requests},
};

BaseItemDto newOutside(int number, {OutsideKind kind = OutsideKind.film, String? name}) => BaseItemDto.of(
  id: outsideId(kind, number),
  type: switch (kind) {
    OutsideKind.film => BaseItemKind.movie,
    OutsideKind.series => BaseItemKind.series,
    _ => BaseItemKind.person,
  },
  name: name ?? 'Title $number',
);

Map<String, Object?> newOurs(String id, int number, {String type = 'Movie'}) => {
  'Id': id,
  'Type': type,
  'Name': 'Title $number',
  'ProviderIds': {'Tmdb': '$number'},
};

/// Whether our server asks the service. Everything else holds just the same, see requests_through_server_test.dart.
bool isUpToServer = false;

/// For someone who is signed in there, unless told otherwise.
({SeerrServer server, Requests sut, SeerrConnection connection, MemoryLogger logger}) newContext(
  Map<String, Object?> answers, {
  int permissions = 32,
  DateTime Function()? now,
  LanguageTag Function()? language,
  bool isConnected = true,
  Map<String, Object?> policy = const {},
}) {
  final beside = Uri.parse('http://home:5055');
  final server = SeerrServer({
    _count: {'pending': 2},
    'GET /Items': const {'Items': <Object?>[]},
    'GET /Users/Me': {'Id': theirId, 'Name': 'asker', 'Policy': policy},
    ...answers,
  });
  server.me = {...server.me, 'permissions': permissions};
  final kept = MemoryStore();
  if (isConnected) {
    server.sessions.add('one');
  }
  if (isConnected && isUpToServer) {
    const requests = {
      'v': [1],
      'on': true,
      'state': 'on',
    };
    unawaited(
      kept.write(
        '${newAccount().id}/plugin',
        jsonEncode({
          'plugin': '1',
          'features': {'requests': requests},
        }),
      ),
    );
  } else if (isConnected) {
    unawaited(RequestsStore(kept).setAddress('s1', beside));
    unawaited(RequestsStore(kept).setCookie(newAccount().id, 'one', url: beside));
  }
  final client = server.client(address: 'http://home:8096');
  final logger = MemoryLogger();
  final profile = Profile(client: client, logger: logger);
  final connection = SeerrConnection(
    plugin: newPlugin(client, store: kept),
    transport: server,
    store: RequestsStore(kept),
    account: newAccount(),
    client: client,
    own: OwnAccount(client: client, userId: theirId),
    profile: profile,
    isKnown: () => true,
    logger: logger,
  )..start();
  final sut = Requests(
    connection: connection,
    client: client,
    profile: profile,
    language: language ?? () => const LanguageTag(language: 'en', country: 'GB'),
    now: now ?? () => DateTime.utc(2026, 12, 22),
    logger: logger,
  );
  return (server: server, sut: sut, connection: connection, logger: logger);
}

void main() {
  int? numberOf(BaseItemDto item) => item.outside?.number;

  group('the shared list', () {
    const mine = 'GET /api/v1/user/2/requests';
    const movie = 'GET /api/v1/movie/9';
    final film = OutsideTitle(item: newOutside(9));
    final waiting = newRequest(1);
    final arrived = newRequest(1, status: 5);

    test('a late identity answer cannot switch back to the old account', () async {
      final (:server, :connection, sut: _, logger: _) = newContext({});
      await connection.refreshPerson();
      final old = Completer<Object?>();
      server.answers['GET /api/v1/auth/me'] = old;
      final first = connection.refreshPerson();
      await pumpEventQueue();
      server.answers['GET /api/v1/auth/me'] = {...server.me, 'id': 3};
      await connection.refreshPerson();
      expect(connection.person!.id, 3);
      old.complete(server.me);
      await first;
      expect(connection.person!.id, 3);
    });

    for (final failed in [false, true]) {
      test('a request remains until the list catches up after ${failed ? "an error" : "an empty page"}', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          mine: newPage([]),
          movie: newTitle(9),
          _ask: ApiResponse(201, waiting),
        });
        await sut.own.ensure();
        if (failed) {
          server.answers[mine] = const ServerUnreachable('silent');
        }
        await sut.ask(film, is4k: false);
        await pumpEventQueue();
        expect(sut.own.list.total, 1);
        expect(sut.own.entries.single.standing, Standing.waiting);
        server.answers[movie] = newTitle(9, status: 5, requests: [arrived]);
        await sut.getTitle(film.item);
        expect(sut.own.entries.single.standing, Standing.there);
        server.answers[mine] = newPage([arrived]);
        await sut.own.refresh();
        expect(sut.own.entries, hasLength(1));
        server.answers[mine] = newPage([]);
        await sut.own.refresh();
        expect(sut.own.entries, isEmpty);
      });
    }

    for (final adding in [true, false]) {
      test('a later page stays right after ${adding ? "adding a request" : "a withdrawal"}', () async {
        final items = [for (var i = 2; i <= pageSize + 2; i++) newRequest(i)];
        final (:server, :sut, connection: _, logger: _) = newContext({
          mine: (ApiRequest request) => {
            'pageInfo': {'results': items.length},
            'results': items.skip(int.parse(request.uri.queryParameters['skip']!)).take(pageSize).toList(),
          },
          movie: newTitle(9),
          _ask: ApiResponse(201, waiting),
          'DELETE /api/v1/request/${items.last['id']}': recorded('withdraw'),
        });
        await sut.own.ensure();
        final list = sut.own.list;
        await list.ensure(pageSize);
        if (adding) {
          await sut.ask(film, is4k: false);
          await pumpEventQueue();
          await list.ensure(pageSize);
          expect(list.total, items.length + 1);
          expect([for (var i = 0; i < list.total!; i++) list[i]?.request.id], [1, ...items.map((item) => item['id'])]);
        } else {
          final outdated = server.answers[mine];
          server.answers[mine] = const ServerUnreachable('silent');
          await sut.withdraw(list[pageSize]!.request);
          await pumpEventQueue();
          expect(list[pageSize], isNull);
          expect(list.total, pageSize);
          server.answers[mine] = outdated;
          await sut.own.refresh();
          await list.ensure(pageSize);
          expect(list[pageSize], isNull);
          expect(list.total, pageSize);
        }
      });
    }

    test('a withdrawal leaves the full list even if the service is late or away', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        mine: newPage([waiting]),
        movie: newTitle(9),
        'DELETE /api/v1/request/1': recorded('withdraw'),
      });
      await sut.own.ensure();
      final request = sut.own.entries.single.request;
      server.answers[mine] = const ServerUnreachable('silent');
      await sut.withdraw(request);
      await pumpEventQueue();
      expect(sut.own.entries, isEmpty);
      expect(sut.own.list.total, 0);
      expect(server.to('/api/v1/user/2/requests'), hasLength(2));
      server.answers[mine] = newPage([waiting, newRequest(1, askedAt: DateTime.utc(2026, 12, 3))]);
      await sut.own.refresh();
      expect(sut.own.entries.single.request.isSame(request), isFalse);
    });
  });

  group('a list', () {
    Object? Function(ApiRequest) pages(Map<int, Iterable<Map<String, Object?>>> pages, {int? total}) =>
        (request) =>
            newPage(pages[int.parse(request.uri.queryParameters['page']!)] ?? const [], pages: total ?? pages.length);

    const trending = 'GET /api/v1/discover/trending';

    test('fills its pages in spite of repeats and what is blocked', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        trending: pages({
          1: [for (var i = 0; i < 20; i++) newCard(i, status: i.isEven ? 6 : null)],
          2: [for (var i = 1; i < 21; i++) newCard(i, status: i.isEven ? 6 : null)],
          3: [for (var i = 100; i < 120; i++) newCard(i)],
        }),
      });
      final list = sut.newList(SeerrList.trending);

      final first = await list.take(20);

      expect(first.map(numberOf), [1, 3, 5, 7, 9, 11, 13, 15, 17, 19, for (var i = 100; i < 110; i++) i]);
      expect(list.total, 30);
      expect((await list.take(40)).map(numberOf).skip(20), [for (var i = 110; i < 120; i++) i]);
      expect(server.asked.where((call) => call == 'GET /discover/trending'), hasLength(3));
    });

    test('goes on after a page that is not full, and has one more as long as there may be', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        trending: pages({
          1: [for (var i = 0; i < 20; i++) newCard(i)],
          2: [for (var i = 20; i < 25; i++) newCard(i)],
        }),
      });
      final list = sut.newList(SeerrList.trending);

      await list.ensure(0);
      expect(list.total, 40);

      await list.ensure(20);
      expect(list.total, 25);
      expect(numberOf(list[24]!), 24);
    });

    test('prepares the next page only, for someone who goes through it', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        trending: pages({
          for (var page = 1; page <= 9; page++) page: [for (var i = 0; i < 20; i++) newCard(page * 20 + i)],
        }),
      });
      final list = sut.newList(SeerrList.trending);
      List<String> asked() => [...server.asked.where((call) => call == 'GET /discover/trending')];
      await list.ensure(0);

      await list.visit(1);
      await pumpEventQueue();
      expect((asked().length, list.total), (2, 60));
      await list.visit(20);
      await pumpEventQueue();

      expect((asked().length, list.total), (3, 80));
    });

    test('ends when there is nothing but what is left out', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({trending: pages(const {}, total: 500)});
      final list = sut.newList(SeerrList.trending);

      expect(await list.take(20), isEmpty);
      expect(list.total, 0);
      expect(server.asked.where((call) => call == 'GET /discover/trending'), hasLength(gatherLimit));
    });

    test('goes on where it was after a failure', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        trending: Sequence([
          newPage([for (var i = 0; i < 10; i++) newCard(i)], pages: 2),
          503,
          newPage([for (var i = 10; i < 20; i++) newCard(i)], pages: 2),
        ]),
      });
      final list = sut.newList(SeerrList.trending);

      await expectLater(list.take(20), throwsA(isA<SeerrUnreachable>()));

      expect((await list.take(20)).map(numberOf), [for (var i = 0; i < 20; i++) i]);
    });

    for (final (hides, left) in [
      (const <String, Object?>{}, [1, 2, 3, 4, 5]),
      (const {'hideAvailable': true}, [1, 2, 3]),
      (const {'hideRequested': true}, [1, 4, 5]),
      (const {'hideAvailable': true, 'hideRequested': true}, [1]),
    ]) {
      test('leaves out what its owner wants: $hides', () async {
        final (server: _, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/settings/public': {...recordedBody('settings-public'), ...hides},
          trending: newPage([
            newCard(1),
            for (final status in const [2, 3, 4, 5, 6]) newCard(status, status: status),
          ]),
        });

        expect((await sut.newList(SeerrList.trending).take(20)).map(numberOf), left);
      });
    }
  });

  group('a list that comes in the language of the service', () {
    const popular = 'GET /api/v1/discover/movies';
    const facts = 'GET /api/v1/settings/public';
    const own = 'GET /api/v1/user/2/settings/main';
    Map<String, Object?> speaking(String locale) => {...recordedBody('settings-public'), 'locale': locale};
    Map<String, Object?> newTranslated(int number) => {...newTitle(number), 'title': 'Home $number'};

    for (final delayed in [false, true]) {
      test('a change of language replaces a ${delayed ? "late" : "cached"} translation of a popular film', () async {
        var language = 'en';
        final held = Completer<Object?>();
        final (:server, :sut, :connection, logger: _) = newContext({
          own: {'locale': 'de'},
          popular: newPage([newCard(1)]),
          'GET /api/v1/movie/1': Sequence([
            if (delayed) held else newTranslated(1),
            {...newTitle(1), 'title': 'Hjem'},
          ]),
        }, language: () => LanguageTag(language: language));
        await connection.refreshPerson();
        final first = sut.recommendations(null);
        await pumpEventQueue();
        language = 'da';
        final next = sut.recommendations(null);
        await pumpEventQueue();
        held.complete(newTranslated(1));
        await first;
        expect((await next).single.name, 'Hjem');
        expect((await sut.recommendations(null)).single.name, 'Hjem');
        expect(server.to('/api/v1/movie/1').map((r) => r.uri.queryParameters['language']), ['en', 'da']);
      });
    }

    for (final (chosen, service, person) in [('by its owner', 'de', null), ('by this person', 'en', 'de')]) {
      test('has the names of its titles in ours, when another was chosen $chosen', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          facts: speaking(service),
          own: {'locale': person},
          popular: newPage([newCard(1), newCard(2, status: 3), newCard(3)]),
          'GET /api/v1/movie/1': newTranslated(1),
          'GET /api/v1/movie/2': newTranslated(2),
          'GET /api/v1/movie/3': 500,
        });

        final films = await sut.newList(SeerrList.popularFilms).take(20);

        expect(films.map((film) => film.name), ['Home 1', 'Home 2', 'Title 3']);
        expect(server.to('/api/v1/movie/1').single.uri.queryParameters['language'], 'en');
      });
    }

    for (final (name, list, service, person) in [
      ('is ours', SeerrList.popularFilms, 'en', null),
      ('is ours for this person', SeerrList.popularFilms, 'de', 'en'),
      ('does not matter', SeerrList.trending, 'de', null),
    ]) {
      test('asks for no title when that $name', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          facts: speaking(service),
          own: {'locale': person},
          popular: newPage([newCard(1)]),
          'GET /api/v1/discover/trending': newPage([newCard(1)]),
        });

        expect(await sut.newList(list).take(20), hasLength(1));
        expect(server.asked.where((call) => call.startsWith('GET /movie')), isEmpty);
      });
    }

    test('stays as it is when its titles cannot be had', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        facts: speaking('de'),
        popular: newPage([for (var number = 1; number <= 20; number++) newCard(number)]),
        for (var number = 1; number <= 20; number++) 'GET /api/v1/movie/$number': 500,
      });

      expect(await sut.newList(SeerrList.popularFilms).take(20), hasLength(20));
      expect(server.asked.where((call) => call.startsWith('GET /movie')), hasLength(titlesAtOnce));
    });
  });

  test('a row of titles has no people in it', () async {
    final (server: _, :sut, connection: _, logger: _) = newContext({
      'GET /api/v1/discover/trending': newPage([
        newCard(1),
        {'id': 8, 'mediaType': 'person', 'name': 'Someone'},
      ]),
    });

    expect((await sut.newList(SeerrList.trending).take(20)).map((item) => item.id), ['tmdb-film-1']);
  });

  group('the row below a search', () {
    const search = 'GET /api/v1/search';

    Shelf newRow(BaseItemKind kind, Future<List<BaseItemDto>> Function() load) => Shelf(
      id: kind.value,
      kind: ShelfKind.itemKind,
      all: ItemQuery(term: 'x', kinds: [kind]),
      logger: MemoryLogger(),
      load: load,
    );
    final films = newRow(BaseItemKind.movie, () async => [BaseItemDto(newOurs('a', 5))]);
    final series = newRow(BaseItemKind.series, () async => [BaseItemDto(newOurs('b', 6, type: 'Series'))]);
    final people = newRow(BaseItemKind.person, () async => [BaseItemDto(newOurs('c', 9, type: 'Person'))]);
    final results = newPage([
      newCard(1),
      newCard(2, status: 5),
      newCard(3, status: 4),
      newCard(4, status: 6),
      newCard(5),
      newCard(6),
      newCard(5, type: 'tv'),
      newCard(6, type: 'tv'),
      newCard(7, status: 2),
      {'id': 8, 'mediaType': 'person', 'name': 'Someone'},
      {'id': 9, 'mediaType': 'person', 'name': 'Someone we have'},
    ]);

    test('has what is neither in the rows above nor there', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({search: results});
      final row = sut.newSearchShelf("what's up", above: [films, series, people])!;

      await row.load();

      expect(row.items.value!.map((item) => item.id), [
        'tmdb-film-1',
        'tmdb-film-6',
        'tmdb-series-5',
        'tmdb-film-7',
        'tmdb-person-8',
      ]);
      expect(server.to('/api/v1/search').single.uri.query, contains('query=what%27s%20up'));
      expect((row.isLazy, row.hasMore), (true, false));
    });

    group('for someone who does not see everything', () {
      final there = newPage([
        newCard(1),
        newCard(2, status: 5, serverId: 'seen'),
        newCard(3, status: 5, serverId: 'kept'),
        newCard(4, status: 4, serverId: 'also', type: 'tv'),
        newCard(5, status: 5, serverId: 'above'),
        newCard(7, status: 5),
      ]);
      Object? list(ApiRequest request) => {
        'Items': [
          for (final id in request.uri.queryParametersAll['ids']!)
            if (id == 'seen') {'Id': id},
        ],
      };

      test('has what the server keeps from them, and what may be on its way there', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          search: there,
          'GET /Items': list,
        }, policy: withTags);
        final row = sut.newSearchShelf('x', above: [films, series])!;

        await row.load();

        expect(row.items.value!.map((item) => item.id), ['tmdb-film-1', 'tmdb-film-3', 'tmdb-series-4', 'tmdb-film-7']);
        expect(row.items.value!.map(sut.isKept), [false, true, true, null]);
        expect(server.to('/Items').single.uri.queryParametersAll['ids'], ['seen', 'kept', 'also']);
      });

      test('asks for one title of each folder when they do not see every library', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          search: there,
          'GET /Items': {
            'Items': [
              {'Id': 'seen', 'ParentId': 'shows'},
              for (final id in ['kept', 'also']) {'Id': id, 'ParentId': 'films'},
            ],
          },
          'GET /UserItems/seen/UserData': const <String, Object?>{},
          'GET /UserItems/kept/UserData': const RequestRejected(404, '/'),
        }, policy: withoutLibrary);
        final row = sut.newSearchShelf('x', above: [films])!;

        await row.load();

        expect(row.items.value!.map((item) => item.id), ['tmdb-film-1', 'tmdb-film-3', 'tmdb-series-4', 'tmdb-film-7']);
        expect(server.requests.where((request) => request.uri.path.endsWith('/UserData')), hasLength(2));
      });

      test('fails when our own server cannot say', () async {
        final (server: _, :sut, connection: _, logger: _) = newContext({
          search: there,
          'GET /Items': const ServerUnreachable('silent'),
        }, policy: withTags);
        final row = sut.newSearchShelf('x', above: [films])!;

        await row.load();

        expect(row.items.value, isNull);
        expect(row.failure.value, isA<ServerUnreachable>());
      });
    });

    test('asks our own server nothing more for someone who sees everything', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        search: newPage([newCard(1), newCard(3, status: 5, serverId: 'gone')]),
      });
      final row = sut.newSearchShelf('x', above: [films])!;

      await row.load();

      expect(row.items.value!.map((item) => item.id), ['tmdb-film-1']);
      expect(server.to('/Items'), isEmpty);
    });

    test('goes on behind it', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        search: Sequence([
          newPage([for (var i = 10; i < 30; i++) newCard(i)], pages: 2),
          newPage([for (var i = 30; i < 40; i++) newCard(i)], pages: 2),
        ]),
      });
      final row = sut.newSearchShelf('x', above: [films])!;

      await row.load();

      expect(row.hasMore, isTrue);
      expect(await row.whole!().take(60), hasLength(30));
    });

    for (final (above, library, kinds) in [
      ([films, people], 'movies', ['tmdb-film-1', 'tmdb-film-6', 'tmdb-film-7']),
      ([series], 'tvshows', ['tmdb-series-5']),
      // A server without a library of series can still get one.
      (
        [films, people],
        null,
        ['tmdb-film-1', 'tmdb-film-6', 'tmdb-series-5', 'tmdb-series-6', 'tmdb-film-7', 'tmdb-person-8'],
      ),
    ]) {
      test('has only what fits in ${library ?? 'everything'}', () async {
        final (server: _, :sut, connection: _, logger: _) = newContext({search: results});
        final view = library == null ? null : BaseItemDto({'Id': 'view', 'CollectionType': library});
        final row = sut.newSearchShelf('x', above: above, library: view)!;

        await row.load();

        expect(row.items.value!.map((item) => item.id), kinds);
      });
    }

    test('is not there in a library of music, or without the service', () {
      final music = newRow(BaseItemKind.audio, () async => const []);
      final (server: _, :sut, connection: _, logger: _) = newContext(const {});
      final (server: _, sut: other, connection: _, logger: _) = newContext(const {}, isConnected: false);

      expect(sut.newSearchShelf('x', above: [music], library: BaseItemDto(const {'Id': 'view'})), isNull);
      expect(other.newSearchShelf('x', above: [films]), isNull);
    });

    test('fails with our own server, and asks nobody else', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({search: results});
      final row = sut.newSearchShelf(
        'x',
        above: [films, newRow(BaseItemKind.series, () => throw const ServerUnreachable('silent'))],
      )!;

      await row.load();

      expect(
        row.failure.value,
        isA<ServerUnreachable>().having((error) => error is SeerrUnreachable, 'is Seerr', false),
      );
      expect(row.items.value, isNull);
      expect(server.asked, isEmpty);
    });
  });

  group('how it stands', () {
    const trending = 'GET /api/v1/discover/trending';

    test('is learned from every answer', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        trending: newPage([newCard(1), newCard(2, status: 2)]),
      });
      expect(sut.reportOf(newOutside(2)).standing, Standing.free);

      await sut.newList(SeerrList.trending).take(20);

      expect(sut.reportOf(newOutside(2)).standing, Standing.waiting);
      expect(sut.reportOf(newOutside(2, kind: OutsideKind.series)).standing, Standing.free);
      expect(sut.revision.value, 1);
    });

    test('follows a download from one list to the next, and keeps to what it told about its end', () async {
      Map<String, Object?> loadingFor(int left, {required String timeLeft}) => newPage([
        {
          ...newCard(2),
          'mediaInfo': {
            'mediaType': 'movie',
            'status': 3,
            'downloadStatus': [
              {'downloadId': 'a', 'status': 'downloading', 'size': 100, 'sizeLeft': left, 'timeLeft': timeLeft},
            ],
          },
        },
      ]);
      final (:server, :sut, connection: _, logger: _) = newContext({trending: loadingFor(60, timeLeft: '01:00:00')});
      await sut.newList(SeerrList.trending).take(20);
      final told = sut.reportOf(newOutside(2)).download!;
      expect((told.progress, told.firstArrival), (0.4, DateTime.utc(2026, 12, 22, 1, 2)));
      final before = sut.revision.value;

      await sut.newList(SeerrList.trending).take(20);
      expect(sut.revision.value, before);
      server.answers[trending] = loadingFor(50, timeLeft: '01:08:00');
      await sut.newList(SeerrList.trending).take(20);

      final now = sut.reportOf(newOutside(2)).download!;
      expect((now.progress, now.firstArrival), (0.5, told.firstArrival));
      expect(sut.revision.value, before + 1);
    });

    test('knows when something that was asked for comes out once its page was read', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/9': {...newTitle(9), 'releaseDate': '2027-03-05'},
      });
      final request = TitleRequest(
        id: 1,
        title: (kind: OutsideKind.film, number: 9),
        status: RequestStatus.approved,
        is4k: false,
        askerId: 2,
        askerName: 'someone',
        askedAt: DateTime.utc(2026),
        changedAt: DateTime.utc(2026),
      );
      expect(sut.nextDayOf(request), isNull);

      await sut.cards.get(request.title);

      expect(sut.nextDayOf(request), DateTime(2027, 3, 5));
    });

    test('counts the episodes of what was asked for once its page was read', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/tv/9': {
          'id': 9,
          'name': 'Series 9',
          'seasons': [
            for (final (number, count) in const [(1, 8), (2, 10), (3, 6)])
              {'seasonNumber': number, 'name': 'Season $number', 'episodeCount': count},
          ],
        },
      });
      TitleRequest request(List<int> seasons) => TitleRequest(
        id: 1,
        title: (kind: OutsideKind.series, number: 9),
        status: RequestStatus.waiting,
        is4k: false,
        askerId: 2,
        askerName: 'someone',
        askedAt: DateTime.utc(2026),
        changedAt: DateTime.utc(2026),
        seasons: seasons,
      );
      expect(sut.episodesOf(request([1, 2])), isNull);

      await sut.cards.get(request(const []).title);

      expect(sut.episodesOf(request([1, 2])), 18);
      expect(sut.seasonsOf(request([1, 2])).map((season) => season.indexNumber), [1, 2]);
      expect(sut.episodesOf(request([2, 4])), isNull);
      expect(sut.episodesOf(request(const [])), isNull);
    });

    test('of a request for seasons has only the download of those', () {
      Download of(List<int> seasons) => Download([
        for (final season in seasons)
          ComingFile(id: '$season', stage: DownloadStage.loading, episodes: [(season: season, number: 1, name: null)]),
      ]);
      RequestEntry entry(List<int> seasons) => (
        request: TitleRequest(
          id: 1,
          title: (kind: OutsideKind.series, number: 9),
          status: RequestStatus.approved,
          is4k: false,
          askerId: 2,
          askerName: 'someone',
          askedAt: DateTime.utc(2026),
          changedAt: DateTime.utc(2026),
          seasons: seasons,
        ),
        report: Report(standing: Standing.loading, download: of([1, 2])),
      );

      expect(entry([2, 3]).download!.episodes.map((episode) => episode.season), [2]);
      expect(entry([3]).download, isNull);
      expect(entry(const []).download!.files, hasLength(2));
    });

    group('with what the server has', () {
      final cards = newPage([
        newCard(1),
        newCard(2, status: 5, serverId: 'seen'),
        newCard(3, status: 4, serverId: 'kept'),
      ]);
      final (first, second, third) = (newOutside(1), newOutside(2), newOutside(3));

      test('follows for someone with tags, and holds up nothing', () async {
        final held = Completer<Object?>();
        final (:server, :sut, connection: _, logger: _) = newContext({
          trending: cards,
          'GET /Items': held,
        }, policy: withTags);

        expect(await sut.newList(SeerrList.trending).take(20), hasLength(3));
        expect([first, second, third].map(sut.isKept), [false, null, null]);
        final before = sut.revision.value;

        held.complete({
          'Items': [
            {'Id': 'seen'},
          ],
        });
        await pumpEventQueue();

        expect([first, second, third].map(sut.isKept), [false, false, true]);
        expect(sut.revision.value, before + 1);
        expect(server.to('/Items').single.uri.queryParametersAll['ids'], ['seen', 'kept']);
      });

      test('follows for what they asked for as well', () async {
        final request = newRequest(1, status: 5, number: 3);
        final (server: _, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/user/2/requests': {
            'results': [
              {
                ...request,
                'media': {'tmdbId': 3, 'status': 5, 'jellyfinMediaId': 'kept'},
              },
            ],
          },
        }, policy: withTags);

        await sut.newRequestList(RequestFilter.own).take(20);
        await pumpEventQueue();

        expect(sut.isKept(third), isTrue);
      });

      test('follows for both versions of what they asked for', () async {
        const media = {'tmdbId': 3, 'status': 5, 'status4k': 5, 'jellyfinMediaId': 'seen', 'jellyfinMediaId4k': 'kept'};
        final (server: _, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/user/2/requests': {
            'results': [
              {...newRequest(1, status: 5, number: 3, is4k: true), 'media': media},
              {...newRequest(2, status: 5, number: 3), 'media': media},
            ],
          },
          'GET /Items': const {
            'Items': [
              {'Id': 'seen'},
            ],
          },
        }, policy: withTags);

        final entries = await sut.newRequestList(RequestFilter.own).take(20);
        await pumpEventQueue();

        expect(entries.map(sut.isRequestKept), [true, false]);
        expect(sut.isKept(third), isFalse);
      });

      test('is asked by nobody who sees everything', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({trending: cards});

        await sut.newList(SeerrList.trending).take(20);
        await pumpEventQueue();

        expect([first, second, third].map(sut.isKept), [false, false, false]);
        expect(server.to('/Items'), isEmpty);
      });

      test('stays open when our own server cannot say', () async {
        final (server: _, :sut, connection: _, :logger) = newContext({
          trending: cards,
          'GET /Items': const ServerUnreachable('silent'),
        }, policy: withTags);

        await sut.newList(SeerrList.trending).take(20);
        await pumpEventQueue();

        expect(sut.isKept(third), isNull);
        expect(logger.errors, isEmpty);
      });
    });

    test('is not told again when nothing changed', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        trending: newPage([newCard(2, status: 2)]),
      });
      await sut.newList(SeerrList.trending).take(20);

      await sut.newList(SeerrList.trending).take(20);

      expect(sut.revision.value, 1);
    });

    test('keeps what only the page of the title said', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': newTitle(2, status: 2, requests: [newRequest(1)]),
        trending: newPage([newCard(2, status: 2)]),
      });
      await sut.getTitle(newOutside(2));

      await sut.newList(SeerrList.trending).take(20);

      expect(sut.ownWaiting(sut.reportOf(newOutside(2)))?.id, 1);
    });

    test('does not go back with a list from before it was asked for', () async {
      final late = Completer<Object?>();
      final (server: _, :sut, connection: _, logger: _) = newContext({
        trending: Sequence([newPage(const []), late]),
        'GET /api/v1/movie/2': newTitle(2, status: 2, requests: [newRequest(1)]),
        _ask: ApiResponse(201, newRequest(1)),
      });
      await sut.newList(SeerrList.trending).take(20);
      final list = sut.newList(SeerrList.trending).take(20);
      await pumpEventQueue();

      await sut.ask(OutsideTitle(item: newOutside(2)), is4k: false);
      await pumpEventQueue();
      expect(sut.reportOf(newOutside(2)).standing, Standing.waiting);
      late.complete(newPage([newCard(2), newCard(3, status: 5)]));
      await list;

      expect(sut.reportOf(newOutside(2)).standing, Standing.waiting);
      expect(sut.reportOf(newOutside(3)).standing, Standing.there);
    });
  });

  group('a title', () {
    final sent = TitleRequest(
      id: 7,
      title: (kind: OutsideKind.film, number: 2),
      status: RequestStatus.waiting,
      is4k: false,
      askerId: 1,
      askerName: 'Zed',
      askedAt: DateTime(2015),
      changedAt: DateTime(2015),
    );
    for (final (name, standing, pending, expected) in [
      ('free', Standing.free, null, null),
      ('declined', Standing.declined, null, null),
      ('still free after asking', Standing.free, sent, requestRefresh),
      ('still declined after asking again', Standing.declined, sent, requestRefresh),
      ('waiting for a decision', Standing.waiting, sent, requestRefresh),
      ('downloading', Standing.loading, sent, titleRefresh),
      ('blocked', Standing.blocked, sent, null),
      ('failed', Standing.failed, sent, null),
      ('waiting for the library', Standing.there, sent, titleRefresh),
    ]) {
      test('how often to look when $name', () {
        final title = OutsideTitle(
          item: newOutside(2),
          normal: Report(standing: standing),
        );
        expect(title.refreshAfter(DateTime(2015), pending: pending), expected);
      });
    }

    test('comes with our own item, by number and never by name', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': {...newTitle(2), 'originalTitle': 'Zwei'},
        'GET /Items': (ApiRequest request) => {
          'Items': [newOurs('other', 3), if (request.uri.queryParameters['searchTerm'] == 'Zwei') newOurs('ours', 2)],
        },
      });

      final title = await sut.getTitle(newOutside(2));

      expect(title.inLibrary?.id, 'ours');
      expect(server.to('/Items').map((request) => request.uri.queryParameters['searchTerm']), ['Title 2', 'Zwei']);
      expect(server.to('/Items').first.uri.queryParameters['includeItemTypes'], 'Movie');
    });

    for (final (who, permissions, asker, standing) in [
      ('somebody else', 32, 3, Standing.free),
      ('somebody else, for whoever may see that', 32 | 16384, 3, Standing.declined),
      ('them', 32, 2, Standing.declined),
    ]) {
      test('that was declined for $who is ${standing.name}', () async {
        final requests = [newRequest(1, asker: asker, status: 3)];
        final (server: _, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/movie/9': newTitle(9, status: 1, requests: requests),
        }, permissions: permissions);

        final title = await sut.getTitle(newOutside(9));

        expect(title.normal.standing, standing);
        expect(title.normal.requests, hasLength(standing == Standing.free ? 0 : 1));
        expect(sut.reportOf(newOutside(9)).standing, standing);
      });
    }

    test('that was declined for somebody else is free for whoever may not see that any more', () async {
      final (:server, :sut, :connection, logger: _) = newContext({
        'GET /api/v1/movie/9': newTitle(9, status: 1, requests: [newRequest(1, asker: 3, status: 3)]),
      }, permissions: 16384);
      await connection.refreshPerson();
      final rights = Completer<Object?>();
      server.answers['GET /api/v1/auth/me'] = rights;

      final title = sut.getTitle(newOutside(9));
      await pumpEventQueue();
      rights.complete({...server.me, 'permissions': 0});

      expect((await title).normal.standing, Standing.free);
      expect(sut.reportOf(newOutside(9)).standing, Standing.free);
    });

    test('comes with what someone may do by now, when they could not ask for it before', () async {
      final (:server, :sut, :connection, logger: _) = newContext({'GET /api/v1/movie/9': newTitle(9)}, permissions: 0);
      await connection.refreshPerson();
      server.me = {...server.me, 'permissions': 32};
      expect(sut.canAsk(newOutside(9)), isFalse);

      await sut.getTitle(newOutside(9));
      expect(sut.canAsk(newOutside(9)), isTrue);

      server.requests.clear();
      await sut.getTitle(newOutside(9));
      expect(server.asked, ['GET /movie/9']);
    });

    for (final (state, answer) in [('away', const ServerUnreachable('')), ('without its details', 500)]) {
      test('is found in the library while the service is $state', () async {
        final (server: _, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/movie/2': answer,
          'GET /Items': {
            'Items': [newOurs('b', 2)],
          },
        });

        final title = await sut.getTitle(newOutside(2));

        expect((title.inLibrary?.id, title.item.name), ('b', 'Title 2'));
      });
    }

    test('that is found there while its page is open keeps what is on it', () async {
      final series = newOutside(2, kind: OutsideKind.series);
      final (:server, :sut, connection: _, logger: _) = newContext({'GET /api/v1/tv/2': newTitle(2, status: 3)});
      final shown = await sut.getTitle(series);
      server.answers.addAll({
        'GET /api/v1/tv/2': const ServerUnreachable(''),
        'GET /Items': {
          'Items': [newOurs('b', 2, type: 'Series')],
        },
      });

      final title = await sut.getTitle(series, shown: shown);

      expect((title.inLibrary?.id, title.normal.standing), ('b', Standing.approved));
      expect((title.item, title.seasons), (shown.item, shown.seasons));
    });

    test('that the library does not have either cannot be shown while the service is away', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': const ServerUnreachable(''),
        'GET /Items': const {'Items': <Object?>[]},
      });

      await expectLater(sut.getTitle(newOutside(2)), throwsA(isA<SeerrUnreachable>()));
    });

    test('is looked for in the library while the service is asked about it', () async {
      final held = Completer<Object?>();
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': held,
        'GET /Items': {
          'Items': [newOurs('ours', 2)],
        },
      });

      final title = sut.getTitle(newOutside(2));
      await pumpEventQueue();
      expect(server.to('/Items'), hasLength(1));

      held.complete(newTitle(2));
      expect((await title).inLibrary?.id, 'ours');
      expect(server.to('/Items'), hasLength(1));
    });

    const there = {
      'mediaInfo': {'status': 5, 'jellyfinMediaId': 'ours'},
    };

    for (final (status, standing) in [(1, Standing.partlyThere), (2, Standing.waiting), (3, Standing.approved)]) {
      test(
        'a partly available series only in 4K opens under a different name while the card says ${standing.name}',
        () async {
          final media = {'mediaType': 'tv', 'tmdbId': 2, 'status': status, 'status4k': 4, 'jellyfinMediaId4k': 'wide'};
          final (server: _, :sut, connection: _, logger: _) = newContext({
            'GET /api/v1/discover/trending': newPage([
              {...newCard(2, type: 'tv'), 'mediaInfo': media},
            ]),
            'GET /api/v1/tv/2': {
              ...newTitle(2),
              'mediaInfo': {
                ...media,
                if (status > 1)
                  'requests': [
                    newRequest(4, status: status - 1, number: 2, seasons: [1]),
                  ],
              },
            },
            'GET /Items/wide': {...newOurs('wide', 2, type: 'Series'), 'Name': 'Another name'},
          });

          final card = (await sut.newList(SeerrList.trending).take(20)).single;
          expect((sut.reportOf(card).standing, sut.reportOf(card).serverId), (standing, 'wide'));
          final title = await sut.getTitle(card);
          expect((title.inLibrary?.id, title.inLibrary?.name), ('wide', 'Another name'));
          if (status > 1) {
            expect(title.normal.requests.single.id, 4);
            expect(sut.reportOf(card).standing, standing);
          }
        },
      );
    }

    test('without a number here is known by the id the service has', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': {...newTitle(2), ...there},
        'GET /Items/ours': {...newOurs('ours', 2), 'ProviderIds': const <String, Object?>{}},
      }, policy: withTags);

      final title = await sut.getTitle(newOutside(2));

      expect((title.inLibrary?.id, title.normal.serverId), ('ours', 'ours'));
      expect((title.isKept, sut.isKept(newOutside(2))), (false, false));
    });

    for (final (who, policy, isKept) in [
      ('with tags', withTags, true),
      ('without the library it is in', withoutLibrary, true),
      ('who sees everything', const <String, Object?>{}, false),
    ]) {
      test('that the server refuses someone $who is ${isKept ? 'kept from them' : 'gone'}', () async {
        final (server: _, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/movie/2': {...newTitle(2), ...there},
          'GET /Items/ours': const RequestRejected(404, '/Items/ours'),
          // In a list the server has it all the same.
          'GET /Items': (ApiRequest request) => {
            'Items': [if (request.uri.queryParameters.containsKey('ids')) newOurs('ours', 2)],
          },
        }, policy: policy);

        final title = await sut.getTitle(newOutside(2));

        expect((title.inLibrary, title.isKept, sut.isKept(newOutside(2))), (null, isKept, isKept));
      });
    }

    test('that is there in 4K alone can be kept as well', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': {
          ...newTitle(2),
          'mediaInfo': {'status': 1, 'status4k': 5, 'jellyfinMediaId4k': 'ours'},
        },
        'GET /Items/ours': const RequestRejected(404, '/Items/ours'),
      }, policy: withTags);

      expect((await sut.getTitle(newOutside(2))).isKept, isTrue);
    });

    test('that came a moment ago may be kept, and nobody knows', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': newTitle(2, status: 5),
      }, policy: withTags);

      final title = await sut.getTitle(newOutside(2));

      expect((title.isKept, title.canBeKept, sut.isKept(newOutside(2))), (false, true, null));
    });

    test('is not called kept when our own server fails', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': {...newTitle(2), ...there},
        'GET /Items/ours': const RequestRejected(500, '/Items/ours'),
      }, policy: withTags);

      await expectLater(sut.getTitle(newOutside(2)), throwsA(isA<RequestRejected>()));
      expect(sut.isKept(newOutside(2)), isNull);
    });

    test('that nobody has is not in the library', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({'GET /api/v1/movie/2': newTitle(2)});

      expect((await sut.getTitle(newOutside(2))).inLibrary, isNull);
    });

    test('fails when our own server cannot say whether it has it', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/movie/2': newTitle(2),
        'GET /Items': const ServerUnreachable('silent'),
      });

      await expectLater(sut.getTitle(newOutside(2)), throwsA(isA<ServerUnreachable>()));
    });

    test('of the library lacks the seasons that neither has', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/tv/6': newTitle(6, status: 4),
        'GET /Shows/b/Seasons': {
          'Items': [
            {'IndexNumber': 1},
            {'Name': 'Season Unknown'},
            {'IndexNumber': 3},
          ],
        },
        'GET /Items/b': newOurs('b', 6, type: 'Series'),
        'GET /Items/c': {'Id': 'c', 'Type': 'Series'},
      });

      final outside = await sut.getOutside(const BaseItemDto({'Id': 'b', 'Type': 'Series'}));

      expect(outside!.inLibrary!.id, 'b');
      expect(outside.openSeasons(is4k: false), [2, 4]);
      expect(sut.canAsk(outside.item), isTrue);
      expect(server.to('/Shows/b/Seasons').single.uri.queryParameters['isMissing'], 'false');
      expect(await sut.getOutside(const BaseItemDto({'Id': 'c', 'Type': 'Series'})), isNull);
      expect(server.asked.where((call) => call.startsWith('GET /tv')), hasLength(1));
    });

    test('of the library is asked for beside its seasons', () async {
      final held = Completer<Object?>();
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/tv/6': newTitle(6, status: 4),
        'GET /Shows/b/Seasons': held,
      });

      final outside = sut.getOutside(BaseItemDto(newOurs('b', 6, type: 'Series')));
      await pumpEventQueue();
      expect(server.asked, contains('GET /tv/6'));

      held.completeError(const ServerUnreachable(''));
      await expectLater(outside, throwsA(isA<ServerUnreachable>()));
    });

    test('of the library has what is on its way for it, and its number is looked up once', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/tv/6': {
          ...newTitle(6),
          'mediaInfo': {
            'status': 4,
            'downloadStatus': [
              {
                'downloadId': 'a',
                'episode': {'seasonNumber': 1, 'episodeNumber': 4},
              },
            ],
          },
        },
        'GET /Items/b': newOurs('b', 6, type: 'Series'),
        'GET /Items/c': {'Id': 'c', 'Type': 'Series'},
      });

      expect((await sut.getComing('b'))!.ofEpisode(1, 4), isNotNull);
      await sut.getComing('b');

      expect(server.to('/Items/b'), hasLength(1));
      expect(await sut.getComing('c'), isNull);
      expect(server.asked.where((call) => call.startsWith('GET /tv')), hasLength(2));
    });

    test('of the library can only lack its version in 4K', () async {
      final answers = {'GET /api/v1/movie/6': newTitle(6, status: 5)};
      final film = BaseItemDto(newOurs('b', 6));
      final (server: _, sut: allowed, connection: _, logger: _) = newContext(answers, permissions: 32 | 2048);
      final (:server, :sut, connection: _, logger: _) = newContext(answers);

      final outside = await allowed.getOutside(film);

      expect((outside!.normal.standing, outside.in4k.standing), (Standing.there, Standing.free));
      expect(await sut.getOutside(film), isNull);
      expect(server.asked, isNot(contains('GET /movie/6')));
    });

    test('of the library is looked at by whoever decides on what others asked for', () async {
      final sut = newContext({'GET /api/v1/movie/6': newTitle(6, status: 5)}, permissions: 16).sut;

      expect(await sut.getOutside(BaseItemDto(newOurs('b', 6))), isNotNull);
    });
  });

  group('someone from a cast', () {
    test('is one of ours when they are in the library, however long the service takes', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /Items': {
          'Items': [newOurs('p', 6384, type: 'Person')],
        },
        'GET /api/v1/person/6384': Completer<Object?>(),
      });

      final person = await sut.getPerson(newOutside(6384, kind: OutsideKind.person));

      expect(person.id, 'p');
    });

    test('is one of ours also while the service is away', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /Items': {
          'Items': [newOurs('p', 6384, type: 'Person')],
        },
        'GET /api/v1/person/6384': const ServerUnreachable(''),
      });

      expect((await sut.getPerson(newOutside(6384, kind: OutsideKind.person))).id, 'p');
    });

    test('is asked for otherwise', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({'GET /api/v1/person/6384': recorded('person')});

      final person = await sut.getPerson(newOutside(6384, kind: OutsideKind.person));

      expect((person.name, person.isOutside), ('Keanu Reeves', true));
    });
  });

  group('what is missing around', () {
    final answers = <String, Object?>{
      'GET /api/v1/movie/2': {
        ...newTitle(2),
        'collection': {'id': 77},
      },
      'GET /api/v1/movie/2/recommendations': newPage([newCard(4), newCard(3), newCard(5, status: 5), newCard(2)]),
      'GET /api/v1/tv/2/recommendations': newPage([newCard(2), newCard(4, type: 'tv')]),
      'GET /api/v1/collection/77': {
        'parts': [newCard(1, status: 5), newCard(2), newCard(3), newCard(6, status: 2)],
      },
      'GET /api/v1/person/9/combined_credits': {
        'cast': [newCard(4), newCard(5, status: 6)],
        'crew': <Object?>[],
      },
      'GET /Items/a': newOurs('a', 2),
    };

    for (final (what, item, ids) in [
      ('a film is the rest of its collection, then what is like it', newOutside(2), ['film-3', 'film-6', 'film-4']),
      ('a film of ours is the same', const BaseItemDto({'Id': 'a', 'Type': 'Movie'}), ['film-3', 'film-6', 'film-4']),
      ('a series is what is like it', newOutside(2, kind: OutsideKind.series), ['film-2', 'series-4']),
      ('a person is their work', newOutside(9, kind: OutsideKind.person), ['film-4']),
      (
        'a collection is what it lacks',
        BaseItemDto({...newOurs('c', 77), 'Type': 'BoxSet'}),
        ['film-2', 'film-3', 'film-6'],
      ),
      ('a song is nothing', BaseItemDto({...newOurs('c', 77), 'Type': 'Audio'}), const <String>[]),
    ]) {
      test(what, () async {
        final (server: _, :sut, connection: _, logger: _) = newContext(answers);

        expect((await sut.getMissingAround(item)).map((item) => item.id), [for (final id in ids) 'tmdb-$id']);
      });
    }

    test('a film is asked for in as few trips as there can be, and never twice', () async {
      final held = Completer<Object?>();
      final (:server, :sut, connection: _, logger: _) = newContext({...answers, 'GET /api/v1/movie/2': held});
      Iterable<String> asked() => server.asked.where((call) => call.contains(RegExp('movie|collection')));

      final page = sut.getTitle(newOutside(2));
      final missing = sut.getMissingAround(newOutside(2));
      await pumpEventQueue();
      expect(asked(), unorderedEquals(['GET /movie/2', 'GET /movie/2/recommendations']));

      held.complete(answers['GET /api/v1/movie/2']);
      await Future.wait<Object?>([page, missing]);
      expect(asked().skip(2), ['GET /collection/77']);

      await sut.getMissingAround(newOutside(2));
      expect(asked().skip(3), unorderedEquals(['GET /collection/77', 'GET /movie/2/recommendations']));
    });

    test('has nothing that our own server has and Seerr does not know', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        ...answers,
        'GET /Items': (ApiRequest request) => {
          'Items': switch (request.uri.queryParameters) {
            {'searchTerm': 'Title 3', 'includeItemTypes': 'Movie'} => [newOurs('x', 33), newOurs('y', 3)],
            // Another one with the same name.
            {'searchTerm': 'Title 4', 'includeItemTypes': 'Movie'} => [newOurs('z', 44)],
            _ => const <Object?>[],
          },
        },
      });

      final missing = await sut.getMissingAround(newOutside(2));

      expect(missing.map(numberOf), [6, 4]);
      expect(server.requests.where((request) => request.uri.path == '/Items'), hasLength(3));
    });

    test('is looked up on our own server a few at a time, until there are enough', () async {
      var (now, most) = (0, 0);
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/person/9/combined_credits': {
          'cast': [
            for (var number = 1; number <= 90; number++) {...newCard(number), 'voteCount': 100 - number},
          ],
          'crew': <Object?>[],
        },
        'GET /Items': (ApiRequest request) async {
          most = ++now > most ? now : most;
          await pumpEventQueue();
          now--;
          final number = int.parse(request.uri.queryParameters['searchTerm']!.split(' ').last);
          return {
            'Items': [if (number.isOdd) newOurs('$number', number)],
          };
        },
      });

      final missing = await sut.getMissingAround(newOutside(9, kind: OutsideKind.person));

      expect(missing.map(numberOf), [for (var number = 2; number <= 40; number += 2) number]);
      expect(server.requests.where((request) => request.uri.path == '/Items'), hasLength(40));
      expect(most, titlesAtOnce);
    });

    test('is not known without our own server', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        ...answers,
        'GET /Items': const ServerUnreachable(''),
      });

      await expectLater(sut.getMissingAround(newOutside(2)), throwsA(isA<ServerUnreachable>()));
    });

    test('nobody asks for without the service, or without a number', () async {
      final (:server, :sut, connection: _, logger: _) = newContext(answers, isConnected: false);
      final (server: _, sut: connected, connection: _, logger: _) = newContext(answers);

      expect(await sut.getMissingAround(const BaseItemDto({'Id': 'a', 'Type': 'Movie'})), isEmpty);
      expect(server.requests, isEmpty);
      expect(
        await connected.getMissingAround(
          const BaseItemDto({'Id': 'x', 'Type': 'Movie', 'ProviderIds': <String, Object?>{}}),
        ),
        isEmpty,
      );
    });
  });

  group('what may be asked for', () {
    for (final (permissions, film, series, film4k, series4k) in [
      (32, true, true, false, false),
      (32 | 1024, true, true, true, false),
      (0, false, false, false, false),
      (2, true, true, true, false),
    ]) {
      test('with $permissions, where films but not series are taken in 4K', () async {
        final (server: _, :sut, :connection, logger: _) = newContext(const {}, permissions: permissions);
        expect(sut.canAsk(newOutside(1)), isFalse);
        await connection.refreshPerson();

        bool canAsk(OutsideKind kind, {bool is4k = false}) => sut.canAsk(newOutside(1, kind: kind), is4k: is4k);

        expect(canAsk(OutsideKind.film), film);
        expect(canAsk(OutsideKind.series), series);
        expect(canAsk(OutsideKind.film, is4k: true), film4k);
        expect(canAsk(OutsideKind.series, is4k: true), series4k);
        expect(canAsk(OutsideKind.person), isFalse);
        expect(sut.canAsk(const BaseItemDto({'Id': 'a', 'Type': 'Movie'})), isFalse);
      });
    }
  });

  group('asking for something', () {
    final film = OutsideTitle(item: newOutside(9));

    test('is done when it is taken', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        _ask: ApiResponse(201, newRequest(1)),
        'GET /api/v1/movie/9': newTitle(9, status: 2, requests: [newRequest(1)]),
      });

      await sut.ask(film, is4k: false);
      await pumpEventQueue();

      expect(server.to('/api/v1/request').single.body, {'mediaType': 'movie', 'mediaId': 9, 'is4k': false});
      expect(sut.reportOf(film.item).standing, Standing.waiting);
      expect(sut.revision.value, 1);
    });

    for (final (reason, answer, requests, refusal) in [
      ('it got lost, but arrived', const ServerUnreachable('silent'), [newRequest(1)], null),
      ('it got lost', const ServerUnreachable('silent'), const <Map<String, Object?>>[], Refusal.silent),
      ('a press before this one did it', recorded('ask-already-asked'), [newRequest(1)], null),
      ('someone else did it', recorded('ask-already-asked'), [newRequest(1, asker: 3)], Refusal.taken),
      ('they have one in 4K', recorded('ask-already-asked'), [newRequest(1, is4k: true)], Refusal.taken),
      ('it was declined once', recorded('ask-already-asked'), [newRequest(1, status: 3)], Refusal.taken),
      ('it is too much', recorded('ask-limit-films'), const <Map<String, Object?>>[], Refusal.limitUsed),
    ]) {
      test('${refusal == null ? 'is done' : 'fails as ${refusal.name}'} when $reason', () async {
        final (server: _, :sut, connection: _, logger: _) = newContext({
          _ask: answer,
          'GET /api/v1/movie/9': newTitle(9, status: 2, requests: requests),
        });

        final asked = sut.ask(film, is4k: false);

        await (refusal == null ? expectLater(asked, completes) : expectLater(asked, refuses(refusal)));
        expect(sut.own.entries, refusal == null ? hasLength(1) : isEmpty);
      });
    }

    test('fails when nobody can say whether it arrived', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        _ask: const ServerUnreachable('silent'),
        'GET /api/v1/movie/9': const ServerUnreachable('silent'),
      });

      await expectLater(sut.ask(film, is4k: false), refuses(Refusal.silent));
    });

    group('of a series that Sonarr has to be told about', () {
      const lookup = 'GET /api/v1/service/sonarr/lookup/9';
      final series = OutsideTitle(item: newOutside(9, kind: OutsideKind.series), isMatched: false);

      test('says which one it is', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          lookup: [
            {'tvdbId': 5, 'title': 'Ashfall', 'year': 2026},
          ],
          _ask: ApiResponse(201, newRequest(1, seasons: [1])),
          'GET /api/v1/tv/9': newTitle(9),
        });

        final [match] = await sut.getMatches(series);
        await sut.ask(series, is4k: false, seasons: [1], match: match);

        expect(server.to('/api/v1/request').single.body, containsPair('tvdbId', 5));
      });

      // It has the same answer for no Sonarr, one that is away, and nothing by that name.
      for (final (state, answer) in <(String, Object?)>[
        (
          'finds nothing',
          const ApiResponse(500, {'message': 'Something went wrong trying to fetch series information'}),
        ),
        ('is not there', const ApiResponse(404, {'message': 'No sonarr server has been setup'})),
        ('finds nothing that has a number', const <Object?>[]),
      ]) {
        test('cannot be done while it $state', () async {
          final (server: _, :sut, connection: _, logger: _) = newContext({lookup: answer});

          await expectLater(sut.getMatches(series), refuses(Refusal.noMatch));
        });
      }
    });

    group('of a series', () {
      OutsideTitle newSeries({int asker = 2, bool is4k = false}) => OutsideTitle(
        item: newOutside(9, kind: OutsideKind.series),
        normal: Report(
          standing: Standing.waiting,
          requests: [
            TitleRequest(
              id: 4,
              title: (kind: OutsideKind.series, number: 9),
              status: RequestStatus.waiting,
              is4k: is4k,
              askerId: asker,
              askerName: 'someone',
              askedAt: DateTime.utc(2026),
              changedAt: DateTime.utc(2026),
              seasons: const [3],
            ),
          ],
        ),
      );
      const change = 'PUT /api/v1/request/4';

      test('adds to their request that still waits', () async {
        final (:server, :sut, :connection, logger: _) = newContext({change: recorded('ask-seasons')});
        await connection.refreshPerson();

        await sut.ask(newSeries(), is4k: false, seasons: [1, 2]);

        expect(server.to('/api/v1/request/4').single.body, {
          'mediaType': 'tv',
          'seasons': [1, 2, 3],
        });
        expect(server.to('/api/v1/request'), isEmpty);
      });

      for (final (taken, refusal) in [
        ([1, 2], Refusal.nothingLeft),
        ([2], Refusal.partlyTaken),
        (const <int>[], null),
      ]) {
        test('${refusal == null ? 'is done' : 'fails as ${refusal.name}'} when someone else took $taken', () async {
          Object? answer(ApiRequest request) {
            final wanted = (request.body! as Map<String, Object?>)['seasons']! as List<Object?>;
            return newRequest(4, seasons: [...wanted.cast<int>().where((season) => !taken.contains(season))]);
          }

          final (server: _, :sut, :connection, logger: _) = newContext({change: answer, _ask: answer});
          await connection.refreshPerson();

          for (final asker in [2, 3]) {
            final asked = sut.ask(newSeries(asker: asker), is4k: false, seasons: [1, 2]);

            await (refusal == null ? expectLater(asked, completes) : expectLater(asked, refuses(refusal)));
          }
        });
      }

      test('asks anew when that was decided meanwhile', () async {
        final (:server, :sut, :connection, logger: _) = newContext({
          change: const ApiResponse(409, {'message': 'Only pending requests can be modified.'}),
          _ask: recorded('ask-seasons'),
        });
        await connection.refreshPerson();

        await sut.ask(newSeries(), is4k: false, seasons: [1]);

        expect(server.to('/api/v1/request').single.body, containsPair('seasons', [1]));
      });

      test('leaves the request of someone else alone', () async {
        final (:server, :sut, :connection, logger: _) = newContext({_ask: recorded('ask-seasons')});
        await connection.refreshPerson();

        await sut.ask(newSeries(asker: 3), is4k: false, seasons: [1]);

        expect(server.to('/api/v1/request/4'), isEmpty);
      });

      for (final (seasons, isDone) in [
        ([1, 3], true),
        ([3], false),
      ]) {
        test('${isDone ? 'arrived' : 'got lost'} when season $seasons are asked for afterwards', () async {
          final (server: _, :sut, :connection, logger: _) = newContext({
            change: const ServerUnreachable('silent'),
            'GET /api/v1/tv/9': newTitle(9, status: 2, requests: [newRequest(4, seasons: seasons)]),
          });
          await connection.refreshPerson();

          final asked = sut.ask(newSeries(), is4k: false, seasons: [1]);

          await (isDone ? expectLater(asked, completes) : expectLater(asked, refuses(Refusal.silent)));
        });
      }
    });
  });

  group('deciding', () {
    RequestEntry newEntry({Standing standing = Standing.waiting, OutsideKind kind = OutsideKind.film}) => (
      request: TitleRequest(
        id: 4,
        title: (kind: kind, number: 9),
        status: RequestStatus.waiting,
        is4k: false,
        askerId: 3,
        askerName: 'someone',
        askedAt: DateTime.utc(2026),
        changedAt: DateTime.utc(2026),
      ),
      report: Report(standing: standing),
    );

    for (final (what, entry, isApproved, call) in [
      ('approves', newEntry(), true, 'POST /request/4/approve'),
      ('declines', newEntry(), false, 'POST /request/4/decline'),
      ('takes away one for a film that is there', newEntry(standing: Standing.there), false, 'DELETE /request/4'),
      ('takes away one for a film that is blocked', newEntry(standing: Standing.blocked), false, 'DELETE /request/4'),
      ('approves one for a film that is there', newEntry(standing: Standing.there), true, 'POST /request/4/approve'),
      (
        'declines one for a series that is there',
        newEntry(standing: Standing.there, kind: OutsideKind.series),
        false,
        'POST /request/4/decline',
      ),
    ]) {
      test(what, () async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          'POST /api/v1/request/4/approve': recorded('approve'),
          'POST /api/v1/request/4/decline': recorded('approve'),
          'DELETE /api/v1/request/4': recorded('withdraw'),
          _count: {'pending': 1},
        }, permissions: 2);

        await sut.decide(entry, isApproved: isApproved);
        await pumpEventQueue();

        expect(server.asked.where((call) => !call.startsWith('GET')), [call]);
        expect((sut.waiting.value, sut.acts.value, sut.isSettled(entry.request)), (1, 1, true));
      });
    }

    for (final is4k in [false, true]) {
      for (final (where, here, there, call) in [
        ('only in Plex', 1, 5, 'DELETE /request/4'),
        ('only in Jellyfin', 5, 2, 'POST /request/4/decline'),
      ]) {
        test('declines a film $where in ${is4k ? '4K' : 'ordinary quality'} according to Seerr', () async {
          final request = newRequest(4, asker: 3, is4k: is4k);
          final media = {
            'tmdbId': 9,
            'status': is4k ? there : here,
            'status4k': is4k ? here : there,
            'seerrStatus': is4k ? here : there,
            'seerrStatus4k': is4k ? there : here,
          };
          final (:server, :sut, connection: _, logger: _) = newContext({
            'GET /api/v1/request': {
              'results': [
                {...request, 'media': media},
              ],
            },
            'POST /api/v1/request/4/decline': recorded('approve'),
            'DELETE /api/v1/request/4': recorded('withdraw'),
          }, permissions: 2);

          final list = sut.newRequestList(RequestFilter.waiting);
          await list.ensure(0);
          expect(list[0]!.report.standing, here == 5 ? Standing.there : Standing.waiting);
          await sut.decide(list[0]!, isApproved: false);
          expect(server.asked.where((call) => !call.startsWith('GET')), [call]);
        });
      }
    }

    test('looks again after a no, because someone else was quicker', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        'POST /api/v1/request/4/approve': recorded('approve-too-late'),
        'GET /api/v1/movie/9': newTitle(9, status: 3, requests: [newRequest(4, status: 2, asker: 3)]),
      }, permissions: 2);

      await expectLater(sut.decide(newEntry(), isApproved: true), refuses(Refusal.decided));
      await pumpEventQueue();

      expect(sut.reportOf(newOutside(9)).standing, Standing.approved);
      expect(server.asked, contains('GET /request/count'));
      expect((sut.acts.value, sut.isSettled(newEntry().request)), (1, true));
    });

    test('leaves it waiting when the answer never came', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'POST /api/v1/request/4/approve': const ServerUnreachable(''),
      }, permissions: 2);

      await expectLater(sut.decide(newEntry(), isApproved: true), throwsException);

      expect(sut.isSettled(newEntry().request), isFalse);
    });

    test('tries again, and takes back', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        'POST /api/v1/request/4/retry': recorded('approve'),
        'DELETE /api/v1/request/4': recorded('withdraw'),
      });

      await sut.retry(newEntry().request);
      await sut.withdraw(newEntry().request);

      expect(server.asked.where((call) => !call.startsWith('GET')), ['POST /request/4/retry', 'DELETE /request/4']);
    });
  });

  group('how many wait', () {
    test('only concerns those who decide', () async {
      final (:server, :sut, connection: _, logger: _) = newContext(const {});
      final (server: _, sut: other, connection: _, logger: _) = newContext(const {}, permissions: 16);

      await sut.countWaiting();
      await other.countWaiting();

      expect((sut.waiting.value, other.waiting.value), (0, 2));
      expect(server.asked, isNot(contains('GET /request/count')));
    });

    test('stays when nobody answers, and goes with the connection', () async {
      final (:server, :sut, :connection, logger: _) = newContext(const {}, permissions: 2);
      await sut.countWaiting();
      server.answers[_count] = 503;

      await sut.countWaiting();
      expect(sut.waiting.value, 2);

      await connection.disconnect();
      await sut.countWaiting();
      expect(sut.waiting.value, 0);
    });
  });

  group('a limit', () {
    Map<String, Object?> newQuota({int? limit, int used = 0, int? days = 7}) => {
      'limit': ?limit,
      'used': used,
      'days': ?days,
    };

    ({SeerrServer server, Requests sut, SeerrConnection connection, MemoryLogger logger}) newLimited(
      Map<String, Object?> quota, {
      List<Map<String, Object?>> requests = const [],
    }) => newContext({
      'GET /api/v1/user/2/quota': {'movie': quota, 'tv': quota},
      'GET /api/v1/user/2/requests': {'results': requests},
    });

    test('is none without one, or without an answer', () async {
      final (server: _, sut: free, connection: _, logger: _) = newLimited(newQuota());
      final (server: _, sut: silent, connection: _, logger: _) = newContext(const {});

      expect((await free.getAllowance(OutsideKind.film)).left, isNull);
      expect((await silent.getAllowance(OutsideKind.film)).left, isNull);
    });

    test('two film pages share the new limit after a slow answer from before a request', () async {
      final late = Completer<Object?>();
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/user/2/quota': Sequence([
          late,
          {'movie': newQuota(limit: 2, used: 2, days: null)},
        ]),
        _ask: ApiResponse(201, newRequest(1)),
        'GET /api/v1/movie/9': newTitle(9, status: 2, requests: [newRequest(1)]),
      });
      final first = sut.getAllowance(OutsideKind.film);
      await pumpEventQueue();
      await sut.ask(OutsideTitle(item: newOutside(9)), is4k: false);
      final second = sut.getAllowance(OutsideKind.film);
      await pumpEventQueue();
      expect(server.to('/api/v1/user/2/quota'), hasLength(1));
      late.complete({'movie': newQuota(limit: 2, used: 1)});
      expect((await first).left, 0);
      expect((await second).left, 0);
      expect(server.to('/api/v1/user/2/quota'), hasLength(2));
    });

    test('that is used up still counts when nobody can say until when', () async {
      final (:server, :sut, connection: _, logger: _) = newLimited(newQuota(limit: 2, used: 2));
      server.answers['GET /api/v1/user/2/requests'] = const ServerUnreachable('');

      final allowance = await sut.getAllowance(OutsideKind.film);

      expect((allowance.left, allowance.nextOn), (0, null));
    });

    test('that is not used up says how much is left, and asks nothing else', () async {
      final (:server, :sut, connection: _, logger: _) = newLimited(newQuota(limit: 5, used: 2));

      final allowance = await sut.getAllowance(OutsideKind.film);

      expect((allowance.left, allowance.nextOn), (3, null));
      expect(server.to('/api/v1/user/2/requests'), isEmpty);
    });

    for (final (what, kind, quota, requests, day) in [
      (
        'the first film no longer counts',
        OutsideKind.film,
        newQuota(limit: 2, used: 2),
        [
          newRequest(20),
          newRequest(18),
          newRequest(17, status: 3),
          newRequest(16, seasons: [1]),
          newRequest(2),
        ],
        25,
      ),
      (
        'enough seasons no longer count',
        OutsideKind.series,
        newQuota(limit: 3, used: 4),
        [
          newRequest(21, seasons: [1, 2]),
          newRequest(19, seasons: [1]),
          newRequest(18, seasons: [1]),
        ],
        26,
      ),
      ('nobody knows', OutsideKind.film, newQuota(limit: 2, used: 2), const <Map<String, Object?>>[], null),
      ('it is for good', OutsideKind.film, newQuota(limit: 2, used: 2, days: null), [newRequest(20)], null),
    ]) {
      test('that is used up lasts until $what', () async {
        final (server: _, :sut, connection: _, logger: _) = newLimited(quota, requests: requests);

        final allowance = await sut.getAllowance(kind);

        expect(allowance.left, 0);
        expect(allowance.nextOn, day == null ? null : DateTime.utc(2026, 12, day));
      });
    }
  });

  group('a list of requests', () {
    for (final (filter, path, query) in [
      (RequestFilter.own, '/api/v1/user/2/requests', null),
      (RequestFilter.all, '/api/v1/request', 'all'),
      (RequestFilter.waiting, '/api/v1/request', 'pending'),
    ]) {
      test('of ${filter.name} comes in pages', () async {
        final (:server, :sut, connection: _, logger: _) = newContext({'GET $path': recorded('requests-own')});
        final list = sut.newRequestList(filter);

        await list.ensure(0);

        expect((list.total, list[0]?.request.askerId), (5, 2));
        expect(server.to(path).single.uri.queryParameters['filter'], query);
      });
    }

    test('is asked for once by all who show it, until something changes', () async {
      final (:server, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/request': recorded('requests-own'),
        'DELETE /api/v1/request/4': recorded('withdraw'),
        'GET /api/v1/movie/9': newTitle(9),
      });
      final lists = [for (var i = 0; i < 2; i++) sut.newRequestList(RequestFilter.waiting)];
      await Future.wait([for (final list in lists) list.ensure(0)]);
      expect(server.to('/api/v1/request'), hasLength(1));
      expect(lists.map((list) => list.total), [5, 5]);

      final before = lists.first.renew();
      await sut.withdraw(
        TitleRequest(
          id: 4,
          title: (kind: OutsideKind.film, number: 9),
          status: RequestStatus.waiting,
          is4k: false,
          askerId: 2,
          askerName: 'someone',
          askedAt: DateTime.utc(2026),
          changedAt: DateTime.utc(2026),
        ),
      );
      final after = lists.last.renew();
      await Future.wait([before, after]);
      expect(server.to('/api/v1/request'), hasLength(3));
    });

    test('says how it stands with its titles, of which the furthest request counts and none in 4K', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/request': {
          'pageInfo': const {'results': 3},
          'results': [
            {
              ...newRequest(1, number: 7, is4k: true),
              'media': const {'tmdbId': 7, 'status': 5, 'status4k': 2},
            },
            {
              ...newRequest(2, number: 9),
              'media': const {'tmdbId': 9, 'status': 2},
            },
            {
              ...newRequest(3, number: 9, status: 2),
              'media': const {'tmdbId': 9, 'status': 3},
            },
          ],
        },
      });

      await sut.newRequestList(RequestFilter.all).ensure(0);

      expect(sut.reportOf(newOutside(7)).standing, Standing.free);
      expect(sut.reportOf(newOutside(9)).standing, Standing.approved);
    });

    group('that is asked for again', () {
      Future<({SeerrServer server, Requests sut, PagedList<RequestEntry> list})> openList(RequestFilter filter) async {
        final (:server, :sut, connection: _, logger: _) = newContext({
          'GET /api/v1/request': {
            'pageInfo': const {'results': 2},
            'results': [newRequest(4, asker: 3), newRequest(5, number: 8)],
          },
          'POST /api/v1/request/4/approve': recorded('approve'),
          'DELETE /api/v1/request/4': recorded('withdraw'),
          'GET /api/v1/movie/9': newTitle(9),
        }, permissions: 2);
        final list = sut.newRequestList(filter);
        await list.ensure(0);
        server.answers['GET /api/v1/request'] = const ServerUnreachable('');
        return (server: server, sut: sut, list: list);
      }

      List<int> idsIn(PagedList<RequestEntry> list) => [for (var i = 0; i < list.total!; i++) list[i]!.request.id];

      test('has what was decided, but not among those that wait', () async {
        final (server: _, :sut, list: waiting) = await openList(RequestFilter.waiting);
        final (server: _, sut: other, list: all) = await openList(RequestFilter.all);

        await sut.decide(waiting[0]!, isApproved: true);
        await other.decide(all[0]!, isApproved: true);
        sut.renewList(waiting, RequestFilter.waiting);
        other.renewList(all, RequestFilter.all);

        expect(
          [idsIn(waiting), idsIn(all)],
          [
            [5],
            [4, 5],
          ],
        );
        expect((other.standingOf(all[0]!), other.standingOf(all[1]!)), (Standing.approved, Standing.waiting));
      });

      test('lacks what was taken back', () async {
        final (server: _, :sut, :list) = await openList(RequestFilter.all);

        await sut.withdraw(list[0]!.request);
        sut.renewList(list, RequestFilter.all);

        expect(idsIn(list), [5]);
      });

      test('does not claim to know what someone else decided', () async {
        final (:server, :sut, :list) = await openList(RequestFilter.all);
        server.answers['POST /api/v1/request/4/approve'] = recorded('approve-too-late');

        await expectLater(sut.decide(list[0]!, isApproved: true), refuses(Refusal.decided));
        sut.renewList(list, RequestFilter.all);

        expect(idsIn(list), [4, 5]);
        expect(sut.standingOf(list[0]!), isNull);
      });
    });
  });

  group('a row of Discover', () {
    test('shows the start of its list', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/discover/trending': newPage([for (var i = 0; i < 20; i++) newCard(i)], pages: 3),
      });
      final row = sut.newShelf((id: 4, kind: ShelfKind.trending, name: null, list: SeerrList.trending));

      await row.load();

      expect((row.id, row.isLazy, row.hasMore), ('outside 4', true, true));
      expect(row.items.value, hasLength(20));
      expect(row.whole!().total, 40);
    });

    test('has genres, studios and networks to choose from', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/genres/movie': recorded('genres-of-films'),
      });
      Future<OutsideKind?> firstOf(ShelfKind kind) async {
        final row = sut.newShelf((id: 6, kind: kind, name: null, list: null));
        await row.ensure();
        return row.items.value!.first.outside?.kind;
      }

      expect(await firstOf(ShelfKind.filmGenres), OutsideKind.filmGenre);
      expect(await firstOf(ShelfKind.studios), OutsideKind.studio);
      expect(await firstOf(ShelfKind.networks), OutsideKind.network);
    });

    test('is empty without its names', () async {
      final (server: _, :sut, connection: _, logger: _) = newContext({
        'GET /api/v1/genres/movie': const ServerUnreachable(''),
      });

      final row = sut.newShelf((id: 6, kind: ShelfKind.filmGenres, name: null, list: null));
      await row.ensure();

      expect(row.items.value, isEmpty);
      expect(row.failure.value, isA<SeerrUnreachable>());
    });
  });
}
