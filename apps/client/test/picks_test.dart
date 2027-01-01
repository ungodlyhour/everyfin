import 'dart:async';

import 'package:client/components/face.dart';
import 'package:client/components/item_card.dart';
import 'package:client/components/spinner.dart';
import 'package:client/icons.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/screens/people_screen.dart';
import 'package:client/screens/picks/pick_deck.dart';
import 'package:client/screens/picks/pick_people.dart';
import 'package:client/screens/picks/picks_page.dart';
import 'package:client/screens/pin_screen.dart';
import 'package:client/screens/player_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/picks_server.dart';
import 'fingers.dart';
import 'harness.dart';
import 'test_mouse.dart';
import 'other_device.dart';

const _phone = Size(390, 844);
const _tablet = Size(1180, 820);
const _amy = ('Amy', null);
const _kim = ('Kim', '1234');
const _tom = ('Tom', null);
const _counts = "Once you've seen it to its end, it counts as watched for all of you.";

const _names = [
  'The Long Way Round',
  'Harbour Lights',
  'A Quiet Heist',
  'Nine Doors',
  'Cold Tea',
  'The Lighthouse Keeper',
  'Paper Boats',
  'North of Here',
  'The Last Tram',
  'Small Hours',
  'Two for the Ferry',
  'Rain Delay',
];

/// Zed is signed in on this device, with others beside him, on a server that can pick for them.
class _Home {
  _Home._(this.ctx, this.fake);

  static Future<_Home> open(
    WidgetTester tester, {
    List<(String name, String? pin)> others = const [_amy],
    PicksServer? fake,
    bool isOn = true,
    Size? phone,
    Size? window,
    String? last,
    double textScale = 1,
    bool isIn = true,
  }) async {
    final server = fake ?? PicksServer();
    final ctx = TestContext(tester, {
      'GET /everyfin/api/about': {
        'plugin': '0.5.0',
        'features': {
          'picks': {
            'v': [1],
            'on': isOn,
          },
          'limits': {
            'v': [1],
            'on': false,
            'minutes': null,
          },
        },
      },
      ...server.answers,
    });
    final list = ctx.server.answers['GET /Items']! as Object? Function(ApiRequest);
    ctx.server.answers['GET /Items'] = (ApiRequest request) => switch (request.uri.queryParametersAll['ids']) {
      // As a server does it, it says no more than what somebody asks for.
      final List<String> ids => newPage([
        for (final id in ids)
          newTitle(id)..removeWhere(
            (key, _) => key == 'Overview' && !(request.uri.queryParametersAll['fields'] ?? []).contains(key),
          ),
      ]),
      null => list(request),
    };
    for (final id in ['f1', 'f1-short', 'f2', 'f11', 'e1']) {
      final title = newTitle(id);
      ctx.server.answers['GET /Items/$id'] = title;
      ctx.server.answers['POST /Items/$id/PlaybackInfo'] = {'PlaySessionId': id, 'MediaSources': title['MediaSources']};
    }
    final store = AccountStore(ctx.platform.store, use: phone == null ? DeviceUse.shared : DeviceUse.carried);
    for (final (name, pin) in [...others, ('Zed', null)]) {
      await store.signIn(
        Account(serverId: 's1', serverName: 'Home', userId: name.toLowerCase(), userName: name, token: name),
        address: Uri.parse('http://server'),
      );
      await store.update(store.active.value!, (known) => known.copyWith(pin: () => pin));
    }
    if (last != null) {
      await ctx.platform.store.write('s1/zed/picks', last);
    }
    if (isOn) {
      // What the server said the last time.
      const about = '{"plugin":"0.5.0","features":{"picks":{"v":[1],"on":true}}}';
      await ctx.platform.store.write('s1/zed/plugin', about);
      await ctx.platform.store.write('s1/kim/plugin', about);
    }
    await ctx.start(isSignedIn: false, phone: phone, window: window, textScale: textScale);
    if (phone == null && isIn && others.isNotEmpty) {
      // Somebody says first who they are.
      await ctx.press([select]);
    }
    return _Home._(ctx, server);
  }

