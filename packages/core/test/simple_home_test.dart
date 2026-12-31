import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';

const _account = Account(serverId: 's1', serverName: 'Home', userId: 'rose', userName: 'Rose', token: 't');
const _api = '/everyfin/api/simple/1';
const _page = '$_api/rose';
const _about = 'GET /everyfin/api/about';
const _film = 'dced0000000000000000000000000001';
const _last = 'dced0000000000000000000000000002';
const _movie = {
  'Id': _film,
  'Name': 'Spring',
  'Type': 'Movie',
  'ImageTags': {'Primary': 'p'},
  'RunTimeTicks': 18000000000,
  'UserData': {'PlaybackPositionTicks': 3600000000},
};
const _other = {
  'Id': _last,
  'Type': 'Episode',
  'Name': 'Summer',
  'UserData': {'PlaybackPositionTicks': 150000000},
};

Map<String, Object?> _example(String name) =>
    jsonDecode(readFile('../../plugin/examples/$name.json')) as Map<String, Object?>;

Map<String, Object?> _place(String title, [String? start]) => {
  'title': title,
  'start': start ?? title,
  'stamp': 1,
  'words': null,
  'at': '2026-12-27T12:00:00Z',
};

class _Context {
  _Context({bool available = true}) {
    if (available) store.values['s1/rose/plugin'] = jsonEncode(_example('about/simple'));
  }

  final store = MemoryStore();
  final line = FakeLine();
  final server = FakeServer({
    _about: _example('about/simple'),
    'GET /Users/Me': {'Id': 'rose'},
    'GET $_page': _example('simple/owner'),
    'GET /Items': {
      'Items': [_other, _movie],
    },
  });
  bool known = true;
  DateTime now = DateTime.utc(2026, 12, 27, 12);
  late final profile = Profile(client: server.client(), logger: MemoryLogger())
    ..user.value = const UserDto({'Policy': <String, Object?>{}});
  late final events = line.events(server.client());
  late final plugin = ServerPlugin(
    client: server.client(),
    events: events,
    store: store,
    accountId: _account.id,
    isKnown: () => known,
    logger: MemoryLogger(),
  );
  SimpleHome open([Account account = _account]) => SimpleHome(
    client: server.client(),
    plugin: plugin,
    account: account,
    profile: profile,
    store: store,
    isKnown: () => known,
    now: () => now,
  );
  late final home = open();
}

