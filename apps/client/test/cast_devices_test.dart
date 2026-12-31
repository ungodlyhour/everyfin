import 'dart:async';

import 'package:client/components/option_menu.dart';
import 'package:client/components/panel.dart';
import 'package:client/components/question.dart';
import 'package:client/components/spinner.dart';
import 'package:client/running.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/screens/remote/cast_texts.dart';
import 'package:client/screens/remote/control_screen.dart';
import 'package:client/screens/remote/device_panel.dart';
import 'package:client/screens/remote/device_strip.dart';
import 'package:client/screens/remote/volume_line.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/cast/test/pretended_device.dart';
import '../../../packages/cast/test/pretended_everyfin_page.dart';
import 'cast_context.dart';
import 'fingers.dart';
import 'harness.dart';
import 'live_tv_server.dart';
import 'music_server.dart';
import 'other_device.dart';

const _phone = Size(390, 844);
const _edges = EdgeInsets.only(top: 47, bottom: 34);
const _titleOfList = 'Cast to';
const _titleWithoutCasts = 'Play on another device';
const _sameNetwork = 'Devices have to be on the same network as this phone.';

const _fcast = (
  id: 'fcast:screen',
  name: 'Screen',
  model: '',
  address: '192.0.2.4',
  port: 46899,
  hasPicture: true,
  playing: '',
  fcast: (fingerprint: null, version: null),
);

const _attic = (
  id: 'attic',
  name: 'Attic',
  model: 'Chromecast',
  address: '192.168.1.9',
  port: 8009,
  hasPicture: true,
  fcast: null,
  playing: '',
);

class _Netflix extends PretendedPage {
  _Netflix() : super('Netflix');

  @override
  void hear(String sender, String namespace, Json words) {}
}

