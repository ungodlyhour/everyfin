import 'dart:async';

import 'package:client/components/item_card.dart';
import 'package:client/components/places_bar.dart';
import 'package:client/components/shelf_row.dart';
import 'package:client/i18n.dart';
import 'package:client/icons.dart';
import 'package:client/screens/requests/outside_list.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'discover_server.dart';
import 'harness.dart';
import 'home_view_test.dart' show highlighted, titles;
import 'language_files.dart';
import 'outside_server.dart' show halfThere;
import 'seerr_server.dart';

const _own = 'GET /api/v1/user/1/requests';

Map<String, Object?> _outside(int number, {int status = 1}) => {
  'id': number,
  'mediaType': 'movie',
  'title': 'Outside $number',
  'releaseDate': '2010-01-02',
  'mediaInfo': {'mediaType': 'movie', 'status': status},
};

Map<String, Object?> _suggestions() {
  final local = [
    for (var i = 10; i < 30; i++)
      newFilm(
        i,
        extra: {
          if (i == 10) 'UserData': {'Likes': false},
          if (i == 11) 'UserData': {'Played': true},
        },
      ),
  ];
  final seen = [
    newFilm(
      1,
      extra: {
        'UserData': {'Played': true},
      },
    ),
    for (var i = 2; i < 6; i++)
      newFilm(
        i,
        extra: {
          'UserData': {'Played': true},
          'ProviderIds': {'Tmdb': '$i'},
        },
      ),
  ];
  return {
    'GET /Items': (ApiRequest request) {
      final query = request.uri.queryParameters;
      if (query.containsKey('ids')) {
        return newPage(local);
      }

      if (query.containsKey('searchTerm')) {
        return newPage(seen);
      }

      if (query.containsKey('filters')) {
        return newPage(seen);
      }

      return newPage(local);
    },
    'GET /Movies/Recommendations': [
      {'BaselineItemName': 'Film 2', 'Items': local},
    ],
    for (var i = 2; i < 5; i++)
      'GET /api/v1/movie/$i/recommendations': {
        'results': [
          _outside(2),
          _outside(5),
          _outside(7, status: 6),
          _outside(8, status: 5),
          _outside(9, status: 2),
          for (var j = 100; j < 115; j++) _outside(j),
        ],
      },
  };
}

ShelfRow _suggestionRow(WidgetTester tester) =>
    tester.widgetList<ShelfRow>(find.byType(ShelfRow)).firstWhere((row) => row.title == 'Suggestions for you');

