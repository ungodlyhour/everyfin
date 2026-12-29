import 'dart:async';

import 'package:client/components/artwork_image.dart';
import 'package:client/components/toasts.dart';
import 'package:client/i18n.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/home_view.dart';
import 'package:client/screens/requests/request_list_screen.dart';
import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'discover_server.dart';
import 'harness.dart';
import 'language_files.dart';
import 'music_server.dart' show newSong;
import 'outside.dart' show newOutsideFilm;
import 'outside_server.dart' show halfThere, newRequestAnswer;
import 'seerr_server.dart';

Wish _loading(int number) =>
    Wish(number, askerId: 1, status: 2, mediaStatus: 3, downloads: [halfThere], serverId: 'm$number');

int _checks(TestContext ctx) => ctx.askedSeerr.where((path) => path == 'GET /user/1/requests').length;

const _mine = 'GET /api/v1/user/1/requests';

void main() {
  setUpAll(useTestLanguages);
  testWidgets('a download and its message follow a change of language', (tester) async {
    final wish = _loading(6);
    final ctx = await startWith(tester, DiscoverServer([wish], permissions: 32));
    final session = ctx.session;
    await tester.runAsync(() => loadStrings(session.preferences.reading..language.value = 'da'));
    await ctx.settle();
    expect(find.text('Hjem'), findsOneWidget);
    expect(ctx.session, same(session));
    wish.arrive(testNow(tester));
    await tester.pump(const Duration(minutes: 1));
    await ctx.settle();
    expect(_checks(ctx), 2);
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a different Seerr account replaces the list and an older answer cannot bring it back', (tester) async {
    final wish = _loading(6);
    final second = Wish(5, askerId: 2);
    final ctx = await startWith(tester, DiscoverServer([wish, second], permissions: 32));
    final held = Completer<Object?>();
    ctx.server.answers[_mine] = held;
    final asking = ctx.session.discover.refreshOwn();
    await ctx.settle();
    ctx.server.answers['GET /api/v1/auth/me'] = {...newSeerrPerson(), 'id': 2};
    ctx.server.answers['GET /api/v1/user/2/requests'] = {
      'results': [second.answer],
    };
    await ctx.session.seerr.refreshPerson();
    await ctx.settle();
    expect(ctx.session.discover.entries.single.request.askerId, 2);
    wish.arrive(testNow(tester));
    held.complete({
      'results': [wish.answer],
    });
    await asking;
    await ctx.settle();
    expect(ctx.session.discover.entries.single.request.askerId, 2);
    expect(find.text('Film 6 has arrived'), findsNothing);
    expect(find.text('Wish 6'), findsNothing);
    expect(ctx.session.discover.openList(RequestFilter.own)[0]!.request.askerId, 2);
    await ctx.finish();
  });

  testWidgets('the open list changes account even when neither has unfinished requests', (tester) async {
    final first = Wish(2, askerId: 1, status: 3);
    final next = Wish(3, askerId: 2, status: 3);
    final ctx = await startWith(tester, DiscoverServer([first, next], permissions: 32));
    openRequests(tester.element(find.byType(HomeView)), filter: RequestFilter.own);
    await ctx.settle();
    expect(find.text('Wish 2'), findsOneWidget);
    ctx.server.answers['GET /api/v1/auth/me'] = {...newSeerrPerson(permissions: 32), 'id': 2};
    ctx.server.answers['GET /api/v1/user/2/requests'] = {
      'pageInfo': {'results': 1},
      'results': [next.answer],
    };
    await ctx.session.seerr.refreshPerson();
    await ctx.settle();
    expect(find.text('Wish 3'), findsOneWidget);
    expect(find.text('Wish 2'), findsNothing);
    expect(ctx.server.to('/api/v1/user/2/requests'), hasLength(1));
    await ctx.finish();
  });

  testWidgets('Discover shares a slow answer with Home and the next check follows whichever is open', (tester) async {
    final wish = _loading(2);
    final server = DiscoverServer([wish], permissions: 32);
    final ctx = await startWith(tester, server, phone: const Size(390, 844));
    await ctx.openPlace('Discover');
    final answer = Completer<Object?>();
    ctx.server.answers[_mine] = answer;
    await ctx.settle(titleRefresh);
    expect(_checks(ctx), 2);
    await ctx.openPlace('Home');
    final same = ctx.session.discover.refreshOwn();
    await ctx.settle(const Duration(seconds: 3));
    expect(_checks(ctx), 2);
    answer.complete({
      'results': [wish.answer],
    });
    ctx.server.answers[_mine] = server.answers[_mine];
    await same;
    await ctx.settle(const Duration(seconds: 45));
    expect(_checks(ctx), 2);
    await ctx.openPlace('Discover');
    expect(_checks(ctx), 3);
    await ctx.settle(titleRefresh);
    expect(_checks(ctx), 4);
    await ctx.finish();
  });

  for (final late in [false, true]) {
    testWidgets('an arrival is told once even if an ${late ? "older" : "inconsistent"} list says approved', (
      tester,
    ) async {
      final wish = _loading(6);
      final server = DiscoverServer([wish], permissions: 32);
      final ctx = await startWith(tester, server);
      final requests = ctx.session.requests;
      final card = requests.cards[requests.own.entries.single.request.title]!;
      final old = wish.answer;
      final answer = Completer<Object?>();
      ctx.server.answers[_mine] = answer;
      final reading = late ? requests.own.refresh() : null;
      await ctx.settle();
      wish.arrive(testNow(tester));
      await requests.getTitle(card);
      await ctx.settle();
      expect(find.text('Film 6 has arrived'), findsOneWidget);
      answer.complete({
        'results': [old],
      });
      await (reading ?? requests.own.refresh());
      if (late) {
        expect(requests.own.entries.single.standing, Standing.there);
      }
      await ctx.settle(const Duration(seconds: 9));
      ctx.server.answers[_mine] = server.answers[_mine];
      await requests.own.refresh();
      await ctx.settle();
      expect(find.text('Film 6 has arrived'), findsNothing);
      await ctx.finish();
    });
  }

  testWidgets('a month-old approval that just finished is new for three days, even after a restart', (tester) async {
    final wish = _loading(6)..askedLongAgo();
    final server = DiscoverServer([wish], permissions: 32);
    final ctx = await startWith(tester, server);
    wish.arrive(DateTime(2014));
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    expect(find.text('Your requests'), findsOneWidget);
    await ctx.finish();
    final again = TestContext(tester, server.answers);
    again.platform.store.values.addAll(ctx.platform.store.values);
    await again.start();
    expect(find.text('Your requests'), findsOneWidget);
    expect(find.text('Film 6 has arrived'), findsNothing);
    await tester.pump(const Duration(days: 3));
    await again.settle();
    expect(find.text('Your requests'), findsNothing);
    await again.finish();
  });

  testWidgets('a failed check on return still confirms arrivals and removes expired ones', (tester) async {
    final wish = _loading(6);
    final old = Wish(7, askerId: 1, status: 5, serverId: 'm7');
    final ctx = await startWith(
      tester,
      DiscoverServer([wish, old], permissions: 32),
      answers: {'GET /Items/m6': const ApiResponse(404, null)},
    );
    wish.arrive(testNow(tester));
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    hideApp(tester);
    await tester.pump(const Duration(days: 2));
    ctx.server.answers['GET /Items/m6'] = newFilm(6);
    ctx.server.answers[_mine] = const ServerUnreachable('silent');
    showApp(tester);
    await ctx.settle();
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    expect(find.text('Wish 7'), findsNothing);
    expect(_checks(ctx), 3);
    await ctx.finish();
  });

  testWidgets('Discover retries do not hurry the first answer about my requests', (tester) async {
    const away = ServerUnreachable('silent');
    final ctx = await openDiscover(
      tester,
      DiscoverServer([], permissions: 32),
      answers: {_mine: away, 'GET /api/v1/settings/discover': away},
    );
    for (var i = 0; i < 24; i++) {
      await ctx.settle(retryDelay);
    }
    expect(ctx.server.to('/api/v1/settings/discover').length, greaterThan(5));
    expect(_checks(ctx), 5);
    await ctx.finish();
  });

  testWidgets('a local request does not count as the first answer about my requests', (tester) async {
    final ctx = await startWith(
      tester,
      DiscoverServer([Wish(11, askerId: 1)], permissions: 32),
      answers: {
        _mine: const ServerUnreachable('silent'),
        'POST /api/v1/request': ApiResponse(201, newRequestAnswer(1)),
      },
    );
    await ctx.session.requests.ask(OutsideTitle(item: newOutsideFilm()), is4k: false);
    await ctx.settle();
    expect(ctx.session.requests.own.entries.single.standing, Standing.waiting);
    expect(_checks(ctx), 2);
    await ctx.settle(requestRefresh);
    expect(_checks(ctx), 3);
    await ctx.finish();
  });

  testWidgets('Home retries until the first answer, only in sight, and stops on an empty list', (tester) async {
    final server = DiscoverServer([], permissions: 32);
    final ctx = await startWith(tester, server, answers: {_mine: const ServerUnreachable('silent')});
    expect(_checks(ctx), 1);
    await ctx.settle(requestRefresh ~/ 2);
    expect(_checks(ctx), 1);
    await ctx.settle(requestRefresh ~/ 2);
    expect(_checks(ctx), 2);
    hideApp(tester);
    await ctx.settle(requestRefresh * 2);
    expect(_checks(ctx), 2);
    showApp(tester);
    await ctx.settle();
    expect(_checks(ctx), 3);
    ctx.server.answers[_mine] = server.answers[_mine];
    await ctx.settle(requestRefresh);
    expect(_checks(ctx), 4);
    expect(ctx.session.requests.own.list.total, 0);
    await ctx.settle(waitingLife * 2);
    expect(_checks(ctx), 4);
    await ctx.finish();
  });

  testWidgets('an unanswered list never retries behind the app and shares one check on return', (tester) async {
    final server = DiscoverServer([_loading(2)], permissions: 32);
    final ctx = await startWith(tester, server);
    openRequests(tester.element(find.byType(HomeView)), filter: RequestFilter.own);
    await ctx.settle();
    ctx.server.answers[_mine] = const ServerUnreachable('silent');
    await ctx.settle(titleRefresh);
    expect(_checks(ctx), 2);
    hideApp(tester);
    await ctx.settle(const Duration(seconds: 30));
    final hidden = _checks(ctx);
    ctx.server.answers[_mine] = server.answers[_mine];
    showApp(tester);
    await ctx.settle();
    expect(hidden, 2);
    expect(_checks(ctx), 3);
    await ctx.finish();
  });

  testWidgets('an arrival without a server ID can recover a missing name after Seerr comes back', (tester) async {
    final wish = Wish(6, askerId: 1);
    final ctx = await startWith(
      tester,
      DiscoverServer([wish], permissions: 32),
      answers: {'GET /api/v1/movie/6': const ServerUnreachable('silent')},
    );
    wish.arrive(testNow(tester));
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(find.text('Film 6 has arrived'), findsNothing);
    ctx.server.answers['GET /api/v1/movie/6'] = wish.title;
    ctx.server.answers['GET /Items'] = newPage([
      newFilm(
        6,
        extra: {
          'ProviderIds': {'Tmdb': '6'},
        },
      ),
    ]);
    await ctx.session.requests.cards.get(ctx.session.discover.entries.single.request.title);
    await ctx.settle();
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    expect(_checks(ctx), 2);
    await ctx.finish();
  });

  testWidgets('one question a minute while on the way, five while approved, none afterwards or out of sight', (
    tester,
  ) async {
    final first = _loading(2);
    final second = Wish(3, askerId: 1, status: 2);
    final ctx = await startWith(tester, DiscoverServer([first, second], permissions: 32));
    expect(_checks(ctx), 1);
    ctx.server.requests.clear();
    first.arrive(testNow(tester));
    await tester.pump(const Duration(minutes: 1));
    await ctx.settle();
    expect(_checks(ctx), 1);
    expect(ctx.askedSeerr.where((path) => path.startsWith('GET /movie/')), isEmpty);
    await tester.pump(const Duration(minutes: 4));
    expect(_checks(ctx), 1);
    await tester.pump(const Duration(minutes: 1));
    await ctx.settle();
    expect(_checks(ctx), 2);
    hideApp(tester);
    await tester.pump(const Duration(minutes: 6));
    expect(_checks(ctx), 2);
    second.status = 3;
    showApp(tester);
    await ctx.settle();
    expect(_checks(ctx), 3);
    await tester.pump(const Duration(minutes: 6));
    expect(_checks(ctx), 3);
    await ctx.finish();
  });

  testWidgets('only an arrival this person can open is announced, without moving focus, and a tap opens it', (
    tester,
  ) async {
    final wish = _loading(6);
    final ctx = await startWith(
      tester,
      DiscoverServer([wish, Wish(7, status: 5), Wish(8, askerId: 1, status: 5, serverId: 'm8')], permissions: 32),
      answers: {
        'GET /Items/m6': newFilm(6, extra: {'PlayAccess': 'None'}),
      },
    );
    expect(find.byType(Notice), findsNothing);
    final focus = FocusManager.instance.primaryFocus;
    wish.arrive(testNow(tester));
    await tester.pump(const Duration(minutes: 1));
    await ctx.settle();
    expect(find.byType(Notice), findsNothing);
    ctx.server.answers['GET /Items/m6'] = newFilm(6);
    await tester.pump(const Duration(minutes: 1));
    await ctx.settle();
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    expect(
      tester.widget<Notice>(find.byType(Notice)).text,
      'You requested it on Tuesday.\nIt is in Your requests on the home page.',
    );
    expect(find.descendant(of: find.byType(Notice), matching: find.byType(ArtworkImage)), findsOneWidget);
    expect(FocusManager.instance.primaryFocus, focus);
    expect(_checks(ctx), 2);
    await ctx.shoot('message-tv');
    await tester.tap(find.text('Film 6 has arrived'));
    await ctx.settle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(find.byType(Notice), findsNothing);
    await ctx.finish();
  });

  testWidgets('several arrivals during a film wait together for pause and stay for eight seconds', (tester) async {
    final wishes = [_loading(2), _loading(3), _loading(4)];
    final ctx = await startWith(tester, DiscoverServer(wishes, permissions: 32));
    await ctx.play(newFilm(1));
    for (final wish in wishes) {
      wish.arrive(testNow(tester));
      await tester.pump(const Duration(minutes: 1));
      await ctx.settle();
      expect(find.textContaining('arrived'), findsNothing);
    }
    await ctx.session.player.playback.pause();
    await ctx.settle();
    expect(find.text('3 requests have arrived'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('3 requests have arrived'), findsOneWidget);
    await ctx.settle(const Duration(seconds: 2));
    expect(find.text('3 requests have arrived'), findsNothing);
    final answer = ctx.server.answers[_mine];
    ctx.server.answers[_mine] = {'results': const []};
    await ctx.session.discover.refreshOwn();
    ctx.server.answers[_mine] = answer;
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(find.text('3 requests have arrived'), findsNothing);
    await ctx.finish();
  });

  testWidgets('songs leave room for messages, and switching them off silences the next one', (tester) async {
    final one = _loading(2);
    final two = _loading(3);
    final ctx = await startWith(
      tester,
      DiscoverServer([one, two], permissions: 32),
      answers: {
        'POST /Items/s1/PlaybackInfo': {'PlaySessionId': 'p1', 'MediaSources': newSong(1)['MediaSources']},
      },
    );
    await ctx.play(newSong(1));
    expect(ctx.session.player.hasVideo, isFalse);
    expect(ctx.session.player.isMoving, isTrue);
    one.arrive(testNow(tester));
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(find.text('Film 2 has arrived'), findsOneWidget);
    ctx.session.preferences.announcesArrivals.value = false;
    two.arrive(testNow(tester));
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(find.textContaining('has arrived'), findsNothing);
    ctx.session.preferences.announcesArrivals.value = true;
    await ctx.session.discover.refreshOwn();
    await ctx.settle();
    expect(find.textContaining('has arrived'), findsNothing);
    await ctx.finish();
  });

  testWidgets('a title page can hear of an arrival through the plugin before the next list is due', (tester) async {
    final wish = _loading(6);
    final server = DiscoverServer([wish], permissions: 32);
    final ctx = TestContext(tester, {
      ...newServerAnswers(),
      for (final entry in server.answers.entries)
        if (entry.key.startsWith('GET /api/v1/')) entry.key.replaceFirst('GET /', 'GET $throughServer/'): entry.value,
    });
    await ctx.start();
    final card = ctx.session.requests.cards[ctx.session.discover.entries.single.request.title]!;
    wish.arrive(testNow(tester));
    await ctx.session.requests.getTitle(card);
    await ctx.settle();
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    final list = ctx.session.discover.openList(RequestFilter.own);
    expect(list[0]!.standing, Standing.there);
    expect(ctx.askedSeerr, isEmpty);
    expect(ctx.server.requests.where((request) => request.uri.path.endsWith('/user/1/requests')), hasLength(1));
    await ctx.finish();
  });

  testWidgets('a fresh arrival while closed is announced once across restarts, an old one never', (tester) async {
    final wish = _loading(6);
    final old = _loading(7);
    final server = DiscoverServer([wish, old], permissions: 32);
    final first = await startWith(tester, server);
    final store = first.platform.store;
    await first.finish();
    await tester.pump(const Duration(days: 4));
    wish.arrive(testNow(tester).subtract(const Duration(days: 1)));
    old.arrive(testNow(tester).subtract(const Duration(days: 3)));
    final second = TestContext(tester, server.answers);
    second.platform.store.values.addAll(store.values);
    await second.start();
    expect(find.text('Film 6 has arrived'), findsOneWidget);
    expect(find.text('Film 7 has arrived'), findsNothing);
    await second.finish();
    final third = TestContext(tester, server.answers);
    third.platform.store.values.addAll(second.platform.store.values);
    await third.start();
    expect(find.textContaining('has arrived'), findsNothing);
    await third.finish();
  });
}
