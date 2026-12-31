import 'dart:async';
import 'dart:convert';

import 'package:client/components/artwork_image.dart';
import 'package:client/components/option_menu.dart';
import 'package:client/components/places_bar.dart';
import 'package:client/components/stored_picture.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/home_view.dart';
import 'package:client/screens/requests/discover_view.dart';
import 'package:client/screens/requests/request_list_screen.dart';
import 'package:client/screens/settings/requests_page.dart';
import 'package:client/screens/settings/server_page.dart';
import 'package:client/screens/settings/settings_page.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'seerr_server.dart';
import 'settings_in_hand.dart';

const _about = 'GET /everyfin/api/about';
const _me = 'GET $throughServer/api/v1/auth/me';
const _where = "You'll find Discover beside Home and requests in Search.";
const _noAccount = "You don't have an account for requests yet. Whoever runs your server can add you";
const _unknown = ApiResponse(403, {'state': 'unknown_there'});
const _away = ApiResponse(424, {'state': 'unreachable'});

extension on TestContext {
  /// What the page says above its lines.
  String? get text => tester.widget<SettingsPage>(find.byType(SettingsPage)).text;

  List<String> get lines => [
    for (final option in tester.widget<OptionList<int>>(find.byType(OptionList<int>).last).options)
      [option.label, if (option.isOn case final bool isOn) isOn ? 'On' : 'Off', ?option.detail].join(': '),
  ];

  Future<void> open() async {
    openRequestsPage(tester.element(find.byType(HomeShell)));
    await settle();
  }

  Future<void> openTab() async {
    session.places.add(Place.discover);
    await settle();
  }

  Future<void> touch(Finder what) async {
    await fingers.tap(tester.getCenter(what));
    await settleMessages();
    await settle();
  }

  /// The server says something else about requests from now on.
  Future<void> hear(Object? says) async {
    server.answers[_about] = says;
    await session.plugin.ask();
    await settle();
  }
}