void main() {
  test('the buttons follow the available libraries in the same order on every server', () {
    final views = [
      for (final kind in [
        CollectionType.music,
        CollectionType.livetv,
        CollectionType.tvshows,
        CollectionType.movies,
        CollectionType.movies,
      ])
        BaseItemDto.of(collectionType: kind),
    ];
    expect(SimpleLibrary.alsoIn(views), [
      SimpleLibrary.films,
      SimpleLibrary.series,
      SimpleLibrary.channels,
      SimpleLibrary.music,
      SimpleLibrary.songs,
    ]);
    expect(SimpleLibrary.alsoIn(views.take(1)), [SimpleLibrary.music, SimpleLibrary.songs]);
    expect(SimpleLibrary.alsoIn([]), isEmpty);
  });

  test('two libraries of books and a mixed one give one list of all books', () {
    final kinds = SimpleLibrary.alsoIn([
      BaseItemDto.of(collectionType: CollectionType.books),
      BaseItemDto.of(collectionType: CollectionType.books),
      BaseItemDto.of(collectionType: CollectionType.unknown),
    ]);
    expect(kinds.where((one) => one == SimpleLibrary.books), hasLength(1));
    expect(SimpleLibrary.books.query.parentId, isNull);
    expect(SimpleLibrary.books.query.sort, ItemSort.name);
    expect(kinds, containsAll([SimpleLibrary.films, SimpleLibrary.series, SimpleLibrary.videos]));
    expect(kinds, isNot(contains(SimpleLibrary.channels)));
    expect(kinds, isNot(contains(SimpleLibrary.music)));
  });

  test('without the plugin there is no switch and nothing asks', () async {
    final ctx = _Context(available: false);
    expect((ctx.home.available, ctx.home.isOn, ctx.home.recall()), (false, false, null));
    await expectLater(ctx.home.read(), throwsStateError);
    expect(ctx.server.requests, isEmpty);
  });

  test('one answer at start, one for the page and one for every title together, ready next time', () async {
    final ctx = _Context();
    expect((ctx.home.available, ctx.home.isOn, ctx.home.recall()), (true, true, null));
    expect(ctx.server.requests, isEmpty);
    final page = await ctx.home.read();
    expect(
      (page.owner, page.on, page.rev, page.subtitles, page.conflict),
      ('rose', false, 2, SimpleSubtitles.off, false),
    );
    expect(page.places.map((one) => one.number), [1, 2, 3, 4, 5, 6]);
    expect(page.action(0), SimpleAction.everythingElse);
    final first = page.place(1);
    expect((first.name, first.picture?.tag, first.line), ('Spring', 'p', SimpleLine.newFrom));
    expect((first.from, first.words, first.at, first.stamp), ('Anna', 'For Sunday', ctx.now, 1));
    expect((first.action, first.start?.id, first.position), (SimpleAction.play, _film, const Duration(minutes: 6)));
    final carry = page.place(2);
    expect(
      (carry.isCarryOn, carry.name, carry.isNew, carry.position),
      (true, 'Summer', false, const Duration(seconds: 15)),
    );
    expect(ctx.server.requests.map((one) => one.uri.path), [_page, '/Items']);
    expect(ctx.server.requests.last.uri.queryParametersAll['ids'], [_film, _last]);
    ctx.known = false;
    expect(ctx.home.recall(), isNull);
  });

  test('six places stand at once and a newly restricted title stays blank after one check', () async {
    final ctx = _Context();
    await ctx.home.read();
    final held = Completer<Object?>();
    ctx.server.answers['GET /Items'] = held;
    ctx.server.requests.clear();
    final shown = <SimplePage>[];
    final before = ctx.open().recall(confirmed: shown.add)!;
    expect(before.places.map((one) => one.number), [1, 2, 3, 4, 5, 6]);
    expect(before.places.every((one) => one.picture == null && one.words == null), isTrue);
    expect(before.place(1).isEmpty, isFalse);
    expect(before.place(2).isEmpty, isFalse);
    expect(before.place(6).isEmpty, isTrue);
    expect(shown, isEmpty);
    held.complete({
      'Items': [_other],
    });
    await pumpEventQueue();
    expect(ctx.server.requests.single.uri.queryParametersAll['ids'], unorderedEquals([_film, _last]));
    expect(shown.single.place(1).isEmpty, isTrue);
    expect(shown.single.place(2).name, 'Summer');
  });

  test('a failed check, sign out or a policy change while waiting cannot reveal the kept titles', () async {
    for (final reason in ['failure', 'sign out', 'policy']) {
      final ctx = _Context();
      await ctx.home.read();
      final shown = <SimplePage>[];
      if (reason == 'failure') ctx.server.answers['GET /Items'] = 403;
      ctx.home.recall(confirmed: shown.add);
      if (reason == 'sign out') ctx.known = false;
      if (reason == 'policy') {
        ctx.profile.user.value = const UserDto({
          'Policy': {'MaxParentalRating': 10},
        });
      }
      await pumpEventQueue();
      expect(shown, isEmpty, reason: reason);
    }
  });

  test('another account or a signed out account gets nothing of the stored page', () async {
    final ctx = _Context();
    await ctx.home.read();
    const sam = Account(serverId: 's1', serverName: 'Home', userId: 'sam', userName: 'Sam', token: 'other');
    ctx.store.values['s1/sam/simple'] = ctx.store.values['s1/rose/simple']!;
    ctx.server.requests.clear();
    for (final account in [sam, _account.copyWith(token: () => null)]) {
      expect(ctx.open(account).recall(confirmed: (_) => fail('The page is private')), isNull);
    }
    expect(ctx.server.requests, isEmpty);
  });

  test('a check that ends after a fresh page cannot put old titles back', () async {
    final ctx = _Context();
    await ctx.home.read();
    final held = Completer<Object?>();
    ctx.server.answers['GET /Items'] = held;
    final shown = <SimplePage>[];
    ctx.home.recall(confirmed: shown.add);
    ctx.server.answers['GET $_page'] = _example('simple/empty');
    await ctx.home.read();
    held.complete({
      'Items': [_movie],
    });
    await pumpEventQueue();
    expect(shown, isEmpty);
  });

  test('a version resumes with its own position even when only the main film is listed', () async {
    final ctx = _Context();
    final version = _example('simple/start');
    ctx.server.answers['GET $_page'] = {
      ..._example('simple/owner'),
      'places': [
        {..._place(_film), ...version},
        {...version, ..._place('carry', _film)},
        null,
        null,
        null,
        null,
      ],
    };
    ctx.server.answers['GET /Items'] = {
      'Items': [
        {
          ..._movie,
          'UserData': {'Played': true},
        },
      ],
    };
    final page = await ctx.home.read();
    expect(ctx.server.requests.last.uri.queryParametersAll['ids'], [_film]);
    for (final place in page.places.take(2)) {
      expect((place.start?.id, place.position, place.line), (_last, const Duration(minutes: 3), SimpleLine.remaining));
    }
    ctx.server.answers['GET $_api/start/$_film'] = version;
    final result = await ctx.home.resolve(_film);
    expect((result.start?.id, result.position, result.action), (_last, const Duration(minutes: 3), SimpleAction.play));
  });

  test('a chosen series, book or channel starts just as it would in a place', () async {
    final ctx = _Context();
    ctx.server.answers['GET /Items'] = {
      'Items': [
        {'Id': 'series', 'Type': 'Series'},
        _other,
        {'Id': 'book', 'Type': 'Book'},
        {'Id': 'tv', 'Type': 'LiveTvChannel'},
      ],
    };
    for (final title in ['series', 'book', 'tv', 'missing']) {
      ctx.server.answers['GET $_api/start/$title'] = {
        'title': title,
        'start': title == 'series' ? _last : title,
        'version': null,
      };
    }
    ctx.server.answers['GET $_api/start/gone'] = _example('simple/not_visible');
    final series = await ctx.home.resolve('series');
    expect((series.start?.id, series.action, series.position), (_last, SimpleAction.play, const Duration(seconds: 15)));
    expect((await ctx.home.resolve('book')).action, SimpleAction.book);
    expect((await ctx.home.resolve('tv')).action, SimpleAction.live);
    await expectLater(ctx.home.resolve('missing'), throwsA(isA<TitleNotVisible>()));
    await expectLater(ctx.home.resolve('gone'), throwsA(isA<TitleNotVisible>()));
  });

  test("the owner can ask for a picture without knowing the helper's account", () async {
    final ctx = _Context();
    final page = await ctx.home.read();
    expect(ctx.home.picture(page.place(1)).path, '$_page/picture/1/1');
  });

  test('Carry on keeps its place when there is nothing unfinished', () async {
    final ctx = _Context();
    ctx.server.answers['GET $_page'] = {
      ..._example('simple/empty'),
      'places': [
        {..._place('carry'), 'start': null},
        null,
        null,
        null,
        null,
        null,
      ],
    };
    final page = await ctx.home.read();
    expect(page.place(1).isCarryOn, isTrue);
    expect(page.action(1), SimpleAction.everythingElse);
  });

  test("subtitles use full tracks in the person's language and never another language", () {
    const file = MediaSourceInfo({
      'MediaStreams': [
        {'Type': 'Subtitle', 'Index': 1, 'Language': 'fre'},
        {'Type': 'Subtitle', 'Index': 2, 'Language': 'eng', 'IsForced': true},
        {'Type': 'Subtitle', 'Index': 3, 'Language': 'eng'},
      ],
    });
    int find(SimpleSubtitles setting, String? chosen) => setting.track(file, chosen: chosen, local: 'en');
    expect(find(SimpleSubtitles.large, 'en'), 3);
    expect(find(SimpleSubtitles.on, 'eng'), 3);
    expect(find(SimpleSubtitles.on, 'de'), noSubtitles);
    expect(find(SimpleSubtitles.on, null), 3);
    expect(find(SimpleSubtitles.on, ''), 3);
    expect(find(SimpleSubtitles.off, 'en'), noSubtitles);
  });

  test('a change to the viewing restrictions or a broken copy keeps old titles out', () async {
    final ctx = _Context();
    await ctx.home.read();
    ctx.profile.user.value = const UserDto({
      'Policy': {'MaxParentalRating': 10},
    });
    expect(ctx.home.recall(), isNull);
    ctx.store.values['s1/rose/simple'] = '{';
    expect(ctx.home.recall(), isNull);
    ctx.server.answers['GET $_page'] = {'places': []};
    await expectLater(ctx.home.read(), throwsFormatException);
  });

  test('only opening the new place clears its words and reveals the time left', () async {
    final ctx = _Context();
    final page = await ctx.home.read();
    expect(await ctx.home.opened(page, 2), same(page));
    final after = _example('simple/owner');
    ((after['places']! as List<Object?>).first! as Map<String, Object?>)['opened'] = true;
    ctx.server.answers['POST $_page/opened'] = after;
    final first = (await ctx.home.opened(page, 1)).place(1);
    expect(
      (first.opened, first.isNew, first.line, first.remaining),
      (true, false, SimpleLine.remaining, const Duration(minutes: 24)),
    );
    expect(first.words, isNull);
    expect(ctx.server.to('$_page/opened').single.body, {'number': 1, 'stamp': 1});
  });

  test('a helper sees only Carry on, even in a conflict, and keeps nothing of the other person', () async {
    final ctx = _Context();
    const path = '$_api/sam';
    ctx.server.answers['GET $path'] = _example('simple/helper');
    final page = await ctx.home.read('sam');
    expect((page.place(1).name, page.place(1).start, page.place(1).line), ('Spring', null, SimpleLine.none));
    expect((page.place(2).isCarryOn, page.place(2).isEmpty, page.place(2).title), (true, false, null));
    expect(await ctx.home.opened(page, 1), same(page));
    final query = ctx.server.to('/Items').single.uri.queryParameters;
    expect((query['ids'], query['enableUserData']), (_film, 'false'));
    ctx.server.answers['PUT $path'] = ApiResponse(409, _example('simple/helper'));
    final newer = await ctx.home.clear(page, 2);
    expect((newer.conflict, newer.rev, newer.place(2).title), (true, 2, null));
    expect(ctx.home.recall(), isNull);
    expect(ctx.server.to(path).last.body, {'rev': 2, 'number': 2, 'title': 'empty'});
  });

  test('every edit takes the revision seen and changes one thing', () async {
    final ctx = _Context();
    ctx.server.answers['GET $_page'] = _example('simple/empty');
    final page = await ctx.home.read();
    expect(ctx.server.requests, hasLength(1));
    ctx.server.answers['PUT $_page'] = _example('simple/empty');
    await ctx.home.put(page, 1, _film, words: 'For Sunday');
    await ctx.home.carryOn(page, 6);
    await ctx.home.setSubtitles(page, SimpleSubtitles.large);
    await ctx.home.setOn(page, true);
    expect(ctx.server.to(_page).skip(1).map((one) => one.body), [
      _example('simple/put'),
      {'rev': 0, 'number': 6, 'title': 'carry'},
      {'rev': 0, 'subtitles': 'large'},
      {'rev': 0, 'on': true},
    ]);
    ctx.server.answers['PUT $_page'] = _example('simple/not_visible');
    await expectLater(ctx.home.put(page, 1, _film), throwsA(isA<TitleNotVisible>()));
  });

  test('what OK starts and what each line says, with the time from the clock', () async {
    final ctx = _Context();
    ctx.server.answers['GET $_page'] = {
      ..._example('simple/owner'),
      'subtitles': 'on',
      'places': [
        _place('series', 'episode'),
        {..._place('tv'), 'programme': 'news'},
        _place('album'),
        _place('photos'),
        _place('book'),
        _place('list'),
      ],
    };
    ctx.server.answers['GET /Items'] = {
      'Items': [
        {'Id': 'episode', 'Type': 'Episode', 'Name': 'Dawn'},
        {'Id': 'series', 'Type': 'Series', 'Name': 'Day'},
        {'Id': 'album', 'Type': 'MusicAlbum'},
        {'Id': 'list', 'Type': 'Playlist'},
        {'Id': 'photos', 'Type': 'PhotoAlbum', 'ChildCount': 18},
        {'Id': 'book', 'Type': 'Book'},
        {'Id': 'tv', 'Type': 'TvChannel'},
        {
          'Type': 'Program',
          'Id': 'news',
          'Name': 'News',
          'StartDate': '2026-12-27T12:00:00Z',
          'EndDate': '2026-12-27T13:00:00Z',
        },
      ],
    };
    final page = await ctx.home.read();
    expect(page.subtitles, SimpleSubtitles.on);
    expect(page.places.map((one) => one.action), [
      SimpleAction.play,
      SimpleAction.live,
      SimpleAction.music,
      SimpleAction.photos,
      SimpleAction.book,
      SimpleAction.music,
    ]);
    expect((page.place(1).name, page.place(1).line, page.place(1).start?.name), ('Day', SimpleLine.next, 'Dawn'));
    expect((page.place(4).line, page.place(4).title?.childCount), (SimpleLine.pictures, 18));
    expect((page.place(2).line, page.place(2).programme?.name), (SimpleLine.onNow, 'News'));
    final shown = <SimplePage>[];
    ctx.home.recall(confirmed: shown.add);
    await pumpEventQueue();
    expect(shown.single.place(2).programme, isNull);
    ctx.now = ctx.now.add(const Duration(hours: 1));
    expect(page.place(2).line, SimpleLine.none);
  });

  test('a folder of pictures in a mixed library opens as pictures too', () async {
    final ctx = _Context();
    ctx.server.answers['GET /Items'] = {
      'Items': [
        {'Id': _film, 'Type': 'Folder', 'ChildCount': 3},
      ],
    };
    final page = await ctx.home.read();
    expect(page.action(1), SimpleAction.photos);
    expect(page.place(2).isEmpty, isTrue);
  });

  test('watched stays and starts again, an empty or missing place opens Everything else', () async {
    final ctx = _Context();
    ctx.server.answers['GET $_page'] = {
      ..._example('simple/owner'),
      'places': [
        _place(_film),
        _place('carry', _film),
        _place('gone'),
        _place('series', 'missing'),
        null,
        _place(_film),
      ],
    };
    ctx.server.answers['GET /Items'] = {
      'Items': [
        {
          ..._movie,
          'UserData': {'Played': true, 'PlaybackPositionTicks': 1000000000},
        },
        {'Id': 'series', 'Type': 'Series'},
        {'Id': 'missing', 'Type': 'Episode', 'LocationType': 'Virtual'},
      ],
    };
    final page = await ctx.home.read();
    expect(
      (page.place(1).line, page.place(1).position, page.action(1)),
      (SimpleLine.watched, Duration.zero, SimpleAction.play),
    );
    for (var number = 2; number <= 5; number++) {
      expect((page.place(number).isEmpty, page.action(number)), (true, SimpleAction.everythingElse));
    }
    expect(page.place(6).name, 'Spring');
    expect(ctx.server.to('/Items').single.uri.queryParametersAll['ids'], [_film, 'gone', 'series', 'missing']);
  });

  test('starting something tells the helper only whether the command went or the title is unavailable', () async {
    final ctx = _Context();
    const path = '$_api/sam/play';
    for (final (example, state) in [
      ('sent', SimplePlay.sent),
      ('away', SimplePlay.away),
      ('not_visible', SimplePlay.notVisible),
    ]) {
      ctx.server.answers['POST $path'] = _example('simple/$example');
      expect(await ctx.home.play('sam', _film), state);
      expect(ctx.server.requests.last.body, {'title': _film});
    }
    ctx.server.answers['POST $path'] = 404;
    await expectLater(ctx.home.play('sam', _film), throwsA(isA<RequestRejected>()));
    expect(ctx.server.to('/everyfin/api/about'), hasLength(1));
  });

  test('turning the page on asks the plugin again, and says so when somebody else was faster', () async {
    final ctx = _Context();
    ctx.server.answers['PUT $_page'] = {..._example('simple/owner'), 'on': true};
    await ctx.home.turn(isOn: true);
    expect(ctx.server.requests.where((request) => request.method == 'PUT').single.body, {'rev': 2, 'on': true});
    expect(ctx.server.to('/everyfin/api/about'), hasLength(1));
    await expectLater(ctx.home.turn(isOn: false), throwsA(isA<ChangedMeanwhile>()));
    expect(ctx.server.requests.where((request) => request.method == 'PUT'), hasLength(1));
    ctx.server.answers['PUT $_page'] = RequestRejected(409, 'taken', _example('simple/owner'));
    await expectLater(ctx.home.turn(isOn: true), throwsA(isA<ChangedMeanwhile>()));
    expect(ctx.server.to('/everyfin/api/about'), hasLength(3));
  });

  test('a late answer cannot replace a newer one or come back after sign out', () async {
    final ctx = _Context();
    final held = Completer<Object?>();
    ctx.server.answers['GET $_page'] = held;
    final old = ctx.home.read();
    await pumpEventQueue();
    ctx.server.answers['GET $_page'] = _example('simple/owner');
    await ctx.home.read();
    held.complete(_example('simple/empty'));
    await old;
    expect(ctx.home.recall()!.rev, 2);
    final later = ctx.home.read();
    ctx.known = false;
    ctx.store.values.clear();
    await later;
    expect(ctx.store.values, isEmpty);
  });

  test('a later request wins even if its ready answer comes first', () async {
    final ctx = _Context();
    final started = <String>[];
    final stop = ctx.home.listen(
      ctx.events,
      inFront: () => true,
      changed: () {},
      requested: (claim) async {
        if (await claim case final title?) started.add(title);
      },
    );
    ctx.line.open();
    await pumpEventQueue();
    final first = Completer<Object?>();
    for (final number in [1, 2]) {
      final request = number.toString().padLeft(32, '0');
      ctx.server.answers['POST $_api/ready/$request'] = number == 1 ? first : {'state': 'ready', 'title': request};
      ctx.line.emit(SessionMessageType.generalCommand, {
        'Name': 'DisplayMessage',
        'Arguments': {'Everyfin': 'simple-ready', 'Request': request},
      });
      await pumpEventQueue();
    }
    first.complete(_example('simple/ready'));
    await pumpEventQueue();
    expect(started, ['00000000000000000000000000000002']);
    stop();
    ctx.line.drop();
  });

  test('only an app in front answers the server and only the switch asks about the plugin', () async {
    final ctx = _Context();
    var inFront = false;
    var changes = 0;
    const request = '0123456789abcdef0123456789abcdef';
    const ready = '$_api/ready/$request';
    ctx.server.answers['POST $ready'] = _example('simple/ready');
    final started = <String>[];
    final stop = ctx.home.listen(
      ctx.events,
      inFront: () => inFront,
      changed: () => changes++,
      requested: (claim) async {
        if (await claim case final title?) started.add(title);
      },
    );
    ctx.line.open();
    await pumpEventQueue();
    void message(String what, [String id = request]) => ctx.line.emit(SessionMessageType.generalCommand, {
      'Name': 'DisplayMessage',
      'Arguments': {'Everyfin': what, 'Request': id},
    });
    message('simple');
    message('simple-ready');
    await pumpEventQueue();
    expect(changes, 1);
    expect(ctx.server.to(ready), isEmpty);
    expect(ctx.server.to('/everyfin/api/about'), isEmpty);
    inFront = true;
    message('simple-switch');
    message('simple-ready', 'unknown');
    message('simple-ready');
    await pumpEventQueue();
    expect(changes, 2);
    expect(ctx.server.to(ready), hasLength(1));
    expect(ctx.server.to('/everyfin/api/about'), hasLength(1));
    expect(started, [_last]);
    ctx.server.answers['POST $ready'] = 404;
    message('simple-ready');
    await pumpEventQueue();
    for (final reason in ['background', 'sign out', 'stop']) {
      final held = Completer<Object?>();
      ctx.server.answers['POST $ready'] = held;
      message('simple-ready');
      await pumpEventQueue();
      if (reason == 'background') inFront = false;
      if (reason == 'sign out') ctx.known = false;
      if (reason == 'stop') stop();
      held.complete(_example('simple/ready'));
      await pumpEventQueue();
      expect(started, [_last], reason: reason);
      inFront = true;
      ctx.known = true;
    }
    message('simple');
    await pumpEventQueue();
    expect(changes, 2);
    expect(started, [_last]);
    ctx.line.drop();
  });
}
