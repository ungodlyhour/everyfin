import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'quick_connect_server.dart';

final _home = Uri.parse('http://server');
final _outside = Uri.parse('https://films.example.org/jellyfin');
const _car = ClientIdentity(client: 'Everyfin video', version: '0.6.0', device: 'Pixel', deviceId: 'car');

/// A phone where Amy and Ben are signed in with the usual app, and nobody with the one for the screen of a car.
class _Context {
  _Context({Map<String, Object?> answers = const {}}) {
    server = FakeServer({...door.answers, ...answers});
  }

  final door = QuickConnectServer();
  late final FakeServer server;
  final here = AccountStore(MemoryStore());

  SignIn newSignIn() => SignIn(
    server: ServerInfo(id: 's1', name: 'Home', version: '12.4.0', baseUrl: _home),
    client: JellyfinClient(route: OneAddress(_home), identity: _car, transport: server),
    accounts: here,
  );

  Future<({DeviceRequest request, EntryAnswer answer})> expectCar() => expectEntry(
    const EntryQuestion(_car),
    client: server.client(token: 'amy'),
    serverId: 's1',
    addresses: [_home, _outside],
    name: 'Everyfin video',
  );

  Iterable<String> authorizationsTo(String path) => [
    for (final request in server.requests)
      if (request.uri.path == path) request.headers['Authorization']!,
  ];
}

void main() {
  group('what the two apps say to each other', () {
    test('arrives as it was said', () {
      final question = EntryWord.tryParse(const EntryQuestion(_car).toText())! as EntryQuestion;
      expect(
        [question.device.client, question.device.version, question.device.device, question.device.deviceId],
        ['Everyfin video', '0.6.0', 'Pixel', 'car'],
      );

      final said = EntryAnswer(serverId: 's1', addresses: [_home, _outside], secrets: const ['a', 'b']);
      final answer = EntryWord.tryParse(said.toText())! as EntryAnswer;
      expect(
        [answer.serverId, answer.addresses, answer.secrets],
        [
          's1',
          [_home, _outside],
          ['a', 'b'],
        ],
      );
    });

    for (final text in ['', 'hello', '7', '{}', '{"client": "Everyfin"}', '{"addresses": [], "secrets": []}']) {
      test('is nothing where it is "$text"', () => expect(EntryWord.tryParse(text), isNull));
    }
  });

  group('the usual app', () {
    test('has the server wait for the other one, as the device that it is, and tells nobody of any sign-in', () async {
      final ctx = _Context();
      final (:request, :answer) = await ctx.expectCar();

      expect((request.codes.length, request.device), (placesInCode, 'Everyfin video'));
      expect(answer.secrets, [for (final code in request.codes) 'secret of $code']);
      expect(answer.addresses, [_home, _outside]);
      expect(answer.toText(), isNot(contains('amy')));
      final asked = ctx.authorizationsTo('/QuickConnect/Initiate');
      expect(asked, everyElement(allOf(contains('DeviceId="car"'), isNot(contains('Token=')))));
    });

    test('goes on with fewer places where the server gives no more', () async {
      final ctx = _Context()..door.left = 2;

      expect((await ctx.expectCar()).request.codes, hasLength(2));
    });

    test('says so where the server has no numbers at all', () async {
      final ctx = _Context(answers: {'POST /QuickConnect/Initiate': 401});

      await expectLater(ctx.expectCar(), throwsA(isA<RequestRejected>()));
    });
  });

  group('the app for the screen of a car', () {
    test('gets a sign-in of its own for each of those who may be in, and the first of them watches', () async {
      final ctx = _Context();
      final (:request, :answer) = await ctx.expectCar();
      ctx.door
        ..approve(request.codes[1], person: 'amy', by: 'amy')
        ..approve(request.codes[0], person: 'ben', by: 'ben');

      final result = await ctx.newSignIn().withSecrets(answer.secrets);

      expect((result?.watcher?.userId, result?.isComplete), ('ben', true));
      expect(ctx.here.active.value?.userId, 'ben');
      expect(
        {for (final account in ctx.here.all.value) account.userId: account.token},
        {'ben': 'new token of ben', 'amy': 'new token of amy'},
      );
    });

    for (final (failed, reply, why) in [
      (0, const ApiResponse(500), 'the watcher is refused'),
      (1, const ApiResponse(500), 'the second person is refused'),
      (0, const ApiResponse(200, {}), 'the watcher gets an empty answer'),
    ]) {
      test('keeps the other sign-in without changing who watches when $why', () async {
        final ctx = _Context();
        final (:request, :answer) = await ctx.expectCar();
        ctx.door
          ..approve(request.codes[0], person: 'ben', by: 'ben')
          ..approve(request.codes[1], person: 'amy', by: 'amy');
        ctx.server.answers['POST /Users/AuthenticateWithQuickConnect'] = (ApiRequest asked) =>
            (asked.body! as Map<String, Object?>)['Secret'] == answer.secrets[failed] ? reply : ctx.door.enter(asked);
        final watched = <Account?>[];
        ctx.here.active.listen(watched.add);

        final result = await ctx.newSignIn().withSecrets(answer.secrets);

        final watcher = failed == 0 ? null : 'ben';
        expect(result?.isComplete, isFalse);
        expect(result?.watcher?.userId, watcher);
        expect(ctx.here.all.value.single.token, failed == 0 ? 'new token of amy' : 'new token of ben');
        expect(watched.map((person) => person?.userId), [if (watcher != null) watcher]);
        expect(ctx.here.active.value?.userId, watcher);
      });
    }

    test('an unused number that has expired leaves the watcher alone', () async {
      final ctx = _Context();
      final (:request, :answer) = await ctx.expectCar();
      ctx.door.approve(request.codes.first, person: 'ben', by: 'ben');

      final result = await ctx.newSignIn().withSecrets([...answer.secrets, 'secret of nothing']);

      expect((result?.watcher?.userId, result?.isComplete), ('ben', true));
    });

    test('says so when nobody gets in', () async {
      final ctx = _Context();

      await expectLater(ctx.newSignIn().withSecrets(['secret of nothing']), throwsA(isA<RequestRejected>()));
      expect(ctx.here.all.value, isEmpty);
    });

    test('lets nobody in before somebody has said yes', () async {
      final ctx = _Context();
      final (:request, :answer) = await ctx.expectCar();

      expect(await ctx.newSignIn().withSecrets(answer.secrets), isNull);
      expect(ctx.here.all.value, isEmpty);
      expect(ctx.authorizationsTo('/Users/AuthenticateWithQuickConnect'), isEmpty);
    });
  });
}
