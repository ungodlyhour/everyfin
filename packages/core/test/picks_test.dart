import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';
import 'picks_server.dart';
import 'queue_player_test.dart' as queue;

Object? _example(String name) => jsonDecode(readFile('../../plugin/examples/picks/$name.json'));

Account _person(String id, {String server = 'home', String? pin, bool isSignedIn = true}) =>
    Account(serverId: server, serverName: 'Home', userId: id, userName: id, token: isSignedIn ? id : null, pin: pin);

/// Anna is signed in, with others beside her. Playing goes through the real queue player, with a player that pretends.
class _Context {
  _Context({
    List<Account>? others,
    PicksServer? plugin,
    Map<String, Object?> features = const {
      'picks': {
        'v': [1],
        'on': true,
      },
      'limits': {
        'v': [1],
        'on': false,
        'minutes': null,
      },
    },
  }) : fake = plugin ?? PicksServer() {
    server.answers
      ..addAll(fake.answers)
      ..['GET /Items'] = _list;
    for (final id in ['f1', 'f1-short', 'e1']) {
      server.answers['GET /Items/$id'] = queue.newItem(id, type: 'Movie');
      server.answers['POST /Items/$id/PlaybackInfo'] = {
        'PlaySessionId': id,
        'MediaSources': queue.newItem(id)['MediaSources'],
      };
    }
    final about = jsonEncode({'plugin': '0.5.0', 'features': features});
    store = MemoryStore({
      AccountStore.accountsKey: jsonEncode([
        for (final account in [
          anna,
          ...others ?? [_person('ben')],
        ])
          {...account.toJson(), 'baseUrl': 'http://server'},
      ]),
      AccountStore.lastKey: anna.id,
      'home/anna/plugin': about,
    });
    accounts = AccountStore(store);
  }

  final anna = _person('anna');
  final PicksServer fake;
  final playing = queue.TestContext(type: 'Movie');
  late final MemoryStore store;
  late final AccountStore accounts;
  late final _line = FakeLine();
  late final plugin = ServerPlugin(
    client: server.client(token: 'anna'),
    events: _line.events(server.client()),
    store: store,
    accountId: anna.id,
    isKnown: () => true,
    logger: playing.logger,
  );
  late final sut = Picks(
    host: anna,
    accounts: accounts,
    clientOf: (account) => server.client(token: account.token),
    plugin: plugin,
    library: Library(
      client: server.client(token: 'anna'),
      logger: playing.logger,
    ),
    player: player,
    store: store,
    onRefused: refused.add,
    onNews: news.add,
    logger: playing.logger,
  );
  final refused = <Account>[];
  final news = <PickNews>[];

  /// Titles that the server does not list, or not any more.
  final hidden = <String>{};

  FakeServer get server => playing.server;
  QueuePlayer get player => playing.sut;

  Object _list(ApiRequest request) => {
    'Items': [
      for (final id in request.uri.queryParametersAll['ids']!)
        if (!hidden.contains(id)) queue.newItem(id, type: id.startsWith('s') ? 'Series' : 'Movie'),
    ],
  };

  Future<PickRound> open() async {
    final round = sut.open();
    await pumpEventQueue();
    return round;
  }

  String get lastAsked => fake.asked.last.people;

  /// The film has another version, which is not one of those that suit all of them.
  void addLongVersion() => server.answers['GET /Items/f1'] = {
    ...queue.newItem('f1', type: 'Movie'),
    'MediaSources': [
      for (final id in ['f1', 'f1-long']) ...queue.newItem(id)['MediaSources']! as List,
    ],
  };

  /// As from its own page.
  Future<void> playFilm() async {
    await player.play(BaseItemDto(queue.newItem('f1', type: 'Movie')));
    await pumpEventQueue();
  }
}

String _namesOf(Iterable<Pick> picks) => picks.map((pick) => pick.item.id).join(' ');

String? _firstOf(PickRound round) => round.state.value.handful.firstOrNull?.item.id;

