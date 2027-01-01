import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';
import 'memory_files.dart';

typedef _Json = Map<String, Object?>;

const _films = BaseItemDto({'Id': 'films', 'Name': 'Films', 'CollectionType': 'movies'});
const _series = BaseItemDto({'Id': 'series', 'Name': 'Series', 'CollectionType': 'tvshows'});
const _file = 'home-s1-u1';

_Json _page(Iterable<_Json> items) => {
  'Items': [...items],
};
_Json _title(String id) => {'Id': id, 'Name': 'The $id', 'Type': 'Movie'};

/// A server with something in every row, and what one device keeps of that.
class _Context {
  _Context({this.sections = const ['resume', 'livetv', 'nextup', 'latestmedia'], this.askAfter = keptRowsHope});

  final List<String> sections;
  final Duration askAfter;
  final files = MemoryFiles();
  final timers = HeldTimers();
  final logger = MemoryLogger();

  _Json policy = {};
  var views = const [_films, _series];

  /// The titles in each row, by its path, or by its library.
  final rows = <String, List<String>>{
    '/UserItems/Resume': ['begun', 'half'],
    '/LiveTv/Programs/Recommended': ['news'],
    '/Shows/NextUp': ['next'],
    'films': ['newest', 'new'],
    'series': ['pilot'],
  };

  /// Titles that are gone, or kept from this person.
  final gone = <String>{};
  bool isKnown = true;
  bool isBusy = false;

  /// What the next start waits for, by path.
  final held = <String, Completer<Object?>>{};
  late FakeServer server;
  late Profile profile;
  late KeptRows sut;
  late Home home;

  Object? _row(ApiRequest request) {
    final path = request.uri.path;
    final ids = rows[request.uri.queryParameters['parentId'] ?? path]!;
    final items = [...ids.where((id) => !gone.contains(id)).map(_title)];
    final Object answer = path == '/Items/Latest' ? items : _page(items);
    return switch (held[path]) {
      final Completer<Object?> held => held.future.then((_) => answer),
      null => answer,
    };
  }

  /// Opens the app and waits until somebody would get impatient, or leaves it open for a while.
  Future<void> open({String accountId = 's1/u1', bool isLong = false}) async {
    await start(accountId: accountId);
    await losePatience();
    if (isLong) {
      await timers.elapse(keptRowsDelay);
    }
  }

  /// In two steps, because what begins in the middle of one counts from its end.
  Future<void> losePatience() async {
    await timers.elapse(keptRowsPatience ~/ 2);
    await timers.elapse(keptRowsPatience ~/ 2);
  }

  Future<void> start({String accountId = 's1/u1'}) => timers.run(() async {
    server = FakeServer({
      'GET /Users/Me': () => {
        'Id': 'u1',
        'Policy': {'EnableLiveTvAccess': true, ...policy},
      },
      'GET /DisplayPreferences/usersettings': {
        'CustomPrefs': {for (var i = 0; i < 10; i++) 'homesection$i': sections.elementAtOrNull(i) ?? 'none'},
      },
      'GET /UserViews': (ApiRequest _) async {
        await held['/UserViews']?.future;
        return _page(views.map((view) => view.json));
      },
      for (final path in ['/UserItems/Resume', '/LiveTv/Programs/Recommended', '/Shows/NextUp', '/Items/Latest'])
        'GET $path': _row,
      'GET /LiveTv/Recordings': _page([_title('recording')]),
      'GET /LiveTv/Timers': _page(const []),
      'GET /Items/set': {'Id': 'set', 'Name': 'Set', 'Type': 'BoxSet'},
      'GET /Items/genre': {'Id': 'genre', 'Name': 'Genre', 'Type': 'Genre'},
      'GET /Items': _answerItems,
    });
    final client = server.client();
    final store = MemoryStore();
    final library = Library(client: client, logger: logger);
    profile = Profile(client: client, logger: logger);
    sut = KeptRows(
      client: client,
      files: files,
      accountId: accountId,
      profile: profile,
      background: testBackground,
      isKnown: () => isKnown,
      logger: logger,
      askAfter: askAfter,
    );
    home = Home(
      client: client,
      library: library,
      profile: profile,
      preferences: PersonPreferences(store, 'u1')..pinnedRows.value = pinned,
      logger: logger,
      liveTv: LiveTv(
        client: client,
        userId: 'u1',
        profile: profile,
        events: ServerEvents(client: client, connector: FakeLine(), logger: logger),
        logger: logger,
        now: () => DateTime.utc(2026),
      ),
      kept: KeptViews(store: store, accountId: accountId, isKnown: () => true),
      keptRows: sut,
    );
    sut.start(isBusy: () => isBusy);
    unawaited(home.loadViews());
    await pumpEventQueue();
  });

