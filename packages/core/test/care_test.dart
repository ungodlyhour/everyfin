import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fake_line.dart';
import 'fakes.dart';

typedef _Json = Map<String, Object?>;

const _account = Account(serverId: 's1', serverName: 'Home', userId: 'anna', userName: 'Anna', token: 't');
const _simple = '/everyfin/api/simple/1';
const _care = '/everyfin/api/care/1';
const _film = BaseItemDto({'Id': 'film', 'Name': 'Spring', 'Type': 'Movie'});

class _Context {
  _Context({bool looksAfter = true, bool enabled = false, bool isAdministrator = false}) {
    said = {
      'plugin': '1',
      'features': {
        'simple': {
          'v': [1],
          'on': true,
          'enabled': enabled,
        },
        'care': {
          'v': [1],
          'on': true,
          'looksAfter': looksAfter,
          'administrator': isAdministrator,
        },
      },
    };
    store.values['s1/anna/plugin'] = jsonEncode(said);
  }

  /// By the plugin.
  late final _Json said;

  final store = MemoryStore();
  final events = FakeLine();
  _Json page = {'rev': 1, 'on': true, 'subtitles': 'off', 'places': List<Object?>.filled(6, null)};
  late final server = FakeServer({
    'GET $_simple/rose': () => page,
    'PUT $_simple/rose': () => page,
    'GET $_care/me': {
      'people': [
        {'id': 'rose', 'name': 'Rose'},
        {'id': 'anna', 'name': 'Anna'},
        {'id': 'old', 'name': 'Old', 'disabled': true},
      ],
    },
  });
  late final profile = Profile(client: server.client(), logger: MemoryLogger());
  late final plugin = ServerPlugin(
    client: server.client(),
    events: events.events(server.client()),
    store: store,
    accountId: _account.id,
    isKnown: () => true,
    logger: MemoryLogger(),
  );
  late final care = Care(
    client: server.client(),
    plugin: plugin,
    me: _account.userId,
    home: SimpleHome(
      client: server.client(),
      plugin: plugin,
      account: _account,
      profile: profile,
      store: store,
      isKnown: () => true,
      now: DateTime.now,
    ),
  );

  Future<CareVisit> visit() async => CareVisit(care, const CarePerson('rose', 'Rose'), await care.home.read('rose'));
}

