import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fakes.dart';
import 'requests_test.dart' show newRequest, newTitle;
import 'seerr_server.dart';

const _about = 'GET /everyfin/api/about';
const _me = 'GET $throughServer/api/v1/auth/me';
const _facts = 'GET $throughServer/api/v1/settings/public';
const _ask = 'POST $throughServer/api/v1/request';
const _english = LanguageTag(language: 'en');
const _film = (kind: OutsideKind.film, number: 603);
const _elsewhere = 'http://films.example.org:5055';

final _unknown = _saying('unknown_there', 403);

Matcher refuses(Refusal reason) => throwsA(isA<SeerrRefused>().having((error) => error.reason, 'reason', reason));

/// What the plugin says itself.
ApiResponse _saying(String state, int status) => ApiResponse(status, {'state': state});

Object? _example(String name) => jsonDecode(readFile('../../plugin/examples/requests/$name.json'));

/// The examples of the plugin with [names], as a server answers them.
Map<String, Object?> _answering(Iterable<String> names) => {
  for (final example in names.map(_example))
    if (example case {'asked': final String asked, 'status': final int status})
      asked.split('?').first.replaceFirst(' ', ' $throughServer'): ApiResponse(status, example['says']),
};

/// What the plugin says about this person.
Map<String, Object?> _plugin({
  bool isOn = true,
  String? state = 'on',
  List<int> versions = const [1],
  String version = '1',
}) => {
  'plugin': version,
  'features': {
    'requests': {'v': versions, 'on': isOn, 'state': ?state},
  },
};

/// Takes its time with what is kept about requests.
class _SlowStore extends MemoryStore {
  _SlowStore(super.values, {this.written});

  final Future<void>? written;

  @override
  Future<void> write(String key, String? value) async {
    await super.write(key, value);
    await (key.contains('requests') ? written : null);
  }
}

final _notForThem = _plugin(isOn: false, state: 'not_for_you');
final _nobodyConnected = _plugin(isOn: false, state: 'off');

