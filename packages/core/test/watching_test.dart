import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';
import 'memory_files.dart';

const _about = 'GET /everyfin/api/about';
const _removed = '/everyfin/api/watching/1/removed';
const _film = BaseItemDto({'Id': 'film', 'Type': 'Movie'});
const _series = BaseItemDto({'Id': 'series', 'Type': 'Series'});
const _first = BaseItemDto({'Id': 'first', 'Type': 'Episode', 'SeriesId': 'series'});
const _next = BaseItemDto({'Id': 'next', 'Type': 'Episode', 'SeriesId': 'series'});

Object? _example(String name) => jsonDecode(readFile('../../plugin/examples/$name.json'));

void main() {
  late FakeServer server;
  late ServerPlugin plugin;
  late Watching sut;
  late Shelves home;
  final logger = MemoryLogger();

  Shelf row(ShelfKind kind, List<BaseItemDto> items) => Shelf(
    id: kind.name,
    kind: kind,
    load: () async {
      final last = server.changes.lastOrNull;
      return [
        for (final item in items)
          if (last != 'PUT $_removed/${item.id}' && last != 'PUT $_removed/${item.seriesId}') item,
      ];
    },
    logger: logger,
  );

  setUp(() async {
    server = FakeServer({_about: _example('about/with-watching')});
    final client = server.client();
    plugin = ServerPlugin(
      client: client,
      events: FakeLine().events(client),
      store: MemoryStore(),
      accountId: 'person',
      isKnown: () => true,
      logger: logger,
    );
    home = Shelves()
      ..show([
        row(ShelfKind.continueWatching, [_film, _first]),
        row(ShelfKind.nextUp, [_next]),
        row(ShelfKind.latest, [_next, _series]),
      ]);
    final kept = KeptRows(
      client: client,
      files: MemoryFiles(),
      accountId: 'person',
      profile: Profile(client: client, logger: logger),
      background: testBackground,
      isKnown: () => true,
      logger: logger,
    );
    sut = Watching(client: client, plugin: plugin, home: home, keptRows: kept);
    await home.ensure();
    await plugin.ask();
  });

  test('offers removal for each title in either row, its series and other films left halfway', () async {
    const position = {'PlaybackPositionTicks': 7};
    for (final title in [
      _film,
      _series,
      _next,
      _first,
      const BaseItemDto({'Id': 'm', 'Type': 'Movie', 'UserData': position}),
    ]) {
      expect(sut.canRemove(title), isTrue);
    }
    for (final title in [
      const BaseItemDto({'Type': 'Episode'}),
      const BaseItemDto({'Id': 'another', 'Type': 'Episode', 'SeriesId': 'series'}),
      const BaseItemDto({'Id': 'sound', 'Type': 'Audio', 'UserData': position}),
      const BaseItemDto({'Id': 'season', 'Type': 'Season', 'UserData': position}),
    ]) {
      expect(sut.canRemove(title), isFalse);
    }
    expect(server.requests, hasLength(1));
    server.answers[_about] = _example('about/without-features');
    await plugin.ask();
    expect(sut.canRemove(_next), isFalse);
  });

  test('one episode leaves its series in the other row and Undo brings it back', () async {
    server.answers['PUT $_removed/first'] = _example('watching/removed');
    server.answers['DELETE $_removed/first'] = _example('watching/restored');
    final undo = await sut.remove('first');

    expect(home.all.first.items.value, [_film]);
    expect(home.visible.value![1].items.value, [_next]);
    expect(sut.canRemove(_first), isFalse);
    await undo!();
    expect(home.all.first.items.value, [_film, _first]);
    expect(server.changes, ['PUT $_removed/first', 'DELETE $_removed/first']);
    expect(server.to('$_removed/first').every((request) => request.body == null && !request.uri.hasQuery), isTrue);
  });

  group('takeOut', () {
    final forgotten = <String>[];
    Future<void> forget() async => forgotten.add('film');
    bool isWanted() => true;
    setUp(forgotten.clear);

    test('keeps the place where the server can, and can be undone', () async {
      server.answers['PUT $_removed/film'] = _example('watching/removed');
      final taken = await sut.takeOut(_film, isWanted: isWanted, forget: forget);
      expect(taken!.isKept, isTrue);
      expect(taken.undo, isNotNull);
      expect(forgotten, isEmpty);
    });

    test('forgets the place where the server cannot keep it', () async {
      server.answers[_about] = _example('about/without-features');
      await plugin.ask();
      final taken = await sut.takeOut(_film, isWanted: isWanted, forget: forget);
      expect(taken, (isKept: false, undo: null));
      expect(forgotten, ['film']);
      expect(server.changes, isEmpty);
    });

    test('says that things have changed where nobody agreed to lose the place', () async {
      server.answers[_about] = _example('about/without-features');
      await plugin.ask();
      await expectLater(sut.takeOut(_film, isWanted: isWanted), throwsA(isA<ChangedMeanwhile>()));
      expect(server.changes, isEmpty);
    });

    test('changes nothing for whoever has gone', () async {
      expect(await sut.takeOut(_film, isWanted: () => false, forget: forget), isNull);
      expect(forgotten, isEmpty);
      expect(server.changes, isEmpty);
    });
  });

  test('a repeated removal clears the stale row but has nothing to undo', () async {
    server.answers['PUT $_removed/first'] = {'state': 'removed', 'changed': false};
    expect(await sut.remove('first'), isNull);
    expect(home.all.first.items.value, [_film]);
  });

  test('an answer without a change flag cannot undo an earlier removal', () async {
    server.answers['PUT $_removed/first'] = {'state': 'removed'};
    expect(await sut.remove('first'), isNull);
    expect(home.all.first.items.value, [_film]);
  });

  for (final whole in [false, true]) {
    test('the combined row finds another episode unless the whole series went ($whole)', () async {
      final again = Completer<List<BaseItemDto>>();
      var answers = 0;
      final combined = Shelf(
        kind: ShelfKind.keepWatching,
        id: 'merged',
        load: () async => ++answers == 1 ? [_first, _film] : again.future,
        logger: logger,
      );
      home.show([combined]);
      await home.ensure();
      final id = whole ? 'series' : 'first';
      server.answers['PUT $_removed/$id'] = _example('watching/removed');
      await sut.remove(id);
      expect(combined.items.value, [_film]);
      expect(answers, 2);
      again.complete([if (!whole) _next, _film]);
      await home.ensure();
      expect(combined.items.value, [if (!whole) _next, _film]);
    });
  }

  test('a series goes from both rows and the combined row, leaving other lists and closed pages alone', () async {
    final combined = row(ShelfKind.keepWatching, [_next, _film]);
    final library = Shelves()..show([combined]);
    final leave = sut.follow(library);
    await library.ensure();
    server.answers['PUT $_removed/series'] = _example('watching/removed');
    final undo = await sut.remove('series');

    expect(home.visible.value!.map((row) => row.items.value), [
      [_film],
      [_next, _series],
    ]);
    expect(combined.items.value, [_film]);
    expect(sut.canRemove(_series), isFalse);
    leave();
    server.answers['DELETE $_removed/series'] = _example('watching/restored');
    await undo!();
    expect(home.visible.value, hasLength(3));
    expect(combined.items.value, [_film]);
  });

  test('what is only in an open library counts too and an old answer cannot put it back', () async {
    const video = BaseItemDto({'Id': 'v', 'Type': 'Video'});
    final old = Completer<List<BaseItemDto>>();
    var calls = 0;
    final shelf = Shelf(
      id: 'videos',
      kind: ShelfKind.continueWatching,
      logger: logger,
      load: () async => switch (++calls) {
        1 => [video],
        2 => old.future,
        _ => <BaseItemDto>[],
      },
    );
    final page = Shelves()..show([shelf]);
    await page.ensure();
    expect(sut.canRemove(video), isFalse);
    sut.follow(page);
    expect(sut.canRemove(video), isTrue);
    final loading = shelf.load();
    server.answers['PUT $_removed/v'] = _example('watching/removed');
    await sut.remove('v');
    expect(page.visible.value, isEmpty);
    old.complete([video]);
    await loading;
    expect(page.visible.value, isEmpty);
  });

  for (final (what, answer, error) in [
    ('refuses', 403, isA<RequestRejected>()),
    ('is gone', 404, isA<RequestRejected>()),
    ('answers something else', {'state': 'other', 'changed': true}, isA<FormatException>()),
  ]) {
    test('when the plugin $what the title and its position stay as they are', () async {
      server.answers['PUT $_removed/next'] = answer;
      server.answers[_about] = 404;
      await expectLater(sut.remove('next'), throwsA(error));
      await pumpEventQueue();

      expect(server.changes, ['PUT $_removed/next']);
      expect(sut.canRemove(_next), answer != 404);
      expect(home.visible.value![1].items.value, [_next]);
    });
  }
}
