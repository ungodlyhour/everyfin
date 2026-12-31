import 'dart:async';

import 'package:client/app.dart';
import 'package:client/components/qr_view.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/settings/approve_device_screen.dart';
import 'package:client/screens/sign_in_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_letter_boxes.dart';
import '../../../packages/core/test/quick_connect_server.dart';
import 'guests.dart';
import 'harness.dart';

const _title = 'With your phone';
const _sheet = 'Sign in Bedroom TV';
const _silent = "Bedroom TV didn't answer";
const _afar = 'Is Bedroom TV in front of you?';

/// A TV that is on no server yet, in the same home as the phone.
class _Tv {
  _Tv({String device = 'Bedroom TV'}) {
    _wait = EntryWait(
      deviceId: 'tv',
      device: device,
      boxes: boxes,
      meeting: boxes,
      logger: MemoryLogger(),
      onAnswer: (word, _) => answers.add(word as EntryAnswer),
    );
  }

  final boxes = FakeLetterBoxes()..hasMeeting = true;
  final answers = <EntryAnswer>[];
  late final EntryWait _wait;

  Future<String> show() async {
    await _wait.start();
    return '${_wait.code.value!.getAddress()}';
  }

  /// One that got no answer waits for ever otherwise.
  void leave() => _wait.stop();
}

/// A TV with nobody on it.
Future<TestContext> _startTv(WidgetTester tester, {required FakeLetterBoxes boxes, QuickConnectServer? door}) async {
  final ctx = TestContext(tester, {
    'GET /System/Info/Public': {'Id': 's1', 'ServerName': 'Home', 'Version': '12.4.0', 'StartupWizardCompleted': true},
    ...?door?.answers,
  })..letterBoxes = boxes;
  await ctx.start(isSignedIn: false);
  return ctx;
}

EntryCode _codeOn(WidgetTester tester) => EntryCode.tryParse(tester.widget<QrView>(find.byType(QrView)).address)!;

EntryAnswer _answer({List<String> secrets = const []}) =>
    EntryAnswer(serverId: 's1', addresses: [Uri.parse('http://server')], secrets: secrets);

