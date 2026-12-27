import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fakes.dart';
import 'memory_files.dart';
import 'names.dart';

final _now = DateTime.utc(2026, 6, 10, 20);

Map<String, Object?> _newPage(List<Map<String, Object?>> items) => {'Items': items, 'TotalRecordCount': items.length};

Map<String, Object?> _newView(String id, CollectionType? type) => {
  'Id': id,
  'Name': id,
  'Type': 'CollectionFolder',
  'CollectionType': ?type?.value,
};

Map<String, Object?> _newShowing(String id, String name, {required int start, int length = 60}) => {
  'Id': id,
  'Name': name,
  'Type': 'Program',
  'StartDate': _now.add(Duration(minutes: start)).toIso8601String(),
  'EndDate': _now.add(Duration(minutes: start + length)).toIso8601String(),
};

({Search sut, FakeServer server, MemoryLogger logger}) _newContext(
  Map<String, Object?> answers, {
  BaseItemDto? library,
  Shelf? Function(String term, List<Shelf> above)? beyond,
}) {
  final server = FakeServer(answers);
  final logger = MemoryLogger();
  final sut = Search(
    background: testBackground,
    client: server.client(),
    logger: logger,
    now: () => _now,
    library: library,
    beyond: beyond,
  );
  return (sut: sut, server: server, logger: logger);
}

List<String> _kindsOf(List<Shelf> rows) => [for (final row in rows) row.all!.kinds.map((kind) => kind.value).join('+')];

/// A search with these [names] on the device.
Future<({Search sut, FakeServer server, TitleNames names})> _newGuessing(
  List<String> names, {
  Map<String, Object?> policy = const {},
  Set<int> gone = const {},
  Set<String> begun = const {},
  BaseItemDto? library,
}) async {
  final server = FakeServer({
    'GET /UserViews': _newPage([_newView('films', CollectionType.movies)]),
    'GET /Users/Me': {'Id': 'u1', 'Name': 'Someone', 'Policy': policy},
    'GET /Items': (ApiRequest request) {
      final ids = request.uri.queryParametersAll['ids'];
      return _newPage([
        for (var number = 0; number < names.length; number++)
          if (!gone.contains(number) && (ids?.contains(idOf(number)) ?? true))
            {'Id': idOf(number), 'Name': names[number], 'Type': 'Movie', if (ids != null) 'ProductionYear': 1995},
      ]);
    },
  });
  final client = server.client();
  final profile = Profile(client: client, logger: MemoryLogger());
  final titles = TitleNames(
    background: testBackground,
    client: client,
    files: MemoryFiles(),
    accountId: 's1/u1',
    profile: profile,
    isKnown: () => true,
    now: () => _now,
    logger: MemoryLogger(),
  );
  await profile.load();
  titles.start(isBusy: () => false);
  addTearDown(titles.stop);
  final isThere = Completer<void>();
  titles
    ..revision.listen((_) => titles.index == null || isThere.isCompleted ? null : isThere.complete())
    ..want();
  await isThere.future;
  server.requests.clear();
  final sut = Search(
    background: testBackground,
    client: client,
    logger: MemoryLogger(),
    now: () => _now,
    library: library,
    names: titles,
    begun: begun,
  );
  return (sut: sut, server: server, names: titles);
}

List<String> _namesOf(Shelf shelf) => [for (final item in shelf.items.value ?? const <BaseItemDto>[]) item.name!];