void main() {
  testWidgets('a new person on a server that does it finds Discover, and connects nothing', (tester) async {
    final ctx = TestContext(tester, newServerAnswers());
    await ctx.start();
    expect(find.text('Discover'), findsOneWidget);

    await ctx.openTab();
    expect(find.byType(DiscoverView), findsOneWidget);
    expect(find.text('Nothing here yet. Search for a film or series to request it.'), findsOneWidget);
    await ctx.open();

    expect(ctx.text, 'Set up by your server.\n$_where');
    expect(ctx.lines, [
      'Discover and requests: On',
      'Open Discover',
      'Your requests',
      'Tell me when a request arrives: On',
    ]);
    expect(ctx.askedSeerr, isEmpty);
    expect(ctx.server.requests.where((request) => request.uri.port == seerrPort), isEmpty);
    await ctx.shoot('requests-by-server');
    await ctx.finish();
  });

  testWidgets('who does not want it turns it off, and on again', (tester) async {
    final ctx = TestContext(tester, newServerAnswers());
    await ctx.tellRequests();
    await ctx.start();
    await ctx.open();
    expect(ctx.isHighlighted('Discover and requests'), isTrue);

    await ctx.press([select]);

    expect(ctx.text, "Set up by your server. Turn it on to ask for films and series it doesn't have.");
    expect(ctx.lines, ['Discover and requests: Off']);
    expect(ctx.session.seerr.state.value, SeerrState.off);
    await ctx.back();
    expect(find.text('Discover'), findsNothing);
    await ctx.openSettings('Requests');
    expect(ctx.isHighlighted('Discover and requests'), isTrue);

    await ctx.press([select]);

    expect(ctx.lines.first, 'Discover and requests: On');
    expect(ctx.isHighlighted('Discover and requests'), isTrue);
    await ctx.back();
    expect(find.text('Discover'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('who is connected already hears nothing of it', (tester) async {
    final ctx = TestContext(tester, {...newSeerrAnswers(), ...newServerAnswers()});
    await ctx.connectSeerr();
    await ctx.start();

    expect(ctx.session.seerr.isUpToServer.value, isTrue);
    expect(ctx.askedSeerr.last, 'POST /auth/logout');
    expect(ctx.platform.store.read('s1/u1/requests'), isNull);
    expect(ctx.services.toasts.shown.value, isEmpty);
    expect(find.text('Discover'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the page follows when the server takes over', (tester) async {
    final ctx = TestContext(tester, {...newSeerrAnswers(), ...newServerAnswers(), _about: 404});
    await ctx.connectSeerr();
    await ctx.start();
    await ctx.open();
    expect(ctx.text, startsWith('Connected as Zed'));

    await ctx.hear(sayRequests());

    expect(ctx.text, startsWith('Set up by your server.'));
    await ctx.finish();
  });

  group('who is about to connect when the server takes over', () {
    const signIn = 'POST /api/v1/auth/jellyfin';
    const authenticate = '$signIn/quickconnect/authenticate';

    Future<TestContext> open(WidgetTester tester, Map<String, Object?> answers) async {
      final ctx = TestContext(tester, {...newSeerrAnswers(), ...newServerAnswers(), _about: 404, ...answers});
      await ctx.start();
      await ctx.open();
      await ctx.press([select]);
      return ctx;
    }

    testWidgets('has nothing to enter any more', (tester) async {
      final ctx = await open(tester, {'GET /QuickConnect/Enabled': false});
      expect(find.text('Password for Zed'), findsOneWidget);

      await ctx.hear(sayRequests());

      expect(find.text('Password for Zed'), findsNothing);
      expect(ctx.text, startsWith('Set up by your server.'));
      expect(ctx.askedSeerr, isNot(contains('POST /auth/jellyfin')));
      await ctx.finish();
    });

    testWidgets('hears nothing of what was on its way', (tester) async {
      final answer = Completer<Object?>();
      final ctx = await open(tester, {authenticate: answer});
      expect(find.text('Connecting'), findsOneWidget);

      await ctx.hear(sayRequests());
      answer.complete(newSeerrPerson());
      await ctx.settle();

      expect(ctx.text, startsWith('Set up by your server.'));
      expect(ctx.services.toasts.shown.value, isEmpty);
      await ctx.finish();
    });

    testWidgets('reads why when it is not for them', (tester) async {
      final ctx = await open(tester, {'GET /QuickConnect/Enabled': false});

      await ctx.hear(sayRequests(isOn: false, state: 'not_for_you'));

      expect(find.text('Password for Zed'), findsNothing);
      expect(find.text('Not for your account'), findsOneWidget);
      expect(ctx.rows, isEmpty);
      await ctx.finish();
    });
  });

  testWidgets('what somebody looks at stays when the server takes over', (tester) async {
    final ctx = TestContext(tester, {
      ...newSeerrAnswers(),
      ...newServerAnswers(),
      _about: 404,
      'GET /api/v1/user/1/requests': const {'results': <Object?>[]},
    });
    await ctx.connectSeerr();
    await ctx.start();
    await ctx.open();
    await ctx.choose('Your requests');
    expect(find.byType(RequestListScreen), findsOneWidget);

    await ctx.hear(sayRequests());

    expect(find.byType(RequestListScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Discover in the bar of a phone closes for whoever is left out', (tester) async {
    final ctx = TestContext(tester, {
      ...newServerAnswers(),
      'GET /UserViews': newPage([
        for (final (id, name) in [('films', 'Films'), ('series', 'Series')])
          {'Id': id, 'Name': name, 'Type': 'CollectionFolder', 'CollectionType': 'movies'},
      ]),
    });
    await ctx.tellRequests();
    await ctx.start(phone: phoneSize, edges: phoneEdges);
    final places = tester.widget<PlacesBar>(find.byType(PlacesBar)).places;
    expect(places.map((place) => place.label), ['Home', 'Discover', 'Libraries', 'Search', 'Zed']);
    await ctx.touch(find.text('Discover'));
    expect(find.byType(DiscoverView), findsOneWidget);

    // Whoever Seerr does not know has it said there.
    ctx.server.answers[_me] = _unknown;
    await expectLater(ctx.session.seerr.refreshPerson(), throwsA(isA<SeerrRefused>()));
    await ctx.settle();
    expect(ctx.session.seerr.state.value, SeerrState.noAccount);
    expect(find.byType(DiscoverView), findsOneWidget);

    await ctx.hear(sayRequests(isOn: false, state: 'not_for_you'));

    expect(find.byType(DiscoverView), findsNothing);
    expect(find.byType(HomeView), findsOneWidget);
    await ctx.finish();
  });

  group('every state of the server has its words:', () {
    testWidgets('away', (tester) async {
      final ctx = TestContext(tester, {...newServerAnswers(), _me: _away});
      await ctx.tellRequests();
      await ctx.start();
      await ctx.openTab();
      expect(find.text("Can't reach the service for requests"), findsOneWidget);
      await ctx.shoot('requests-away');

      await ctx.open();
      expect(ctx.text, "Set up by your server.\nCan't reach the service for requests.");
      expect(ctx.lines, ['Discover and requests: On', 'Try again']);

      ctx.server.answers.addAll(newServerAnswers());
      await ctx.choose('Try again');
      expect(ctx.lines, contains('Open Discover'));
      await ctx.finish();
    });

    testWidgets('unknown there', (tester) async {
      final ctx = TestContext(tester, {...newServerAnswers(), _me: _unknown});
      await ctx.tellRequests();
      await ctx.start();
      expect(ctx.session.seerr.state.value, SeerrState.noAccount);

      await ctx.openTab();
      expect(find.text(_noAccount), findsOneWidget);
      await ctx.shoot('requests-unknown');
      await ctx.open();
      expect(ctx.text, 'Set up by your server.\n$_noAccount.');
      expect(ctx.lines, ['Discover and requests: On', 'Try again']);
      await ctx.back();

      ctx.server.answers.addAll(newServerAnswers());
      await ctx.press([down, select]);
      expect(find.text(_noAccount), findsNothing);
      expect(find.text('Nothing here yet. Search for a film or series to request it.'), findsOneWidget);
      await ctx.finish();
    });

    for (final (who, policy, title, detail) in [
      (
        'not for you',
        const <String, Object?>{},
        'Not for your account',
        "Whoever runs your server decides who can ask for films and series it doesn't have.",
      ),
      (
        'not for a child',
        const {'MaxParentalRating': 9},
        'Not for people with an age limit',
        'It lists every film and series there is, for any age, and knows nothing of the limit your account has.',
      ),
    ]) {
      testWidgets(who, (tester) async {
        final says = sayRequests(isOn: false, state: 'not_for_you');
        final ctx = TestContext(tester, newServerAnswers(says: says, policy: policy));
        await ctx.tellRequests(says);
        await ctx.start();
        expect(find.text('Discover'), findsNothing);
        await ctx.openSettings('Requests');

        expect(find.text(title), findsOneWidget);
        expect(find.text(detail), findsOneWidget);
        expect(ctx.lines, isEmpty);
        await ctx.finish();
      });
    }

    for (final (isAdministrator, text) in [
      (false, ''),
      (true, '\nIn the Dashboard, under Everyfin, you can connect it once for everybody.'),
    ]) {
      testWidgets('off, for ${isAdministrator ? 'an administrator' : 'everybody else'}', (tester) async {
        final says = sayRequests(isOn: false, state: 'off');
        final ctx = TestContext(tester, {
          ...newSeerrAnswers(policy: {'IsAdministrator': isAdministrator}),
          _about: says,
        });
        await ctx.start();
        await ctx.open();

        expect(
          ctx.text,
          "Ask whoever runs your server for films and series it doesn't have. "
          'This needs Seerr, which they set up.$text',
        );
        expect(ctx.lines.first, 'Seerr: server:5055');
        await ctx.finish();
      });
    }

    testWidgets('no longer there', (tester) async {
      final ctx = TestContext(tester, newServerAnswers());
      await ctx.tellRequests();
      await ctx.start();
      await ctx.openTab();
      await ctx.open();

      await ctx.hear(404);

      // The same as for somebody new without the plugin.
      expect(ctx.text, startsWith('Ask whoever runs your server'));
      expect(ctx.lines.last, startsWith('Enter an address'));
      await ctx.back();
      expect(find.text('Discover'), findsNothing);
      await ctx.finish();
    });
  });

  group('a page that the server hands out', () {
    Future<TestContext> open(WidgetTester tester, Map<String, Object?> says) async {
      final ctx = TestContext(tester, newServerAnswers(says: says));
      ctx.platform.page = FakeBrowserPage(
        server: ServerInfo(id: 's1', name: 'Home', version: '12.4.0', baseUrl: Uri.parse('http://server')),
      );
      ctx.platform.wayOut = Observable(false);
      await ctx.tellRequests(says);
      await ctx.start(window: const Size(1280, 720));
      return ctx;
    }

    testWidgets('has it where the server does', (tester) async {
      final ctx = await open(tester, sayRequests());

      expect(find.text('Discover'), findsWidgets);
      ctx.session.places.add(Place.settings);
      await ctx.settle();
      await ctx.choose('Requests');
      expect(ctx.text, startsWith('Set up by your server.'));
      expect(ctx.server.requests.where((request) => request.uri.host != 'server'), isEmpty);
      await ctx.finish();
    });

    testWidgets('says nothing of it where nobody can connect it', (tester) async {
      final ctx = await open(tester, sayRequests(isOn: false, state: 'off'));
      ctx.session.places.add(Place.settings);
      await ctx.settle();
      expect(find.text('Requests'), findsNothing);

      await ctx.hear(sayRequests());

      expect(find.text('Requests'), findsOneWidget);
      await ctx.finish();
    });

    for (final (what, says) in [
      ('is turned off', sayRequests(isOn: false, state: 'off')),
      ('goes with the plugin', 404),
    ]) {
      testWidgets('closes the settings of it when it $what, and looks for nothing by itself', (tester) async {
        final ctx = await open(tester, sayRequests());
        ctx.session.places.add(Place.settings);
        await ctx.settle();
        await ctx.choose('Requests');
        expect(find.byType(RequestsPage), findsOneWidget);

        await ctx.hear(says);

        expect(find.byType(RequestsPage), findsNothing);
        expect(ctx.lines.where((row) => row.startsWith('Requests')), isEmpty);
        expect(ctx.isHighlighted('Server'), isTrue, reason: 'back on the list, at what took its place');
        expect(find.byType(ServerPage), findsOneWidget);
        expect(ctx.server.requests.where((request) => request.uri.port == seerrPort), isEmpty);
        await ctx.finish();
      });
    }
  });

  testWidgets('pictures come from the server, with a sign-in', (tester) async {
    final ctx = TestContext(tester, newServerAnswers());
    await ctx.tellRequests();
    await ctx.start();
    final context = tester.element(find.byType(HomeShell));
    StoredPicture pictureOf(String itemId) =>
        artworkProvider(context, Artwork(itemId: itemId, type: ImageType.primary, tag: 'a.jpg'), 200) as StoredPicture;

    final (outside, ours) = (pictureOf('tmdb-film-603'), pictureOf('m1'));

    expect('${outside.uri}', 'http://server$throughServer/picture/w342/a.jpg');
    // They move with the server, as its own do.
    expect((outside.isOutside, ours.isOutside), (false, false));
    expect(outside.authorization, contains('Token="t1"'));
    expect(ours.authorization, isNull);
    expect('$outside', isNot(contains('t1')));
    await ctx.finish();
  });

  testWidgets('a phone has the switch and the words as well', (tester) async {
    final ctx = TestContext(tester, newServerAnswers());
    await ctx.tellRequests();
    await ctx.start(phone: phoneSize, edges: phoneEdges);
    ctx.session.places.add(Place.settings);
    await ctx.settle();
    await ctx.shoot('requests-row-phone');

    await ctx.tapRow('Requests');
    await ctx.shoot('requests-by-server-phone');
    expect(ctx.text, startsWith('Set up by your server.'));
    await ctx.tapRow('Discover and requests');

    expect(ctx.lines, ['Discover and requests: Off']);
    await ctx.shoot('requests-off-phone');
    expect(jsonDecode(ctx.platform.store.read('s1/u1/requests')!), {'isOff': true});
    await ctx.finish();
  });
}