void main() {
  group('through the server', () {
    late FakeServer server;
    SeerrClient open(Map<String, Object?> answers, {ServerRoute? route}) =>
        SeerrClient.throughServer((server = FakeServer(answers)).client(route: route), version: 1);

    test('says what the service says about itself and about them', () async {
      final sut = open(_answering(['me', 'facts']));

      final me = await sut.getMe();
      final facts = await sut.getFacts();

      expect((me.id, me.canAsk(OutsideKind.film), me.canDecide), (2, true, false));
      expect((facts.name, facts.takesSingleSeasons, facts.hasSpecials), ('Seerr', true, false));
      expect(server.requests.first.headers, {'Authorization': contains('token')});
    });

    for (final (example, standing, asker) in [
      ('film-wanted-by-me', Standing.approved, 'ben'),
      ('film-wanted-by-somebody-else', Standing.approved, ''),
      ('film-loading', Standing.loading, null),
      ('film-there', Standing.there, null),
      ('plex-film', Standing.approved, ''),
      ('film-blocked', Standing.blocked, null),
      ('film-refused-to-me', Standing.declined, null),
      ('film-refused-to-somebody-else', Standing.free, null),
    ]) {
      test('$example is ${standing.name}', () async {
        final sut = open(_answering([example]));
        final asked = (_example(example)! as Map<String, Object?>)['asked']! as String;

        final title = await sut.getTitle((
          kind: OutsideKind.film,
          number: int.parse(RegExp(r'\d+$').firstMatch(asked)![0]!),
        ), language: _english);

        expect(title.normal.standing, standing);
        if (asker != null) {
          expect(title.normal.requests.single.askerName, asker);
        }
      });
    }

    test('has the titles, rows and requests of the service', () async {
      final sut = open(_answering(['search', 'rows', 'own-requests', 'all-requests', 'quota', 'language']));

      final found = await sut.getCards(SeerrList.search('matrix'), page: 1, language: _english);
      final own = await sut.getRequests(personId: _number('own-requests'), start: 0, limit: 20);
      final all = await sut.getRequests(start: 0, limit: 20);
      final (:films, seasons: _) = await sut.getAllowances(_number('quota'));

      expect(found.cards.first.item.name, 'The Matrix');
      expect(await sut.getRows(), isNotEmpty);
      expect(own.entries, isNotEmpty);
      expect(all.entries, isNotEmpty);
      expect((films.limit, films.left), (1, 0));
      await sut.getLanguage(_number('language'));
    });

    test('hands a name on as the service wants it written', () async {
      final sut = open(_answering(['search']));

      await sut.getCards(SeerrList.search('a b*c&d'), page: 1, language: _english);

      expect(server.requests.single.uri.query, startsWith('query=a%20b%2Ac%26d&page=1'));
    });

    for (final (example, refusal) in [
      ('refused-limit', Refusal.limitUsed),
      ('refused-twice', Refusal.taken),
      ('refused-nothing-left', Refusal.nothingLeft),
    ]) {
      test('$example is ${refusal.name}', () async {
        final sut = open(_answering([example]));

        await expectLater(sut.ask(_film, is4k: false), refuses(refusal));
      });
    }

    test('knows that somebody else was quicker', () async {
      final sut = open(_answering(['refused-too-late']));

      await expectLater(sut.withdraw(1), refuses(Refusal.decided));
    });

    /// How each state is heard. What it answers with is in the examples.
    final heard = {
      'off': refuses(Refusal.notOffered),
      'not_for_you': refuses(Refusal.notOffered),
      'unknown_there': refuses(Refusal.noAccount),
      'unreachable': throwsA(isA<SeerrUnreachable>()),
      'failed': refuses(Refusal.noDetails),
    };
    for (final MapEntry(key: state, value: statuses) in (_example('states')! as Map<String, Object?>).entries) {
      if (heard[state] case final matcher?) {
        test('$state is understood wherever it is said', () async {
          final sut = open({
            for (final MapEntry(key: asked, value: status) in (statuses! as Map<String, Object?>).entries)
              asked.replaceFirst(' ', ' $throughServer'): _saying(state, status! as int),
          });

          await expectLater(sut.getTitle(_film, language: _english), matcher);
          await expectLater(sut.ask(_film, is4k: false), matcher);
        });
      }
    }

    for (final (what, answer, matcher) in [
      ('a plugin that has gone', const ApiResponse(404), refuses(Refusal.notOffered)),
      ('a feature that failed', const ApiResponse(424), throwsA(isA<SeerrUnreachable>())),
      (
        'a server that lets nobody in at this hour',
        const ApiResponse(403),
        throwsA(isA<RequestRejected>().having((error) => error.statusCode, 'status', 403)),
      ),
      (
        'a server that is starting',
        const ApiResponse(503),
        throwsA(allOf(isA<ServerUnreachable>(), isNot(isA<SeerrUnreachable>()))),
      ),
      (
        'a server that is away',
        const ServerUnreachable('at http://server/?query=secret', wasHeard: false),
        throwsA(
          isA<ServerUnreachable>()
              .having((error) => error, 'itself', isNot(isA<SeerrUnreachable>()))
              .having((error) => error.reason, 'reason', isNot(contains('secret')))
              .having((error) => error.wasHeard, 'wasHeard', isFalse),
        ),
      ),
    ]) {
      test('$what is what it is', () async {
        final sut = open({'GET $throughServer/api/v1/movie/603': answer});

        await expectLater(sut.getTitle(_film, language: _english), matcher);
      });
    }

    test('goes to where the server is by now', () async {
      final route = KnownAddresses([
        Uri.parse('http://home:8096'),
        Uri.parse('https://films.example.org/jellyfin'),
      ], check: (address) async => address.host == 'home' ? const ServerUnreachable('silent') : null);
      server = FakeServer({
        'GET /jellyfin$throughServer/api/v1/auth/me': (_answering(['me'])).values.single,
      });
      final sut = SeerrClient.throughServer(server.client(route: route), version: 1);

      await sut.getMe();

      expect('${server.requests.single.uri}', 'https://films.example.org/jellyfin$throughServer/api/v1/auth/me');
    });

    test('requests a film once, also when nobody hears the answer', () async {
      Uri? gone;
      final [home, away] = [Uri.parse('http://home:8096'), Uri.parse('https://films.example.org')];
      final route = KnownAddresses([
        home,
        away,
      ], check: (address) async => address == gone ? const ServerUnreachable('silent') : null);
      final sut = open({
        ..._answering(['me']),
        _ask: const ServerUnreachable('cut'),
      }, route: route);
      await sut.getMe();

      gone = home;
      await expectLater(sut.ask(_film, is4k: false), throwsA(isA<ServerUnreachable>()));

      expect(server.to('$throughServer/api/v1/request'), hasLength(1));
    });
  });

  group('someone', () {
    ({SeerrServer server, SeerrConnection sut, ServerPlugin plugin, RequestsStore store, Profile profile}) newContext({
      Object? told,
      Map<String, Object?> answers = const {},
      bool isConnected = false,
      bool isOff = false,
      String address = 'http://home:5055',
      Future<void>? written,
    }) {
      final server = SeerrServer({
        ..._answering(['me', 'facts']),
        _about: ?told,
        ...answers,
      });
      final kept = _SlowStore({if (told != null) '${newAccount().id}/plugin': jsonEncode(told)}, written: written);
      final store = RequestsStore(kept);
      if (isConnected) {
        server.sessions.add('one');
        unawaited(store.setAddress('s1', Uri.parse(address)));
        unawaited(store.setCookie(newAccount().id, 'one', url: Uri.parse(address)));
      }
      if (isOff) {
        unawaited(store.forget(newAccount().id, isOff: true));
      }
      final client = server.client(address: 'http://home:8096');
      final profile = Profile(client: client, logger: MemoryLogger());
      final plugin = newPlugin(client, store: kept);
      final sut = SeerrConnection(
        plugin: plugin,
        transport: server,
        store: store,
        account: newAccount(),
        client: client,
        own: OwnAccount(client: client, userId: theirId),
        profile: profile,
        isKnown: () => true,
        logger: MemoryLogger(),
      );
      return (server: server, sut: sut, plugin: plugin, store: store, profile: profile);
    }

    Future<void> ask(SeerrConnection sut) =>
        sut.run((service) => service.getCards(SeerrList.trending, page: 1, language: _english));

    const trending = 'GET $throughServer/api/v1/discover/trending';
    final trendingAnswer = _answering(['trending']);

    test('of whom the server was told last has it at once, and connects nothing', () async {
      final (:server, :sut, plugin: _, :store, :profile) = newContext(told: _plugin(), answers: trendingAnswer);

      sut.start();
      expect((sut.state.value, sut.isUpToServer.value), (SeerrState.on, true));
      await profile.load();
      expect(server.asked, isEmpty);

      await Future.wait([ask(sut), ask(sut)]);

      expect(server.asked, isEmpty);
      expect(server.to('$throughServer/api/v1/auth/me'), hasLength(1));
      expect(server.to('$throughServer/api/v1/settings/public'), hasLength(1));
      expect((sut.person?.id, sut.facts?.name), (2, 'Seerr'));
      expect(store.addressOf('s1'), isNull);
    });

    test('has its pictures from the server, without asking for the way', () async {
      final (:server, :sut, plugin: _, store: _, profile: _) = newContext(told: _plugin(), answers: trendingAnswer);
      sut.start();
      expect(sut.hasPicturesOnServer, isTrue);

      await ask(sut);

      expect('${sut.pictureUri('a.jpg', width: 300)}', 'http://home:8096$throughServer/picture/w342/a.jpg');
      expect('${sut.pictureUri('a.jpg', width: 9999)}', 'http://home:8096$throughServer/picture/w1280/a.jpg');
      expect(server.requests.where((request) => request.uri.path.contains('backdrops')), isEmpty);
    });

    group('who is connected already', () {
      test('is taken over without a word', () async {
        final (:server, :sut, :plugin, :store, :profile) = newContext(isConnected: true, answers: trendingAnswer);
        server.answers['GET /api/v1/discover/trending'] = server.forThem(const {'results': <Object?>[]});
        final states = <SeerrState>[];
        sut
          ..start()
          ..state.listen(states.add);
        await profile.load();
        await ask(sut);
        final before = server.asked.length;
        expect(sut.hasPicturesOnServer, isFalse);

        server.answers[_about] = _plugin();
        await plugin.ask();
        await pumpEventQueue();
        await ask(sut);

        expect(states, isEmpty);
        expect(sut.isUpToServer.value, isTrue);
        expect(server.asked.skip(before), ['POST /auth/logout']);
        expect(server.to(trending.split(' ').last), hasLength(1));
        expect(store.hasSession(newAccount().id), isFalse);
        expect(sut.hasPicturesOnServer, isTrue);
      });

      test('keeps the rights they had until the server has said which', () async {
        final (:server, :sut, :plugin, store: _, :profile) = newContext(isConnected: true, answers: trendingAnswer);
        sut.start();
        await profile.load();
        await sut.refreshPerson();
        final before = sut.person;

        server.answers[_about] = _plugin();
        await plugin.ask();

        expect(before, isNotNull);
        expect(sut.person, before);
      });

      test('goes on through the server with what was asked while nobody answered', () async {
        final late = Completer<Object?>();
        final (:server, :sut, :plugin, store: _, :profile) = newContext(
          isConnected: true,
          address: _elsewhere,
          answers: {...trendingAnswer, 'GET /api/v1/settings/public': (ApiRequest _) => late.future},
        );
        sut.start();
        await profile.load();
        final asked = ask(sut);
        await pumpEventQueue();

        server.answers[_about] = _plugin();
        await plugin.ask();
        late.completeError(const ServerUnreachable('silent'));

        await asked;
        expect(sut.person?.id, 2);
        expect(sut.state.value, SeerrState.on);
      });

      test('is not signed in there again by what was on its way', () async {
        final me = Completer<Object?>();
        final (:server, :sut, :plugin, :store, :profile) = newContext(
          isConnected: true,
          answers: {...trendingAnswer, 'GET /api/v1/auth/me': (ApiRequest _) => me.future},
        );
        sut.start();
        await profile.load();
        final asked = ask(sut);
        await pumpEventQueue();

        server.answers[_about] = _plugin();
        await plugin.ask();
        me.complete(ended.body);
        server.answers['GET /api/v1/auth/me'] = ended;
        await asked;

        expect(server.signIns, 0);
        expect(store.hasSession(newAccount().id), isFalse);
        expect(sut.state.value, SeerrState.on);
      });

      test('and is in the middle of signing in again stays with the server', () async {
        final code = Completer<Object?>();
        final (:server, :sut, :plugin, :store, :profile) = newContext(
          isConnected: true,
          answers: {...trendingAnswer, 'GET /QuickConnect/Enabled': code},
        );
        server.sessions.clear();
        sut.start();
        await profile.load();
        final asked = ask(sut);
        await pumpEventQueue();

        server.answers[_about] = _plugin();
        await plugin.ask();
        code.complete(true);
        await asked;

        expect(sut.state.value, SeerrState.on);
        expect(store.hasSession(newAccount().id), isFalse);
        expect(server.to(trending.split(' ').last), hasLength(1));
      });

      test('keeps it turned off when they turned it off', () async {
        final (:server, :sut, :plugin, store: _, :profile) = newContext(isOff: true);
        sut.start();
        await profile.load();

        server.answers[_about] = _plugin();
        await plugin.ask();
        await pumpEventQueue();

        expect((sut.state.value, sut.isUpToServer.value), (SeerrState.off, true));
        expect(server.to('$throughServer/api/v1/auth/me'), isEmpty);
      });
    });

    group('who signs in by themselves', () {
      final beside = Uri.parse('http://home:5055');

      test('cannot any more once the server does it', () async {
        final (:server, :sut, :plugin, :store, :profile) = newContext(answers: trendingAnswer);
        sut.start();
        await profile.load();
        server.answers[_about] = _plugin();
        await plugin.ask();

        await expectLater(sut.connect(beside, password: 'secret'), refuses(Refusal.notAllowed));

        expect(server.asked, isEmpty);
        expect((store.addressOf('s1'), store.hasSession(newAccount().id)), (null, false));
        await ask(sut);
        expect(server.to(trending.split(' ').last), hasLength(1));
      });

      test('stays with the server when it takes over while that is written down', () async {
        final written = Completer<void>();
        final (:server, :sut, :plugin, :store, :profile) = newContext(answers: trendingAnswer, written: written.future);
        sut.start();
        await profile.load();
        final connected = expectLater(sut.connect(beside), refuses(Refusal.notAllowed));
        await pumpEventQueue();
        expect(store.hasSession(newAccount().id), isTrue);

        server.answers[_about] = _plugin();
        await plugin.ask();
        written.complete();
        await connected;

        expect(server.asked.last, 'POST /auth/logout');
        expect(store.hasSession(newAccount().id), isFalse);
        await ask(sut);
        expect(server.to(trending.split(' ').last), hasLength(1));
      });
    });

    group('what was asked for before the server took over', () {
      const list = 'GET /api/v1/request';
      const count = 'GET /api/v1/request/count';
      const changes = '$throughServer/api/v1/request';

      /// The service beside the server has request 4, and the one that the server asks has [there] of the same number.
      Future<({SeerrServer server, Requests requests, ServerPlugin plugin, RequestEntry entry})> newRequests({
        required Map<String, Object?> there,
        List<int> seasons = const [],
      }) async {
        final path = seasons.isEmpty ? 'movie/9' : 'tv/9';
        final (:server, :sut, :plugin, store: _, :profile) = newContext(
          isConnected: true,
          answers: {
            list: {
              'results': [newRequest(4, seasons: seasons)],
            },
            count: const {'pending': 1},
            _me: const {'id': 2, 'jellyfinUserId': theirId, 'permissions': 2},
            'GET $changes': {
              'results': [there],
            },
            'GET $changes/count': const {'pending': 7},
            'GET $throughServer/api/v1/$path': newTitle(9, status: 2, requests: [there]),
            for (final change in ['POST $changes/4/approve', 'POST $changes/4/retry', 'DELETE $changes/4'])
              change: there,
            'PUT $changes/4': newRequest(4, seasons: const [1, 2]),
            'POST $changes': newRequest(5, seasons: const [2]),
            'POST /api/v1/request/4/approve': newRequest(4),
          },
        );
        server.me = {...server.me, 'permissions': 2};
        sut.start();
        await profile.load();
        final requests = Requests(
          connection: sut,
          client: server.client(address: 'http://home:8096'),
          profile: profile,
          language: () => _english,
          now: () => DateTime.utc(2026, 12, 22),
          logger: MemoryLogger(),
        );
        final entry = (await requests.newRequestList(RequestFilter.waiting).take(20)).single;
        return (server: server, requests: requests, plugin: plugin, entry: entry);
      }

      Future<void> takeOver(SeerrServer server, ServerPlugin plugin) async {
        server.answers[_about] = _plugin();
        await plugin.ask();
      }

      final another = newRequest(4, askedAt: DateTime.utc(2025));
      for (final (what, change, does) in [
        (
          'is approved',
          (Requests sut, RequestEntry entry) => sut.decide(entry, isApproved: true),
          'POST $changes/4/approve',
        ),
        ('is taken back', (Requests sut, RequestEntry entry) => sut.withdraw(entry.request), 'DELETE $changes/4'),
        ('is tried again', (Requests sut, RequestEntry entry) => sut.retry(entry.request), 'POST $changes/4/retry'),
      ]) {
        test('$what there', () async {
          final (:server, :requests, :plugin, :entry) = await newRequests(there: newRequest(4));
          await takeOver(server, plugin);

          await change(requests, entry);

          expect(server.changes.skipWhile((change) => change.endsWith('logout')), [does]);
        });

        test('never $what where another request has its number', () async {
          final (:server, :requests, :plugin, :entry) = await newRequests(there: another);
          await takeOver(server, plugin);

          await expectLater(change(requests, entry), refuses(Refusal.gone));

          expect(server.changes, ['POST /api/v1/auth/logout']);
          final now = (await requests.newRequestList(RequestFilter.waiting).take(20)).single;
          expect((now.request.askedAt, requests.isSettled(now.request)), (DateTime.utc(2025), false));
        });
      }

      for (final (what, there, does) in [
        ('gets more seasons there', newRequest(4, seasons: const [1]), 'PUT $changes/4'),
        (
          'leaves another one with its number alone, and the seasons are asked for anew',
          newRequest(4, seasons: const [1], askedAt: DateTime.utc(2025)),
          'POST $changes',
        ),
      ]) {
        test(what, () async {
          final (:server, :requests, :plugin, :entry) = await newRequests(there: there, seasons: const [1]);
          final shown = OutsideTitle(
            item: BaseItemDto.of(id: outsideId(OutsideKind.series, 9), type: BaseItemKind.series),
            normal: Report(standing: Standing.waiting, requests: [entry.request]),
          );
          await takeOver(server, plugin);

          await requests.ask(shown, is4k: false, seasons: const [2]);

          expect(server.changes.skip(1), [does]);
        });
      }

      test('is asked for again, and so is how many wait', () async {
        final (:server, :requests, :plugin, entry: _) = await newRequests(there: another);
        await requests.countWaiting();
        expect(requests.waiting.value, 1);
        final before = requests.acts.value;

        await takeOver(server, plugin);
        await pumpEventQueue();

        expect(requests.acts.value, before + 1);
        expect(requests.waiting.value, 7);
      });

      test('and decided says nothing about another one with its number', () async {
        final (:server, :requests, :plugin, :entry) = await newRequests(there: another);
        await requests.decide(entry, isApproved: true);
        expect(requests.isSettled(entry.request), isTrue);

        await takeOver(server, plugin);

        final now = (await requests.newRequestList(RequestFilter.waiting).take(20)).single;
        expect(requests.isSettled(now.request), isFalse);
      });

      test('and found decided only then says nothing about another one with its number', () async {
        final (:server, :requests, :plugin, :entry) = await newRequests(there: another);
        await takeOver(server, plugin);

        requests.noteDecided(entry.request);

        final now = (await requests.newRequestList(RequestFilter.waiting).take(20)).single;
        expect((requests.isSettled(entry.request), requests.isSettled(now.request)), (true, false));
      });
    });

    test('turns it off and on again', () async {
      final (:server, :sut, plugin: _, :store, :profile) = newContext(told: _plugin(), answers: trendingAnswer);
      sut.start();
      await profile.load();

      await sut.disconnect();

      expect((sut.state.value, store.isOff(newAccount().id)), (SeerrState.off, true));
      await expectLater(ask(sut), refuses(Refusal.notAllowed));
      // What is on the screen keeps its pictures.
      expect(sut.pictureUri('a.jpg', width: 300)?.path, startsWith(throughServer));

      await sut.resume();
      await ask(sut);

      expect((sut.state.value, store.isOff(newAccount().id)), (SeerrState.on, false));
      expect(server.asked, isEmpty);
    });

    for (final (what, told) in [
      ('nobody has connected it for everybody', _nobodyConnected),
      ('this app is too old for it', _plugin(versions: const [2])),
      ('the feature is broken', _plugin(isOn: false, state: null)),
    ]) {
      test('connects by themselves when $what', () async {
        final (:server, :sut, plugin: _, store: _, :profile) = newContext(told: told, isConnected: true);
        sut.start();
        await profile.load();
        await sut.refreshPerson();

        expect((sut.state.value, sut.isUpToServer.value), (SeerrState.on, false));
        expect(server.asked, contains('GET /auth/me'));
        expect(server.to('$throughServer/api/v1/auth/me'), isEmpty);
      });
    }

    group('left out', () {
      test('gets nothing, and has no session of their own either', () async {
        final (:server, :sut, plugin: _, :store, :profile) = newContext(told: _notForThem, isConnected: true);
        sut.start();
        await profile.load();
        await pumpEventQueue();

        expect((sut.state.value, sut.isUpToServer.value), (SeerrState.leftOut, true));
        expect(server.asked, ['POST /auth/logout']);
        expect(store.hasSession(newAccount().id), isFalse);
        await expectLater(ask(sut), refuses(Refusal.notAllowed));
      });

      test('is so as an administrator as well, who hears that it is on', () {
        final (server: _, :sut, plugin: _, store: _, profile: _) = newContext(told: _plugin(state: 'not_for_you'));
        sut.start();

        expect(sut.state.value, SeerrState.leftOut);
      });

      test('meanwhile hears of it with the next question', () async {
        final (:server, :sut, plugin: _, store: _, :profile) = newContext(told: _plugin(), answers: trendingAnswer);
        sut.start();
        await profile.load();
        await ask(sut);

        server.answers[_about] = _notForThem;
        server.answers[trending] = _saying('not_for_you', 403);
        await expectLater(Future.wait([ask(sut), ask(sut)]), refuses(Refusal.notOffered));
        await pumpEventQueue();

        expect(sut.state.value, SeerrState.leftOut);
        expect(server.to('/everyfin/api/about'), hasLength(1));
      });
    });

    test('who is not known there has a page, and is let in once they are', () async {
      final (:server, :sut, plugin: _, store: _, :profile) = newContext(
        told: _plugin(),
        answers: {...trendingAnswer, _me: _unknown, _facts: _unknown},
      );
      sut.start();
      await profile.load();

      await expectLater(ask(sut), refuses(Refusal.noAccount));
      expect(sut.state.value, SeerrState.noAccount);
      expect(SeerrState.withPage, contains(sut.state.value));

      server.answers.addAll(_answering(['me', 'facts']));
      await ask(sut);
      expect(sut.state.value, SeerrState.on);

      // And taken out again later.
      server.answers.addAll({_me: _unknown, trending: _unknown});
      await expectLater(ask(sut), refuses(Refusal.noAccount));
      await expectLater(ask(sut), refuses(Refusal.noAccount));
      expect(sut.state.value, SeerrState.noAccount);
    });

    test('stays while the service or the server is away', () async {
      final (:server, :sut, plugin: _, store: _, :profile) = newContext(
        told: _plugin(),
        answers: {...trendingAnswer, _me: _saying('unreachable', 424)},
      );
      sut.start();
      await profile.load();

      await expectLater(ask(sut), throwsA(isA<SeerrUnreachable>()));
      server.answers[_me] = const ServerUnreachable('gone');
      await expectLater(ask(sut), throwsA(isNot(isA<SeerrUnreachable>())));
      expect(sut.state.value, SeerrState.on);

      server.answers.addAll(_answering(['me']));
      await ask(sut);
      expect(sut.state.value, SeerrState.on);
    });

    test('is told what they may not do, and what they may instead', () async {
      final (:server, :sut, plugin: _, store: _, :profile) = newContext(told: _plugin());
      sut.start();
      await profile.load();
      await sut.refreshPerson();
      expect(sut.person?.canAsk(OutsideKind.film), isTrue);

      server.answers[_ask] = ended;
      server.answers[_me] = {'id': 2, 'jellyfinUserId': theirId, 'permissions': 0};
      await expectLater(
        sut.runWithoutPictures((service) => service.ask(_film, is4k: false)),
        refuses(Refusal.notAllowed),
      );

      expect(sut.person?.canAsk(OutsideKind.film), isFalse);
      expect((sut.state.value, server.signIns), (SeerrState.on, 0));
    });

    test('is never signed in anywhere because the service will not say who they are', () async {
      final (:server, :sut, plugin: _, store: _, profile: _) = newContext(told: _plugin(), answers: {_ask: ended});
      sut.start();
      await sut.refreshPerson();

      server.answers[_me] = ended;
      await expectLater(sut.runWithoutPictures((service) => service.ask(_film, is4k: false)), refuses(Refusal.unclear));

      expect(sut.state.value, SeerrState.on);
      expect(server.asked, isEmpty);
    });

    group('when the plugin goes', () {
      test('has nothing, as somebody new', () async {
        final (:server, :sut, :plugin, store: _, :profile) = newContext(told: _plugin(), answers: trendingAnswer);
        sut.start();
        await profile.load();
        await ask(sut);

        server.answers[trending] = 404;
        server.answers.remove(_about);
        await expectLater(ask(sut), refuses(Refusal.notOffered));
        await pumpEventQueue();

        expect(plugin.answer.value, isNull);
        expect((sut.state.value, sut.isUpToServer.value), (SeerrState.off, false));
        expect(server.asked, isEmpty);
      });

      test('is signed in beside the server again, where they had been', () async {
        final (:server, :sut, :plugin, :store, :profile) = newContext(told: _plugin(), isConnected: true);
        sut.start();
        await profile.load();
        await pumpEventQueue();
        expect(store.hasSession(newAccount().id), isFalse);

        server.answers.remove(_about);
        await plugin.ask();
        await pumpEventQueue();
        await sut.refreshPerson();

        expect((sut.state.value, server.signIns), (SeerrState.on, 1));
        expect(sut.hasPicturesOnServer, isFalse);
        expect('${sut.pictureUri('a.jpg', width: 300)}', startsWith('http://home:5055/'));
      });
    });

    group('an age limit', () {
      const limits = {'MaxParentalRating': 12};
      Map<String, Object?> person(Map<String, Object?> policy) => {'Id': theirId, 'Name': 'asker', 'Policy': policy};

      test('says more than that it is not for them', () async {
        final (server: _, :sut, plugin: _, store: _, :profile) = newContext(
          told: _notForThem,
          answers: {'GET /Users/Me': person(limits)},
        );
        sut.start();
        await profile.load();

        expect(sut.state.value, SeerrState.ageLimited);
      });

      test('that comes ends it, and one that goes has the server asked again', () async {
        final (:server, :sut, plugin: _, store: _, :profile) = newContext(told: _plugin(), answers: trendingAnswer);
        sut.start();
        await profile.load();
        expect(sut.state.value, SeerrState.on);

        server.answers['GET /Users/Me'] = person(limits);
        await profile.reload();
        expect(sut.state.value, SeerrState.ageLimited);
        await expectLater(ask(sut), refuses(Refusal.notAllowed));

        server.answers['GET /Users/Me'] = person(const {});
        await profile.reload();
        await ask(sut);

        expect(sut.state.value, SeerrState.on);
        expect(server.to('/everyfin/api/about'), hasLength(1));
      });

      test('that the server spoke of is over once it is', () async {
        final (:server, :sut, plugin: _, store: _, :profile) = newContext(
          told: _notForThem,
          answers: {'GET /Users/Me': person(limits)},
        );
        sut.start();
        await profile.load();

        server.answers['GET /Users/Me'] = person(const {});
        server.answers[_about] = _plugin();
        await profile.reload();
        await pumpEventQueue();

        expect(sut.state.value, SeerrState.on);
      });
    });
  });
}

/// Whose number an example is about.
int _number(String example) =>
    int.parse(RegExp(r'/user/(\d+)').firstMatch((_example(example)! as Map<String, Object?>)['asked']! as String)![1]!);
