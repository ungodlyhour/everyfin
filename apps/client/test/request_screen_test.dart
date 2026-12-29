import 'dart:async';

import 'package:client/screens/requests/outside_screen.dart';
import 'package:client/screens/requests/request_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'discover_server.dart';
import 'harness.dart';
import 'home_view_test.dart' show highlighted;

void main() {
  testWidgets('says who asked, with which account, and how much would come', (tester) async {
    final ctx = await openDiscover(
      tester,
      DiscoverServer([
        Wish(1, askerName: 'moviefan', askerMail: 'ann@example.org', seasons: [1, 2], is4k: true),
      ]),
    );
    expect(find.text('moviefan · 20 episodes · In 4K'), findsOneWidget);

    await ctx.press([select]);

    expect(find.byType(RequestScreen), findsOneWidget);
    expect(find.text('moviefan would like Seasons 1–2. Requested on 30 December.'), findsOneWidget);
    expect(find.text('20 episodes · In 4K · ann@example.org'), findsOneWidget);
    expect(find.text('What 1 is about.'), findsOneWidget);
    expect(ctx.isHighlighted('Approve'), isTrue);
    await ctx.shoot('request');

    await ctx.press([down]);
    expect(ctx.isHighlighted('Season 1 · 10 episodes'), isTrue);
    await ctx.shoot('request-seasons');
    await ctx.finish();
  });

  testWidgets('fits a phone', (tester) async {
    final ctx = await startWith(
      tester,
      DiscoverServer([
        Wish(1, askerName: 'moviefan', askerMail: 'ann@example.org', seasons: [1, 2]),
      ]),
      phone: const Size(390, 844),
    );
    await ctx.openPlace('Libraries');
    ctx.services.hands!.useFinger();
    for (final name in ['Discover', 'Serial 1']) {
      await ctx.fingers.tap(tester.getCenter(find.text(name).last));
      await ctx.settle();
    }

    expect(find.byType(RequestScreen), findsOneWidget);
    expect(find.text('20 episodes · ann@example.org'), findsOneWidget);
    await ctx.shoot('request-phone');
    await ctx.finish();
  });

  testWidgets('has no gap where nobody says who it was', (tester) async {
    final ctx = await openDiscover(tester, DiscoverServer([Wish(1, askerName: '')]));
    expect(find.text('Someone'), findsOneWidget);

    await ctx.press([select]);

    expect(find.text('Someone would like this. Requested on 30 December.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('asks nothing about what somebody has decided since the list came', (tester) async {
    final server = DiscoverServer([Wish(1), Wish(2)]);
    final ctx = await openDiscover(tester, server);
    server.wishes.first.status = 2;

    await ctx.press([select]);

    expect(find.text('Someone has already decided this'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    expect(ctx.isHighlighted('Details'), isTrue);
    await ctx.finish();
  });

  testWidgets('still waits when only the library answers about the title', (tester) async {
    final server = DiscoverServer([Wish(1), Wish(2)]);
    final ctx = await openDiscover(tester, server);
    ctx.server.answers
      ..['GET /api/v1/movie/1'] = const ServerUnreachable('silent')
      ..['GET /Items'] = newPage([
        {
          'Id': 'ours',
          'Name': 'Wish 1',
          'Type': 'Movie',
          'ProviderIds': {'Tmdb': '1'},
        },
      ]);

    await ctx.press([select]);

    expect(find.text('Someone has already decided this'), findsNothing);
    expect(ctx.isHighlighted('Approve'), isTrue);
    await ctx.back();
    expect(highlighted(tester), 'Wish 1');
    expect(find.text('Ann 2'), findsNWidgets(2), reason: 'It is still in the row');
    await ctx.finish();
  });

  testWidgets('is about the seasons that are asked for by now', (tester) async {
    final seasons = [1];
    final ctx = await openDiscover(tester, DiscoverServer([Wish(1, seasons: seasons)]));
    seasons.add(3);

    await ctx.press([select]);

    expect(find.text('Ann 2 would like Seasons 1, 3. Requested on 30 December.'), findsOneWidget);
    expect(find.text('20 episodes'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('of a film that is there already stays open when nobody answers', (tester) async {
    final ctx = await openDiscover(tester, DiscoverServer([Wish(1, mediaStatus: 5), Wish(2)]));
    ctx.server.answers['POST /api/v1/request/99/approve'] = const ServerUnreachable('silent');

    await ctx.press([select, select]);

    expect(find.byType(RequestScreen), findsOneWidget);
    expect(ctx.isHighlighted('Approve'), isTrue);
    await ctx.finish();
  });

  testWidgets('hears of a decision that came through although nobody answered', (tester) async {
    final server = DiscoverServer([Wish(1), Wish(2)]);
    final ctx = await openDiscover(tester, server);
    final held = Completer<Object?>();
    ctx.server.answers['POST /api/v1/request/99/approve'] = held;
    await ctx.press([select, select]);

    server.wishes.first.status = 2;
    held.completeError(const ServerUnreachable('silent'));
    await ctx.settle();

    expect(find.byType(RequestScreen), findsOneWidget);
    expect(find.text('Someone has already decided this'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    await ctx.finish();
  });

  testWidgets('leaves with whoever does not wait for the answer', (tester) async {
    final server = DiscoverServer([Wish(1), Wish(2)]);
    final ctx = await openDiscover(tester, server);
    final held = Completer<Object?>();
    ctx.server.answers['POST /api/v1/request/99/approve'] = held;

    await ctx.press([select, select]);
    await ctx.back();
    expect(find.byType(RequestScreen), findsNothing);

    server.wishes.first.status = 2;
    held.complete(server.wishes.first.answer);
    await ctx.settle();
    expect(highlighted(tester), 'Wish 2');
    await ctx.finish();
  });

  testWidgets('has nothing left to press when it was opened again before the answer came', (tester) async {
    final server = DiscoverServer([Wish(1), Wish(2)]);
    final ctx = await openDiscover(tester, server);
    final held = Completer<Object?>();
    ctx.server.answers['POST /api/v1/request/99/approve'] = held;
    await ctx.press([select, select]);
    await ctx.back();
    await ctx.press([select]);
    expect(ctx.isHighlighted('Approve'), isTrue);

    held.complete(server.wishes.first.answer);
    await ctx.settle();

    expect(find.byType(RequestScreen), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    expect(ctx.isHighlighted('Details'), isTrue);
    await ctx.finish();
  });

  testWidgets('is never about another one that has its number by now', (tester) async {
    final server = DiscoverServer([Wish(1), Wish(2)]);
    final ctx = await openDiscover(tester, server);
    server.wishes.first.askedLongAgo();

    await ctx.press([select]);

    expect(find.text('Someone has already decided this'), findsOneWidget);
    expect(find.text('Approve'), findsNothing);
    await ctx.finish();
  });

  testWidgets('leads to the page of the title, and Back from there out of both', (tester) async {
    final ctx = await openDiscover(tester, DiscoverServer([Wish(1)]));

    await ctx.press([select, right, right, select]);
    expect(find.byType(OutsideScreen), findsOneWidget);
    expect(find.byType(RequestScreen), findsNothing);

    await ctx.back();
    expect(highlighted(tester), 'Wish 1');
    await ctx.finish();
  });
}