void main() {
  group('a phone', () {
    testWidgets('tells the TV whose code it has read where its server is, and who may be in', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, here: ['amy', 'ben'], letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();
      expect(find.text(_sheet), findsOneWidget);
      expect(tv.answers, isEmpty);

      await ctx.tap('Ben');
      await ctx.shoot('entry_sheet');
      await ctx.tap('Sign in 2 people');

      final EntryAnswer(:serverId, :addresses, :secrets) = tv.answers.single;
      expect((serverId, '${addresses.single}', secrets.length), ('s1', 'http://server', placesInCode));
      expect(ctx.door.approved.values, unorderedEquals(['amy', 'ben']));
      expect(find.text('2 people are signed in on Bedroom TV'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('does the same with the code before its own camera, and leaves that page', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      unawaited(Navigator.of(ctx.home).push(screenRoute<void>(const ApproveDeviceScreen())));
      await ctx.settle();
      final code = await tv.show();

      ctx.camera.show(code);
      await ctx.settle();
      await ctx.tap('Sign in as Amy');

      expect(tv.answers, hasLength(1));
      expect(find.byType(ApproveDeviceScreen), findsNothing);
      await ctx.finish();
    });

    testWidgets('tells it nothing when nobody is chosen', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();

      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(tv.answers, isEmpty);
      expect(ctx.door.approved, isEmpty);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('says that the TV does not answer, and tries again for as long as somebody wants that', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final code = await tv.show();
      tv.boxes
        ..silent.add('192.168.1.5')
        ..met.clear();
      ctx.platform.links.open!(code);
      await ctx.settle();
      await ctx.tap('Sign in as Amy');
      await ctx.settle(letterLimitAtHome);
      await ctx.tap('Continue');
      await ctx.settle(letterLimit);
      expect(find.text(_silent), findsOneWidget);
      expect(find.text('Amy is signed in on Bedroom TV'), findsNothing);

      tv.boxes.silent.clear();
      await ctx.tap('Try again');

      expect(tv.answers, hasLength(1));
      expect(find.text('Amy is signed in on Bedroom TV'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('sends nobody anything over the internet before somebody says that the TV is in front of them', (
      tester,
    ) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      tv.boxes.boxes.clear();
      await ctx.settle();

      await ctx.tap('Sign in as Amy');
      expect(find.text(_afar), findsOneWidget);
      expect(tv.answers, isEmpty);
      await ctx.shoot('entry_afar');
      await ctx.tap('Continue');

      expect(tv.answers, hasLength(1));
      expect(find.text('Amy is signed in on Bedroom TV'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('tells it nothing when it is not in front of them', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      tv.boxes.boxes.clear();
      await ctx.settle();
      await ctx.tap('Sign in as Amy');

      await ctx.tap('Cancel');

      expect(tv.answers, isEmpty);
      expect(find.textContaining('Bedroom TV'), findsNothing);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('leaves what is still open for one code when another one is read', (tester) async {
      final [first, second] = [_Tv(), _Tv(device: 'Kitchen TV')];
      final ctx = await GuestContext.withGuests(tester, letterBoxes: first.boxes);
      ctx.platform.links.open!(await first.show());
      first.boxes.boxes.clear();
      await ctx.settle();
      await ctx.tap('Sign in as Amy');
      expect(find.text(_afar), findsOneWidget);

      ctx.platform.links.open!(await second.show());
      await ctx.settle();
      expect(find.text(_afar), findsNothing);
      expect(find.text('Sign in Kitchen TV'), findsOneWidget);
      ctx.platform.links.open!(await first.show());
      await ctx.settle();

      expect(find.text('Sign in Kitchen TV'), findsNothing);
      expect(find.text(_sheet), findsOneWidget);
      expect(first.answers, isEmpty);
      first.leave();
      second.leave();
      await ctx.finish();
    });

    testWidgets('is asked to let in whoever an administrator has chosen on the page', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, here: ['dan', 'amy'], letterBoxes: tv.boxes);
      unawaited(Navigator.of(ctx.home).push(screenRoute<void>(const ApproveDeviceScreen())));
      await ctx.settle();
      await ctx.tap('For Dan');
      await ctx.tap('Ben');
      final code = await tv.show();

      ctx.camera.show(code);
      await ctx.settle();

      expect(find.text('Sign in as Ben'), findsOneWidget);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('only tells it where the server is when that wants a password from everybody', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.server.answers['POST /QuickConnect/Initiate'] = 401;
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();

      await ctx.tap('Continue');

      expect(tv.answers.single.secrets, isEmpty);
      await ctx.finish();
    });

    testWidgets('has a name for a TV without one', (tester) async {
      final tv = _Tv(device: '');
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();

      expect(find.text('Sign in the other device'), findsOneWidget);
      tv.leave();
      await ctx.finish();
    });
  });

  group('a TV', () {
    testWidgets('signs in whoever a phone has let in, on the server that the phone names', (tester) async {
      final boxes = FakeLetterBoxes();
      final door = QuickConnectServer();
      final ctx = await _startTv(tester, boxes: boxes, door: door);
      expect(find.text(_title), findsOneWidget);
      await ctx.shoot('connect_with_phone');
      final [amy, ben] = [door.giveCode(), door.giveCode()];
      door.approved.addAll({amy: 'amy', ben: 'ben'});

      unawaited(sendHome(_codeOn(tester), _answer(secrets: ['secret of $amy', 'secret of $ben']), boxes: boxes));
      await ctx.settle();
      await ctx.settle();

      expect(find.byType(HomeShell), findsOneWidget);
      expect(ctx.services.accounts.active.value?.userName, 'Amy');
      expect(ctx.services.accounts.all.value, hasLength(2));
      expect(boxes.boxes, isEmpty);
      await ctx.finish();
    });

    testWidgets('shows the page of a server that wants a password, and a new code to whoever comes back', (
      tester,
    ) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      final before = _codeOn(tester);

      unawaited(sendHome(before, _answer(), boxes: boxes));
      await ctx.settle();
      await ctx.settle();
      expect(find.byType(SignInScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(_codeOn(tester).key.name, isNot(before.key.name));
      await ctx.finish();
    });

    testWidgets('goes to the address that was typed on a phone, or says what is wrong with it', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      Future<void> type(String address) async {
        final letter = _codeOn(tester).key.seal(EntryAddress(address).toText());
        expect(await boxes.deliver(boxes.boxes.keys.single, letter), isTrue);
        await ctx.settle();
        await ctx.settle();
      }

      await type('not an address');
      expect(find.text("That address doesn't look right"), findsOneWidget);

      await type('http://server');
      expect(find.byType(SignInScreen), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('leads the page on where the address was typed, as soon as the server has a code for that', (
      tester,
    ) async {
      final boxes = FakeLetterBoxes()..hasMeeting = true;
      final ctx = await _startTv(tester, boxes: boxes, door: QuickConnectServer());
      ctx.server.answers['GET /QuickConnect/Enabled'] = true;
      final key = _codeOn(tester).key;
      final words = await hearAsPage(key, boxes: boxes);

      unawaited(
        boxes.deliver(Uri.parse('$meetingAddress/${key.name}'), key.seal(const EntryAddress('http://server').toText())),
      );
      await ctx.settle();
      await ctx.settle();

      final request = DeviceRequest.tryParse(words.single['link']! as String)!;
      expect(request.server, Uri.parse('http://server'));
      expect(request.codes, hasLength(1));
      await ctx.finish();
    });

    testWidgets('has the page ask again after an address without a server, with the key of the new code', (
      tester,
    ) async {
      final boxes = FakeLetterBoxes()..hasMeeting = true;
      final ctx = await _startTv(tester, boxes: boxes, door: QuickConnectServer());
      ctx.server.answers['GET /QuickConnect/Enabled'] = true;
      Future<List<Map<String, Object?>>> type(String address, LetterKey key) async {
        final words = await hearAsPage(key, boxes: boxes);
        final letter = key.seal(EntryAddress(address).toText());
        unawaited(boxes.deliver(Uri.parse('$meetingAddress/${key.name}'), letter));
        await ctx.settle();
        await ctx.settle();
        return words;
      }

      final wrong = await type('not an address', _codeOn(tester).key);
      expect(wrong, [
        {'key': '${_codeOn(tester).key}'},
      ]);

      final right = await type('http://server', LetterKey.tryParse(wrong.single['key']! as String)!);
      expect(right.single.keys, ['link']);
      await ctx.finish();
    });

    testWidgets('waits for nobody while it is out of sight', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      hideApp(tester);
      expect(boxes.boxes, isEmpty);

      showApp(tester);
      await ctx.settle();

      expect(boxes.boxes, hasLength(1));
      await ctx.finish();
    });

    testWidgets('waits for nobody behind another page, and has a new code after that', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      final before = _codeOn(tester);
      await ctx.press([select]);
      expect(boxes.boxes, isEmpty);

      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(_codeOn(tester).key.name, isNot(before.key.name));
      await ctx.finish();
    });

    testWidgets('waits for nobody when it went out of sight while it tried an address', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      final letter = _codeOn(tester).key.seal(const EntryAddress('not an address').toText());
      await boxes.deliver(boxes.boxes.keys.single, letter);
      hideApp(tester);
      await ctx.settle();
      expect(boxes.boxes, isEmpty);

      showApp(tester);
      await ctx.settle();

      expect(boxes.boxes, hasLength(1));
      await ctx.finish();
    });

    testWidgets('shows its code as soon as the network is there', (tester) async {
      final boxes = FakeLetterBoxes()..failure = const LetterBoxFailed('No network');
      final ctx = await _startTv(tester, boxes: boxes);
      expect(find.byType(QrView), findsNothing);

      boxes.failure = null;
      await ctx.settle(waitAgainDelay);

      expect(_codeOn(tester).addresses, isNotEmpty);
      await ctx.finish();
    });

    testWidgets('is no phone, which shows no code and waits for nobody', (tester) async {
      final boxes = FakeLetterBoxes()..hasMeeting = true;
      final ctx = TestContext(tester, const {})..letterBoxes = boxes;
      await ctx.start(isSignedIn: false, phone: phoneSize);

      expect(find.byType(QrView), findsNothing);
      expect(boxes.boxes, isEmpty);
      expect(boxes.met, isEmpty);
      await ctx.finish();
    });

    testWidgets('shows a code on a computer only for our meeting point', (tester) async {
      final ctx = TestContext(tester, const {})..letterBoxes = (FakeLetterBoxes()..hasMeeting = true);
      await ctx.start(isSignedIn: false, window: const Size(1280, 720));

      expect(_codeOn(tester).addresses, isEmpty);
      expect(ctx.letterBoxes!.boxes, isEmpty);
      await ctx.finish();
    });

    testWidgets('has the list alone where no phone could reach it', (tester) async {
      final ctx = await _startTv(tester, boxes: FakeLetterBoxes()..failure = const LetterBoxFailed('Not allowed'));

      expect(find.text(_title), findsNothing);
      expect(find.byType(QrView), findsNothing);
      await ctx.press([select]);
      expect(find.text('Choose your server'), findsNothing);
      await ctx.finish();
    });
  });
}
