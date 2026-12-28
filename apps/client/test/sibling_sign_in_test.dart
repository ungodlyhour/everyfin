import 'package:client/i18n.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/sign_in_screen.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/quick_connect_server.dart';
import 'guests.dart';
import 'harness.dart';

const _button = 'Sign in with Everyfin on this phone';
const _car = ClientIdentity(client: 'Everyfin video', version: '0.6.0', device: 'Pixel', deviceId: 'car');
final _question = const SiblingQuestion(_car).toText();

/// The usual app with people in it, and the app for the screen of a car beside it.
Future<(GuestContext, FakeSibling)> _startUsual(
  WidgetTester tester, {
  List<String> here = const ['amy', 'ben'],
  Map<String, Object?> answers = const {},
}) async {
  final ctx = await GuestContext.withGuests(tester, here: here, sibling: FakeSibling());
  ctx.server.answers.addAll(answers);
  return (ctx, ctx.platform.sibling!);
}

/// The app for the screen of a car with nobody in it yet, on a phone where the usual one is in the [state].
Future<TestContext> _startCarApp(
  WidgetTester tester, {
  SiblingState state = SiblingState.ready,
  CarState car = CarState.away,
  Map<String, Object?> answers = const {},
}) async {
  isCarApp = true;
  addTearDown(() => isCarApp = false);
  final ctx = TestContext(tester, {
    'GET /System/Info/Public': {'Id': 's1', 'ServerName': 'Home', 'Version': '12.4.0', 'StartupWizardCompleted': true},
    ...answers,
  });
  ctx.platform
    ..sibling = (FakeSibling()..state = state)
    ..car = FakeCar(car);
  await ctx.start(isSignedIn: false, phone: phoneSize);
  return ctx;
}