String _peopleOf(PickRound round) => round.people.value.map((account) => account.userId).join(' ');

void main() {
  group('the answers', () {
    test('of the plugin are read from its examples', () {
      Iterable<PickAnswer> read(String name) => switch ((_example(name)! as Map)['says']) {
        {'titles': final List<Object?> titles} => titles.map(PickAnswer.read),
        _ => const [],
      };

      final [crime, other] = [...read('films')];
      expect((crime.id, crime.start, crime.versions.length, crime.genre), (crime.start, crime.id, 2, 'Crime'));
      expect((other.versions.single, other.genre), (other.id, null));
      final series = read('series').single;
      expect(series.versions, {series.start});
      expect(series.start, isNot(series.id));
    });

    test('that are something else are a fault', () {
      expect(() => PickAnswer.read({'id': 'f1'}), throwsFormatException);
      expect(() => PickAnswer.read('f1'), throwsFormatException);
    });
  });

  group('who can be there', () {
    test('is everybody else here who is signed in on this server', () {
      final ctx = _Context(
        others: [
          _person('ben'),
          _person('kim', pin: '1234'),
          _person('out', isSignedIn: false),
          _person('away', server: 'work'),
        ],
      );

      expect([for (final other in ctx.sut.others) other.userId], ['ben', 'kim']);
      expect(ctx.sut.isOffered, isTrue);
    });

    test('is nobody when there is only one, and then nothing is offered', () {
      expect(_Context(others: []).sut.isOffered, isFalse);
      expect(_Context(others: [_person('away', server: 'work')]).sut.isOffered, isFalse);
    });

    for (final (what, features) in [
      ('without the plugin', const <String, Object?>{}),
      (
        'where it is turned off',
        const {
          'picks': {
            'v': [1],
            'on': false,
          },
        },
      ),
    ]) {
      test('does not matter $what', () => expect(_Context(features: features).sut.isOffered, isFalse));
    }
  });

  group('whoever was there the last time', () {
    test('is there again, whoever of them is signed in', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim'), _person('leo')]);
      final round = await ctx.open();
      expect(_peopleOf(round), 'anna');
      round
        ..add(ctx.accounts.find('home/ben')!)
        ..add(ctx.accounts.find('home/kim')!);
      await pumpEventQueue();

      expect(_peopleOf(await ctx.open()), 'anna ben kim');
      expect(jsonDecode(ctx.store.read('home/kim/picks')!), ['anna', 'ben']);
      expect(ctx.store.read('home/leo/picks'), isNull);
    });

    test('is there without a word when there is only one other', () async {
      expect(_peopleOf(await _Context().open()), 'anna ben');
    });

    test('still has to enter a PIN', () async {
      final ctx = _Context(others: [_person('kim', pin: '1234')]);
      expect(_peopleOf(await ctx.open()), 'anna');
      expect([for (final likely in ctx.sut.findLikely()) likely.userId], ['kim']);
    });

    test('is nobody new when it was somebody who has left this device', () async {
      final ctx = _Context(others: [_person('ben')]);
      ctx.store.values['home/anna/picks'] = '["leo"]';
      expect(_peopleOf(await ctx.open()), 'anna');
    });

    test('is not kept for somebody who has left this device meanwhile', () async {
      final ctx = _Context();
      ctx.fake.held = Completer();
      final round = await ctx.open();
      await ctx.accounts.remove(ctx.accounts.find('home/ben')!);
      ctx.fake.held!.complete();
      await pumpEventQueue();

      expect(round.state.value.phase, PickPhase.ready);
      expect(ctx.store.read('home/ben/picks'), isNull);
    });
  });

  group('a round', () {
    test('has everybody come in with their own sign-in, and shows a handful', () async {
      final ctx = _Context();
      final round = await ctx.open();

      expect(ctx.fake.rounds, {
        'r1': {'anna', 'ben'},
      });
      final PickState(:phase, :handful, :hasOthers) = round.state.value;
      expect((phase, _namesOf(handful), hasOthers), (PickPhase.ready, 'f1 f2 f3 f4 f5', true));
      expect((handful.first.genre, handful.first.length), ('Crime', const Duration(minutes: 20)));
    });

    test('looks through what one person may see while nobody else is there', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      final round = await ctx.open();
      expect(round.state.value.phase, PickPhase.alone);
      expect(round.state.value.picks, isEmpty);
      expect(ctx.lastAsked, 'anna');

      round.add(ctx.accounts.find('home/ben')!);
      expect(round.state.value.phase, PickPhase.looking);
      await pumpEventQueue();
      expect((round.state.value.phase, ctx.lastAsked), (PickPhase.ready, 'anna ben'));
    });

    test('goes by who is there now, whatever comes late', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      ctx.fake.unsuited['kim'] = {'f1'};
      final round = await ctx.open();
      final (ben, kim) = (ctx.accounts.find('home/ben')!, ctx.accounts.find('home/kim')!);
      final held = ctx.fake.held = Completer();
      round.add(ben);
      await pumpEventQueue();
      round
        ..add(kim)
        ..leave(ben);
      ctx.fake.held = null;
      await pumpEventQueue();
      expect((_peopleOf(round), ctx.lastAsked), ('anna kim', 'anna kim'));
      expect(_namesOf(round.state.value.handful), 'f2 f3 f4 f5 f6');

      held.complete();
      await pumpEventQueue();
      expect(_firstOf(round), 'f2');
    });

    test('keeps whoever is signed in', () async {
      final ctx = _Context();
      final round = await ctx.open();
      round.leave(ctx.anna);
      expect(_peopleOf(round), 'anna ben');
    });

    test('goes on without whoever has no sign-in any more', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      ctx.store.values['home/anna/picks'] = '["ben","kim"]';
      ctx.fake.refused.add('kim');
      final round = await ctx.open();

      expect(_peopleOf(round), 'anna ben');
      expect(ctx.refused.single.userId, 'kim');
      expect(round.state.value.phase, PickPhase.ready);
    });

    test('waits for somebody else when that was the only one', () async {
      final ctx = _Context();
      ctx.fake.refused.add('ben');
      expect((await ctx.open()).state.value.phase, PickPhase.alone);
    });

    test('begins anew when somebody cannot leave by themselves any more', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      ctx.store.values['home/anna/picks'] = '["ben","kim"]';
      final round = await ctx.open();
      ctx.fake.refused.add('kim');
      round.leave(ctx.accounts.find('home/kim')!);
      await pumpEventQueue();

      expect((round.id, ctx.lastAsked), ('r2', 'anna ben'));
      expect(round.state.value.phase, PickPhase.ready);
    });

    test('is without somebody who came unheard and has left since', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      final round = await ctx.open();
      final (ben, kim) = (ctx.accounts.find('home/ben')!, ctx.accounts.find('home/kim')!);
      ctx.fake.unanswered.add('ben');
      round.add(ben);
      await pumpEventQueue();
      expect(round.state.value.phase, PickPhase.failed);

      round
        ..leave(ben)
        ..add(kim);
      await pumpEventQueue();
      expect((round.state.value.phase, ctx.lastAsked), (PickPhase.ready, 'anna kim'));
    });

    test('is with somebody who left unheard and is back', () async {
      final ctx = _Context();
      final round = await ctx.open();
      final ben = ctx.accounts.find('home/ben')!;
      ctx.fake.unanswered.add('ben');
      round.leave(ben);
      await pumpEventQueue();

      round.add(ben);
      await pumpEventQueue();
      expect((round.state.value.phase, ctx.lastAsked), (PickPhase.ready, 'anna ben'));
    });

    test('begins anew when somebody came unheard and has no sign-in any more', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      final round = await ctx.open();
      final (ben, kim) = (ctx.accounts.find('home/ben')!, ctx.accounts.find('home/kim')!);
      ctx.fake.unanswered.add('ben');
      round.add(ben);
      await pumpEventQueue();
      ctx.fake.refused.add('ben');
      round.add(kim);
      await pumpEventQueue();

      expect((round.id, _peopleOf(round), ctx.lastAsked), ('r2', 'anna kim', 'anna kim'));
      expect(round.state.value.phase, PickPhase.ready);
    });

    test('begins anew when the server has forgotten it', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      round.choose(kind: PickKind.series);
      await pumpEventQueue();

      expect((round.id, ctx.lastAsked), ('r2', 'anna ben'));
      expect(_namesOf(round.state.value.handful), 's1 s2 s3');
    });

    test('begins anew without a word of whoever has left', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      ctx.store.values['home/anna/picks'] = '["ben","kim"]';
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      round.leave(ctx.accounts.find('home/kim')!);
      await pumpEventQueue();

      expect((round.id, ctx.lastAsked), ('r2', 'anna ben'));
      expect([for (final said in ctx.server.to('/everyfin/api/picks/1/r2/people')) said.method], ['POST']);
    });

    test('that does not last is a failure', () async {
      final ctx = _Context();
      ctx.server.answers['GET /everyfin/api/picks/1/r1/titles'] = {'state': 'gone'};
      expect((await ctx.open()).state.value.phase, PickPhase.failed);
    });

    test('can be tried again after a failure', () async {
      final ctx = _Context();
      ctx.fake.fault = const ServerUnreachable('away');
      final round = await ctx.open();
      expect(round.state.value.failure, isA<ServerUnreachable>());

      ctx.fake.fault = null;
      await round.look();
      expect(round.state.value.phase, PickPhase.ready);
    });

    test('has the plugin asked what it still does when it is not there', () async {
      final ctx = _Context();
      ctx.fake.fault = 404;
      ctx.server.answers['GET /everyfin/api/about'] = 404;
      await ctx.open();
      expect(ctx.sut.isOffered, isFalse);
    });

    test('says nothing more once nobody looks at it', () async {
      final ctx = _Context();
      ctx.fake.held = Completer();
      final round = await ctx.open();
      round.close();
      ctx.fake.held!.complete();
      await pumpEventQueue();
      expect(round.state.value.phase, PickPhase.looking);
    });
  });

  group('what they look for', () {
    test('can be series, of any length again', () async {
      final ctx = _Context();
      final round = await ctx.open();
      round.choose(longest: () => const Duration(minutes: 90));
      await pumpEventQueue();
      expect(ctx.fake.asked.last, (people: ctx.lastAsked, kind: 'film', minutes: 90, from: 0));

      round.choose(kind: PickKind.series);
      await pumpEventQueue();
      expect(ctx.fake.asked.last, (people: ctx.lastAsked, kind: 'series', minutes: null, from: 0));
      final pick = round.state.value.handful.first;
      expect((pick.item.id, pick.start.id, pick.versions.single), ('s1', 'e1', 'e1'));
    });

    test('stays when it is chosen again', () async {
      final ctx = _Context();
      final round = await ctx.open();
      round.choose(longest: () => const Duration(minutes: 90));
      await pumpEventQueue();
      final asked = ctx.fake.asked.length;
      round.choose(kind: PickKind.film);
      await pumpEventQueue();
      expect((ctx.fake.asked.length, round.wish.value.longest?.inMinutes), (asked, 90));
    });

    test('may be a version that the server lists nowhere', () async {
      final ctx = _Context();
      ctx.fake.titles['film'] = [
        PicksServer.newTitle('f1', start: 'f1-short'),
        PicksServer.newTitle('f2', start: 'gone'),
      ];
      ctx.hidden.addAll(['f1-short', 'gone']);
      final round = await ctx.open();
      expect([for (final pick in round.state.value.picks) (pick.item.id, pick.start.id)], [('f1', 'f1-short')]);
    });

    test('may not be there at all', () async {
      final ctx = _Context(plugin: PicksServer(films: 0));
      final PickState(:phase, :picks, :hasOthers) = (await ctx.open()).state.value;
      expect((phase, picks.length, hasOthers), (PickPhase.ready, 0, false));
    });

    test('is looked for again and again for as long as the server has not seen everything', () async {
      final ctx = _Context(plugin: PicksServer(films: 31));
      ctx.fake.unsuited['ben'] = {for (var number = 1; number <= 30; number++) 'f$number'};
      final round = await ctx.open();
      expect(_namesOf(round.state.value.handful), 'f31');
      expect([for (final question in ctx.fake.asked) question.from], [0, 10, 20, 30]);
    });
  });

  group('others', () {
    test('come at once, with more asked for ahead, and begin again after the last ones', () async {
      final ctx = _Context(plugin: PicksServer(films: 17));
      final round = await ctx.open();
      expect(ctx.fake.asked, hasLength(1));

      expect(await round.showOthers(), isTrue);
      expect(_namesOf(round.state.value.handful), 'f6 f7 f8 f9 f10');
      await pumpEventQueue();
      expect([for (final question in ctx.fake.asked) question.from], [0, 10]);

      await round.showOthers();
      await round.showOthers();
      expect(_namesOf(round.state.value.handful), 'f16 f17');
      expect(await round.showOthers(), isFalse);
      expect(_firstOf(round), 'f1');
    });

    test('are waited for when they are not there yet', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.held = Completer();
      await round.showOthers();
      final others = round.showOthers();
      expect(round.state.value.phase, PickPhase.looking);
      expect(round.state.value.handful, isEmpty);

      ctx.fake.held!.complete();
      expect(await others, isTrue);
      expect(_namesOf(round.state.value.handful), 'f11 f12');
    });

    test('that do not come leave those before them', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.fault = const ServerUnreachable('away');
      await round.showOthers();
      await expectLater(round.showOthers(), throwsA(isA<ServerUnreachable>()));
      expect((round.state.value.phase, round.state.value.from), (PickPhase.ready, 5));

      ctx.fake.fault = null;
      await round.showOthers();
      expect(round.state.value.from, 10);
    });

    test('are those of another round when the server has forgotten this one', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      await round.showOthers();
      await pumpEventQueue();
      expect((round.id, _firstOf(round)), ('r1', 'f6'));

      expect(await round.showOthers(), isTrue);
      expect((round.id, _firstOf(round)), ('r2', 'f1'));
    });

    test('are those of another round when somebody waits for them behind the last one', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      round.prepare(5);
      await pumpEventQueue();
      expect((round.id, round.state.value.picks.length), ('r1', 10));
      expect(round.state.value.failure, isNotNull);

      final steps = <(PickPhase, int)>[];
      round.state.listen((state) => steps.add((state.phase, state.picks.length)));
      round.prepare(10);
      await pumpEventQueue();
      expect(steps, [(PickPhase.ready, 10), (PickPhase.looking, 0), (PickPhase.ready, 10)]);
      expect((round.id, _firstOf(round)), ('r2', 'f1'));
      expect((round.state.value.phase, round.state.value.failure), (PickPhase.ready, null));
    });

    test('that were on their way before somebody waited for them are so as well', () async {
      final ctx = _Context();
      final round = await ctx.open();
      final answer = ctx.server.answers['GET /everyfin/api/picks/1/r1/titles'] = Completer<Object?>();
      round
        ..prepare(5)
        ..prepare(10);
      answer.complete(const {'state': 'gone'});
      await pumpEventQueue();
      expect((round.id, _firstOf(round), round.state.value.phase), ('r2', 'f1', PickPhase.ready));
    });

    test('that do not come to whoever waits behind the last one are a failure that can be tried again', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.fault = const ServerUnreachable('away');
      round.prepare(10);
      await pumpEventQueue();
      final PickState(:phase, :picks, :failure, :hasMore) = round.state.value;
      expect((phase, picks.length, hasMore), (PickPhase.ready, 10, true));
      expect(failure, isA<ServerUnreachable>());

      ctx.fake.fault = null;
      round.prepare(10);
      await pumpEventQueue();
      expect((round.state.value.picks.length, round.state.value.failure), (12, null));
    });

    test('that another round cannot bring leave nothing to choose from', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      ctx.server.answers['POST /everyfin/api/picks/1'] = const ServerUnreachable('away');
      round.prepare(10);
      await pumpEventQueue();
      expect(round.state.value.phase, PickPhase.failed);
      expect(round.state.value.failure, isA<ServerUnreachable>());
    });

    test('that another round cannot bring to whoever asked for them leave nothing either', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      ctx.server.answers['POST /everyfin/api/picks/1'] = const ServerUnreachable('away');
      await round.showOthers();
      await expectLater(round.showOthers(), throwsA(isA<ServerUnreachable>()));
      expect((round.state.value.phase, round.state.value.hasOthers), (PickPhase.failed, false));
    });

    test('are not those of another round for whoever only looks at the last ones', () async {
      final ctx = _Context();
      ctx.fake.unsuited['ben'] = {'f8', 'f9', 'f10'};
      const titles = 'GET /everyfin/api/picks/1/r1/titles';
      ctx.server.answers[titles] = Sequence([
        ctx.server.answers[titles],
        const {'state': 'gone'},
      ]);
      final round = await ctx.open();
      await round.showOthers();
      await pumpEventQueue();
      expect((round.id, _namesOf(round.state.value.handful)), ('r1', 'f6 f7'));
    });

    test('take the place of one that was begun', () async {
      final ctx = _Context();
      final round = await ctx.open();
      round.drop(round.state.value.handful.first);
      expect(_namesOf(round.state.value.handful), 'f2 f3 f4 f5 f6');
    });
  });

  group('the time of a day', () {
    test('is that of whoever has the least of it left', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      ctx.store.values['home/anna/picks'] = '["ben","kim"]';
      ctx.fake.left.addAll({'ben': 7200, 'kim': 2880});
      final round = await ctx.open();
      expect(round.time.value?.left.inMinutes, 48);

      round.leave(ctx.accounts.find('home/kim')!);
      await pumpEventQueue();
      expect(round.time.value?.left.inMinutes, 120);
    });

    test('is nobody\'s business where nobody has a limit', () async {
      expect((await _Context().open()).time.value, isNull);
    });

    test('is not asked for where the server knows no limits', () async {
      final ctx = _Context(
        features: const {
          'picks': {
            'v': [1],
            'on': true,
          },
        },
      );
      await ctx.open();
      expect(ctx.server.to('/everyfin/api/limits/1/me'), isEmpty);
    });
  });

  group('what they have chosen', () {
    test('plays once the server knows for whom', () async {
      final ctx = _Context();
      final round = await ctx.open();
      expect(await ctx.sut.play(round, round.state.value.handful.first), PickStart.begun);
      await pumpEventQueue();

      expect(ctx.fake.played, [(round: 'r1', title: 'f1', people: 'anna ben')]);
      expect(ctx.playing.playing, 'f1');
      expect(ctx.news, isEmpty);
    });

    test('waits for whoever has to make room for it', () async {
      final ctx = _Context();
      final round = await ctx.open();
      await ctx.player.play(BaseItemDto(queue.newItem('e1', type: 'Movie')));
      await pumpEventQueue();

      final (:start, :begin) = await ctx.sut.ask(round, round.state.value.handful.first);
      expect((start, ctx.playing.playing), (PickStart.begun, 'e1'));

      unawaited(ctx.player.stop());
      unawaited(begin!());
      await pumpEventQueue();
      expect(ctx.playing.playing, 'f1');
      expect((ctx.fake.played.length, ctx.news.length), (1, 0));
    });

    test('is the version that is short enough', () async {
      final ctx = _Context();
      ctx.fake.titles['film'] = [PicksServer.newTitle('f1', start: 'f1-short')];
      final round = await ctx.open();
      await ctx.sut.play(round, round.state.value.handful.first);
      await pumpEventQueue();
      expect(ctx.playing.playing, 'f1-short');
    });

    test('does not play when it suits somebody no more', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.unsuited['ben'] = {'f1'};
      expect(await ctx.sut.play(round, round.state.value.handful.first), PickStart.notForAll);
      expect(ctx.player.isIdle, isTrue);
    });

    test('does not play when the server has forgotten the round', () async {
      final ctx = _Context();
      final round = await ctx.open();
      ctx.fake.rounds.clear();
      expect(await ctx.sut.play(round, round.state.value.handful.first), PickStart.over);
      expect(ctx.player.isIdle, isTrue);
    });

    test('gives way to what somebody has asked for since', () async {
      final ctx = _Context();
      final round = await ctx.open();
      final started = ctx.sut.play(round, round.state.value.handful.first);
      ctx.player.ask();
      await started;
      await pumpEventQueue();
      expect(ctx.player.isIdle, isTrue);
    });

    for (final (what, change) in <(String, void Function(_Context ctx, PickRound round))>[
      ('somebody else has come', (ctx, round) => round.add(ctx.accounts.find('home/kim')!)),
      ('they look for something else', (_, round) => round.choose(kind: PickKind.series)),
      ('nobody looks at it any more', (_, round) => round.close()),
      (
        'the server has started again',
        (ctx, round) {
          ctx.fake.rounds.clear();
          round.prepare(10);
        },
      ),
      (
        'the server is away after it has started again',
        (ctx, round) {
          ctx.fake.rounds.clear();
          ctx.server.answers['POST /everyfin/api/picks/1'] = const ServerUnreachable('away');
          round.prepare(10);
        },
      ),
    ]) {
      test('does not begin once $what', () async {
        final ctx = _Context(others: [_person('ben'), _person('kim')]);
        ctx.store.values['home/anna/picks'] = '["ben"]';
        final round = await ctx.open();
        ctx.fake.heldPlay = Completer();
        final started = ctx.sut.play(round, round.state.value.handful.first);
        await pumpEventQueue();
        change(ctx, round);
        await pumpEventQueue();
        ctx.fake.heldPlay!.complete();

        expect(await started, PickStart.givenUp);
        await pumpEventQueue();
        expect(ctx.player.isIdle, isTrue);
      });
    }

    test('is told of once more after what is shown before it', () async {
      final ctx = _Context();
      ctx.playing.addIntro();
      ctx.server.answers['GET /Items/f1/Intros'] = ctx.server.answers['GET /Items/e1/Intros'];
      final round = await ctx.open();
      await ctx.sut.play(round, round.state.value.handful.first);
      await pumpEventQueue();
      expect((ctx.playing.playing, ctx.fake.played.length), ('i1', 1));

      await ctx.playing.finishItem();
      expect((ctx.playing.playing, ctx.fake.played.length), ('f1', 2));
    });

    test('counts for one alone in another version, which is said once', () async {
      final ctx = _Context()..addLongVersion();
      final round = await ctx.open();
      await ctx.sut.play(round, round.state.value.handful.first);
      await pumpEventQueue();
      expect(ctx.news, isEmpty);

      await ctx.player.selectVersion('f1-long');
      await ctx.player.selectVersion('f1');
      await ctx.player.selectVersion('f1-long');
      await pumpEventQueue();
      expect((ctx.player.playback.state.value.source?.id, ctx.news.single), ('f1-long', PickNews.alone));
    });

    test('counts for all of them wherever they begin it, for as long as they choose', () async {
      final ctx = _Context();
      final round = await ctx.open();
      await ctx.playFilm();
      expect(ctx.fake.played.single.title, 'f1');
      expect(ctx.news, [PickNews.together]);

      await ctx.player.stop();
      round.close();
      await ctx.playFilm();
      expect(ctx.fake.played, hasLength(1));
    });

    test('counts for whoever is there when it begins again', () async {
      final ctx = _Context(others: [_person('ben'), _person('kim')]);
      ctx.store.values['home/anna/picks'] = '["ben"]';
      final round = await ctx.open();
      await ctx.sut.play(round, round.state.value.handful.first);
      await pumpEventQueue();
      await ctx.player.stop();
      round.close();

      ctx.store.values['home/anna/picks'] = '["kim"]';
      await ctx.open();
      await ctx.playFilm();
      expect(ctx.fake.played.last, (round: 'r2', title: 'f1', people: 'anna kim'));
      expect(ctx.news, [PickNews.together]);
    });

    for (final (what, spoil) in <(String, void Function(PicksServer fake))>[
      ('the round is over', (fake) => fake.rounds.clear()),
      ('it suits somebody no more', (fake) => fake.unsuited['ben'] = {'f1'}),
      ('the server does not answer', (fake) => fake.fault = const ServerUnreachable('away')),
    ]) {
      test('counts for one alone from its own page once $what, which is said', () async {
        final ctx = _Context();
        await ctx.open();
        spoil(ctx.fake);
        await ctx.playFilm();
        expect((ctx.playing.playing, ctx.news.single), ('f1', PickNews.notCounted));
      });
    }

    test('is nobody\'s business while nothing is noted', () async {
      final ctx = _Context();
      await ctx.open();
      ctx.player.isUnnoted.value = true;
      await ctx.playFilm();
      expect((ctx.playing.playing, ctx.fake.played.length, ctx.news.length), ('f1', 0, 0));
    });

    test('is not said of it once something else is on', () async {
      final ctx = _Context();
      await ctx.open();
      ctx.fake.heldPlay = Completer();
      await ctx.playFilm();
      await ctx.player.play(BaseItemDto(queue.newItem('e1', type: 'Movie')));
      await pumpEventQueue();
      ctx.fake.heldPlay!.complete();
      await pumpEventQueue();
      expect((ctx.playing.playing, ctx.news.length), ('e1', 0));
    });

    test('is not said again of what goes on', () async {
      final ctx = _Context()..addLongVersion();
      await ctx.open();
      ctx.fake.rounds.clear();
      await ctx.playFilm();
      await ctx.player.selectVersion('f1-long');
      await pumpEventQueue();
      expect(ctx.news, hasLength(1));
    });

    test('is told once it opens again, when the server did not hear of it', () async {
      final ctx = _Context()..addLongVersion();
      ctx.fake.titles['film'] = [
        PicksServer.newTitle('f1', versions: ['f1', 'f1-long']),
      ];
      await ctx.open();
      ctx.fake.fault = const ServerUnreachable('away');
      await ctx.playFilm();
      ctx.fake.fault = null;
      await ctx.player.selectVersion('f1-long');
      await pumpEventQueue();
      expect(ctx.fake.played.single.title, 'f1');
      expect(ctx.news, [PickNews.notCounted, PickNews.together]);
    });

    test('counts for one alone where that begins a version that is too long', () async {
      final ctx = _Context();
      ctx.fake.titles['film'] = [PicksServer.newTitle('f1', start: 'f1-short')];
      await ctx.open();
      await ctx.playFilm();
      expect(ctx.news, [PickNews.alone]);
    });

    test('is nothing else that plays meanwhile', () async {
      final ctx = _Context();
      await ctx.open();
      await ctx.player.play(BaseItemDto(queue.newItem('e1', type: 'Movie')));
      await pumpEventQueue();
      expect(ctx.fake.played, isEmpty);
    });

    test('is no longer new once somebody has begun it', () async {
      final ctx = _Context();
      final pick = (await ctx.open()).state.value.handful.first;
      expect(await ctx.sut.hasBegun(pick), isFalse);

      ctx.server.answers['GET /Items/f1'] = {
        ...queue.newItem('f1', type: 'Movie'),
        'UserData': {'PlaybackPositionTicks': 600000000},
      };
      expect(await ctx.sut.hasBegun(pick), isTrue);
    });
  });
}
