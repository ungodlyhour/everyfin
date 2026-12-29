import 'dart:async';

import 'package:client/components/button_row.dart';
import 'package:client/components/item_card.dart';
import 'package:client/components/item_heading.dart';
import 'package:client/components/spinner.dart';
import 'package:client/icons.dart';
import 'package:client/screens/home_view.dart';
import 'package:client/screens/requests/discover_view.dart';
import 'package:client/screens/requests/outside_list.dart';
import 'package:client/screens/requests/request_list_screen.dart';
import 'package:client/screens/requests/outside_screen.dart';
import 'package:client/screens/settings/requests_page.dart';
import 'package:client/theme.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'discover_server.dart';
import 'fingers.dart';
import 'harness.dart';
import 'home_view_test.dart' show highlighted, titles;
import 'outside_server.dart' show halfThere, withTags;
import 'seerr_server.dart';

const _rows = 'GET /api/v1/settings/discover';

extension on TestContext {
  /// What is in the bar behind the menus, with the number that waits.
  List<String> get tabs => [
    for (final RowAction(:label, :count) in tester.widget<ButtonRow>(find.byType(ButtonRow).last).actions)
      count > 0 ? '$label $count' : label,
  ].skip(1).toList();

  /// Someone is there, so the screensaver is not.
  Future<void> stay(Duration time) async {
    for (var i = 0; i < 4; i++) {
      await press([down]);
      await settle(time ~/ 4);
    }
  }
}