void main() {
  group('the usual app', () {
    testWidgets('asks once who may be in the other one, and hands it no sign-in', (tester) async {
      final (ctx, sibling) = await _startUsual(tester);
      sibling.tell!(_question);
      await ctx.settle();
      expect(find.text('Sign in Everyfin video'), findsOneWidget);
      expect(sibling.heard, isEmpty);

      await ctx.tap('Sign in as Amy');

      final answer = sibling.heard.single as SiblingAnswer;
      expect(
        [answer.serverId, answer.addresses],
        [
          's1',
          [Uri.parse('http://server')],
        ],
      );
      expect(ctx.door.approved, {'100001': 'amy'});
      expect(answer.secrets.first, 'secret of 100001');
      await ctx.finish();
    });

    testWidgets('goes back to the other one without a word when nobody may', (tester) async {
      final (ctx, sibling) = await _startUsual(tester);
      sibling.tell!(_question);
      await ctx.settle();

      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(sibling.heard, isEmpty);
      expect(ctx.platform.exits, 1);
      expect(ctx.door.approved, isEmpty);
      await ctx.finish();
    });

    testWidgets('only says where the server is when that lets nobody in without their password', (tester) async {
      final (ctx, sibling) = await _startUsual(tester, answers: {'POST /QuickConnect/Initiate': 401});
      sibling.tell!(_question);
      await ctx.settle();
      expect(find.text('Home lets nobody in without their password'), findsOneWidget);
      expect(sibling.heard, isEmpty);

      await ctx.tap('Continue');

      final answer = sibling.heard.single as SiblingAnswer;
      expect([answer.serverId, answer.secrets], ['s1', isEmpty]);
      await ctx.finish();
    });

    testWidgets('says what is in the way when the server is away', (tester) async {
      final (ctx, sibling) = await _startUsual(tester);
      ctx.server.isAway = true;
      sibling.tell!(_question);
      await ctx.settle();

      expect(find.text("Can't reach your server"), findsOneWidget);
      expect(sibling.heard, isEmpty);
      await ctx.finish();
    });

    testWidgets('says that somebody has to be in here first', (tester) async {
      final ctx = TestContext(tester, {});
      ctx.platform.sibling = FakeSibling()..first = _question;
      await ctx.start(isSignedIn: false, phone: phoneSize);

      expect(find.text('Nobody is signed in here yet'), findsOneWidget);
      expect(find.textContaining('Everyfin video'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('takes no server from the other one', (tester) async {
      final (ctx, sibling) = await _startUsual(tester);
      sibling.tell!(SiblingAnswer(serverId: 's2', addresses: [Uri.parse('http://server')]).toText());
      await ctx.settle();

      expect(find.byType(HomeShell), findsOneWidget);
      expect(find.text("Can't reach your server"), findsNothing);
      await ctx.finish();
    });

    testWidgets('has no button for that itself', (tester) async {
      final ctx = TestContext(tester, {});
      ctx.platform.sibling = FakeSibling();
      await ctx.start(isSignedIn: false, phone: phoneSize);

      expect(find.textContaining('Sign in with'), findsNothing);
      await ctx.finish();
    });
  });

  group('the app for the screen of a car', () {
    testWidgets('asks the usual one with one press, as the device that it is', (tester) async {
      final ctx = await _startCarApp(tester);

      await tester.tap(find.textContaining(_button));
      await ctx.settle();

      final question = ctx.platform.sibling!.heard.single as SiblingQuestion;
      final ClientIdentity(:client, :deviceId) = ctx.services.identity;
      expect((question.device.client, question.device.deviceId), (client, deviceId));
      expect(appTitle, 'Everyfin video');
      await ctx.finish();
    });

    testWidgets('has everybody in whom the usual one lets in, and every address of their server', (tester) async {
      final door = QuickConnectServer();
      final ctx = await _startCarApp(tester, answers: door.answers);
      final codes = [door.giveCode(), door.giveCode(), door.giveCode()];
      door
        ..approve(codes[1], person: 'amy', by: 'amy')
        ..approve(codes[0], person: 'ben', by: 'ben');
      final addresses = [Uri.parse('http://server'), Uri.parse('https://films.example.org')];

      ctx.platform.sibling!.tell!(
        SiblingAnswer(
          serverId: 's1',
          addresses: addresses,
          secrets: [for (final code in codes) 'secret of $code'],
        ).toText(),
      );
      await ctx.settle();

      expect(ctx.services.accounts.active.value?.userName, 'Ben');
      expect([
        for (final account in ctx.services.accounts.all.value) account.userName,
      ], unorderedEquals(['Ben', 'Amy']));
      expect(ctx.services.accounts.addressesOf('s1')!.all.value, unorderedEquals(addresses));
      expect(find.byType(HomeShell), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('lets nobody into the usual one', (tester) async {
      final ctx = await _startCarApp(tester);
      ctx.platform.sibling!.tell!(_question);
      await ctx.settle();

      expect(find.textContaining(_button), findsOneWidget);
      expect(find.text('Nobody is signed in here yet'), findsNothing);
      await ctx.finish();
    });

    testWidgets('has the page of the server where it wants a password', (tester) async {
      final ctx = await _startCarApp(tester);
      ctx.platform.sibling!.tell!(SiblingAnswer(serverId: 's1', addresses: [Uri.parse('http://server')]).toText());
      await ctx.settle();

      expect(find.byType(SignInScreen), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('tells another server at the same address nothing', (tester) async {
      final ctx = await _startCarApp(tester);
      ctx.platform.sibling!.tell!(
        SiblingAnswer(serverId: 's2', addresses: [Uri.parse('http://server')], secrets: const ['a']).toText(),
      );
      await ctx.settle();

      expect(find.text("Can't reach your server"), findsOneWidget);
      expect(ctx.server.to('/QuickConnect/Connect'), isEmpty);
      await ctx.finish();
    });

    testWidgets('says that the usual one is too old for it', (tester) async {
      final ctx = await _startCarApp(tester, state: SiblingState.old);
      await tester.tap(find.textContaining(_button));
      await ctx.settle();

      expect(find.text('Everyfin on this phone is too old for that'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has no such button without the usual one', (tester) async {
      final ctx = await _startCarApp(tester, state: SiblingState.none);

      expect(find.textContaining('Sign in with'), findsNothing);
      await ctx.finish();
    });

    testWidgets('has it on the phone and not on the screen of the car', (tester) async {
      final ctx = await _startCarApp(tester, car: CarState.parked);
      expect(find.textContaining(_button), findsNothing);
      expect(find.textContaining('easier on the phone'), findsOneWidget);

      ctx.platform.car!.state.value = CarState.away;
      await ctx.settle();
      expect(find.textContaining(_button), findsOneWidget);
      expect(find.textContaining('easier on the phone'), findsNothing);
      await ctx.finish();
    });
  });
}