  Future<void> loadAgain() async {
    await timers.run(home.shelves.load);
    await timers.elapse(keptRowsDelay);
  }

  List<PinnedRow> pinned = const [];

  /// What the fourth question gets. Everything else that is asked for there is a pinned row.
  Object? _answerItems(ApiRequest request) {
    final ids = request.uri.queryParametersAll['ids'];
    return _page((ids ?? ['pinned']).where((id) => !gone.contains(id)).map(_title));
  }

  Iterable<ApiRequest> get asked =>
      server.to('/Items').where((request) => request.uri.queryParameters.containsKey('ids'));

  /// The titles in each row that is there. Null for one that only has its place.
  Map<String, List<String>?>? get shown => {
    for (final shelf in home.shelves.visible.value ?? const <Shelf>[])
      shelf.id.split(' ').take(2).join(' '): shelf.items.value?.map((item) => item.id!).toList(),
  };

  void holdRows() {
    for (final path in ['/UserItems/Resume', '/LiveTv/Programs/Recommended', '/Shows/NextUp', '/Items/Latest']) {
      held[path] = Completer();
    }
  }

  void release(String path) => held[path]!.complete();
}

void main() {
  const all = {
    'continueWatching': ['begun', 'half'],
    'onNow': null,
    'nextUp': ['next'],
    'latest films': ['newest', 'new'],
    'latest series': ['pilot'],
  };

  test('taking out a series updates the saved rows together without touching the same episode in a library', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    final episode = {'Id': 'first', 'Type': 'Episode', 'SeriesId': 'harbour', 'Overview': 'a' * 33000};
    final other = _title('half');
    final kept = {
      'continueWatching': [episode, other],
      'nextUp': [episode],
      'keep watching': [episode, other],
      'latest films': [episode],
    };
    final limit = (jsonDecode(utf8.decode(ctx.files.files[_file]!).split('\n').first) as _Json)['limit'];
    final header = jsonEncode({
      'limit': limit,
      'rows': kept.map((id, items) => MapEntry(id, [for (final item in items) item['Id']])),
    });
    ctx.files.files[_file] = utf8.encode('$header\n${jsonEncode(kept.values.expand((items) => items).toList())}');
    await ctx.sut.takeOut('harbour');
    final lines = utf8.decode(ctx.files.files[_file]!).split('\n');
    expect(jsonDecode(lines.first), {
      'limit': limit,
      'rows': {
        'continueWatching': ['half'],
        'nextUp': <String>[],
        'keep watching': ['half'],
        'latest films': ['first'],
      },
    });
    expect(jsonDecode(lines.last), [other, other, episode]);
    ctx.files.writes.clear();
    await ctx.sut.takeOut('harbour');
    expect(ctx.files.writes, isEmpty);
  });

  test('the file has the newest answer after two removals together and a later replay', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    await Future.wait([ctx.sut.takeOut('begun'), ctx.sut.takeOut('half')]);
    ctx.holdRows();
    await ctx.open();
    expect(ctx.shown, isNot(contains('continueWatching')));
    ctx.release('/UserItems/Resume');
    await pumpEventQueue();
    expect(ctx.shown?['continueWatching'], ['begun', 'half']);
  });

  test('are there on the next start before a single row has answered, and then as the server says', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    expect(ctx.asked, isEmpty);
    ctx.holdRows();
    ctx.rows['/UserItems/Resume'] = ['new', 'half'];

    await ctx.open();
    expect(ctx.shown, all);

    ctx
      ..release('/UserItems/Resume')
      ..release('/LiveTv/Programs/Recommended');
    await pumpEventQueue();
    expect(ctx.shown, {
      ...all,
      'continueWatching': ['new', 'half'],
      'onNow': ['news'],
    });
  });

  test('stay out for a second, and are not asked for when the server is quicker', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx.holdRows();
    ctx.files.reads.clear();

    await ctx.start();
    expect(ctx.files.reads, isEmpty);
    await ctx.timers.elapse(keptRowsPatience ~/ 2);
    expect(ctx.asked, hasLength(1));
    expect(ctx.shown, isEmpty);
    await ctx.timers.elapse(keptRowsPatience ~/ 2);
    expect(ctx.shown, all);

    ctx.files.reads.clear();
    await ctx.start();
    ctx.held.keys.forEach(ctx.release);
    await ctx.losePatience();
    expect(ctx.shown!['continueWatching'], isNotNull);
    expect(ctx.files.reads, isEmpty);
    expect(ctx.asked, isEmpty);
  });

  test('are asked about before the rows where those would be in the way, and come no sooner', () async {
    final ctx = _Context(askAfter: Duration.zero);
    await ctx.open(isLong: true);
    ctx
      ..holdRows()
      ..held['/UserViews'] = Completer();

    await ctx.start();
    await ctx.timers.elapse(Duration.zero);
    expect(ctx.asked, hasLength(1));
    expect(ctx.server.to('/Shows/NextUp'), isEmpty);

    ctx.release('/UserViews');
    await pumpEventQueue();
    expect(ctx.shown, isEmpty);
    await ctx.losePatience();
    expect(ctx.shown, all);
  });

  test('fill the rows that still have no answer after that second, and leave the others', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx
      ..holdRows()
      ..rows['/UserItems/Resume'] = ['other'];

    await ctx.start();
    ctx.release('/UserItems/Resume');
    await ctx.losePatience();

    expect(ctx.shown, {
      ...all,
      'continueWatching': ['other'],
    });
  });

  test('never come once their person has gone', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx.holdRows();
    await ctx.start();

    ctx.sut.stop();
    await ctx.losePatience();

    expect(ctx.asked, isEmpty);
    expect(ctx.shown, isEmpty);
  });

  test('are read and asked about once, also when nobody knows the libraries by then', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx.held['/UserViews'] = Completer();

    await ctx.open();

    final query = ctx.asked.single.uri.queryParametersAll;
    expect(query['ids'], ['begun', 'half', 'next', 'newest', 'new', 'pilot']);
    expect([query['enableImages'], query['enableUserData']], everyElement(['false']));
    expect(ctx.shown, isEmpty);
    ctx.release('/UserViews');
    await pumpEventQueue();
    expect(ctx.shown!.keys, all.keys);
    expect(ctx.asked, hasLength(1));
  });

  test('leave out what the server no longer lists, and a row of which nothing is left waits', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx
      ..holdRows()
      ..gone.addAll(['begun', 'newest', 'new']);

    await ctx.open();

    expect(ctx.shown, {
      'continueWatching': ['half'],
      'onNow': null,
      'nextUp': ['next'],
    });
  });

  for (final (what, answer) in [
    ('refuses to', 400),
    ('fails to', 500),
    ('cannot be reached to', const ServerUnreachable('')),
  ]) {
    test('stay out when the server $what say what may be shown', () async {
      final ctx = _Context();
      await ctx.open(isLong: true);
      ctx.holdRows();
      final opened = ctx.open();
      ctx.server.answers['GET /Items'] = answer;
      await opened;

      expect(ctx.shown, isEmpty);
      ctx.release('/UserItems/Resume');
      await pumpEventQueue();
      expect(ctx.shown!.keys, ['continueWatching']);
    });
  }

  for (final (what, policy) in [
    ('an age limit', {'MaxParentalRating': 12}),
    (
      'a blocked tag',
      {
        'BlockedTags': ['secret'],
      },
    ),
    (
      'fewer libraries',
      {
        'EnableAllFolders': false,
        'EnabledFolders': ['films', 'series'],
      },
    ),
  ]) {
    test('stay out for somebody who has $what since', () async {
      final ctx = _Context();
      await ctx.open(isLong: true);
      ctx
        ..holdRows()
        ..policy = policy;

      await ctx.open();

      expect(ctx.shown, isEmpty);
    });

    test('are there for somebody who had $what last time too', () async {
      final ctx = _Context()..policy = policy;
      await ctx.open(isLong: true);
      ctx.holdRows();

      await ctx.open();

      expect(ctx.shown, all);
    });
  }

  test('stay out as long as nobody says who this is', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx.holdRows();
    final opened = ctx.open();
    ctx.server.answers['GET /Users/Me'] = const ServerUnreachable('');
    await opened;

    expect(ctx.shown, isEmpty);
  });

  test('are not for anybody else', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx.holdRows();

    await ctx.open(accountId: 's1/u2');

    expect(ctx.shown, isEmpty);
    expect(ctx.asked, isEmpty);
  });

  test('have no row of a library that is gone', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx
      ..holdRows()
      ..views = const [_series];

    await ctx.open();

    expect(ctx.shown!.keys, ['continueWatching', 'onNow', 'nextUp', 'latest series']);
  });

  test('are dropped where the server was quicker', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    ctx
      ..holdRows()
      ..rows['/UserItems/Resume'] = const []
      ..rows['/Shows/NextUp'] = ['other'];
    final allowed = Completer<void>();
    final opened = ctx.open();
    final answer = ctx.server.answers['GET /Items']! as Object? Function(ApiRequest);
    ctx.server.answers['GET /Items'] = (ApiRequest request) => allowed.future.then((_) => answer(request));
    await opened;
    ctx
      ..release('/UserItems/Resume')
      ..release('/Shows/NextUp');
    await pumpEventQueue();

    allowed.complete();
    await pumpEventQueue();

    expect(
      ctx.shown,
      {
        ...all,
        'nextUp': ['other'],
      }..remove('continueWatching'),
    );
  });

  test('hold nothing that is on TV, nor what is picked at random, and others wait for those', () async {
    final ctx = _Context(sections: ['activerecordings', 'resume'])
      ..pinned = const [
        PinnedRow(id: 'set', type: BaseItemKind.boxSet, name: 'Set', slotsAbove: 0),
        PinnedRow(id: 'genre', type: BaseItemKind.genre, name: 'Genre', slotsAbove: 2),
      ];
    await ctx.open(isLong: true);

    final text = utf8.decode(ctx.files.files[_file]!);
    expect(text, allOf(contains('"pinned set Set":["pinned"]'), contains('"continueWatching":["begun","half"]')));
    expect(text, allOf(isNot(contains('recording')), isNot(contains('genre'))));
    ctx.holdRows();
    await ctx.open();
    // The recordings have answered.
    expect(ctx.shown!.keys, ['pinned set', 'recordings', 'continueWatching', 'pinned genre']);
  });

  test('end before the first row that one question has no more room for', () async {
    final ctx = _Context();
    ctx.rows['films'] = [for (var i = 0; i < idsPerRequest - 2; i++) 'film$i'];
    await ctx.open(isLong: true);
    ctx.holdRows();

    await ctx.open();

    expect(ctx.shown!.keys, ['continueWatching', 'onNow', 'nextUp']);
  });

  test('are written once nothing has come for a while, and after that only when something is different', () async {
    final ctx = _Context();
    await ctx.open();
    expect(ctx.files.writes, isEmpty);
    await ctx.timers.elapse(keptRowsDelay);
    expect(ctx.files.writes, [_file]);

    await ctx.loadAgain();
    expect(ctx.files.writes, hasLength(1));

    // Nobody has read the file on this start, so nobody knows that it has the same.
    await ctx.open(isLong: true);
    await ctx.loadAgain();
    expect(ctx.files.writes, hasLength(2));

    ctx.rows['/UserItems/Resume'] = ['half'];
    await ctx.loadAgain();
    expect(ctx.files.writes, hasLength(3));
    ctx.holdRows();
    await ctx.open();
    expect(ctx.shown!['continueWatching'], ['half']);
  });

  test('wait with writing while a video is on, and end with their person', () async {
    final ctx = _Context()..isBusy = true;
    await ctx.open(isLong: true);
    expect(ctx.files.writes, isEmpty);
    ctx.isBusy = false;
    await ctx.timers.elapse(keptRowsDelay);
    expect(ctx.files.writes, hasLength(1));

    ctx.rows['/UserItems/Resume'] = ['half'];
    await ctx.timers.run(ctx.home.shelves.load);
    expect(ctx.timers.delays, [keptRowsDelay]);
    ctx.sut.stop();
    await ctx.loadAgain();
    expect(ctx.files.writes, hasLength(1));
  });

  test('are not written when a video starts meanwhile, but once it is over', () async {
    final ctx = _Context();
    await ctx.open();
    ctx.timers.pass(keptRowsDelay, step: keptRowsDelay);
    ctx.isBusy = true;
    await pumpEventQueue();
    expect(ctx.files.writes, isEmpty);

    ctx.isBusy = false;
    await ctx.timers.elapse(keptRowsDelay);
    expect(ctx.files.writes, [_file]);
    ctx.holdRows();
    await ctx.open();
    expect(ctx.shown, all);
  });

  test('are not written when their person goes meanwhile, but once they are back', () async {
    final ctx = _Context();
    await ctx.open();
    ctx.timers.pass(keptRowsDelay, step: keptRowsDelay);
    ctx.sut.stop();
    await pumpEventQueue();
    await ctx.timers.elapse(keptRowsDelay);
    expect(ctx.files.writes, isEmpty);

    ctx.timers.run(() => ctx.sut.start(isBusy: () => false));
    await ctx.timers.elapse(keptRowsDelay);
    expect(ctx.files.writes, [_file]);
  });

  test('are not written for somebody who has left', () async {
    final ctx = _Context()..isKnown = false;
    await ctx.open(isLong: true);
    expect(ctx.files.writes, isEmpty);
  });

  test('are not written with a limit that came after them', () async {
    final ctx = _Context();
    await ctx.open();
    ctx.policy = {'MaxParentalRating': 12};
    await ctx.profile.reload();

    await ctx.timers.elapse(keptRowsDelay);

    expect(ctx.files.writes, isEmpty);
  });

  test('stay as they were while the server is away, and leave out a row that it fails to give', () async {
    final ctx = _Context();
    await ctx.open(isLong: true);
    await ctx.open();
    ctx.server.answers['GET /Shows/NextUp'] = const ServerUnreachable('');
    await ctx.loadAgain();
    expect(ctx.files.writes, hasLength(1));

    ctx.server.answers['GET /Shows/NextUp'] = 500;
    await ctx.loadAgain();
    expect(ctx.files.writes, hasLength(2));
    ctx.holdRows();
    await ctx.open();
    expect(ctx.shown!.keys, ['continueWatching', 'onNow']);
  });

  test('ask nothing when there was nothing', () async {
    final ctx = _Context();
    ctx.rows.updateAll((_, _) => const []);
    await ctx.open(isLong: true);
    ctx.holdRows();

    await ctx.open();

    expect(ctx.asked, isEmpty);
    expect(ctx.home.shelves.visible.value, isNull);
  });

  for (final kept in [
    '',
    'nonsense',
    '{"limit": "a"}\n[]',
    '{"limit": "a", "rows": {"nextUp": "next"}}\n[]',
    '{"limit": "a", "rows": {"nextUp": [7]}}\n[]',
    '{"limit": "a", "rows": {"nextUp": ["next"]}}',
    '{"limit": "a", "rows": {"nextUp": ["next"]}}\n[{"Id": "next"',
    '{"limit": "a", "rows": {"nextUp": ["next"]}}\n[]',
    '{"limit": "a", "rows": {"nextUp": ["next"]}}\n["next"]',
  ]) {
    test('count as none when they cannot be read, such as $kept', () async {
      final ctx = _Context();
      ctx.files.files[_file] = Uint8List.fromList(
        utf8.encode(kept.replaceFirst('"a"', jsonEncode(const UserPolicy({'EnableLiveTvAccess': true}).limit))),
      );
      ctx.holdRows();
      await ctx.open();
      expect(ctx.shown, isEmpty);
    });
  }
}