  static Map<String, Object?> newTitle(String id) {
    final number = int.parse(id.substring(1).split('-').first);
    final isSeries = id.startsWith('s');
    return {
      'Id': id,
      'Name': _names[(number - 1) % _names.length],
      'Type': isSeries ? 'Series' : (id.startsWith('e') ? 'Episode' : 'Movie'),
      'ProductionYear': 2000 + number,
      'OfficialRating': 'PG',
      'CommunityRating': 8.1,
      'MediaType': isSeries ? null : 'Video',
      if (!isSeries) 'RunTimeTicks': Duration(minutes: 88 + number).inTicks,
      'Overview':
          'Two old friends take the slow road home and find that neither the road nor the home is where they left it. '
          'What begins as a favour ends as the longest summer of their lives.',
      'MediaSources': [
        if (!isSeries) {'Id': id, 'Container': 'mkv', 'SupportsDirectPlay': true, 'MediaStreams': <Object>[]},
      ],
    };
  }

  final TestContext ctx;
  final PicksServer fake;

  Future<void> openPage() async {
    unawaited(openPicks(ctx.tester.element(find.byType(HomeShell))));
    await ctx.settle();
  }

  /// Plays for a while, and no longer.
  Future<void> stop() async {
    ctx.platform.player.sessions.last.position = const Duration(minutes: 20);
    await ctx.settle();
    await ctx.session.player.stop();
    await ctx.settle();
  }

  /// How often the server has heard from Zed that people still look for something.
  int get kept => [
    for (final request in ctx.server.to('/everyfin/api/picks/1/r1/people'))
      if (request.headers['Authorization']!.contains('Token="Zed"')) request,
  ].length;

  /// Pulls the deck on by so many cards.
  Future<void> pull(int cards) async {
    for (var pulled = 0; pulled < cards; pulled++) {
      await ctx.tester.fling(find.byType(PickDeck), const Offset(-200, 0), 1000);
      await ctx.settle();
    }
  }

  /// Whoever is ticked.
  List<String> get chosen => [
    for (final face in ctx.tester.widgetList<Face>(find.byType(Face)))
      if (face.isChosen ?? false) face.name,
  ];

  /// The posters in sight.
  List<String?> get handful => [
    for (final card in ctx.tester.widgetList<ItemCard>(
      find.descendant(of: find.byType(PicksPage), matching: find.byType(ItemCard)),
    ))
      card.item.id,
  ];

  /// The person or the poster with the highlight.
  String? get highlighted => [
    for (final face in ctx.tester.widgetList<Face>(find.byType(Face)))
      if (face.isFocused) face.name,
    for (final card in ctx.tester.widgetList<ItemCard>(find.byType(ItemCard)))
      if (card.isFocused) card.item.id,
  ].firstOrNull;

  /// What plays, by its ID.
  String? get playing => ctx.session.player.state.value.item?.id;

  Future<void> tap(Finder what) async {
    await ctx.fingers.tap(ctx.tester.getCenter(what));
    await ctx.settleMessages();
    await ctx.settle();
  }
}