void main() {
  Future<CastContext> newContext(
    WidgetTester tester, {
    bool hasGoogle = false,
    Map<String, Object?> answers = const {},
    Size? phone = _phone,
    Size? window,
    double textScale = 1,
    void Function(FakePlatform platform)? begin,
  }) async {
    final ctx = CastContext(
      tester,
      hasGoogle: hasGoogle,
      answers: {
        for (var i = 1; i <= 3; i++) ...{
          'GET /Items/m$i': newFilm(i),
          'POST /Items/m$i/PlaybackInfo': {'PlaySessionId': 'p$i', 'MediaSources': newFilm(i)['MediaSources']},
        },
        ...answers,
      },
    );
    begin?.call(ctx.platform);
    await ctx.start(phone: phone, window: window, edges: _edges, textScale: textScale);
    return ctx;
  }

  Future<void> tap(TestContext ctx, Finder what, {Duration wait = const Duration(seconds: 1)}) async {
    await ctx.fingers.tap(ctx.tester.getCenter(what));
    await ctx.settle(wait);
    await ctx.settleMessages();
    await ctx.settle(const Duration(milliseconds: 100));
  }

  /// Leaves the list open, with whatever is found by then.
  Future<void> openList(CastContext ctx, {List<CastNeighbour> found = const [den], String title = _titleOfList}) async {
    unawaited(openDevices(ctx.tester.element(find.byType(Navigator).first)));
    await ctx.settle();
    ctx.search.show(found);
    await ctx.settle();
    expect(find.text(title), findsOneWidget);
  }

  /// The same from the menu of a film.
  Future<void> openListFor(CastContext ctx, int film, {List<CastNeighbour> found = const [den]}) async {
    final page = ctx.tester.state<NavigatorState>(find.byType(Navigator).first).context;
    unawaited(playOnDevice(page, BaseItemDto(newFilm(film))));
    await ctx.settle();
    ctx.search.show(found);
    await ctx.settle();
    expect(find.text(_titleOfList), findsOneWidget);
  }

  Finder row(String label) => find.widgetWithText(OptionRow, label);

  List<String> rowsOf(WidgetTester tester) => [
    for (final row in tester.widgetList<OptionRow>(find.byType(OptionRow))) row.option.label,
  ];

  String? detailOf(WidgetTester tester, String label) => tester.widget<OptionRow>(row(label)).option.detail;

  /// Long enough for the page to be there and to take the film.
  const connected = Duration(seconds: 6);

  /// Chooses it and says yes: no pretended device can show that it is real.
  Future<void> choose(CastContext ctx, {Duration wait = connected}) async {
    await tap(ctx, row('Den'));
    await tap(ctx, find.text('Play there'), wait: wait);
  }

  group('the list', () {
    testWidgets('FCast asks once about a personal sign-in before sending a stream', (tester) async {
      final ctx = await newContext(tester, answers: {'POST /QuickConnect/Initiate': 401});
      await openListFor(ctx, 1, found: const [_fcast]);
      await tap(ctx, row('Screen'));
      expect(find.textContaining('until you sign out here'), findsOneWidget);
      expect(find.textContaining('unencrypted'), findsOneWidget);
      expect(ctx.receiver.codes, isNot(contains(1)));
      await tap(ctx, find.text('Play there'));
      expect(ctx.receiver.codes, contains(1));
      await ctx.finish();
    });

    testWidgets('FCast is in the same list and a film has the same strip', (tester) async {
      final ctx = await newContext(tester);
      await openListFor(ctx, 1, found: const [den, _fcast]);
      expect(detailOf(tester, 'Screen'), 'FCast');
      await tap(ctx, row('Screen'));
      expect(find.textContaining('unencrypted connection'), findsOneWidget);
      expect(ctx.receiver.codes, [11, 14, 17]);
      await tap(ctx, find.text('Play there'));
      ctx.receiver.say(6, {'state': 1, 'time': 12});
      await ctx.settle();
      expect(ctx.receiver.codes, contains(1));
      expect(ctx.lines, isEmpty);
      expect(ctx.search.isRunning, isFalse);
      expect(find.byType(ControlScreen), findsOneWidget);
      await ctx.back();
      expect(find.byType(DeviceStrip), findsOneWidget);
      expect(ctx.session.devices.current.value!.item!.id, 'm1');
      await ctx.finish();
    });

    testWidgets('a TV looks for FCast alone while the list is open', (tester) async {
      final ctx = await newContext(tester, phone: null);
      expect(ctx.search.isRunning, isFalse);
      await openList(ctx, found: const [den, _fcast]);
      expect(ctx.search.onlyFCast, isTrue);
      expect(detailOf(tester, 'Screen'), 'FCast');
      expect(row('Den'), findsNothing);
      expect(describeCast(const CastNews(_fcast, trouble: CastTrouble.live)), contains('recording'));
      final secure = (
        id: _fcast.id,
        name: _fcast.name,
        address: _fcast.address,
        port: _fcast.port,
        model: '',
        hasPicture: true,
        playing: '',
        fcast: (fingerprint: 'key', version: 4),
      );
      expect(describeQuestion(DoubtQuestion(secure)).detail, contains('unencrypted'));
      expect(describeQuestion(const DoubtQuestion(den, isPersonal: true)).detail, contains('real Chromecast'));
      expect(describeQuestion(DoubtQuestion(secure, isPersonal: true)).detail, contains('your sign-in'));
      await ctx.back();
      expect(ctx.search.isRunning, isFalse);
      await ctx.finish();
    });

    testWidgets('has what is found at its end, and looks only while it is open', (tester) async {
      final ctx = await newContext(
        tester,
        answers: {
          'GET /Sessions': [newDevice()],
        },
      );
      expect(ctx.search.isRunning, isFalse);

      await openList(ctx, found: const []);
      expect(ctx.search.isRunning, isTrue);
      expect(find.text('Looking for devices'), findsOneWidget);

      ctx.search.show(const [den, kitchen]);
      await ctx.settle();

      expect(rowsOf(tester), ['This phone', 'Bedroom', 'Den', 'Kitchen']);
      expect(detailOf(tester, 'Den'), 'Chromecast');
      expect(detailOf(tester, 'Kitchen'), 'Speaker');
      expect(find.text('Looking for devices'), findsNothing);

      await ctx.back();
      expect(ctx.search.isRunning, isFalse);
      expect(ctx.lines, isEmpty);
      await ctx.finish();
    });

    testWidgets('moves nothing that is under a finger when more is found', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);
      final place = tester.getCenter(row('Den'));

      ctx.search.show([den, kitchen]);
      ctx.server.answers['GET /Sessions'] = [newDevice()];
      await ctx.settle(const Duration(seconds: 6));

      expect(rowsOf(tester), ['This phone', 'Den', 'Kitchen', 'Bedroom']);
      expect(tester.getCenter(row('Den')), place);
      await ctx.finish();
    });

    testWidgets('moves nothing either in a home with many', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);
      final place = tester.getCenter(row('Den'));
      final many = [
        den,
        for (var i = 2; i <= 9; i++)
          (
            id: 'c$i',
            name: 'Cast $i',
            model: '',
            address: '192.168.1.2$i',
            port: 8009,
            hasPicture: true,
            fcast: null,
            playing: '',
          ),
      ];

      for (var count = 2; count <= many.length; count++) {
        ctx.search.show(many.sublist(0, count));
        await ctx.settle();
        expect(tester.getCenter(row('Den')), place, reason: 'with $count of them');
      }

      expect(row('Cast 5'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('says after a while what it takes to find any', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx, found: const []);
      expect(find.textContaining(_sameNetwork), findsNothing);
      final place = tester.getCenter(row('This phone'));

      await ctx.settle(const Duration(seconds: 8));

      expect(find.textContaining(_sameNetwork), findsOneWidget);
      expect(tester.getCenter(row('This phone')), place);
      expect(find.textContaining('No other device can play anything right now.'), findsOneWidget);
      ctx.search.show(const [den]);
      await ctx.settle();
      expect(find.textContaining(_sameNetwork), findsNothing);
      await ctx.finish();
    });

    testWidgets('leads to the settings where the owner said no', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx, found: const []);
      var opened = 0;
      ctx.search.refuse(SearchRefused(openSettings: () async => opened++));
      await ctx.settle();
      expect(find.text("Everyfin isn't allowed to look for devices here."), findsOneWidget);

      await tap(ctx, row('Open the settings'));
      expect(opened, 1);

      ctx.search.show(const [den]);
      await ctx.settle();
      expect(rowsOf(tester), ['This phone', 'Den']);
      await ctx.finish();
    });

    testWidgets('stops looking while nobody sees the app', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);

      hideApp(tester);
      await ctx.settle();
      expect(ctx.search.isRunning, isFalse);

      showApp(tester);
      await ctx.settle();
      expect(ctx.search.isRunning, isTrue);
      expect(rowsOf(tester), ['This phone', 'Den']);
      await ctx.finish();
    });

    testWidgets('has a TV once where an app is open on it', (tester) async {
      final ctx = await newContext(
        tester,
        answers: {
          'GET /Sessions': [
            {...newDevice(), 'RemoteEndPoint': den.address},
          ],
        },
      );
      await openList(ctx);

      expect(rowsOf(tester), ['This phone', 'Bedroom']);
      await ctx.finish();
    });

    testWidgets('says what else is on there', (tester) async {
      final ctx = await newContext(tester);
      final (:id, :name, :model, :address, :port, :hasPicture, fcast: _, playing: _) = den;
      await openList(
        ctx,
        found: [
          (
            id: id,
            name: name,
            model: model,
            address: address,
            port: port,
            hasPicture: hasPicture,
            fcast: null,
            playing: 'YouTube',
          ),
        ],
      );

      expect(detailOf(tester, 'Den'), 'Chromecast  ·  YouTube');
      await ctx.finish();
    });

    testWidgets('has a TV twice where somebody else is signed in, and says for whom that would play', (tester) async {
      final ctx = await newContext(
        tester,
        answers: {
          'GET /Sessions': [
            {...newDevice(), 'RemoteEndPoint': den.address, 'UserId': 'u2', 'UserName': 'Mum'},
          ],
        },
      );
      await openList(ctx);

      expect(rowsOf(tester), ['This phone', 'Bedroom', 'Den']);
      expect(detailOf(tester, 'Bedroom'), 'Jellyfin Web  ·  plays as Mum');
      await ctx.finish();
    });

    testWidgets('tells two with one name apart by what they are', (tester) async {
      final ctx = await newContext(tester);
      const twin = (
        id: 'twin',
        name: 'Den',
        model: 'Hub',
        address: '192.168.1.9',
        port: 8009,
        hasPicture: true,
        fcast: null,
        playing: '',
      );
      await openList(ctx, found: const [den, twin]);

      final details = [for (final row in tester.widgetList<OptionRow>(find.byType(OptionRow))) row.option.detail];
      expect(details, [null, 'Chromecast  ·  Chromecast', 'Chromecast  ·  Hub']);
      await ctx.finish();
    });

    testWidgets('is as before where nothing of it can be used', (tester) async {
      final ctx = CastContext(tester)..platform.castSearch = null;
      await ctx.start();
      await openList(ctx, title: _titleWithoutCasts);

      expect(find.textContaining('No other device can play anything right now.'), findsOneWidget);
      expect(rowsOf(tester), ['This TV']);
      await ctx.finish();
    });
  });

  group('choosing a Chromecast', () {
    testWidgets('says how far it is in its line, and closes the list once it is there', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.proofTime = const Duration(seconds: 2);
      await openList(ctx);

      await tap(ctx, row('Den'));
      expect(detailOf(tester, 'Den'), 'Connecting');
      expect(find.descendant(of: row('Den'), matching: find.byType(Spinner)), findsOneWidget);

      await ctx.settle(const Duration(seconds: 2));
      await tap(ctx, find.text('Play there'));
      expect(find.text(_titleOfList), findsNothing);
      expect(find.text('What you play now goes to Den'), findsOneWidget);
      expect(find.byType(DeviceStrip), findsOneWidget);
      expect(find.text('Nothing is playing there'), findsOneWidget);

      await openList(ctx);
      expect(find.descendant(of: row('Den'), matching: find.byType(Spinner)), findsNothing);
      expect(tester.widget<OptionRow>(row('Den')).isSelected, isTrue);
      await ctx.finish();
    });

    testWidgets('takes along what plays here, and brings its controls up in place of the list', (tester) async {
      final ctx = await newContext(tester);
      await ctx.play(newFilm(1), from: const Duration(minutes: 5));
      await openList(ctx);

      final told = <String>[];
      ctx.services.toasts.shown.listen((toasts) => told.addAll(toasts.map((toast) => toast.text)));
      await choose(ctx);

      expect(ctx.playing, 'm1');
      expect(told, isEmpty);
      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.byType(ControlScreen), findsOneWidget);
      expect(find.text(_titleOfList), findsNothing);
      expect(find.text('Film 1'), findsOneWidget);

      await ctx.back();
      expect(find.byType(ControlScreen), findsNothing);
      expect(find.byType(DeviceStrip), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('goes on without the list, and says so', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.proofTime = const Duration(seconds: 2);
      await openList(ctx);
      await tap(ctx, row('Den'), wait: const Duration(milliseconds: 300));

      await ctx.back();
      expect(find.text('Connecting to Den'), findsOneWidget);

      await ctx.settle(const Duration(seconds: 2));
      await tap(ctx, find.text('Play there'), wait: const Duration(seconds: 3));
      expect(find.text('Connecting to Den'), findsNothing);
      expect(find.text('What you play now goes to Den'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('says no longer that it connects once it is there', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.delay = const Duration(seconds: 3);
      await ctx.play(newFilm(1), from: const Duration(minutes: 5));
      await openList(ctx);
      await choose(ctx, wait: const Duration(milliseconds: 100));
      await ctx.back();
      expect(find.text('Connecting to Den'), findsOneWidget);

      await ctx.settle(const Duration(seconds: 3));

      expect(find.byType(ControlScreen), findsOneWidget);
      expect(find.text('Connecting to Den'), findsNothing);
      await ctx.finish();
    });

    testWidgets('that does not answer leaves the list open, which says why', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.isAway = true;
      await openList(ctx, found: const [den, kitchen]);

      await tap(ctx, row('Den'));

      expect(find.text("Den doesn't answer"), findsOneWidget);
      expect(detailOf(tester, 'Den'), 'Chromecast');
      expect(ctx.session.devices.current.value, isNull);

      ctx.device.isAway = false;
      await choose(ctx);
      expect(find.text(_titleOfList), findsNothing);
      expect(ctx.session.devices.current.value!.name, 'Den');
      await ctx.finish();
    });

    testWidgets('says the same without the list', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.isStuck = true;
      await openList(ctx);
      await tap(ctx, row('Den'), wait: const Duration(milliseconds: 300));
      await ctx.back();

      await ctx.settle(const Duration(seconds: 12));

      expect(find.text("Den doesn't answer"), findsOneWidget);
      ctx.device.isStuck = false;
      await ctx.finish();
    });

    testWidgets('says that a channel cannot go there, and leaves it on here', (tester) async {
      final ctx = CastContext(tester)..platform.relay = FakeRelay();
      ctx.server.answers.addAll(LiveTvServer(tester).context.server.answers);
      await ctx.start(phone: _phone, edges: _edges);
      await ctx.play(newChannel(2));
      await ctx.settle();
      await openList(ctx);

      await tap(ctx, row('Den'));

      expect(find.text("Chromecasts can't play channels from here yet"), findsOneWidget);
      expect(ctx.lines, isEmpty);
      expect(ctx.session.player.isIdle, isFalse);
      await ctx.finish();
    });

    testWidgets('that did not answer once leaves the next one its words', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.isAway = true;
      await openList(ctx, found: const [den, _attic]);
      await tap(ctx, row('Den'));
      expect(find.text("Den doesn't answer"), findsOneWidget);

      ctx.device
        ..isAway = false
        ..isStuck = true;
      await tap(ctx, row('Attic'), wait: const Duration(milliseconds: 300));
      await ctx.back();
      expect(find.text('Connecting to Attic'), findsOneWidget);

      await ctx.settle(const Duration(seconds: 12));
      expect(find.text("Attic doesn't answer"), findsOneWidget);
      ctx.device.isStuck = false;
      await ctx.finish();
    });

    testWidgets('once more while it is on its way shows how far it is, and plays only what was chosen last', (
      tester,
    ) async {
      final ctx = await newContext(tester);
      ctx.device.proofTime = const Duration(seconds: 4);
      await openListFor(ctx, 1);
      await tap(ctx, row('Den'), wait: const Duration(milliseconds: 300));
      await ctx.back();

      await openListFor(ctx, 2, found: const []);
      expect(detailOf(tester, 'Den'), 'Connecting');
      expect(find.descendant(of: row('Den'), matching: find.byType(Spinner)), findsOneWidget);
      await tap(ctx, row('Den'));
      expect(find.text(_titleOfList), findsOneWidget);
      expect(ctx.session.player.isIdle, isTrue);

      await ctx.settle(const Duration(seconds: 3));
      await tap(ctx, find.text('Play there'), wait: connected);

      expect(find.text(_titleOfList), findsNothing);
      expect(ctx.playing, 'm2');
      expect(ctx.page.asked.where((word) => word['command'] == 'PlayNow'), hasLength(1));
      expect(ctx.session.player.isIdle, isTrue);
      expect(find.byType(ControlScreen), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('that is in use already sends it there, and this phone plays it here', (tester) async {
      final ctx = await newContext(tester);
      await ctx.cast();
      await openListFor(ctx, 1);
      await tap(ctx, row('Den'), wait: connected);
      expect(ctx.playing, 'm1');
      expect(ctx.lines, ['den']);
      expect(find.byType(ControlScreen), findsOneWidget);

      await openListFor(ctx, 2);
      await tap(ctx, row('This phone'));

      expect((ctx.playing, ctx.session.devices.current.value), ('m1', null));
      expect(ctx.session.player.state.value.item?.id, 'm2');
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(find.text(_titleOfList), findsNothing);
      await ctx.finish();
    });

    for (final isCast in [true, false]) {
      testWidgets('says that a speaker has no screen while ${isCast ? 'another one' : 'a TV'} is in use', (
        tester,
      ) async {
        final ctx = await newContext(
          tester,
          answers: {
            'GET /Sessions': [newDevice()],
          },
        );
        isCast ? await ctx.cast() : await ctx.session.devices.choose(SessionInfoDto(newDevice()));
        await openListFor(ctx, 1, found: const [den, kitchen]);

        await tap(ctx, row('Kitchen'));

        expect(find.text('Kitchen has no screen. It plays music and audiobooks'), findsOneWidget);
        expect(ctx.session.devices.current.value!.name, isCast ? 'Den' : 'Bedroom');
        expect(ctx.lines, isCast ? ['den'] : isEmpty);
        await ctx.finish();
      });
    }

    testWidgets('this phone leaves what plays there alone', (tester) async {
      final ctx = await newContext(tester);
      await ctx.cast();
      await ctx.play(newFilm(1));
      await ctx.settle(connected);
      await openList(ctx);
      expect(detailOf(tester, 'Den'), 'Chromecast  ·  Film 1');

      await tap(ctx, row('This phone'));
      hideApp(tester);
      await ctx.settle();
      showApp(tester);
      await ctx.settle();

      expect(ctx.playing, 'm1');
      expect(ctx.session.devices.current.value, isNull);
      expect(find.byType(DeviceStrip), findsNothing);
      await ctx.finish();
    });

    testWidgets('one title is sent from its menu, and what plays here ends only then', (tester) async {
      final ctx = await newContext(tester);
      await ctx.play(newFilm(1));
      final page = tester.element(find.byType(PlayerScreen));
      unawaited(playOnDevice(page, BaseItemDto(newFilm(2))));
      await ctx.settle();
      ctx.search.show(const [den]);
      await ctx.settle();

      await choose(ctx, wait: const Duration(milliseconds: 100));
      expect(ctx.session.player.isIdle, isFalse);
      await ctx.settle(connected);

      expect(ctx.session.player.isIdle, isTrue);
      expect(ctx.playing, 'm2');
      expect(find.byType(ControlScreen), findsOneWidget);
      await ctx.finish();
    });
  });

  group('a device that does not show that it is real', () {
    final question = find.byType(QuestionPanel);

    testWidgets('is asked about, and used after a yes', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);
      await tap(ctx, row('Den'));
      expect(find.textContaining("It can't show that it is a real Chromecast"), findsOneWidget);
      expect(ctx.server.to('/QuickConnect/Initiate'), isEmpty);

      await tap(ctx, find.text('Play there'), wait: connected);

      expect(question, findsNothing);
      expect(ctx.session.devices.current.value!.name, 'Den');
      await ctx.finish();
    });

    testWidgets('gets nothing after a no, and the list is still there', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);
      await tap(ctx, row('Den'));

      await tap(ctx, find.text('Cancel'));

      expect(question, findsNothing);
      expect(find.text(_titleOfList), findsOneWidget);
      expect(find.byType(Spinner), findsNothing);
      expect(ctx.session.devices.current.value, isNull);
      expect(ctx.server.to('/QuickConnect/Initiate'), isEmpty);
      await ctx.finish();
    });

    testWidgets('takes the question along when it goes away', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);
      await tap(ctx, row('Den'));
      expect(question, findsOneWidget);

      ctx.device.isAway = true;
      ctx.device.cutLines();
      await ctx.settle(const Duration(seconds: 3));

      expect(question, findsNothing);
      expect(find.text("Den doesn't answer"), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('is asked about without the list as well', (tester) async {
      final ctx = await newContext(tester);
      ctx.device.proofTime = const Duration(seconds: 2);
      await openList(ctx);
      await tap(ctx, row('Den'), wait: const Duration(milliseconds: 300));
      await ctx.back();
      expect(find.text(_titleOfList), findsNothing);

      await ctx.settle(const Duration(seconds: 3));
      await tap(ctx, find.text('Play there'), wait: connected);

      expect(ctx.session.devices.current.value!.name, 'Den');
      await ctx.finish();
    });
  });

  group('a Chromecast that somebody uses', () {
    const instead = 'Play yours instead?';

    Future<void> watchNetflix(CastContext ctx) async {
      ctx.device.pages['netflix'] = () => _Netflix();
      ctx.device.show('netflix');
      await ctx.settle();
    }

    testWidgets('is chosen without ending anything there', (tester) async {
      final ctx = await newContext(tester);
      await watchNetflix(ctx);
      await openList(ctx);

      await choose(ctx);

      expect(find.text(instead), findsNothing);
      expect(ctx.device.pageId, 'netflix');
      expect(ctx.session.devices.current.value!.name, 'Den');
      await ctx.finish();
    });

    testWidgets('is asked about before a film goes there', (tester) async {
      final ctx = await newContext(tester);
      await watchNetflix(ctx);
      await openListFor(ctx, 1);
      await choose(ctx);

      expect(find.text(instead), findsOneWidget);
      expect(find.text('Netflix is playing on Den.'), findsOneWidget);
      await tap(ctx, find.text('Cancel'));
      expect(ctx.device.pageId, 'netflix');

      await choose(ctx);
      await tap(ctx, find.text('Play there'), wait: connected);
      expect(ctx.playing, 'm1');
      await ctx.finish();
    });

    testWidgets('has a question that also names who watches', (tester) async {
      final watching = {
        ...newDevice(item: newPlayingFilm(2)),
        'RemoteEndPoint': den.address,
        'UserId': 'u2',
        'UserName': 'Mum',
      };
      final ctx = await newContext(
        tester,
        answers: {
          'GET /Sessions': [watching],
        },
      );
      await watchNetflix(ctx);
      await openListFor(ctx, 1);
      await choose(ctx);

      expect(find.text('Mum is playing Film 2 on Den.'), findsOneWidget);
      await ctx.finish();
    });
  });

  group('the list, for the one in use,', () {
    Finder line() => find.descendant(of: find.byType(Panel), matching: find.byType(VolumeLine));

    testWidgets('has how loud it is, and ends what was sent there', (tester) async {
      final ctx = await newContext(tester);
      await ctx.cast();
      await ctx.play(newFilm(1));
      await ctx.settle(connected);
      await openList(ctx);
      final level = ctx.device.level;
      await ctx.fingers.tap(tester.getCenter(find.bySemanticsLabel('Louder').hitTestable()));
      await ctx.settle();
      expect(ctx.device.level, greaterThan(level));

      await tap(ctx, find.text('Stop casting'));

      expect(line(), findsNothing);
      expect(ctx.device.page, isNull);
      expect(ctx.session.devices.current.value, isNull);
      expect(find.byType(DeviceStrip), findsNothing);
      await ctx.finish();
    });

    testWidgets('leaves the film to the others while more than one phone is connected', (tester) async {
      final ctx = await newContext(tester, hasGoogle: true);
      await ctx.cast();
      await ctx.play(newFilm(1));
      await ctx.settle(connected);
      final page = ctx.device.page! as PretendedEveryfinPage;
      page
        ..phones = 2
        ..change('playing');
      await ctx.settle();
      await openList(ctx);
      expect(find.text('Stop casting'), findsNothing);

      await tap(ctx, find.text('Disconnect'));

      expect(ctx.session.devices.current.value, isNull);
      expect((ctx.device.page, page.phase), (page, 'playing'));
      await ctx.finish();
    });

    testWidgets('leaves an app alone, and works with keys', (tester) async {
      final ctx = await newContext(
        tester,
        answers: {
          'GET /Sessions': [newDevice(item: newPlayingFilm(2))],
        },
        phone: null,
        window: const Size(1280, 800),
      );
      await ctx.session.devices.choose(SessionInfoDto(newDevice(item: newPlayingFilm(2))));
      await ctx.settle();
      await openList(ctx, found: const []);
      expect(line(), findsOneWidget);
      expect(find.text('Stop casting'), findsNothing);

      await ctx.press([down, down, select]);

      expect(ctx.session.devices.current.value, isNull);
      expect(ctx.server.requests.where((request) => request.uri.path.contains('/Playing')), isEmpty);
      await ctx.finish();
    });

    testWidgets('has none of it while this phone plays', (tester) async {
      final ctx = await newContext(tester);
      await openList(ctx);

      expect(line(), findsNothing);
      expect(find.text('Disconnect'), findsNothing);
      await ctx.finish();
    });
  });

  group('a Chromecast in use', () {
    Future<CastContext> play(WidgetTester tester, {Duration wait = connected}) async {
      final ctx = await newContext(tester);
      await ctx.cast();
      await ctx.play(newFilm(1), from: const Duration(minutes: 5));
      await ctx.settle(wait);
      return ctx;
    }

    testWidgets('has no buttons but those that work', (tester) async {
      final ctx = await play(tester);
      expect(find.byType(ControlScreen), findsOneWidget);

      expect(find.text('Type'), findsNothing);
      expect(find.text('Number'), findsNothing);
      expect(find.text('Guide'), findsNothing);
      await tap(ctx, find.text('More'));

      expect(rowsOf(tester), ['Favourite', 'Mute', 'Stop']);
      await ctx.finish();
    });

    for (final (where, phone, window) in [('a phone', _phone, null), ('a computer', null, const Size(1280, 800))]) {
      testWidgets('has no More with nothing under it on $where', (tester) async {
        final ctx = await newContext(tester, phone: phone, window: window);
        await ctx.cast();
        openControls(tester.state(find.byType(Navigator).first));
        await ctx.settle();

        expect(find.text('Nothing is playing there'), findsOneWidget);
        expect(find.text('More'), findsNothing);
        await ctx.finish();
      });
    }

    testWidgets('obeys the keys for playing on every page', (tester) async {
      final ctx = await play(tester);
      await ctx.back();
      expect(find.byType(ControlScreen), findsNothing);
      final RemoteDevices(:current) = ctx.session.devices;

      await ctx.press([LogicalKeyboardKey.mediaTrackNext, LogicalKeyboardKey.mediaPlayPause]);
      await ctx.settle();
      expect((ctx.playing, current.value!.isPlaying), ('m1', false));

      await ctx.press([LogicalKeyboardKey.mediaStop]);
      await ctx.settle();
      expect((ctx.playing, current.value!.item), (null, null));
      await ctx.press([LogicalKeyboardKey.mediaPlayPause]);
      await ctx.finish();
    });

    testWidgets('has the key for play and pause also from a highlighted card', (tester) async {
      final ctx = await newContext(tester, phone: null, window: const Size(1280, 800));
      await ctx.cast();
      await ctx.play(newFilm(3));
      await ctx.settle(connected);
      await ctx.back();
      final RemoteDevices(:current) = ctx.session.devices;

      await ctx.press([down, LogicalKeyboardKey.mediaPlayPause]);
      await ctx.settle(connected);
      expect((ctx.playing, current.value!.isPlaying), ('m3', false));

      await ctx.press([LogicalKeyboardKey.mediaStop]);
      await ctx.settle();
      await ctx.press([LogicalKeyboardKey.mediaPlayPause]);
      await ctx.settle(connected);
      expect((ctx.playing, current.value!.isPlaying), ('m1', true));
      await ctx.finish();
    });

    testWidgets('goes on here from the same place, and stops there', (tester) async {
      final ctx = await play(tester);

      await tap(ctx, find.text('Continue on this phone'), wait: const Duration(seconds: 3));

      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(ctx.session.player.playback.position.value.inMinutes, 5);
      expect(ctx.playing, isNull);
      expect(ctx.session.devices.current.value, isNull);
      await ctx.finish();
    });

    testWidgets('says that the server is not ready yet', (tester) async {
      final ctx = await newContext(tester);
      ctx.takes = (_) => const Duration(seconds: 40);
      await ctx.cast();
      await ctx.play(newFilm(1));

      await ctx.settle(const Duration(seconds: 2));
      expect(find.text('Starting'), findsOneWidget);
      await ctx.settle(const Duration(seconds: 26));
      expect(find.text('Your server is still getting it ready'), findsOneWidget);
      await ctx.back();
      expect(find.text('Your server is still getting it ready'), findsOneWidget);

      await ctx.settle(const Duration(seconds: 15));
      expect(find.text('Your server is still getting it ready'), findsNothing);
      await ctx.finish();
    });

    /// The server hands out nothing more.
    Future<void> breakOff(CastContext ctx) async {
      ctx.isStreamless = true;
      unawaited(ctx.session.devices.current.value!.seekTo(const Duration(minutes: 20)));
      await ctx.settle();
    }

    testWidgets('that gives up says so on its page, which offers to play it here', (tester) async {
      final ctx = await play(tester);

      await breakOff(ctx);
      expect(find.text('Den stopped by itself'), findsOneWidget);

      await tap(ctx, find.text('Continue on this phone'), wait: const Duration(seconds: 3));
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(ctx.session.player.state.value.item!.id, 'm1');
      await ctx.finish();
    });

    for (final (where, phone, window) in [('phone', _phone, null), ('computer', null, const Size(1280, 800))]) {
      testWidgets('that does not begin says so on its page, which tries it again, on a $where', (tester) async {
        final ctx = await newContext(tester, phone: phone, window: window);
        ctx.takes = (_) => const Duration(seconds: 40);
        await ctx.cast();
        await ctx.play(newFilm(1));
        await ctx.settle(const Duration(seconds: 3));
        ctx
          ..device.rest = const Duration(seconds: 20)
          ..takes = (_) => const Duration(seconds: 1);

        await ctx.play(newFilm(3), from: const Duration(minutes: 5));
        await ctx.settle(const Duration(seconds: 6));
        expect(find.text("Den didn't start playing"), findsOneWidget);
        expect(find.textContaining('Continue'), findsOneWidget);
        await ctx.shoot('cast-refused-$where');

        await ctx.settle(const Duration(seconds: 15));
        await tap(ctx, find.text('Try again'), wait: const Duration(seconds: 6));

        expect(ctx.playing, 'm3');
        expect(ctx.page.place, greaterThan(300));
        expect(find.text('Try again'), findsNothing);
        await ctx.finish();
      });
    }

    testWidgets('that gives up says so on every other page as well', (tester) async {
      final ctx = await play(tester);
      await ctx.back();

      await breakOff(ctx);

      expect(find.text('Den stopped by itself'), findsNWidgets(2));
      await ctx.finish();
    });

    testWidgets('that somebody else takes is gone, and says so', (tester) async {
      final ctx = await play(tester);

      ctx.device.leavePage();
      await ctx.settle();

      expect(find.byType(ControlScreen), findsNothing);
      expect(find.text('Den is no longer connected'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('is there again when the app begins anew', (tester) async {
      final ctx = await play(tester);
      await tester.pumpWidget(const SizedBox());
      ctx.running!.close();
      await ctx.leave();
      expect(ctx.device.lines, 0);
      expect(ctx.playing, 'm1');

      ctx.running = Running(ctx.services);
      await ctx.openApp();
      await ctx.settle();

      expect(find.byType(DeviceStrip), findsOneWidget);
      expect(find.descendant(of: find.byType(DeviceStrip), matching: find.textContaining('Film 1')), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has no line while nobody sees the app, and is right again after that', (tester) async {
      final ctx = await play(tester);

      hideApp(tester);
      await ctx.leave();
      expect(ctx.device.lines, 0);
      ctx.page.asked.clear();
      await ctx.settle(const Duration(minutes: 3));
      showApp(tester);
      await ctx.settle();

      expect(ctx.device.lines, 1);
      expect(find.byType(ControlScreen), findsOneWidget);
      expect(ctx.session.devices.current.value!.position, greaterThan(const Duration(minutes: 8)));
      await ctx.finish();
    });
  });

  group('beside the sofa, on a phone that shows what plays', () {
    Future<CastContext> newShown(WidgetTester tester, {Map<String, Object?> answers = const {}}) => newContext(
      tester,
      answers: answers,
      begin: (platform) => platform.mediaControls = FakeControls()..showsOthers = true,
    );

    Future<CastContext> playShown(WidgetTester tester) async {
      final ctx = await newShown(tester);
      await ctx.cast();
      await ctx.play(newFilm(1), from: const Duration(minutes: 5));
      await ctx.settle(connected);
      return ctx;
    }

    FakeControls controlsOf(CastContext ctx) => ctx.platform.mediaControls!;

    testWidgets('it stays there and does what is pressed, with nobody looking', (tester) async {
      final ctx = await playShown(tester);
      hideApp(tester);
      await ctx.leave();

      expect(ctx.device.lines, 1);
      final shown = controlsOf(ctx).shown!;
      expect((shown.title.name, shown.title.detail, shown.isElsewhere), ('Film 1', 'Den', true));

      controlsOf(ctx)
        ..press(const ControlVolumeStep(isLouder: true))
        ..press(const ControlPress(ControlButton.pause));
      await ctx.settle();
      expect(ctx.device.level, closeTo(0.55, 0.001));
      expect(controlsOf(ctx).shown!.status, PlayingStatus.paused);
      await ctx.finish();
    });

    testWidgets('its X ends the film, and the notice goes', (tester) async {
      final ctx = await playShown(tester);
      hideApp(tester);
      await ctx.leave();
      expect(controlsOf(ctx).shown!.endsThere, isTrue);

      controlsOf(ctx).press(const ControlPress(ControlButton.letGo));
      await ctx.settle(connected);

      expect(controlsOf(ctx).shown, isNull);
      expect(ctx.session.devices.current.value, isNull);
      expect(ctx.device.page, isNull);
      await ctx.finish();
    });

    testWidgets('it goes once the film is over, and the line with it', (tester) async {
      final ctx = await playShown(tester);
      hideApp(tester);
      await ctx.leave();

      controlsOf(ctx).press(const ControlPress(ControlButton.stop));
      await ctx.leave();

      expect(controlsOf(ctx).shown, isNull);
      expect(ctx.device.lines, 0);
      expect(ctx.socket.isOpen, isFalse);
      await ctx.finish();
    });

    for (final (what, film, open) in [
      ('what plays here', 1, openList),
      ('something else', 2, (CastContext ctx) => openListFor(ctx, 1)),
      ('something with nothing on here', null, (CastContext ctx) => openListFor(ctx, 1)),
    ]) {
      testWidgets('$what goes there also when the phone is put away at once', (tester) async {
        final ctx = await newShown(tester);
        film == null ? null : await ctx.play(newFilm(film), from: const Duration(minutes: 5));
        await open(ctx);
        await choose(ctx, wait: const Duration(milliseconds: 100));
        expect(ctx.playing, isNull);

        hideApp(tester);
        await ctx.settle(const Duration(milliseconds: 100));
        final early = controlsOf(ctx).shown!;
        expect((early.title.name, early.title.detail, early.isElsewhere), ('Film 1', 'Den', true));
        expect(early.status, PlayingStatus.waiting);
        expect(early.position, film == 1 ? const Duration(minutes: 5) : Duration.zero);
        expect(ctx.session.player.isMoving, isFalse);
        await ctx.settle(connected);
        await ctx.leave();

        expect((ctx.playing, ctx.device.lines), ('m1', 1));
        final shown = controlsOf(ctx).shown!;
        expect((shown.title.name, shown.isElsewhere, shown.status), ('Film 1', true, PlayingStatus.playing));
        expect(ctx.session.player.isIdle, isTrue);
        controlsOf(ctx).press(const ControlPress(ControlButton.pause));
        await ctx.settle();
        expect(ctx.session.devices.current.value!.isPlaying, isFalse);
        await ctx.finish();
      });
    }

    testWidgets('music goes on here until it is there, and is shown as that', (tester) async {
      final ctx = await newShown(tester, answers: MusicServer().all());
      await ctx.playSongs(2);
      await openList(ctx);
      await choose(ctx, wait: const Duration(milliseconds: 100));
      hideApp(tester);
      await ctx.settle(const Duration(milliseconds: 100));
      expect((controlsOf(ctx).shown!.title.name, controlsOf(ctx).shown!.isElsewhere), ('Song 1', false));
      expect(ctx.session.player.isMoving, isTrue);

      await ctx.settle(connected);

      expect((controlsOf(ctx).shown!.title.name, controlsOf(ctx).shown!.isElsewhere), ('Song 1', true));
      expect(ctx.session.player.isIdle, isTrue);
      await ctx.finish();
    });

    testWidgets('a film on its way there can be called off from the lock screen', (tester) async {
      final ctx = await newShown(tester);
      await ctx.play(newFilm(1), from: const Duration(minutes: 5));
      await openList(ctx);
      await choose(ctx, wait: const Duration(milliseconds: 100));
      hideApp(tester);
      await ctx.settle(const Duration(milliseconds: 100));

      controlsOf(ctx).press(const ControlPress(ControlButton.pause));
      await ctx.settle(connected);
      await ctx.leave();

      expect((ctx.device.page, controlsOf(ctx).shown, ctx.socket.isOpen), (null, null, false));
      expect(ctx.session.player.state.value.item?.id, 'm1');
      await ctx.finish();
    });

    testWidgets('the phone keeps nothing for a device that does not answer', (tester) async {
      final ctx = await newShown(tester);
      ctx.device.isStuck = true;
      await openListFor(ctx, 1);
      await tap(ctx, row('Den'), wait: const Duration(milliseconds: 300));
      hideApp(tester);
      await ctx.settle();
      expect(controlsOf(ctx).shown, isNotNull);

      await ctx.settle(const Duration(seconds: 12));
      await ctx.leave();

      expect((controlsOf(ctx).shown, ctx.socket.isOpen), (null, false));
      ctx.device.isStuck = false;
      await ctx.finish();
    });

    testWidgets('a pause is not waited out for ever, and somebody who looks finds it again', (tester) async {
      final ctx = await playShown(tester);
      hideApp(tester);
      await ctx.leave();
      controlsOf(ctx).press(const ControlPress(ControlButton.pause));
      await ctx.settle(const Duration(minutes: 9));
      expect((ctx.device.lines, controlsOf(ctx).shown == null), (1, false));

      await ctx.settle(const Duration(minutes: 1));
      await ctx.leave();
      expect((ctx.device.lines, controlsOf(ctx).shown == null), (0, true));

      showApp(tester);
      await ctx.settle();
      expect((ctx.device.lines, controlsOf(ctx).shown?.status), (1, PlayingStatus.paused));
      await ctx.finish();
    });
  });

  group('beside the sofa, with a TV that has an app of its own', () {
    Map<String, Object?> newEpisode(int number) => {
      ...newPlayingFilm(number),
      'Name': 'Episode $number',
      'Type': 'Episode',
    };

    Future<CastContext> watch(WidgetTester tester, Map<String, Object?> item) async {
      final tv = newDevice(item: item);
      final ctx = await newContext(
        tester,
        answers: {
          'GET /Sessions': [tv],
        },
        begin: (platform) => platform.mediaControls = FakeControls()..showsOthers = true,
      );
      await ctx.session.devices.choose(SessionInfoDto(tv));
      await ctx.settle();
      hideApp(tester);
      await ctx.settle(const Duration(seconds: 5));
      expect(ctx.platform.mediaControls!.shown?.title.name, item['Name']);
      return ctx;
    }

    void tell(CastContext ctx, {Map<String, Object?>? item}) =>
        ctx.server.answers['GET /Sessions'] = [newDevice(item: item)];

    testWidgets('an episode that takes its time to begin is still shown', (tester) async {
      final ctx = await watch(tester, newEpisode(1));
      final controls = ctx.platform.mediaControls!;

      tell(ctx);
      await ctx.settle(const Duration(seconds: 25));
      expect((controls.shown?.title.name, controls.shown?.status), ('Episode 1', PlayingStatus.waiting));

      tell(ctx, item: newEpisode(2));
      await ctx.settle(const Duration(seconds: 5));
      expect((controls.shown?.title.name, controls.shown?.status), ('Episode 2', PlayingStatus.playing));
      await ctx.finish();
    });

    for (final (what, item, limit) in [
      ('an episode is waited out when none follows', newEpisode(1), const Duration(seconds: 50)),
      ('a film goes at once', newPlayingFilm(1), const Duration(seconds: 6)),
    ]) {
      testWidgets(what, (tester) async {
        final ctx = await watch(tester, item);

        tell(ctx);
        await ctx.settle(limit);
        await ctx.leave();

        expect((ctx.platform.mediaControls!.shown, ctx.socket.isOpen), (null, false));
        await ctx.finish();
      });
    }

    testWidgets('one that ended just before the phone was put away is waited for as well', (tester) async {
      final ctx = await watch(tester, newEpisode(1));
      showApp(tester);
      await ctx.settle();
      tell(ctx);
      await ctx.settle(const Duration(seconds: 3));
      hideApp(tester);
      await ctx.settle(const Duration(seconds: 10));

      tell(ctx, item: newEpisode(2));
      await ctx.settle(const Duration(seconds: 5));

      expect(ctx.platform.mediaControls!.shown?.title.name, 'Episode 2');
      await ctx.finish();
    });

    testWidgets('whoever looks meanwhile sees that nothing is on', (tester) async {
      final ctx = await watch(tester, newEpisode(1));
      tell(ctx);
      await ctx.settle(const Duration(seconds: 10));

      showApp(tester);
      await ctx.settle(const Duration(seconds: 4));

      expect(ctx.session.devices.current.value!.item, isNull);
      expect(find.text('Nothing is playing there'), findsOneWidget);
      await ctx.finish();
    });
  });

  group('for whoever switches it off', () {
    testWidgets('it only looks for FCast receivers and leaves Google alone', (tester) async {
      final ctx = await newContext(tester);
      await ctx.cast();
      await ctx.play(newFilm(1));
      await ctx.settle(connected);
      await ctx.back();

      ctx.services.preferences.usesCasts.value = false;
      await ctx.leave();
      expect(find.byType(DeviceStrip), findsNothing);
      expect(ctx.device.lines, 0);
      expect(ctx.playing, 'm1');

      ctx.lines.clear();
      await openList(ctx, title: _titleWithoutCasts);
      expect(rowsOf(tester), ['This phone']);
      expect(ctx.search.onlyFCast, isTrue);
      await ctx.back();
      hideApp(tester);
      await ctx.settle();
      showApp(tester);
      await ctx.settle();
      unawaited(ctx.session.signOut());
      await ctx.leave();

      expect(ctx.lines, isEmpty);
      await ctx.finish();
    });

    testWidgets('there is a switch under Playback', (tester) async {
      final ctx = await newContext(tester);
      await ctx.openSettings('Playback');
      await tester.scrollUntilVisible(row('Chromecasts and speakers'), 200);
      await ctx.settle();
      expect(ctx.optionOf('Chromecasts and speakers').isOn, isTrue);
      expect(detailOf(tester, 'Chromecasts and speakers'), startsWith('Finds them on your network'));

      await tap(ctx, row('Chromecasts and speakers'));

      expect(ctx.services.preferences.usesCasts.value, isFalse);
      await ctx.finish();
    });

    testWidgets('a TV has no such switch', (tester) async {
      final ctx = CastContext(tester)..platform.castSearch = null;
      await ctx.start();
      await ctx.openSettings('Playback');

      expect(row('Chromecasts and speakers'), findsNothing);
      await ctx.finish();
    });
  });

  testWidgets('a panel at the side works with keys alone', (tester) async {
    final ctx = await newContext(tester, phone: null, window: const Size(1280, 800));
    await openList(ctx, found: const [den, kitchen]);

    await ctx.press([down, select]);
    await ctx.settle(connected);
    await tap(ctx, find.text('Play there'), wait: connected);

    expect(ctx.session.devices.current.value!.name, 'Den');
    await ctx.finish();
  });

  testWidgets('its rows are large enough for a thumb, also with large texts', (tester) async {
    final ctx = await newContext(tester, textScale: 2);
    await openList(ctx, found: const [den, kitchen]);
    ctx.services.hands!.useFinger();

    expectTargets(tester);
    await ctx.finish();
  });
}
