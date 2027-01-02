import 'dart:async';

import 'package:client/app.dart';
import 'package:client/components/qr_view.dart';
import 'package:client/constants.dart';
import 'package:client/screens/connect_screen.dart';
import 'package:client/screens/entry.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/settings/approve_device_screen.dart';
import 'package:client/screens/sign_in_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/fake_letter_boxes.dart';
import '../../../packages/core/test/quick_connect_server.dart';
import 'guests.dart';
import 'harness.dart';

const _title = 'With your phone';
const _sheet = 'Sign in Bedroom TV';
const _silent = "Bedroom TV didn't answer";
const _question = 'Is this number on the screen you scanned?';
const _outdated = 'Bedroom TV needs a newer version of Everyfin';
const _away = "Can't reach your server";

/// A TV that is on no server yet, in the same home as the phone.
class _Tv {
  _Tv({String device = 'Bedroom TV'}) {
    _wait = EntryWait(
      deviceId: 'tv',
      device: device,
      boxes: boxes,
      meeting: boxes,
      logger: MemoryLogger(),
      now: DateTime.now,
      onAnswer: (word, _) => answers.add(word as EntryAnswer),
      onOutdated: () {},
    );
  }

  final boxes = FakeLetterBoxes()..hasMeeting = true;
  final answers = <EntryAnswer>[];
  late final EntryWait _wait;

  Future<String> show() async {
    await _wait.start();
    return '${_wait.code.value!.getAddress()}';
  }

  /// What stands there now.
  String? get code => _wait.code.value == null ? null : '${_wait.code.value!.getAddress()}';

  EntryVisitor? get visitor => _wait.visitor.value;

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

/// Opens the [code] of a TV on the phone, where somebody sees the same number.
Future<void> _agree(GuestContext ctx, String code) async {
  ctx.platform.links.open!(code);
  await ctx.settle();
  await ctx.tap('Yes');
}

/// Taps twice where [text] stands, whatever is there the second time.
Future<void> _tapTwice(GuestContext ctx, String text, {required Duration gap}) async {
  final place = ctx.tester.getCenter(find.text(text));
  await ctx.fingers.tap(place);
  for (var i = 0; i < 10; i++) {
    await ctx.tester.pump(gap ~/ 10);
  }
  await ctx.fingers.tap(place);
  await ctx.settleMessages();
  await ctx.settle();
}

/// Not one that is like it, such as the year of a film behind it.
Finder _findNumber(String number) => find.descendant(of: find.byType(PairNumber), matching: find.text(number));

/// Over how many lines the number goes that is on screen.
int _linesOfNumber(WidgetTester tester) {
  final words = find.descendant(of: find.byType(PairNumber), matching: find.byType(RichText));
  final digits = tester
      .renderObject<RenderParagraph>(words)
      .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 4));
  return {for (final digit in digits) digit.top}.length;
}

EntryAnswer _answer({List<String> secrets = const []}) =>
    EntryAnswer(serverId: 's1', addresses: [Uri.parse('http://server')], secrets: secrets);