void main() {
  group('guess', () {
    test('has titles at once, without asking the server', () async {
      final ctx = await _newGuessing(['Heat', 'Into the Dark', 'Dark City']);

      final guess = ctx.sut.guess('dark')!;

      expect(_namesOf(guess.shelf), ['Dark City', 'Into the Dark']);
      expect(ctx.server.requests, isEmpty);
    });

    test('says what the number keys mean, and what else they can', () async {
      final ctx = await _newGuessing(['Dark City', 'Dark Waters', 'East of Eden', 'Fargo']);

      final guess = ctx.sut.guess(keysOf('327'))!;

      expect([guess.reading, ...guess.words], ['dar', 'dark', 'east', 'fargo']);
    });

    test('shows the whole cards once the server has sent them, also for the next press', () async {
      final ctx = await _newGuessing(['Heat', 'Hereafter']);

      final guess = ctx.sut.guess('he')!;
      await guess.shelf.ensure();
      expect(guess.shelf.items.value!.map((item) => item.productionYear), [1995, 1995]);

      expect(ctx.sut.guess('hea')!.shelf.items.value!.single.productionYear, 1995);
    });

    test('drops what the server no longer has, for good', () async {
      final gone = <int>{};
      final ctx = await _newGuessing(['Heat', 'Hereafter'], gone: gone);
      gone.add(0);

      final guess = ctx.sut.guess('he')!;
      expect(_namesOf(guess.shelf), ['Heat', 'Hereafter']);
      await guess.shelf.ensure();

      expect(_namesOf(guess.shelf), ['Hereafter']);
      await pumpEventQueue();
      expect(ctx.sut.guess('heat'), isNull);
    });

    test('puts first what somebody is in the middle of', () async {
      final ctx = await _newGuessing(['Dark City', 'Dark Waters'], begun: {idOf(1)});

      expect(_namesOf(ctx.sut.guess('dark')!.shelf), ['Dark Waters', 'Dark City']);
    });

    test('is null when no name fits, or there are none', () async {
      final ctx = await _newGuessing(['Heat']);

      expect(ctx.sut.guess('zzz'), isNull);
      expect(_newContext({}).sut.guess('heat'), isNull);
    });

    test('stays inside a library', () async {
      final ctx = await _newGuessing(['Heat'], library: BaseItemDto(_newView('other', CollectionType.movies)));

      expect(ctx.sut.guess('heat'), isNull);
    });

    test('names nothing to somebody with an age limit before the server has', () async {
      final gone = <int>{};
      final ctx = await _newGuessing(['Heat', 'Hereafter'], policy: {'MaxParentalRating': 6}, gone: gone);
      gone.add(0);

      final guess = ctx.sut.guess(keysOf('43'))!;
      expect((guess.shelf.items.value, guess.reading, guess.words.isEmpty, guess.next), (null, null, true, null));

      await guess.shelf.ensure();
      expect((_namesOf(guess.shelf).single, guess.reading), ('Hereafter', 'he'));
    });

    test('names to them nothing that was theirs a moment ago, until the server says so again', () async {
      final gone = <int>{};
      final ctx = await _newGuessing(['Heat', 'Heat Wave'], policy: {'MaxParentalRating': 6}, gone: gone);
      await ctx.sut.guess('he')!.shelf.ensure();
      gone.add(0);

      final guess = ctx.sut.guess('hea')!;
      expect((guess.shelf.items.value, guess.words.isEmpty), (null, true));

      await guess.shelf.ensure();
      expect(_namesOf(guess.shelf), ['Heat Wave']);
    });
  });

  group('understand', () {
    test('takes the name that comes closest', () async {
      final ctx = await _newGuessing(['Paper Satellites']);

      expect(await ctx.sut.understand(['paper satelites']), 'paper satellites');
      expect(ctx.server.requests, isEmpty);
    });

    test('does that beside the interface where there are many names', () async {
      final ctx = await _newGuessing([
        for (var number = 0; number < 499; number++) 'Paper Number $number and its Sequel',
      ]);

      expect(await ctx.sut.understand(['papper number 7 and its sequel']), 'paper number 7 and its sequel');
    });

    test('takes the first when no name comes close, or there are none', () async {
      final ctx = await _newGuessing(['Heat']);

      expect(await ctx.sut.understand(['quicksilver', 'quick silver']), 'quicksilver');
      expect(await ctx.sut.understand(['het']), 'het');
    });

    test('names no title to somebody with an age limit that the server keeps from them', () async {
      final gone = <int>{};
      final ctx = await _newGuessing(
        ['Paper Satellites', 'Harbour Lights'],
        policy: {'MaxParentalRating': 6},
        gone: gone,
      );
      gone.add(0);

      expect(await ctx.sut.understand(['paper satelites']), 'paper satelites');
      expect(await ctx.sut.understand(['harbor lights']), 'harbour lights');
    });
  });

  group('find', () {
    test('asks the server for what the number keys most likely mean', () async {
      final ctx = await _newGuessing(['Dark City', 'East of Eden']);
      final guess = ctx.sut.guess(keysOf('3275'));

      final [first, films, ...] = await ctx.sut.find(keysOf('3275'), guess: guess);
      await films.load();

      expect(first, same(guess!.shelf));
      expect(ctx.server.to('/Items').last.uri.queryParameters['searchTerm'], 'dark');
    });

    test('asks again for what the keys mean once there are names, and leaves out what those found', () async {
      final ctx = await _newGuessing(['Dark City', 'East of Eden']);
      final keys = keysOf('3275');
      final shown = Shelves()..show(await ctx.sut.find(keys));
      await shown.answer;
      expect(ctx.server.to('/Items').last.uri.queryParameters['searchTerm'], '3275');
      expect(_namesOf(shown.visible.value!.first), ['Dark City', 'East of Eden']);

      shown.show(await ctx.sut.find(keys, guess: ctx.sut.guess(keys)));
      await shown.ensure();

      final terms = ctx.server.to('/Items').map((request) => request.uri.queryParameters['searchTerm']);
      expect(terms.nonNulls.last, 'dark');
      expect(shown.visible.value!.take(2).map(_namesOf), [
        ['Dark City'],
        ['East of Eden'],
      ]);
    });

    test('asks for the digits when no name fits', () async {
      final ctx = await _newGuessing(['Heat']);

      final rows = await ctx.sut.find(keysOf('1917'));
      await rows.first.load();

      expect(ctx.server.to('/Items').last.uri.queryParameters['searchTerm'], '1917');
    });

    test('shows no title twice', () async {
      final ctx = await _newGuessing(['Heat', 'Alien']);

      final [_, films, ...] = await ctx.sut.find('heat', guess: ctx.sut.guess('heat'));

      await films.load();

      expect(_namesOf(films), ['Alien']);
    });

    test('looks for what the libraries can hold, in a fixed order', () async {
      final ctx = _newContext({
        'GET /UserViews': _newPage([_newView('tv', CollectionType.tvshows), _newView('films', CollectionType.movies)]),
      });

      expect(_kindsOf(await ctx.sut.find('ha')), ['Movie', 'Series', 'Episode', 'Person', 'Studio']);
      expect(ctx.server.to('/UserViews').single.uri.queryParameters['includeHidden'], 'true');
    });

    test('shares one row between videos of both kinds', () async {
      final ctx = _newContext({
        'GET /UserViews': _newPage([
          _newView('home', CollectionType.homevideos),
          _newView('clips', CollectionType.musicvideos),
        ]),
      });

      expect(_kindsOf(await ctx.sut.find('ha')), contains('Video+MusicVideo'));
    });

    test('stays inside a library', () async {
      final ctx = _newContext({
        'GET /Items': _newPage(const []),
      }, library: BaseItemDto(_newView('films', CollectionType.movies)));

      final rows = await ctx.sut.find('ha');
      await rows.single.load();

      final query = ctx.server.requests.single.uri.queryParameters;
      expect((query['parentId'], query['includeItemTypes'], query['searchTerm']), ('films', 'Movie', 'ha'));
    });

    test('finds something else for the same words in one library than everywhere', () async {
      final server = FakeServer({
        'GET /UserViews': _newPage([_newView('films', CollectionType.movies)]),
        'GET /Items': (ApiRequest request) => _newPage([
          {'Id': request.uri.queryParameters['parentId'] ?? 'anywhere', 'Type': 'Movie'},
        ]),
        'GET /Persons': _newPage(const []),
        'GET /Studios': _newPage(const []),
      });
      Future<List<Shelf>> find(BaseItemDto? library) => Search(
        background: testBackground,
        client: server.client(),
        logger: MemoryLogger(),
        now: () => _now,
        library: library,
      ).find('ha');
      final shown = Shelves()..show(await find(const BaseItemDto({'Id': 'films', 'CollectionType': 'movies'})));
      await shown.answer;
      expect(shown.visible.value!.single.items.value!.single.id, 'films');

      shown.show(await find(null));
      await shown.answer;

      expect(shown.visible.value!.first.items.value!.single.id, 'anywhere');
    });

    test('looks for everything when nobody knows which libraries there are, and asks again', () async {
      final ctx = _newContext({'GET /UserViews': const ServerUnreachable('')});

      expect(await ctx.sut.find('ha'), hasLength(17));
      expect(ctx.logger.errors, hasLength(1));
      ctx.server.answers['GET /UserViews'] = _newPage([_newView('books', CollectionType.books)]);

      expect(_kindsOf(await ctx.sut.find('ha')), ['Person', 'Studio', 'AudioBook', 'Book']);
      await ctx.sut.find('har');
      expect(ctx.server.to('/UserViews'), hasLength(2));
    });

    test('shows the next showing of a programme, best matches first', () async {
      final ctx = _newContext({
        'GET /Items': _newPage([
          _newShowing('late', 'News', start: 300),
          _newShowing('over', 'News', start: -90),
          _newShowing('now', 'News', start: -10),
          _newShowing('other', 'News Quiz', start: -30),
          _newShowing('gone', 'Old News', start: -300),
        ]),
      }, library: BaseItemDto(_newView('tv', CollectionType.livetv)));

      final row = (await ctx.sut.find('news')).first;
      await row.load();

      expect(row.items.value!.map((programme) => programme.id), ['now', 'other']);
      expect(row.hasMore, isFalse);
    });
  });

  test('finds channels in Live TV, which older servers do not look for there', () async {
    final ctx = _newContext({
      'GET /Items': _newPage(const []),
    }, library: BaseItemDto(_newView('tv', CollectionType.livetv)));

    final rows = await ctx.sut.find('ha');
    await rows.last.load();

    final query = ctx.server.requests.single.uri.queryParameters;
    expect((query['includeItemTypes'], query['parentId']), ('LiveTvChannel', null));
    expect(rows.last.all!.parentId, isNull, reason: 'and neither does all of the row');
  });

  group('what the library does not have', () {
    final films = _newPage([_newView('films', CollectionType.movies)]);

    test('comes last, and knows what is above it', () async {
      late List<Shelf> known;
      final beyond = Shelf.of(const [], id: 'beyond', kind: ShelfKind.notInLibrary);
      final ctx = _newContext(
        {'GET /UserViews': films, 'GET /Items': _newPage(const [])},
        beyond: (term, above) {
          known = above;
          return term == 'ha' ? beyond : null;
        },
      );

      final rows = await ctx.sut.find('ha');
      expect(rows.last, same(beyond));
      expect(rows.take(rows.length - 1), known);
      expect(await ctx.sut.find('x'), isNot(contains(beyond)));
    });

    for (final (beyond, expected) in [
      (null, ('MediaSourceCount,Taglines', null)),
      ((String term, List<Shelf> above) => null, ('MediaSourceCount,Taglines,ProviderIds', 'ProviderIds')),
    ]) {
      test('takes the numbers of titles and people: $expected', () async {
        final ctx = _newContext({
          'GET /UserViews': films,
          for (final path in const ['Items', 'Persons', 'Studios']) 'GET /$path': _newPage(const []),
        }, beyond: beyond);

        for (final row in await ctx.sut.find('ha')) {
          await row.load();
        }

        String? fieldsOf(String path) => ctx.server.to(path).first.uri.queryParametersAll['fields']?.join(',');
        expect((fieldsOf('/Items'), fieldsOf('/Persons')), expected);
      });
    }
  });

  group('getSuggestions', () {
    test('starts with favourites, and stays as it is when loaded again', () async {
      final ctx = _newContext({
        'GET /UserViews': _newPage([_newView('films', CollectionType.movies)]),
        'GET /Items': _newPage([
          {'Id': 'b', 'Type': 'Movie'},
          {'Id': 'a', 'Type': 'Movie'},
        ]),
      });
      final row = (await ctx.sut.getSuggestions()).single;

      await row.load();
      await row.load();

      final [first, second] = [for (final request in ctx.server.to('/Items')) request.uri.queryParametersAll];
      expect(first['includeItemTypes'], ['Movie']);
      expect(first['sortBy'], ['IsFavoriteOrLiked', 'Random']);
      expect(first['sortOrder'], ['Descending', 'Ascending']);
      expect(second['ids'], ['b', 'a']);
      expect(row.items.value!.map((item) => item.id), ['b', 'a']);
    });

    test('has nothing for a library of books', () async {
      final ctx = _newContext(const {}, library: BaseItemDto(_newView('books', CollectionType.books)));

      expect(await ctx.sut.getSuggestions(), isEmpty);
      expect(ctx.server.requests, isEmpty);
    });
  });

  test('remembers the last searches, each once', () {
    final sut = PersonPreferences(MemoryStore(), 'zed');

    for (var i = 0; i < 12; i++) {
      sut.rememberSearch('term $i');
    }
    sut.rememberSearch('term 5');

    expect(sut.searches.value.take(3), ['term 5', 'term 11', 'term 10']);
    expect(sut.searches.value, hasLength(10));
  });

  test('a list of what was found keeps its own order', () {
    expect(const ItemQuery(term: 'ha', kinds: [BaseItemKind.movie]).sorts, [ItemSort.name]);
  });
}