void main() {
  testWidgets('Waiting goes when access is lost while the next row is still loading', (tester) async {
    final held = Completer<Object?>();
    final server = DiscoverServer([Wish(1)], rows: const [6]);
    const genres = 'GET /api/v1/genres/movie';
    final ctx = await openDiscover(tester, server, answers: {genres: held});
    expect(titles(tester).first, 'Waiting for approval');
    expect(find.text('Ann 2'), findsOneWidget);
    ctx.server.answers['GET /api/v1/auth/me'] = newSeerrPerson(permissions: 32);
    await ctx.session.seerr.refreshPerson();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(titles(tester), isNot(contains('Waiting for approval')));
    expect(find.text('Wish 1'), findsNothing);
    held.complete(server.answers[genres]);
    await ctx.settle();
    expect(titles(tester), contains('Film genres'));
    await ctx.finish();
  });

  group('the tab', () {
    testWidgets('is not there without the service', (tester) async {
      final ctx = TestContext(tester, DiscoverServer([Wish(1)]).answers);

      await ctx.start();

      expect(ctx.tabs, ['Search', 'Home', 'Films', 'Favourites', 'Settings']);
      expect(ctx.askedSeerr, isEmpty);
      await ctx.finish();
    });

    testWidgets('comes after Home when they connect, and says how much waits', (tester) async {
      final ctx = TestContext(tester, DiscoverServer([Wish(1), Wish(2)]).answers);
      await ctx.start();

      await ctx.session.seerr.connect(Uri.parse(seerrAddress));
      await ctx.settle();

      expect(ctx.tabs, ['Search', 'Home', 'Discover 2', 'Films', 'Favourites', 'Settings']);
      await ctx.finish();
    });

    testWidgets('says nothing of what waits to someone who does not decide', (tester) async {
      final ctx = await startWith(tester, DiscoverServer([Wish(1)], permissions: 32));

      expect(ctx.tabs, contains('Discover'));
      expect(ctx.askedSeerr, isNot(contains('GET /request/count')));
      await ctx.finish();
    });

    testWidgets('asks again after a while, but not behind another page', (tester) async {
      final server = DiscoverServer([Wish(1)]);
      final ctx = await startWith(tester, server);
      server.wishes.single.status = 2;
      openRequestsPage(tester.element(find.byType(HomeView)));
      await ctx.settle();
      final asked = ctx.askedSeerr.length;

      await ctx.stay(waitingLife);
      expect(ctx.askedSeerr, hasLength(asked));
      await ctx.back();
      await ctx.stay(waitingLife);

      expect(ctx.tabs, contains('Discover'));
      await ctx.finish();
    });

    testWidgets('leaves the highlight in the bar where it is when the number changes', (tester) async {
      final server = DiscoverServer([Wish(1), Wish(2)]);
      final ctx = await openDiscover(tester, server);
      await ctx.press([up, right, right]);

      server.wishes.first.status = 2;
      await ctx.session.requests.countWaiting();
      await ctx.settle();
      await ctx.press([left]);

      expect(ctx.tabs, contains('Discover 1'));
      expect(ctx.isHighlighted('Films'), isTrue);
      await ctx.finish();
    });

    testWidgets('goes with an age limit, and home takes its place', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));
      expect(find.byType(DiscoverView), findsOneWidget);

      ctx.limit();
      await ctx.settle();

      expect(ctx.tabs, ['Search', 'Home', 'Films', 'Favourites', 'Settings']);
      expect(find.byType(DiscoverView), findsNothing);
      expect(highlighted(tester), 'Film 1');
      await ctx.finish();
    });

    testWidgets('opens from the page for connecting', (tester) async {
      final ctx = await startWith(tester, DiscoverServer(const []));
      openRequestsPage(tester.element(find.byType(HomeView)));
      await ctx.settle();
      expect(ctx.isHighlighted('Open Discover'), isTrue);

      await ctx.press([select]);

      expect(find.byType(RequestsPage), findsNothing);
      expect(highlighted(tester), 'Outside 500');
      await ctx.finish();
    });

    testWidgets('that is not there cannot be opened', (tester) async {
      final ctx = TestContext(tester, defaultAnswers);
      await ctx.start();

      ctx.session.places.add(Place.discover);
      await ctx.settle();

      expect(find.byType(HomeView), findsOneWidget);
      expect(tester.takeException(), isNull);
      await ctx.finish();
    });
  });

  group('the page', () {
    testWidgets('has what waits first, what they asked for, and the rows of the server', (tester) async {
      final ctx = await openDiscover(
        tester,
        DiscoverServer([
          Wish(1),
          Wish(2, askerId: 3, seasons: [1, 2]),
          Wish(3, askerId: 1, status: 5),
          Wish(4, askerId: 1, status: 3),
          Wish(5, askerId: 1, status: 2, is4k: true),
        ]),
      );

      expect(titles(tester).take(2), ['Waiting for approval', 'Your requests']);
      expect(highlighted(tester), 'Wish 1');
      expect(find.text('Ann 2'), findsOneWidget);
      expect(find.text('Ann 3 · 20 episodes'), findsOneWidget);
      expect(find.text('Arrived · 2010'), findsOneWidget);
      expect(find.text('Declined · 2010'), findsOneWidget);
      expect(find.text('Approved · In 4K'), findsOneWidget);
      await ctx.shoot('discover');

      await ctx.press([down, down]);
      expect(titles(tester), ['Trending', 'Film genres']);
      await ctx.press([down]);
      expect(ctx.isHighlighted('Action'), isTrue);
      await ctx.press([select]);
      expect(find.byType(OutsideListScreen), findsOneWidget);
      expect(highlighted(tester), 'Outside 900');
      await ctx.finish();
    });

    testWidgets('has the sign for what was asked for, and not for the rest of the title', (tester) async {
      final ctx = await openDiscover(
        tester,
        DiscoverServer([Wish(1, askerId: 1, is4k: true, ordinaryStatus: 5)], permissions: 32, rows: const []),
      );

      expect(find.text('Requested · In 4K'), findsOneWidget);
      expect(find.byIcon(AppIcons.schedule), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('In your library')), findsNothing);
      await ctx.finish();
    });

    testWidgets('says of what they asked for whether it is shared with them, once that is known', (tester) async {
      final held = Completer<Object?>();
      final ctx = await openDiscover(
        tester,
        DiscoverServer([
          Wish(3, askerId: 1, status: 5, serverId: 'kept'),
          Wish(4, askerId: 1, status: 5, serverId: 'seen'),
        ]),
        answers: {
          ...newSeerrAnswers(policy: withTags),
          'GET /Items': (ApiRequest request) =>
              request.uri.queryParameters.containsKey('ids') ? held.future : newPage(const []),
        },
      );
      expect(find.text('Arrived · 2010'), findsNWidgets(2));
      expect(find.byIcon(AppIcons.lock), findsNothing);

      held.complete(
        newPage([
          {'Id': 'seen'},
        ]),
      );
      await ctx.settle();

      expect(find.text('Arrived · 2010'), findsOneWidget);
      expect(find.text('Not shared with you'), findsOneWidget);
      expect(find.byIcon(AppIcons.lock), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('the row follows an approval, a long search and then a download', (tester) async {
      final wish = Wish(1, askerId: 1);
      final ctx = await openDiscover(tester, DiscoverServer([wish], permissions: 32));
      int asked() => ctx.server.to('/api/v1/user/1/requests').length;
      final before = asked();
      wish.status = 2;
      await ctx.settle(const Duration(seconds: 15));
      expect(asked(), before);
      await ctx.settle(const Duration(seconds: 15));
      expect(asked(), before + 1);
      wish.downloads = [halfThere];
      await ctx.settle(const Duration(seconds: 45));
      expect(asked(), before + 1);
      await ctx.settle(const Duration(seconds: 15));
      expect(find.text('in about 8 minutes'), findsOneWidget);
      await ctx.settle(const Duration(seconds: 15));
      expect(asked(), before + 3);
      await ctx.finish();
    });

    testWidgets('follows what is on its way for them, and about when it ends', (tester) async {
      final wish = Wish(1, askerId: 1, status: 2, downloads: [halfThere]);
      final ctx = await openDiscover(tester, DiscoverServer([wish], permissions: 32, rows: const [4]));
      expect(find.text('in about 8 minutes'), findsOneWidget);
      expect(tester.widget<ProgressLine>(find.byType(ProgressLine)).progress, 0.4);
      expect(find.bySemanticsLabel(RegExp('On its way · 40%')), findsWidgets);
      await ctx.shoot('discover-loading');

      wish.downloads = [
        {...halfThere, 'sizeLeft': 30, 'status': 'paused'},
      ];
      await ctx.settle(titleRefresh);

      expect(find.text('Paused · 70%'), findsOneWidget);
      expect(tester.widget<ProgressLine>(find.byType(ProgressLine)).progress, 0.7);
      await ctx.finish();
    });

    testWidgets('says of a request for the version in 4K whether that is shared with them', (tester) async {
      final ctx = await openDiscover(
        tester,
        DiscoverServer([Wish(3, askerId: 1, status: 5, is4k: true, ordinaryStatus: 5, serverId: 'kept')]),
        answers: newSeerrAnswers(policy: withTags),
      );

      expect(find.text('Not shared with you'), findsOneWidget);
      expect(find.byIcon(AppIcons.lock), findsOneWidget);
      expect(find.byIcon(AppIcons.play), findsNothing);
      await ctx.finish();
    });

    testWidgets('describes a title of the next row when the first one has failed', (tester) async {
      final ctx = await openDiscover(
        tester,
        DiscoverServer(const []),
        answers: {'GET /api/v1/discover/trending': const RequestRejected(500, '')},
      );

      expect(tester.widget<ItemHeading>(find.byType(ItemHeading)).item.name, startsWith('Outside '));
      await ctx.finish();
    });

    testWidgets('describes the first title before the remote gets there', (tester) async {
      final ctx = await startWith(tester, DiscoverServer([Wish(1)]));

      // Resting on the tab opens it.
      await ctx.press([up, right]);

      expect(ctx.isHighlighted('Discover'), isTrue);
      expect(tester.widget<ItemHeading>(find.byType(ItemHeading)).item.name, 'Wish 1');
      await ctx.finish();
    });

    testWidgets('goes on describing the last title while the remote is on genres, and lights up what they are', (
      tester,
    ) async {
      Color? colourOf(String title) => tester.widget<Text>(find.text(title)).style?.color;
      final ctx = await openDiscover(tester, DiscoverServer(const []));
      expect(colourOf('Film genres'), Palette.textMuted);

      await ctx.press([down]);
      expect(ctx.isHighlighted('Action'), isTrue);
      expect(tester.widget<ItemHeading>(find.byType(ItemHeading)).item.name, 'Outside 500');
      expect(colourOf('Film genres'), Palette.text);

      await ctx.press([up]);
      expect(tester.widget<ItemHeading>(find.byType(ItemHeading)).item.name, 'Outside 500');
      await ctx.finish();
    });

    testWidgets('begins with its rows on a phone, where nothing is described that nobody is at', (tester) async {
      final server = DiscoverServer([Wish(1)]);
      final ctx = await startWith(tester, server, phone: const Size(390, 844));
      ctx.services.hands!.useFinger();
      await ctx.fingers.tap(tester.getCenter(find.text('Discover')));
      await ctx.settle();

      expect(titles(tester).first, 'Waiting for approval');
      expect(find.byType(ItemHeading), findsNothing);
      expect(ctx.placeOf(find.text('Waiting for approval')).top, lessThan(100));
      expectTargets(tester);
      await ctx.finish();
    });

    testWidgets('leads from the name of a row to all of it, under a finger', (tester) async {
      final ctx = await startWith(tester, DiscoverServer([Wish(1)]), phone: const Size(390, 844));
      ctx.services.hands!.useFinger();
      await ctx.fingers.tap(tester.getCenter(find.text('Discover')));
      await ctx.settle();

      await ctx.fingers.tap(tester.getCenter(find.text('Waiting for approval')));
      await ctx.settle();

      expect(find.byType(RequestListScreen), findsOneWidget);
      final (name, state) = (ctx.placeOf(find.text('Wish 1')), ctx.placeOf(find.text('Waiting for approval')));
      expect((state.top > name.bottom, state.left < 200), (true, true), reason: 'beside it nobody could read it');
      expectTargets(tester);
      await ctx.finish();
    });

    testWidgets('is still there on coming back, and so is the highlight', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));
      await ctx.press([down, right, right, select]);
      expect(find.byType(OutsideScreen), findsOneWidget);

      await ctx.back();

      expect(highlighted(tester), 'Outside 502');
      await ctx.finish();
    });

    testWidgets('has the rows of the server while what waits is still on its way', (tester) async {
      final held = Completer<Object?>();
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]), answers: {'GET /api/v1/request': held});

      expect(titles(tester).take(2), ['Waiting for approval', 'Trending']);
      expect(find.text('Outside 500'), findsWidgets);
      await ctx.press([down]);
      expect(highlighted(tester), 'Outside 500');
      held.complete(null);
      await ctx.finish();
    });

    testWidgets('has what waits at once, also when the name of one takes long', (tester) async {
      final server = DiscoverServer([Wish(1), Wish(2)]);
      final held = Completer<Object?>();
      final ctx = await openDiscover(tester, server, answers: {'GET /api/v1/movie/1': held});

      expect(find.text('Ann 2'), findsNWidgets(2));
      expect(find.text('Wish 2'), findsWidgets);
      expect(find.text('Unknown title'), findsNothing);
      await ctx.shoot('discover-name-on-its-way');
      await ctx.press([right, select]);
      expect(ctx.isHighlighted('Approve'), isTrue);
      await ctx.back();
      await ctx.press([left]);
      held.complete(server.wishes.first.title);
      await ctx.settle();

      expect(highlighted(tester), 'Wish 1');
      expect(tester.widget<ItemHeading>(find.byType(ItemHeading)).item.name, 'Wish 1');
      await ctx.finish();
    });

    testWidgets('says that there is nothing, and still lets the remote out', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer(const [], rows: const []));
      final message = tester.widget<Text>(find.text('Nothing here yet. Search for a film or series to request it.'));
      expect(message.style?.color, Palette.textMuted, reason: 'The remote is on the button below it');
      await ctx.shoot('discover-empty');

      await ctx.press([up, left, select]);

      expect(find.text('100 items'), findsNothing);
      expect(find.byType(DiscoverView), findsNothing);
      await ctx.finish();
    });

    group('without any row leads to what was requested before', () {
      DiscoverServer newServer() =>
          DiscoverServer([Wish(1, askerId: 1, status: 5)..askedLongAgo()], permissions: 32, rows: const []);

      testWidgets('on a TV', (tester) async {
        final ctx = await openDiscover(tester, newServer());
        expect(find.textContaining('Nothing here yet.'), findsOneWidget);
        await ctx.shoot('discover-only-lists');

        await ctx.press([select]);

        expect(find.byType(RequestListScreen), findsOneWidget);
        expect(find.text('Wish 1'), findsOneWidget);
        await ctx.finish();
      });

      testWidgets('on a phone', (tester) async {
        final ctx = await startWith(tester, newServer(), phone: const Size(390, 844));
        ctx.services.hands!.useFinger();
        await ctx.fingers.tap(tester.getCenter(find.text('Discover')));
        await ctx.settle();
        expect(find.textContaining('Nothing here yet.'), findsOneWidget);
        await ctx.shoot('discover-only-lists-phone');

        await ctx.fingers.tap(tester.getCenter(find.text('Show all')));
        await ctx.settle();

        expect(find.byType(RequestListScreen), findsOneWidget);
        await ctx.finish();
      });
    });

    testWidgets('says that the service is away, and comes by itself once it is back', (tester) async {
      final server = DiscoverServer(const []);
      final ctx = await openDiscover(tester, server, answers: {_rows: const ServerUnreachable('silent')});
      expect(find.text("Can't reach the service for requests"), findsOneWidget);
      expect(ctx.isHighlighted('Try again'), isTrue);

      ctx.server.answers[_rows] = server.answers[_rows];
      await ctx.settle(retryDelay * 2);

      expect(highlighted(tester), 'Outside 500');
      await ctx.finish();
    });

    testWidgets('leads someone who was signed out to signing in, and is there afterwards', (tester) async {
      final server = DiscoverServer(const []);
      final ctx = await openDiscover(
        tester,
        server,
        answers: {
          'GET /QuickConnect/Enabled': false,
          'GET /api/v1/auth/me': const ApiResponse(403, {'status': 403, 'error': 'Not signed in'}),
          'POST /api/v1/auth/jellyfin': ApiResponse(200, newSeerrPerson(), null, const {'connect.sid': 'next'}),
        },
      );
      expect(ctx.tabs, contains('Discover'));
      expect(find.text('The service for requests wants you to sign in again'), findsOneWidget);
      await ctx.shoot('discover-signed-out');

      ctx.server.answers['GET /api/v1/auth/me'] = newSeerrPerson();
      await ctx.press([right, select]);
      await ctx.press([select]);
      await ctx.enter('right');
      await ctx.back();

      expect(highlighted(tester), 'Outside 500');
      await ctx.finish();
    });

    testWidgets('shows a spinner while it asks, and holds the remote', (tester) async {
      final held = Completer<Object?>();
      final server = DiscoverServer(const []);
      final ctx = await openDiscover(tester, server, answers: {_rows: held});
      expect(find.byType(Spinner), findsOneWidget);

      held.complete(server.answers[_rows]);
      await ctx.settle();

      expect(highlighted(tester), 'Outside 500');
      await ctx.finish();
    });
  });

  group('deciding', () {
    testWidgets('the card in Trending follows an approval without reloading the row', (tester) async {
      final wish = Wish(1);
      final ctx = await openDiscover(
        tester,
        DiscoverServer([wish, Wish(2)]),
        answers: {
          'GET /api/v1/discover/trending': {
            'results': [
              {...wish.title, 'mediaType': 'movie'},
            ],
          },
        },
      );
      expect(find.text('Requested · 2010'), findsOneWidget);

      final held = Completer<Object?>();
      ctx.server.answers['GET /api/v1/movie/1'] = held;
      await ctx.press([select, select]);
      held.complete(wish.title);
      await ctx.settle();

      expect(find.text('Approved · 2010'), findsOneWidget);
      expect(ctx.askedSeerr.where((path) => path == 'GET /discover/trending'), hasLength(1));
      await ctx.finish();
    });

    testWidgets('takes two presses, says who would like what, and goes on to the next', (tester) async {
      final server = DiscoverServer([
        Wish(1),
        Wish(2, askerId: 3, seasons: [1, 2]),
        Wish(3),
      ]);
      final ctx = await openDiscover(tester, server);

      await ctx.press([select]);
      expect(find.text('Ann 2 would like this. Requested on 30 December.'), findsOneWidget);
      expect(ctx.isHighlighted('Approve'), isTrue);
      await ctx.shoot('discover-question');
      await ctx.press([select]);

      expect(ctx.askedSeerr, contains('POST /request/99/approve'));
      expect(find.text('Approved'), findsOneWidget);
      expect(ctx.tabs, contains('Discover 2'));
      expect(highlighted(tester), 'Serial 2');

      await ctx.press([select]);
      expect(find.text('Ann 3 would like Seasons 1–2. Requested on 30 December.'), findsOneWidget);
      expect(find.text('20 episodes'), findsOneWidget);
      await ctx.press([right, select]);

      expect(ctx.askedSeerr, contains('POST /request/98/decline'));
      expect(find.text('Declined'), findsOneWidget);
      expect(highlighted(tester), 'Wish 3');
      await ctx.finish();
    });

    testWidgets('the last one takes the row and the number with it', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));

      await ctx.press([select, select]);

      expect(titles(tester).first, 'Trending');
      expect(ctx.tabs, contains('Discover'));
      expect(highlighted(tester), 'Outside 500');
      await ctx.finish();
    });

    testWidgets('goes on at once while the list is still asked for', (tester) async {
      final server = DiscoverServer([Wish(1), Wish(2)]);
      final ctx = await openDiscover(tester, server);
      final held = Completer<Object?>();
      ctx.server.answers['GET /api/v1/request'] = held;

      await ctx.press([select, select]);

      expect(highlighted(tester), 'Wish 2');
      expect(find.text('Wish 1'), findsNothing);
      held.complete(null);
      await ctx.finish();
    });

    testWidgets('says when someone else was quicker, and goes on as well', (tester) async {
      final server = DiscoverServer([Wish(1), Wish(2)])
        ..refusal = const ApiResponse(409, {'message': 'Request is already approved.'});
      final ctx = await openDiscover(tester, server);

      await ctx.press([select]);
      server.wishes.first.status = 2;
      await ctx.press([select]);

      expect(find.text('Someone has already decided this'), findsOneWidget);
      expect(highlighted(tester), 'Wish 2');
      expect(ctx.tabs, contains('Discover 1'));
      await ctx.finish();
    });

    testWidgets('without an answer it still waits', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1), Wish(2)]));
      ctx.server.answers['POST /api/v1/request/99/approve'] = const ServerUnreachable('silent');

      await ctx.press([select, select]);

      expect(find.text("Can't reach the service for requests"), findsOneWidget);
      expect(ctx.isHighlighted('Approve'), isTrue);
      await ctx.back();
      expect(highlighted(tester), 'Wish 1');
      expect(ctx.tabs, contains('Discover 2'));
      await ctx.finish();
    });

    testWidgets('leads to the page, which offers the same', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));

      await ctx.press([select, right, right, select]);

      expect(find.byType(OutsideScreen), findsOneWidget);
      expect(find.text('Requested by Ann 2, on 30 December.'), findsOneWidget);
      expect(ctx.isHighlighted('Approve'), isTrue);

      await ctx.press([select]);
      expect(ctx.askedSeerr, contains('POST /request/99/approve'));
      expect(find.text('Approved. Whoever runs your server takes care of it.'), findsOneWidget);
      expect(ctx.isHighlighted('More about this'), isTrue);

      await ctx.back();
      expect(titles(tester).first, 'Trending');
      await ctx.finish();
    });

    testWidgets('Back leaves it waiting', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));

      await ctx.press([select]);
      await ctx.back();

      expect(ctx.askedSeerr.where((path) => path.startsWith('POST')), isEmpty);
      expect(highlighted(tester), 'Wish 1');
      await ctx.finish();
    });

    testWidgets('is in the menu of a card as well', (tester) async {
      final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));

      await ctx.hold(select);
      expect(ctx.choices, ['Details', 'Approve', 'Decline']);
      await ctx.choose('Decline');

      expect(ctx.askedSeerr, contains('POST /request/99/decline'));
      await ctx.finish();
    });
  });
}