void main() {
  final page = find.byType(PicksPage);
  final sofa = find.byIcon(AppIcons.sofa);

  group('the way there', () {
    for (final (what, others, isOn, isThere) in [
      ('with others and a server that has it', const [_amy], true, true),
      ('with nobody else', const <(String, String?)>[], true, false),
      ('where the server does not have it', const [_amy], false, false),
    ]) {
      testWidgets('is ${isThere ? 'there' : 'not there'} $what', (tester) async {
        final _Home(:ctx) = await _Home.open(tester, others: others, isOn: isOn);
        expect(sofa, isThere ? findsOneWidget : findsNothing);
        await ctx.press([up, left, left, left]);
        await ctx.press([select]);
        expect(find.text('Pick for us'), isThere ? findsOneWidget : findsNothing);
        await ctx.finish();
      });
    }

    testWidgets('is one press from the places of the app, and goes on from there without another', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      expect(fake.rounds, isEmpty, reason: 'nobody has pressed anything yet');
      // Up to the places, and past the search.
      await ctx.press([up, left, left, select]);

      expect(page, findsOneWidget);
      expect((home.chosen.join(' '), home.highlighted), ('Zed Amy', 'f1'));
      expect(home.handful, ['f1', 'f2', 'f3', 'f4', 'f5']);
      await ctx.finish();
    });

    testWidgets('comes and goes with the server and with whoever else is here', (tester) async {
      final _Home(:ctx) = await _Home.open(tester);
      final about = ctx.server.answers['GET /everyfin/api/about'];
      ctx.server.answers['GET /everyfin/api/about'] = 404;
      await ctx.session.plugin.ask();
      await ctx.settle();
      expect(sofa, findsNothing);

      ctx.server.answers['GET /everyfin/api/about'] = about;
      await ctx.session.plugin.ask();
      await ctx.settle();
      expect(sofa, findsOneWidget);
      await ctx.services.accounts.remove(ctx.services.accounts.find('s1/amy')!);
      await ctx.settle();
      expect(sofa, findsNothing);
      await ctx.finish();
    });

    testWidgets('begins where somebody says who is watching', (tester) async {
      final home = await _Home.open(tester, isIn: false);
      final _Home(:ctx) = home;
      expect(find.byType(PeopleScreen), findsOneWidget);
      await ctx.press([down, select]);

      expect((page.evaluate().length, home.chosen.join(' '), home.highlighted), (1, 'Zed Amy', 'f1'));
      await ctx.back();
      expect((page.evaluate().length, find.byType(PeopleScreen).evaluate().length), (0, 0));
      await ctx.finish();
    });

    testWidgets('asks for a PIN there first', (tester) async {
      final home = await _Home.open(tester, isIn: false, others: const [_kim]);
      final _Home(:ctx) = home;
      await ctx.press([left, down, select]);
      expect(find.byType(PinScreen), findsOneWidget);
      await ctx.back();
      expect((page.evaluate().length, ctx.services.picksWish.value), (0, null));

      await ctx.press([select]);
      await ctx.type('1234');
      expect((page.evaluate().length, home.chosen.join(' ')), (1, 'Kim Zed'));
      await ctx.finish();
    });

    testWidgets('is not among what can be done with people', (tester) async {
      final _Home(:ctx) = await _Home.open(tester);
      unawaited(managePeople(tester.element(find.byType(HomeShell))));
      await ctx.settle();
      expect(find.byType(PeopleScreen), findsOneWidget);
      expect(find.text('Pick for us'), findsNothing);
      await ctx.finish();
    });

    testWidgets('is in the sheet of whoever is watching in a hand', (tester) async {
      final home = await _Home.open(tester, phone: _phone);
      await home.tap(find.text('Zed').last);
      await home.tap(find.text('Pick for us'));
      expect(page, findsOneWidget);
      await home.ctx.finish();
    });
  });

  group('who is here', () {
    testWidgets('is ticked with one press each, with more of them than two', (tester) async {
      final home = await _Home.open(tester, others: const [_amy, _tom]);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      expect((home.chosen.join(' '), home.highlighted), ('Zed', 'Amy'));
      expect(find.text('Tick everybody who is here'), findsOneWidget);
      expect(home.handful, isEmpty);

      await ctx.press([select]);
      expect((home.chosen.join(' '), home.handful.length, home.highlighted), ('Zed Amy', 5, 'Amy'));
      await ctx.press([right, select]);
      expect((home.chosen.join(' '), fake.asked.last.people), ('Zed Amy Tom', 'Amy Tom Zed'));
      await ctx.press([select, left, select]);
      expect((home.chosen.join(' '), home.handful.length), ('Zed', 0));
      await ctx.finish();
    });

    testWidgets('is asked for a PIN once, also when they were here the last time', (tester) async {
      final home = await _Home.open(tester, others: const [_amy, _kim], last: '["amy","kim"]');
      final _Home(:ctx) = home;
      await home.openPage();
      expect((home.chosen.join(' '), home.highlighted), ('Zed Amy', 'f1'));
      await ctx.press([up]);
      expect(home.highlighted, 'Kim');
      await ctx.press([select]);
      expect(find.byType(PinScreen), findsOneWidget);
      await ctx.type('1234');
      expect((home.chosen.join(' '), home.highlighted), ('Zed Amy Kim', 'Kim'));

      await ctx.press([select, select]);
      expect(find.byType(PinScreen), findsNothing);
      expect(home.chosen.join(' '), 'Zed Amy Kim');
      await ctx.finish();
    });

    testWidgets('stays away without the PIN', (tester) async {
      final home = await _Home.open(tester, others: const [_kim]);
      final _Home(:ctx) = home;
      await home.openPage();
      await ctx.press([select]);
      await ctx.back();
      expect((home.chosen.join(' '), home.highlighted), ('Zed', 'Kim'));
      await ctx.finish();
    });

    testWidgets('includes whoever is signed in, and says why', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      await ctx.press([up, left, select]);
      expect(home.chosen.join(' '), 'Zed Amy');
      expect(find.text('Zed is signed in here, so it plays in their name'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('is no longer whoever has left this device', (tester) async {
      final home = await _Home.open(tester, others: const [_amy, _tom], last: '["amy","tom"]');
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      await ctx.services.accounts.remove(ctx.services.accounts.find('s1/tom')!);
      await ctx.settle();
      expect((home.chosen.join(' '), fake.asked.last.people), ('Zed Amy', 'Amy Zed'));
      await ctx.finish();
    });
  });

  group('a title', () {
    testWidgets('says what helps to choose, and plays with one press for everybody', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      expect(find.text('Crime, which all of you watch'), findsOneWidget);
      expect(find.textContaining('1h 29m', findRichText: true), findsOneWidget);
      expect(find.textContaining('Two old friends', findRichText: true), findsOneWidget);
      expect(find.text(_counts), findsOneWidget);
      await ctx.press([right]);
      expect(find.text('Harbour Lights'), findsWidgets);
      expect(find.textContaining('1h 30m', findRichText: true), findsOneWidget);

      await ctx.press([select]);
      expect((home.playing, fake.played.single.people), ('f2', 'Amy Zed'));
      expect(find.byType(PlayerScreen), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('that somebody has begun is gone when they come back', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      await ctx.press([select]);
      ctx.server.answers['GET /Items/f1'] = {
        ..._Home.newTitle('f1'),
        'UserData': {'PlaybackPositionTicks': const Duration(minutes: 20).inTicks},
      };
      await home.stop();
      expect((home.handful.first, home.highlighted), ('f2', 'f2'));
      await ctx.finish();
    });

    testWidgets('that somebody has seen or marked on its own page is gone as well', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      ctx.server.answers['GET /Items/f2'] = {
        ..._Home.newTitle('f2'),
        'UserData': {'Played': true},
      };
      unawaited(ctx.session.player.play(BaseItemDto(_Home.newTitle('f2'))));
      await ctx.settle();
      await home.stop();
      expect(home.handful, ['f1', 'f3', 'f4', 'f5', 'f6']);

      ctx.server.answers['GET /Items/f3'] = {
        ..._Home.newTitle('f3'),
        'UserData': {'Played': true},
      };
      ctx.server.answers['POST /UserPlayedItems/f3'] = {'Played': true, 'Key': 'f3'};
      await ctx.session.library.setPlayed('f3', isPlayed: true);
      await ctx.settle();
      expect(home.handful, ['f1', 'f4', 'f5', 'f6', 'f7']);
      await ctx.finish();
    });

    testWidgets('that was the last one leaves everything else where it is', (tester) async {
      final home = await _Home.open(tester, fake: PicksServer(films: 1));
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      final before = tester.getTopLeft(find.byType(PickPeople));
      await ctx.press([select]);
      ctx.server.answers['GET /Items/f1'] = {
        ..._Home.newTitle('f1'),
        'UserData': {'Played': true},
      };
      fake.titles['film'] = [];
      await home.stop();
      expect(ctx.isHighlighted('Series instead'), isTrue);
      expect(tester.getTopLeft(find.byType(PickPeople)), before);
      await ctx.finish();
    });

    testWidgets('that is as new as before stays', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      await ctx.press([right, select]);
      await home.stop();
      expect((home.handful.first, home.highlighted), ('f1', 'f2'));
      await ctx.finish();
    });

    testWidgets('that suits somebody no more makes room', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.unsuited['Amy'] = {'f1'};
      await ctx.press([select]);
      expect(find.text("That one doesn't suit all of you any more"), findsOneWidget);
      expect((home.playing, home.handful.first), (null, 'f2'));
      await ctx.finish();
    });

    testWidgets('of a round that is over leads to others', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.rounds.clear();
      await ctx.press([select]);
      expect(find.text('Those were too long ago. Here are others.'), findsOneWidget);
      expect((home.playing, home.handful.length, fake.rounds.keys.single), (null, 5, 'r2'));
      await ctx.finish();
    });

    testWidgets('says why it does not play', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.fault = const ServerUnreachable('away');
      await ctx.press([select]);
      expect(find.text("Can't reach your server"), findsOneWidget);
      expect(home.playing, isNull);
      await ctx.finish();
    });

    testWidgets('has all that can be done with it behind a longer press', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      await ctx.hold(select);
      expect(ctx.choices, contains('Play'));
      await ctx.choose('Play');
      expect((home.playing, fake.played.single.title), ('f1', 'f1'));
      await ctx.finish();
    });

    for (final phone in const [null, _phone]) {
      testWidgets('plays from there in the version it is offered in ${phone == null ? 'with keys' : 'in a hand'}', (
        tester,
      ) async {
        final fake = PicksServer();
        fake.titles['film'] = [PicksServer.newTitle('f1', start: 'f1-short')];
        final home = await _Home.open(tester, fake: fake, phone: phone);
        final _Home(:ctx) = home;
        await home.openPage();
        if (phone == null) {
          await ctx.hold(select);
          await ctx.choose('Play');
        } else {
          await tester.longPress(find.text('Crime, which all of you watch').first);
          await ctx.settle();
          await home.tap(find.text('Play').last);
        }
        expect((home.playing, fake.played.single.title), ('f1-short', 'f1'));
        await ctx.finish();
      });
    }

    testWidgets('plays from there on another device in the same version', (tester) async {
      final fake = PicksServer();
      fake.titles['film'] = [PicksServer.newTitle('f1', start: 'f1-short')];
      final home = await _Home.open(tester, fake: fake);
      final _Home(:ctx) = home;
      ctx.server.answers.addAll({
        'GET /Sessions': [newDevice()],
        'POST /Sessions/s2/Playing': 204,
      });
      await home.openPage();
      await ctx.hold(select);
      await ctx.choose('Play on another device');
      await ctx.press([down, select]);
      final sent = ctx.server.to('/Sessions/s2/Playing').single.uri.queryParametersAll;
      expect((sent['itemIds']?.first, fake.played.length), ('f1-short', 0));
      const alone = 'This plays on Bedroom, so it counts as watched for Zed alone.';
      expect(find.text(alone, skipOffstage: false), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('does not begin once somebody has left the page', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.heldPlay = Completer();
      await ctx.press([select]);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(page, findsOneWidget, reason: 'it is still on its way out');
      fake.heldPlay!.complete();
      await ctx.settle();
      expect((home.playing, page.evaluate().length), (null, 0));
      await ctx.finish();
    });

    testWidgets('still counts for all of them after a long time on its own page', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      openItem(tester.element(page), BaseItemDto(_Home.newTitle('f2')));
      await ctx.settle();
      expect(find.byType(DetailsScreen), findsOneWidget);
      final before = home.kept;
      await tester.pump(picksKeepInterval * 2);
      expect(home.kept - before, 2);
      await ctx.finish();
    });

    testWidgets('says that it counts for one alone when it was too long after all', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.rounds.clear();
      unawaited(ctx.session.player.play(BaseItemDto(_Home.newTitle('f2'))));
      await ctx.settle();
      expect(home.playing, 'f2');
      expect(find.text('This counts as watched for Zed alone'), findsOneWidget);
      await ctx.finish();
    });
  });

  group('others', () {
    testWidgets('come with one press, as often as somebody wants', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      await ctx.press([down, select]);
      expect(home.handful, ['f6', 'f7', 'f8', 'f9', 'f10']);
      await ctx.press([select]);
      expect(home.handful, ['f11', 'f12']);
      await ctx.press([select]);
      expect(home.handful.first, 'f1');
      expect(find.text('Those were all. These are the first ones again.'), findsOneWidget);
      await ctx.press([up]);
      expect(home.highlighted, 'f1');
      await ctx.finish();
    });

    testWidgets('are only offered where there are any', (tester) async {
      final home = await _Home.open(tester, fake: PicksServer(films: 4));
      await home.openPage();
      expect((home.handful.length, find.text('Others').evaluate().length), (4, 0));
      await home.ctx.finish();
    });

    testWidgets('can be series, or no longer than somebody says', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      await ctx.press([down, right, right, select]);
      await ctx.choose('Up to 1h 30m');
      expect((fake.asked.last.minutes, find.text('Up to 1h 30m').evaluate().length), (90, 1));

      await ctx.press([left, select]);
      expect(home.handful, ['s1', 's2', 's3']);
      expect((fake.asked.last.kind, fake.asked.last.minutes), ('series', null));
      expect(find.textContaining('First episode 1h 29m', findRichText: true), findsOneWidget);
      expect(find.text('Films instead'), findsOneWidget);
      expect(find.textContaining("Once you've seen the first episode"), findsOneWidget);
      await ctx.finish();
    });
  });

  group('it says', () {
    testWidgets('that somebody has little time left, but not who', (tester) async {
      final home = await _Home.open(tester, fake: PicksServer()..left['Amy'] = 48 * 60);
      await home.openPage();
      expect(find.text('One of you has 48 min left today, so nothing here takes longer.'), findsOneWidget);
      await home.ctx.finish();
    });

    testWidgets('that somebody has none left', (tester) async {
      final home = await _Home.open(tester, fake: PicksServer(films: 0)..left['Amy'] = 0);
      await home.openPage();
      expect(find.text('One of you has no time left today.'), findsOneWidget);
      expect(find.text('There is nothing to choose from today'), findsOneWidget);
      expect(find.text(_counts), findsNothing);
      await home.ctx.finish();
    });

    testWidgets('that nothing is short enough for whoever has little time left', (tester) async {
      final home = await _Home.open(tester, fake: PicksServer(films: 0)..left['Amy'] = 20 * 60);
      await home.openPage();
      expect(find.text('Nothing that short suits all of you'), findsOneWidget);
      await home.ctx.finish();
    });

    testWidgets('that nothing suits them, and that a shorter one does not', (tester) async {
      final home = await _Home.open(tester, fake: PicksServer(films: 0));
      final _Home(:ctx) = home;
      await home.openPage();
      expect(find.text('There is nothing that all of you may see and nobody has seen yet'), findsOneWidget);
      // The highlight is still somewhere.
      expect(ctx.isHighlighted('Series instead'), isTrue);
      await ctx.press([right, select]);
      await ctx.choose('Up to 1h');
      expect(find.text('Nothing that short suits all of you'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('when the server is away, and tries again', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      fake.fault = const ServerUnreachable('away');
      await home.openPage();
      expect(find.text("Can't reach your server"), findsOneWidget);
      fake.fault = null;
      await ctx.press([select]);
      expect((home.handful.length, home.highlighted), (5, 'f1'));
      await ctx.finish();
    });

    testWidgets('nothing more once the server has it no more', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx, :fake) = home;
      ctx.server.answers['GET /everyfin/api/about'] = 404;
      fake.fault = 404;
      await home.openPage();
      expect(page, findsNothing);
      await ctx.finish();
    });

    testWidgets('that nobody has it noted while nothing is', (tester) async {
      final home = await _Home.open(tester);
      final _Home(:ctx) = home;
      await home.openPage();
      ctx.session.player.isUnnoted.value = true;
      await ctx.settle();
      expect(find.text("It counts as watched for nobody, because “Don't note what I watch” is on."), findsOneWidget);
      await ctx.finish();
    });
  });

  group('in a hand', () {
    testWidgets('two fingers pull one pick into place', (tester) async {
      final home = await _Home.open(tester, phone: _phone);
      await home.openPage();
      final deck = find.byType(PageView);
      final pages = tester.widget<PageView>(deck).controller!;
      final pad = TestPad(home.ctx, tester.getCenter(deck));
      await pad.start();
      await pad.move(0, 1);
      await pad.move(12, 1, times: 12);
      expect(pages.offset, 144);
      await pad.lift();
      await home.ctx.settle();
      expect(pages.page, 1);
      await home.ctx.finish();
    });

    testWidgets('one title after the other is pulled past', (tester) async {
      final home = await _Home.open(tester, phone: _phone);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      expect(home.chosen.join(' '), 'Zed Amy');
      await home.pull(6);
      expect(find.text('Paper Boats').hitTestable(), findsWidgets);
      expect([for (final question in fake.asked) question.from], [0, 10]);

      await home.tap(find.text('Play').hitTestable().first);
      expect((home.playing, fake.played.single.title), ('f7', 'f7'));
      await ctx.finish();
    });

    testWidgets('more about it is behind the card', (tester) async {
      final home = await _Home.open(tester, phone: _phone);
      await home.openPage();
      await home.tap(find.text('Crime, which all of you watch').first);
      expect(find.byType(DetailsScreen), findsOneWidget);
      await home.ctx.finish();
    });

    testWidgets('other people have others from the first one on', (tester) async {
      final home = await _Home.open(tester, phone: _phone, others: const [_amy, _tom], last: '["amy"]');
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      await home.pull(1);
      fake.unsuited['Tom'] = {'f1'};
      await home.tap(find.text('Tom'));
      final first = tester.getTopLeft(find.text('Harbour Lights').last).dx;
      expect(first, lessThan(60));
      await ctx.finish();
    });

    testWidgets('more of them can be tried again behind the last one', (tester) async {
      final home = await _Home.open(tester, phone: _phone);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.fault = const ServerUnreachable('away');
      await home.pull(10);
      expect(find.byType(Spinner), findsNothing);
      expect(find.text("Can't reach your server"), findsOneWidget);
      await ctx.shoot('phone-no-more');

      fake.fault = null;
      await home.tap(find.text('Try again'));
      expect(find.text('Two for the Ferry').hitTestable(), findsWidgets);
      expect(find.text("Can't reach your server"), findsNothing);
      await ctx.finish();
    });

    for (final (what, size, pulls) in const [('a phone', _phone, 10), ('a tablet', _tablet, 8)]) {
      testWidgets('others come behind the last one on $what when the server has forgotten the round', (tester) async {
        final home = await _Home.open(tester, phone: size);
        final _Home(:ctx, :fake) = home;
        await home.openPage();
        fake.rounds.clear();
        await home.pull(pulls);
        expect(fake.rounds.keys.single, 'r2');
        expect(find.text('The Long Way Round').hitTestable(), findsWidgets);
        await home.tap(find.text('Play').hitTestable().first);
        expect((home.playing, fake.played.single.round), ('f1', 'r2'));
        await ctx.finish();
      });
    }

    testWidgets('more of them can be tried again on a tablet, which shows several at once', (tester) async {
      final home = await _Home.open(tester, phone: _tablet);
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.fault = const ServerUnreachable('away');
      await home.pull(10);
      expect(find.byType(Spinner), findsNothing);
      await ctx.shoot('tablet-no-more');
      fake
        ..fault = null
        ..rounds.clear();
      await home.tap(find.text('Try again'));
      expect(fake.rounds.keys.single, 'r2');
      expect(find.text('The Long Way Round').hitTestable(), findsWidgets);
      await ctx.finish();
    });

    testWidgets('more of them can be tried again with keys', (tester) async {
      final home = await _Home.open(tester, window: const Size(420, 800));
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      fake.fault = const ServerUnreachable('away');
      await ctx.press([for (var pressed = 0; pressed < 10; pressed++) right]);
      expect(find.text('Try again'), findsOneWidget);
      await ctx.shoot('window-no-more');
      fake.fault = null;
      await ctx.press([select]);
      expect(home.playing, isNull);
      await ctx.press([select]);
      expect(home.playing, 'f11');
      await ctx.finish();
    });

    testWidgets('a small window has the same for keys', (tester) async {
      final home = await _Home.open(tester, window: const Size(420, 800));
      final _Home(:ctx, :fake) = home;
      await home.openPage();
      await ctx.press([right, right, select]);
      expect((home.playing, fake.played.single.title), ('f3', 'f3'));
      await ctx.finish();
    });
  });

  group('all of it fits', () {
    const limited = 2 * 60 * 60;
    for (final (what, phone, window, textScale) in const [
      ('on a small phone', Size(320, 568), null, 1.0),
      ('on a small phone with large texts', Size(360, 640), null, 2.0),
      ('on a phone that lies', Size(844, 390), null, 1.0),
      ('on a small phone that lies with large texts', Size(640, 360), null, 1.6),
      ('on a tablet', Size(1180, 820), null, 1.0),
      ('in a window', null, Size(900, 700), 1.0),
      ('in a low window', null, Size(1000, 420), 1.0),
      ('in the smallest window', null, Size(320, 320), 1.0),
    ]) {
      testWidgets(what, (tester) async {
        final home = await _Home.open(
          tester,
          others: const [_amy, _kim, _tom, ('Bartholomew', null), ('Eve', null), ('Ida', null)],
          last: '["amy"]',
          fake: PicksServer()..left['Amy'] = limited,
          phone: phone,
          window: window,
          textScale: textScale,
        );
        await home.openPage();
        await home.ctx.shoot(what.replaceAll(' ', '-'));
        expect(find.text('The Long Way Round'), findsWidgets);
        if (phone != null) {
          expectTargets(tester);
          // Everybody from the first one on.
          expect(find.text('Zed').hitTestable(), findsOneWidget);
        }
        await home.ctx.finish();
      });
    }

    for (final (what, size, textScale) in const [
      ('on a small phone with large texts', Size(360, 640), 2.0),
      ('on a small phone that lies with large texts', Size(640, 360), 1.6),
    ]) {
      testWidgets('$what when no more of them come', (tester) async {
        final home = await _Home.open(tester, phone: size, textScale: textScale);
        await home.openPage();
        home.fake.fault = const ServerUnreachable('away');
        // Such a page is longer than the screen.
        await tester.drag(find.byType(PickPeople), const Offset(0, -400));
        await home.pull(10);
        await home.ctx.shoot('no-more-${what.replaceAll(' ', '-')}');
        expect(find.text("Can't reach your server"), findsOneWidget);
        expect(find.text('Try again').hitTestable(), findsOneWidget);
        await home.ctx.finish();
      });
    }
  });

  testWidgets('pictures for looking', (tester) async {
    final home = await _Home.open(tester, others: const [_amy, _kim, _tom]);
    final _Home(:ctx) = home;
    await ctx.shoot('tv-home');
    await home.openPage();
    await ctx.shoot('tv-alone');
    await ctx.press([select, down, right]);
    await ctx.shoot('tv-picks');
    await ctx.finish();
  });
}