void main() {
  setUpAll(useTestLanguages);

  testWidgets('a phone shows the number waiting on Discover until the last is decided', (tester) async {
    final wish = Wish(1);
    final ctx = await startWith(tester, DiscoverServer([wish]), phone: const Size(390, 844));
    final badge = find.descendant(of: find.byType(PlacesBar), matching: find.text('1'));
    expect(badge, findsOneWidget);
    expect(find.bySemanticsLabel('Discover, 1 request waiting'), findsOneWidget);
    wish.status = 2;
    await ctx.session.requests.countWaiting();
    await ctx.settle();
    expect(badge, findsNothing);
    expect(find.bySemanticsLabel('Discover'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a kept Discover asks again after ten minutes away and leaves when signed out', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), phone: const Size(390, 844));
    await ctx.openPlace('Discover');
    await ctx.openPlace('Home');
    await tester.pump(discoverLife);
    final rows = 'GET /api/v1/settings/discover';
    ctx.server.answers[rows] = const <Object?>[];
    await ctx.openPlace('Discover');
    expect(ctx.server.to('/api/v1/settings/discover'), hasLength(2));
    expect(titles(tester), isNot(contains('Trending')));
    ctx.session.seerr.state.value = SeerrState.signedOut;
    await ctx.settle();
    expect(find.text('The service for requests wants you to sign in again'), findsOneWidget);
    ctx.session.seerr.state.value = SeerrState.noAccount;
    await ctx.settle();
    expect(find.textContaining("You don't have an account for requests"), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a missing recommendation page leaves the other two and the library in their places', (tester) async {
    final ctx = await startWith(
      tester,
      DiscoverServer([], permissions: 32),
      answers: {..._suggestions(), 'GET /api/v1/movie/2/recommendations': const ServerUnreachable('away')},
    );
    await ctx.openPlace('Search');
    final items = ctx.session.mixed.row.value!.items.value!;
    expect(items.take(2).map((item) => item.name), ['Film 12', 'Outside 100']);
    expect(ctx.session.mixed.reasonOf(items[1])?.name, 'Film 3');
    await ctx.finish();
  });

  testWidgets('Discover retries an unavailable first suggestion only in sight', (tester) async {
    const popular = 'GET /api/v1/discover/movies';
    final ctx = await startWith(
      tester,
      DiscoverServer([], permissions: 32, rows: const []),
      phone: const Size(390, 844),
      answers: {popular: const ServerUnreachable('silent')},
    );
    await ctx.openPlace('Discover');
    expect(ctx.session.mixed.row.value, isNull);
    final before = ctx.server.to('/api/v1/discover/movies').length;
    await ctx.openPlace('Home');
    ctx.server.answers[popular] = {
      'results': [_outside(3)],
    };
    await ctx.settle(waitingLife);
    expect(ctx.server.to('/api/v1/discover/movies'), hasLength(before));
    await ctx.openPlace('Discover');
    expect(ctx.session.mixed.row.value!.items.value!.single.name, 'Outside 3');
    expect(ctx.server.to('/api/v1/discover/movies'), hasLength(before + 1));
    await ctx.finish();
  });

  testWidgets('a popular suggestion comes in the language of the app', (tester) async {
    final ctx = await startWith(
      tester,
      DiscoverServer([], permissions: 32, rows: const []),
      answers: {
        'GET /api/v1/user/1/settings/main': {'locale': 'de'},
        'GET /api/v1/discover/movies': {
          'results': [_outside(3)],
        },
        'GET /api/v1/movie/3': {...Wish(3).title, 'title': 'Translated', 'mediaInfo': null},
      },
    );
    await ctx.openPlace('Search');
    expect(ctx.session.mixed.row.value!.items.value!.first.name, 'Translated');
    await ctx.finish();
  });

  for (final lookup in ['searchTerm', 'ids']) {
    testWidgets('refresh keeps both halves of the suggestions when the library fails on $lookup', (tester) async {
      final answers = _suggestions();
      final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: answers);
      await ctx.openPlace('Search');
      final mixed = ctx.session.mixed;
      final before = mixed.row.value!;
      final saved = ctx.session.preferences.mixedSuggestions.value;
      final items = answers['GET /Items']! as Object? Function(ApiRequest);
      ctx.server.answers['GET /Items'] = (ApiRequest request) =>
          request.uri.queryParameters.containsKey(lookup) ? throw const ServerUnreachable('silent') : items(request);

      await mixed.load(renew: true);
      expect(mixed.row.value, same(before));
      expect(ctx.session.preferences.mixedSuggestions.value, same(saved));
      await ctx.finish();
    });
  }

  testWidgets('Show all stops listening to suggestions when the language replaces the navigator', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
    final session = ctx.session;
    final row = session.mixed.row;
    final before = row.listenerCount;
    await ctx.openPlace('Search');
    _suggestionRow(tester).onShowAll!();
    await ctx.settle();
    expect(find.byType(OutsideListScreen), findsOneWidget);

    await tester.runAsync(() => loadStrings(session.preferences.reading..language.value = 'da'));
    await ctx.settle();
    expect(find.text('Hjem'), findsOneWidget);
    expect(ctx.session, same(session));
    expect(row.listenerCount, before);
    await ctx.finish();
  });

  for (final when in ['before', 'just before', 'during']) {
    testWidgets('Show all cannot show suggestions cleared $when opening', (tester) async {
      final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
      await ctx.openPlace('Search');
      final open = _suggestionRow(tester).onShowAll!;
      if (when == 'during') {
        open();
      }
      ctx.session.mixed.row.value = null;
      if (when == 'before') {
        await ctx.settle();
      }
      if (when != 'during') {
        open();
      }
      await ctx.settle();
      expect(find.byType(OutsideListScreen), findsNothing);
      await ctx.finish();
    });
  }

  testWidgets('a missing suggestion is announced once with either the caption or the plus', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
    await ctx.openPlace('Search');
    void check() {
      final label = tester.getSemantics(find.byIcon(AppIcons.add).first).label;
      expect('Not in your library'.allMatches(label), hasLength(1), reason: label);
    }

    check();
    _suggestionRow(tester).onShowAll!();
    await ctx.settle();
    expect(find.text('2010'), findsWidgets);
    check();
    await ctx.finish();
  });

  testWidgets('Show all hides suggestions as soon as a library is restricted', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
    await ctx.openPlace('Search');
    _suggestionRow(tester).onShowAll!();
    await ctx.settle();
    final grid = find.byType(OutsideListScreen);
    await ctx.session.mixed.load(renew: true);
    await ctx.settle();
    expect(find.descendant(of: grid, matching: find.text('Film 12')), findsWidgets);
    ctx.session.profile.user.value = UserDto.of(
      id: 'u1',
      name: 'Zed',
      policy: const UserPolicy({
        'EnableAllFolders': false,
        'EnabledFolders': ['series'],
      }),
    );
    expect(ctx.session.mixed.row.value, isNull);
    await tester.pump();
    expect(find.descendant(of: grid, matching: find.text('Film 12')), findsNothing);
    await ctx.finish();
  });

  testWidgets('a failed library check leaves the daily selection intact', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
    await ctx.openPlace('Search');
    final mixed = ctx.session.mixed;
    final before = mixed.row.value;
    final saved = ctx.session.preferences.mixedSuggestions.value;
    ctx.server.answers['GET /Items'] = const ServerUnreachable('silent');
    ctx.session.library.markChanged(const LibraryChange.marked({'m12'}));
    await ctx.settle();
    expect(mixed.row.value, same(before));
    expect(ctx.session.preferences.mixedSuggestions.value, same(saved));
    await ctx.finish();
  });

  testWidgets('a suggestion that joins the library stays in place until watched under its library ID', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
    await ctx.openPlace('Search');
    final mixed = ctx.session.mixed;
    List<String?> names() => mixed.row.value!.items.value!.map((item) => item.name).toList();
    final before = names();
    var played = false;
    ctx.server.answers['GET /Items'] = (ApiRequest request) => newPage([
      for (var i = 12; i < 30; i++) newFilm(i),
      newFilm(
        100,
        extra: {
          'ProviderIds': {'Tmdb': '100'},
          'UserData': {'Played': played},
        },
      ),
    ]);
    ctx.session.library.markChanged(const LibraryChange.content({'films'}));
    await ctx.settle();
    expect(names(), [...before]..[1] = 'Film 100');
    expect(mixed.reasonOf(mixed.row.value!.items.value![1])?.name, 'Film 2');
    played = true;
    ctx.session.library.markChanged(const LibraryChange.marked({'m100'}));
    await ctx.settle();
    expect(names(), [...before]..removeAt(1));
    await ctx.finish();
  });

  testWidgets('watching and disliking remove just those suggestions and a policy change clears the rest', (
    tester,
  ) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 32), answers: _suggestions());
    await ctx.openPlace('Search');
    List<String?> names() => ctx.session.mixed.row.value!.items.value!.map((item) => item.name).toList();
    final before = names();
    ctx.server.answers['GET /Items'] = newPage([
      for (var i = 12; i < 30; i++)
        newFilm(
          i,
          extra: {
            if (i == 12) 'UserData': {'Played': true},
            if (i == 13) 'UserData': {'Likes': false},
          },
        ),
    ]);
    ctx.session.library.markChanged(const LibraryChange.marked({'m12', 'm13'}));
    await ctx.settle();
    expect(names(), before.where((name) => !{'Film 12', 'Film 13'}.contains(name)));
    ctx.session.profile.user.value = UserDto.of(
      id: 'u1',
      name: 'Zed',
      policy: const UserPolicy({
        'BlockedTags': ['hidden'],
      }),
    );
    expect(ctx.session.mixed.row.value, isNull);
    await ctx.finish();
  });

  testWidgets('Discover and Search share up to twenty suggestions and their reasons until refreshed', (tester) async {
    final ctx = await startWith(
      tester,
      DiscoverServer([Wish(1, askerId: 1)], permissions: 32),
      answers: _suggestions(),
    );
    expect(ctx.askedSeerr.where((path) => path.endsWith('/recommendations')), isEmpty);
    await ctx.openPlace('Search');
    expect(titles(tester).take(2), ['Your requests', 'Suggestions for you']);
    final row = ctx.session.mixed.row.value!;
    final items = row.items.value!;
    expect(items.length, 20);
    expect(items.take(4).map((item) => item.name), ['Film 12', 'Outside 100', 'Film 13', 'Outside 101']);
    expect(items.indexed.every((pair) => pair.$2.isOutside == pair.$1.isOdd), isTrue);
    expect(find.text('Not in your library'), findsWidgets);
    expect(find.byIcon(AppIcons.add), findsWidgets);
    await ctx.press([right, right, right, right, right, right, down]);
    await ctx.shoot('search-tv');
    await ctx.openPlace('Discover');
    expect(titles(tester).take(2), ['Your requests', 'Suggestions for you']);
    await ctx.press([down, right]);
    expect(find.text('Suggested because you watched Film 2.'), findsOneWidget);
    await ctx.shoot('discover-tv');
    expect(ctx.askedSeerr.where((path) => path.endsWith('/recommendations')), hasLength(3));
    await ctx.session.discover.renewSuggestions();
    expect(ctx.askedSeerr.where((path) => path.endsWith('/recommendations')), hasLength(6));
    await ctx.finish();
  });

  testWidgets('the daily choice survives a restart and a new request stays in its place', (tester) async {
    final server = DiscoverServer([], permissions: 32);
    final ctx = await startWith(tester, server, answers: _suggestions());
    await ctx.openPlace('Search');
    final before = ctx.session.mixed.row.value!.items.value!;
    final wish = Wish(100, askerId: 1);
    server.wishes.add(wish);
    ctx.server.answers['GET /api/v1/movie/100'] = wish.title;
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(ctx.session.mixed.row.value!.items.value!, same(before));
    expect(ctx.session.requests.reportOf(before[1]).standing, Standing.waiting);
    await ctx.finish();

    final again = TestContext(tester, {...server.answers, ..._suggestions()});
    again.platform.store.values.addAll(ctx.platform.store.values);
    await again.start();
    await again.openPlace('Search');
    expect(again.session.mixed.row.value!.items.value!.map((item) => item.id), before.map((item) => item.id));
    expect(again.askedSeerr.where((path) => path.endsWith('/recommendations')), isEmpty);
    again.server.answers['GET /api/v1/auth/me'] = newSeerrPerson(permissions: 0);
    await again.session.seerr.refreshPerson();
    await again.settle();
    expect(titles(tester), isNot(contains('Suggestions for you')));
    expect(find.byIcon(AppIcons.add), findsNothing);
    await again.finish();
  });

  testWidgets('without the service a phone keeps the chosen library and asks nobody in Search', (tester) async {
    final ctx = TestContext(tester, {
      ...DiscoverServer([]).answers,
      'GET /Items': newPage([newFilm(2)]),
    });
    await ctx.start(phone: const Size(390, 844));
    final places = tester.widget<PlacesBar>(find.byType(PlacesBar)).places;
    expect(places.map((place) => place.label), ['Home', 'Libraries', 'Films', 'Search', 'Zed']);
    await ctx.openPlace('Search');
    expect(titles(tester), ['Suggestions']);
    expect(ctx.askedSeerr, isEmpty);
    await ctx.finish();
  });

  testWidgets('a finger on Home holds the new row until it lifts', (tester) async {
    final wish = Wish(2, askerId: 1);
    final held = Completer<Object?>();
    final ctx = await startWith(
      tester,
      DiscoverServer([wish], permissions: 32),
      phone: const Size(390, 844),
      answers: {_own: held},
    );
    final finger = await tester.startGesture(const Offset(110, 380));
    held.complete({
      'results': [wish.answer],
    });
    await ctx.settle(const Duration(milliseconds: 150));
    expect(ctx.session.discover.entries, hasLength(1));
    expect(titles(tester), isNot(contains('Your requests')));
    await finger.cancel();
    await ctx.settle();
    expect(titles(tester), contains('Your requests'));
    await ctx.finish();
  });

  testWidgets('on the phone the suggestions follow requests, and without a history they start with popular films', (
    tester,
  ) async {
    final ctx = await startWith(
      tester,
      DiscoverServer([Wish(1, askerId: 1)], permissions: 32),
      phone: const Size(390, 844),
      answers: {
        'GET /api/v1/discover/movies': {
          'results': [for (var i = 1; i <= 8; i++) _outside(i)],
        },
      },
    );
    await ctx.openPlace('Discover');
    expect(titles(tester).take(2), ['Your requests', 'Suggestions for you']);
    expect(ctx.session.mixed.row.value!.items.value!.first.name, 'Outside 2');
    await ctx.shoot('discover-phone');
    await ctx.openPlace('Home');
    await ctx.shoot('home-phone');
    await ctx.finish();
  });

  testWidgets('somebody who cannot request gets the ordinary suggestions and no plus', (tester) async {
    final ctx = await startWith(tester, DiscoverServer([], permissions: 0), answers: _suggestions());
    await ctx.openPlace('Search');
    expect(titles(tester), ['Suggestions']);
    await ctx.openPlace('Discover');
    expect(find.byIcon(AppIcons.add), findsNothing);
    expect(find.text('Suggestions for you'), findsNothing);
    expect(ctx.askedSeerr.where((path) => path.endsWith('/recommendations')), isEmpty);
    await ctx.finish();
  });

  for (final search in [false, true]) {
    testWidgets('${search ? 'Search' : 'Home'} shows the library before ten-second answers from Seerr', (tester) async {
      final ctx = TestContext(tester, {
        ...DiscoverServer([Wish(1, askerId: 1)], permissions: 32).answers,
        'GET /Items': newPage([newFilm(2)]),
        'GET /Persons': newPage(const []),
        'GET /Studios': newPage(const []),
      });
      await ctx.connectSeerr();
      ctx.server.seerrDelay = const Duration(seconds: 10);
      final start = tester.binding.clock.now();
      await ctx.start();
      if (search) {
        await ctx.press([up, left, select, select]);
        expect(titles(tester), contains('Films'));
        expect(find.text('Film 2'), findsWidgets);
      } else {
        expect(highlighted(tester), 'Film 1');
      }
      expect(tester.binding.clock.now().difference(start), lessThan(const Duration(seconds: 10)));
      expect(ctx.askedSeerr, isNotEmpty);
      await ctx.finish();
      await tester.pump(const Duration(seconds: 30));
    });
  }

  testWidgets('the last request waits for the highlight to leave, and a late row leaves the highlight still', (
    tester,
  ) async {
    final wish = Wish(2, askerId: 1);
    final held = Completer<Object?>();
    final server = DiscoverServer([wish], permissions: 32);
    final ctx = await startWith(tester, server, answers: {_own: held});
    Finder latest() => find.byWidgetPredicate((widget) => widget is ItemCard && widget.isFocused);
    await ctx.press([down, right]);
    final top = tester.getTopLeft(latest());
    expect(highlighted(tester), 'Film 2');
    held.complete({
      'results': [wish.answer],
    });
    await ctx.settle();
    expect(highlighted(tester), 'Film 2');
    expect(tester.getTopLeft(latest()), top);
    await ctx.press([up]);
    expect(highlighted(tester), 'Wish 2');
    server.wishes.clear();
    ctx.server.answers[_own] = server.answers[_own];
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(highlighted(tester), 'Wish 2');
    await ctx.press([down]);
    expect(highlighted(tester), 'Film 2');
    expect(titles(tester), isNot(contains('Your requests')));
    await ctx.finish();
  });

  testWidgets('Home shares the list, keeps only current wishes and fresh unstarted arrivals, and can hide them', (
    tester,
  ) async {
    final server = DiscoverServer([
      Wish(1, askerId: 1),
      Wish(2, askerId: 1, status: 2),
      Wish(3, askerId: 1, status: 2, mediaStatus: 3, downloads: [halfThere]),
      Wish(4, askerId: 1, status: 3),
      Wish(5, askerId: 1, status: 4),
      Wish(6, askerId: 1, status: 5, serverId: 'm6'),
      Wish(7, askerId: 1, status: 5, serverId: 'm7')..askedLongAgo(),
      Wish(8, askerId: 1, status: 5, serverId: 'm8'),
      Wish(9),
    ], permissions: 32);
    final ctx = await startWith(
      tester,
      server,
      answers: {
        'GET /Items/m8': newFilm(
          8,
          extra: {
            'UserData': {'PlaybackPositionTicks': 100},
          },
        ),
      },
    );
    await ctx.press([down]);
    final row = tester.widgetList<ShelfRow>(find.byType(ShelfRow)).singleWhere((row) => row.title == 'Your requests');
    expect(row.items!.map((card) => card.name), ['Wish 6', 'Wish 3', 'Wish 2', 'Wish 1']);
    expect(row.onShowAll, isNotNull);
    expect(find.byIcon(AppIcons.play), findsOneWidget);
    await ctx.press([right]);
    await ctx.shoot('home-tv');
    await ctx.openPlace('Discover');
    expect(find.text('Declined · 2010'), findsOneWidget);
    expect(ctx.askedSeerr.where((path) => path == 'GET /user/1/requests'), hasLength(1));
    ctx.session.preferences.hasHomeRequests.value = false;
    await ctx.openPlace('Home');
    expect(titles(tester), isNot(contains('Your requests')));
    await ctx.finish();
  });
}