void main() {
  test('only those who can choose a page have the way to one, without a question', () {
    expect(_Context().care.canPut(_film), isTrue);
    expect(_Context(looksAfter: false).care.canPut(_film), isFalse);
    expect(_Context(looksAfter: false, enabled: true).care.canPut(_film), isTrue);
    expect(_Context().care.canPut(const BaseItemDto({'Id': 'a', 'Type': 'Season'})), isFalse);
    expect(_Context().server.requests, isEmpty);
  });

  test('a title can go on a page of my own, and those I look after come after it', () async {
    const mine = CarePerson('anna', 'Anna');
    expect((await _Context().care.findPeople()).map((one) => one.id), ['rose']);
    expect((await _Context(enabled: true).care.findPeople(mine: mine)).map((one) => one.id), ['anna', 'rose']);
    final alone = _Context(looksAfter: false, enabled: true);
    expect((await alone.care.findPeople(mine: mine)).map((one) => one.id), ['anna']);
    expect(alone.server.requests, isEmpty);
  });

  test('whoever has nobody left to look after gets none of them to choose', () async {
    const mine = CarePerson('anna', 'Anna');
    final ctx = _Context(enabled: true);
    await ctx.care.findPeople(mine: mine);
    ctx.server.answers['GET /everyfin/api/about'] = _Context(looksAfter: false, enabled: true).said;
    await ctx.plugin.ask();
    expect((await ctx.care.findPeople(mine: mine)).map((one) => one.id), ['anna']);
  });

  test('a change that comes too late shows the newer page and can be sent again', () async {
    final ctx = _Context();
    final visit = await ctx.visit();
    ctx.page = {...ctx.page, 'rev': 5};
    ctx.server.answers['PUT $_simple/rose'] = (ApiRequest _) => ApiResponse(409, ctx.page);
    expect(await visit.put(2, _film, words: 'For Sunday'), CareAnswer.changed);
    expect(visit.page.rev, 5);
    ctx.server.answers['PUT $_simple/rose'] = () => ctx.page = {...ctx.page, 'rev': 6};
    expect(await visit.change(visit.retry!), CareAnswer.saved);
    expect(ctx.server.requests.where((request) => request.method == 'PUT').last.body, {
      'rev': 5,
      'number': 2,
      'title': 'film',
      'words': 'For Sunday',
    });
    expect(visit.retry, isNull);
  });

  test('a second change waits until somebody asks for it again', () async {
    final ctx = _Context();
    final visit = await ctx.visit();
    final held = Completer<Object?>();
    ctx.server.answers['PUT $_simple/rose'] = held;
    final first = visit.setOn();
    expect(await visit.put(1, _film), isNull);
    expect(await visit.isOver(), isFalse);
    held.complete(ctx.page);
    expect(await first, CareAnswer.saved);
    expect(ctx.server.changes, hasLength(1));
  });

  for (final (reply, answer) in [
    ({'state': 'not_visible'}, CareAnswer.hidden),
    (404, CareAnswer.lost),
    (403, CareAnswer.lost),
  ]) {
    test('$reply says that the title or the page is $answer', () async {
      final ctx = _Context();
      final visit = await ctx.visit();
      ctx.server.answers['PUT $_simple/rose'] = reply;
      expect(await visit.put(1, _film), answer);
    });
  }

  test('a server in trouble takes nobody away, and one that knows no such helper does', () async {
    final ctx = _Context();
    final visit = await ctx.visit();
    ctx.server.answers['GET $_care/people/rose'] = const ServerUnreachable('away');
    expect(await visit.isOver(), isFalse);
    ctx.server.answers['GET $_care/people/rose'] = 404;
    expect(await visit.isOver(), isTrue);
  });

  for (final state in ['sent', 'away']) {
    test('starting something on their screen is $state', () async {
      final ctx = _Context();
      final visit = await ctx.visit();
      ctx.server.answers['POST $_simple/rose/play'] = {'state': state};
      expect((await visit.play(_film))?.name, state);
    });
  }

  test('an administrator changes who helps, and sees the newer list after somebody else did', () async {
    final ctx = _Context(isAdministrator: true);
    _Json rose(List<String> helpers) => {'id': 'rose', 'name': 'Rose', 'helpers': helpers, 'rev': helpers.join('.')};
    ctx.server.answers['GET $_care/people'] = () => {
      'people': [
        rose(['kim']),
        {'id': 'kim', 'name': 'Kim'},
        {'id': 'old', 'name': 'Old', 'disabled': true},
      ],
    };
    await ctx.care.load();
    final visit = await ctx.visit();
    expect(visit.candidates.map((one) => one.id), ['kim']);
    expect(visit.helpers.single.name, 'Kim');
    ctx.server.answers['PUT $_care/people/rose'] = rose([]);
    expect(await visit.toggleHelper('kim'), CareAnswer.saved);
    expect(ctx.server.to('$_care/people/rose').single.body, {'rev': 'kim', 'helpers': <String>[]});
    expect(visit.helpers, isEmpty);
    ctx.server.answers['PUT $_care/people/rose'] = 409;
    expect(await visit.toggleHelper('kim'), CareAnswer.changed);
    expect(visit.helpers.single.name, 'Kim');
  });

  test('channels are there to choose without a library for them, and collections are not', () async {
    final ctx = _Context();
    List<Object?> views(List<String> kinds) => [
      for (final kind in kinds) {'Id': kind, 'CollectionType': kind},
    ];
    ctx.server.answers['GET /UserViews'] = {
      'Items': views(['movies', 'boxsets']),
    };
    Future<List<CollectionType?>> kinds({required bool canWatch}) async => [
      for (final view in await ctx.care.findLibraries(canWatchChannels: canWatch)) view.collectionType,
    ];
    expect(await kinds(canWatch: true), [CollectionType.livetv, CollectionType.movies]);
    expect(await kinds(canWatch: false), [CollectionType.movies]);
    ctx.server.answers['GET /UserViews'] = {
      'Items': views(['livetv']),
    };
    expect(await kinds(canWatch: true), [CollectionType.livetv]);
    expect(Care.titlesIn(null, term: 'spr').kinds, contains(BaseItemKind.tvChannel));
    expect(Care.titlesIn(BaseItemDto.of(id: 'b', collectionType: CollectionType.books)).kinds, [BaseItemKind.book]);
  });
}