void main() {
  group('a phone', () {
    testWidgets('tells the TV whose code it has read where its server is, and who may be in', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, here: ['amy', 'ben'], letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();
      expect(find.text(_question), findsOneWidget);
      expect(_findNumber(tv.visitor!.number), findsOneWidget);
      await ctx.shoot('entry_number');

      await ctx.tap('Yes');
      expect(tv.visitor!.isSure, isTrue);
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
      await ctx.tap('Yes');
      await ctx.tap('Sign in as Amy');

      expect(tv.answers, hasLength(1));
      expect(find.byType(ApproveDeviceScreen), findsNothing);
      await ctx.finish();
    });

    testWidgets('tells it nothing when nobody is chosen', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      await _agree(ctx, await tv.show());

      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(tv.answers, isEmpty);
      expect(ctx.door.approved, isEmpty);
      expect(tv.visitor, isNull, reason: 'It waits for nobody then');
      tv.leave();
      await ctx.finish();
    });

    for (final (name, answer, end) in <(String, Object, Future<void> Function(GuestContext))>[
      ('does not answer', const ServerUnreachable('Away'), (_) async {}),
      ('wants a password and nobody goes on', 401, (ctx) => ctx.tester.binding.handlePopRoute()),
    ]) {
      testWidgets('has the TV wait no longer when the server $name', (tester) async {
        final tv = _Tv();
        final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
        ctx.server.answers['POST /QuickConnect/Initiate'] = answer;
        await _agree(ctx, await tv.show());

        await end(ctx);
        await ctx.settle();

        expect(find.text(_sheet), findsNothing);
        expect(tv.visitor, isNull);
        tv.leave();
        await ctx.finish();
      });
    }

    for (final (name, begin) in <(String, Future<void> Function(GuestContext, String))>[
      (
        'asks for the number',
        (ctx, code) async {
          ctx.platform.links.open!(code);
          await ctx.settle();
        },
      ),
      ('asks who is to be in', _agree),
    ]) {
      testWidgets('begins anew where the same code is read again while it $name', (tester) async {
        final tv = _Tv();
        final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
        final code = await tv.show();
        await begin(ctx, code);
        final before = tv.visitor!.number;

        ctx.platform.links.open!(code);
        await ctx.settle();
        await ctx.settle();

        expect(find.text(_silent), findsNothing);
        expect(find.text(_question), findsOneWidget);
        expect(tv.visitor!.number, isNot(before));
        expect(tv.code, code, reason: 'It stays good for another phone');
        expect(_findNumber(tv.visitor!.number), findsOneWidget);
        await ctx.tap('Yes');
        await ctx.tap('Sign in as Amy');
        expect(tv.answers, hasLength(1));
        await ctx.finish();
      });
    }

    testWidgets('begins anew where the same code is read again while the server gives out its numbers', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final give = ctx.server.answers['POST /QuickConnect/Initiate']! as Object? Function(ApiRequest);
      final isAwake = Completer<void>();
      ctx.server.answers['POST /QuickConnect/Initiate'] = (ApiRequest request) =>
          isAwake.future.then((_) => give(request));
      final code = await tv.show();
      await _agree(ctx, code);

      ctx.platform.links.open!(code);
      await ctx.settle();
      isAwake.complete();
      await ctx.settleMessages();
      await ctx.settle();

      expect(find.text(_sheet), findsNothing);
      expect(find.text(_question), findsOneWidget);
      await ctx.tap('Yes');
      await ctx.tap('Sign in as Amy');
      expect(tv.answers, hasLength(1));
      expect(find.text(_sheet), findsNothing);
      await ctx.finish();
    });

    testWidgets('says that the TV does not answer, and tries again for as long as somebody wants that', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final code = await tv.show();
      final met = {...tv.boxes.met};
      void goSilent() => tv.boxes
        ..silent.add('192.168.1.5')
        ..met.clear();
      void comeBack() => tv.boxes
        ..silent.clear()
        ..met.addAll(met);
      goSilent();
      ctx.platform.links.open!(code);
      await ctx.settle(letterLimit);
      await ctx.settle(letterLimit);
      expect(find.text(_silent), findsOneWidget);

      comeBack();
      await ctx.tap('Try again');
      await ctx.tap('Yes');
      goSilent();
      await ctx.tap('Sign in as Amy');
      await ctx.settle(letterLimit);
      await ctx.settle(letterLimit);
      expect(find.text(_silent), findsOneWidget);
      expect(find.text('Amy is signed in on Bedroom TV'), findsNothing);

      comeBack();
      await ctx.tap('Try again');

      expect(tv.answers, hasLength(1));
      expect(find.text('Amy is signed in on Bedroom TV'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('goes by the meeting point where it cannot get to the TV by itself', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final code = await tv.show();
      tv.boxes.boxes.clear();

      await _agree(ctx, code);
      await ctx.tap('Sign in as Amy');

      expect(tv.answers, hasLength(1));
      expect(find.text('Amy is signed in on Bedroom TV'), findsOneWidget);
      await ctx.finish();
    });

    for (final (name, leave) in <(String, Future<void> Function(GuestContext))>[
      ('shows another number', (ctx) => ctx.tap('No')),
      ('is not worth an answer', (ctx) => ctx.tester.binding.handlePopRoute()),
    ]) {
      testWidgets('tells a TV nothing that $name', (tester) async {
        final tv = _Tv();
        final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
        final code = await tv.show();
        ctx.platform.links.open!(code);
        await ctx.settle();

        await leave(ctx);
        await ctx.settle();

        expect(tv.answers, isEmpty);
        expect(tv.visitor, isNull);
        expect(ctx.server.to('/QuickConnect/Initiate'), isEmpty);
        expect(find.textContaining('Bedroom TV'), findsNothing);
        expect(await tv.show(), isNot(code));
        tv.leave();
        await ctx.finish();
      });
    }

    testWidgets('asks for a newer version on a TV that shows no number, and tells it nothing', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.platform.links.open!((await tv.show()).replaceFirst('&v=2', ''));
      await ctx.settle();

      expect(find.text(_outdated), findsOneWidget);
      await ctx.tap('OK');

      expect(tv.visitor, isNull);
      expect(find.text(_sheet), findsNothing);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('asks nobody for a newer version any more once it has read another code', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final code = await tv.show();
      ctx.platform.links.open!(code.replaceFirst('&v=2', ''));
      await ctx.settle();
      expect(find.text(_outdated), findsOneWidget);

      ctx.platform.links.open!(code);
      await ctx.settle();

      expect(find.text(_outdated), findsNothing);
      expect(find.text(_question), findsOneWidget);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('says no more that the server was away once it has read another code', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final give = ctx.server.answers['POST /QuickConnect/Initiate'];
      ctx.server.answers['POST /QuickConnect/Initiate'] = const ServerUnreachable('Away');
      await _agree(ctx, await tv.show());
      expect(find.text(_away), findsOneWidget);

      ctx.server.answers['POST /QuickConnect/Initiate'] = give;
      await _agree(ctx, tv.code!);
      await ctx.tap('Sign in as Amy');

      expect(tv.answers, hasLength(1));
      expect(find.text(_away), findsNothing);
      await ctx.finish();
    });

    testWidgets('asks without the name in the code, which can be part of a trick', (tester) async {
      final tv = _Tv(device: 'this phone');
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();

      expect(find.text(_question), findsOneWidget);
      expect(find.textContaining('this phone'), findsNothing);
      tv.leave();
      await ctx.finish();
    });

    for (final (name, leave) in <(String, Future<void> Function(GuestContext))>[
      ('No', (ctx) => ctx.tap('No')),
      ('Back', (ctx) => ctx.tester.binding.handlePopRoute()),
      (
        'Yes and Back',
        (ctx) async {
          await ctx.tap('Yes');
          await ctx.tester.binding.handlePopRoute();
        },
      ),
    ]) {
      testWidgets('asks once about a TV that stays before its camera after $name, and shows new codes', (tester) async {
        final tv = _Tv();
        final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
        unawaited(Navigator.of(ctx.home).push(screenRoute<void>(const ApproveDeviceScreen())));
        await ctx.settle();
        final code = await tv.show();
        ctx.camera.show(code);
        await ctx.settle();

        await leave(ctx);
        await ctx.settle();
        expect(tv.code, isNot(code));
        for (var i = 0; i < 5; i++) {
          ctx.camera.show(tv.code!);
          await ctx.settle();
        }
        expect(find.text(_question), findsNothing);
        expect(tv.visitor, isNull);

        await ctx.settle(sameCodeDuration);
        ctx.camera.show(tv.code!);
        await ctx.settle();
        expect(find.text(_question), findsOneWidget);
        tv.leave();
        await ctx.finish();
      });
    }

    testWidgets('lets nobody in with the second half of a double press on Yes', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, here: ['amy', 'ben'], letterBoxes: tv.boxes);
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();

      await _tapTwice(ctx, 'Yes', gap: const Duration(milliseconds: 250));

      expect(ctx.door.approved, isEmpty);
      expect(find.text(_sheet), findsOneWidget);
      await ctx.tap('Sign in as Amy');
      expect(tv.answers, hasLength(1));
      await ctx.finish();
    });

    for (final (name, answer, said) in <(String, Object, String)>[
      ('wants a password', 401, 'Home lets nobody in without their password'),
      ('is away', const ServerUnreachable('Away'), _away),
    ]) {
      testWidgets('still says that the server $name after a double press on Yes', (tester) async {
        final tv = _Tv();
        final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
        ctx.server.answers['POST /QuickConnect/Initiate'] = answer;
        ctx.platform.links.open!(await tv.show());
        await ctx.settle();

        await _tapTwice(ctx, 'Yes', gap: const Duration(milliseconds: 250));

        expect(find.text(said), findsOneWidget);
        expect(tv.answers, isEmpty);
        tv.leave();
        await ctx.finish();
      });
    }

    testWidgets('believes nobody who has pressed twice to try again, and has not seen the number', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      final code = await tv.show();
      final box = {...tv.boxes.boxes};
      final met = {...tv.boxes.met};
      tv.boxes
        ..boxes.clear()
        ..met.clear();
      ctx.platform.links.open!(code);
      await ctx.settle();
      expect(find.text(_silent), findsOneWidget);

      tv.boxes
        ..boxes.addAll(box)
        ..met.addAll(met);
      await _tapTwice(ctx, 'Try again', gap: const Duration(milliseconds: 250));

      expect(find.text(_question), findsOneWidget);
      expect(tv.visitor!.isSure, isFalse);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('has all four digits in one line above the answers, with large texts on a small phone', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(
        tester,
        letterBoxes: tv.boxes,
        phone: const Size(320, 568),
        textScale: 2,
        edges: const EdgeInsets.only(top: 20),
      );
      ctx.platform.links.open!(await tv.show());
      await ctx.settle();
      await ctx.shoot('entry_number_large');

      expect(_linesOfNumber(tester), 1);
      expect(tester.getRect(_findNumber(tv.visitor!.number)).bottom, lessThan(tester.getRect(find.text('Yes')).top));
      tv.leave();
      await ctx.finish();
    });

    testWidgets('leaves what is still open for one code when another one is read', (tester) async {
      final [first, second] = [_Tv(), _Tv(device: 'Kitchen TV')];
      final ctx = await GuestContext.withGuests(tester, letterBoxes: first.boxes);
      ctx.platform.links.open!(await first.show());
      await ctx.settle();
      expect(find.text(_question), findsOneWidget);

      second.boxes.addresses = const ['192.168.1.6:1'];
      final other = await second.show();
      first.boxes.boxes.addAll(second.boxes.boxes);
      await _agree(ctx, other);
      expect(find.text(_question), findsNothing);
      expect(find.text('Sign in Kitchen TV'), findsOneWidget);
      await _agree(ctx, await first.show());

      expect(find.text('Sign in Kitchen TV'), findsNothing);
      expect(find.text(_sheet), findsOneWidget);
      expect(first.answers, isEmpty);
      expect(second.visitor, isNull, reason: 'It waits for nobody then');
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
      await ctx.tap('Yes');

      expect(find.text('Sign in as Ben'), findsOneWidget);
      tv.leave();
      await ctx.finish();
    });

    testWidgets('only tells it where the server is when that wants a password from everybody', (tester) async {
      final tv = _Tv();
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      ctx.server.answers['POST /QuickConnect/Initiate'] = 401;
      await _agree(ctx, await tv.show());

      await ctx.tap('Continue');

      expect(tv.answers.single.secrets, isEmpty);
      await ctx.finish();
    });

    testWidgets('has a name for a TV without one', (tester) async {
      final tv = _Tv(device: '');
      final ctx = await GuestContext.withGuests(tester, letterBoxes: tv.boxes);
      await _agree(ctx, await tv.show());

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

      final phone = (await EntryVisit.begin(_codeOn(tester), boxes: boxes))!;
      await ctx.settle();
      expect(_findNumber(phone.number), findsOneWidget);
      expect(find.byType(QrView), findsOneWidget);
      await ctx.shoot('connect_with_number');
      await phone.tell(const EntryMatch(isSame: true));
      await ctx.settle();
      expect(find.text('Go on with your phone.'), findsOneWidget);
      unawaited(phone.tell(_answer(secrets: ['secret of $amy', 'secret of $ben'])));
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

      unawaited((await visit(before, boxes: boxes)).tell(_answer()));
      await ctx.settle();
      await ctx.settle();
      expect(find.byType(SignInScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await ctx.settle();

      expect(_codeOn(tester).key.name, isNot(before.key.name));
      await ctx.finish();
    });

    testWidgets('shows a new code when the phone has another number', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      final before = _codeOn(tester);
      final phone = (await EntryVisit.begin(before, boxes: boxes))!;

      await phone.tell(const EntryMatch(isSame: false));
      await ctx.settle();

      expect(_findNumber(phone.number), findsNothing);
      expect(_codeOn(tester).key.name, isNot(before.key.name));
      await ctx.finish();
    });

    for (final (window, zoom) in const [
      (null, 125),
      (null, 150),
      (Size(1280, 800), 125),
      (Size(1280, 800), 150),
      (Size(1100, 700), 100),
      (Size(1024, 768), 100),
      (Size(900, 700), 100),
      (Size(800, 600), 100),
      (Size(640, 600), 100),
    ]) {
      testWidgets('has all of the number in one line on ${window ?? 'a TV'} at $zoom %', (tester) async {
        final boxes = FakeLetterBoxes()..hasMeeting = true;
        final ctx = TestContext(tester, const {})..letterBoxes = boxes;
        DevicePreferences(ctx.platform.store).zoom.value = zoom;
        PersonPreferences(ctx.platform.store, 's1/u1').zoom.value = zoom;
        await ctx.start(window: window);
        unawaited(
          Navigator.of(ctx.tester.element(find.byType(HomeShell))).push(screenRoute<void>(const ConnectScreen())),
        );
        await ctx.settle();
        await ctx.shoot('connect_${window?.width.round()}_$zoom');

        await EntryVisit.begin(_codeOn(tester), boxes: boxes);
        await ctx.settle();
        await ctx.shoot('connect_number_${window?.width.round()}_$zoom');

        expect(_linesOfNumber(tester), 1);
        expect(tester.getSize(find.byType(PairNumber)).width, greaterThan(80));
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(tester.getRect(find.textContaining('Does your phone show')).bottom, lessThan(screen.height));
        await ctx.finish();
      });
    }

    testWidgets('keeps the screensaver away from a number that has just come', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      await tester.pump(readingLimit - const Duration(seconds: 20));

      final phone = (await EntryVisit.begin(_codeOn(tester), boxes: boxes))!;
      await ctx.settle(const Duration(minutes: 1));

      expect(_findNumber(phone.number), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has the list alone when the network has gone with the code', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);
      final phone = (await EntryVisit.begin(_codeOn(tester), boxes: boxes))!;

      boxes.failure = const LetterBoxFailed('No network');
      await phone.tell(const EntryMatch(isSame: false));
      await ctx.settle();
      expect(find.text(_title), findsNothing);

      boxes.failure = null;
      await ctx.settle(waitAgainDelay);
      expect(find.byType(QrView), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('asks for a newer version on a phone that shows no number', (tester) async {
      final boxes = FakeLetterBoxes();
      final ctx = await _startTv(tester, boxes: boxes);

      expect(await boxes.deliver(boxes.boxes.keys.single, _codeOn(tester).key.seal(_answer().toText())), isNull);
      await ctx.settle();

      expect(find.text('Update Everyfin on your phone, and scan the code again.'), findsOneWidget);
      expect(find.byType(SignInScreen), findsNothing);
      await ctx.finish();
    });

    testWidgets('leads the page on where the address was typed, as soon as the server has a code for that', (
      tester,
    ) async {
      final boxes = FakeLetterBoxes()..hasMeeting = true;
      final ctx = await _startTv(tester, boxes: boxes, door: QuickConnectServer());
      ctx.server.answers['GET /QuickConnect/Enabled'] = true;
      final code = _codeOn(tester).key;
      final page = await meetAsPage(code, boxes: boxes);
      final words = await hearAsPage(page, boxes: boxes);

      unawaited(sayAsPage(page, const EntryAddress('http://server'), boxes: boxes, place: code.name));
      await ctx.settle();
      await ctx.settle();

      final request = DeviceRequest.tryParse(words.single['link']! as String)!;
      expect(request.server, Uri.parse('http://server'));
      expect(request.codes, hasLength(1));
      await ctx.finish();
    });

    testWidgets('says what is wrong with an address, and has the page ask again under the new code', (tester) async {
      final boxes = FakeLetterBoxes()..hasMeeting = true;
      final ctx = await _startTv(tester, boxes: boxes, door: QuickConnectServer());
      ctx.server.answers['GET /QuickConnect/Enabled'] = true;
      final page = await meetAsPage(_codeOn(tester).key, boxes: boxes);
      Future<List<Map<String, Object?>>> type(String address, String place) async {
        final words = await hearAsPage(page, boxes: boxes);
        unawaited(sayAsPage(page, EntryAddress(address), boxes: boxes, place: place));
        await ctx.settle();
        await ctx.settle();
        return words;
      }

      final wrong = await type('not an address', _codeOn(tester).key.name);
      expect(find.text("That address doesn't look right"), findsOneWidget);
      expect(wrong, [
        {'place': _codeOn(tester).key.name},
      ]);

      final right = await type('http://server', wrong.single['place']! as String);
      expect(right.single.keys, ['link']);
      expect(find.byType(SignInScreen), findsOneWidget);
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
      final boxes = FakeLetterBoxes()..hasMeeting = true;
      final ctx = await _startTv(tester, boxes: boxes);
      final code = _codeOn(tester).key;
      final page = await meetAsPage(code, boxes: boxes);
      await sayAsPage(page, const EntryAddress('not an address'), boxes: boxes, place: code.name);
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
