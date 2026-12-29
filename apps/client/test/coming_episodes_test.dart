import 'package:client/components/item_card.dart';
import 'package:client/icons.dart';
import 'package:client/screens/details/season_screen.dart';
import 'package:client/screens/requests/outside_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'outside.dart';
import 'outside_server.dart';
import 'seerr_server.dart';

const _phone = Size(390, 844);

const _series = <String, Object?>{
  'Id': 'series',
  'Name': 'Harbour Lights',
  'Type': 'Series',
  'ProviderIds': {'Tmdb': '12'},
};

const _season = <String, Object?>{
  'Id': 'season1',
  'Name': 'Season 1',
  'Type': 'Season',
  'IndexNumber': 1,
  'SeriesId': 'series',
};

Map<String, Object?> _episode(int number, {bool isMissing = false}) => {
  ...newFilm(number),
  'Id': 'e$number',
  'Name': 'Night $number',
  'Type': 'Episode',
  'SeriesId': 'series',
  'SeasonId': 'season1',
  'IndexNumber': number,
  'ParentIndexNumber': 1,
  if (isMissing) 'LocationType': 'Virtual',
};

Map<String, Object?> _coming(int season, int number, {String timeLeft = '00:06:00', String status = 'downloading'}) => {
  ...halfThere,
  'downloadId': '$season $number',
  'status': status,
  'timeLeft': timeLeft,
  'episode': {'seasonNumber': season, 'episodeNumber': number, 'title': number == 7 ? 'TBA' : 'Night $number'},
};

void main() {
  /// The library has the first and the third of the first season, and knows that the fifth is missing.
  Map<String, Object?> ownSeries(List<Map<String, Object?>> episodes) => {
    'GET /Items/series': _series,
    'GET /Items/season1': _season,
    'GET /Shows/series/Seasons': newPage([_season]),
    'GET /Shows/series/Episodes': (ApiRequest _) => newPage(episodes),
  };

  OutsideServer serverWith(List<Map<String, Object?>> downloads) => OutsideServer(
    series: newMedia(4, seasons: {1: 4}, downloads: downloads),
  );

  int asked(TestContext ctx) => ctx.askedSeerr.where((path) => path == 'GET /tv/12').length;

  List<String> cards(WidgetTester tester) => [
    for (final card in tester.widgetList<ItemCard>(find.byType(ItemCard)))
      if (card.item.type == BaseItemKind.episode) card.item.name ?? '',
  ];

  group('the page of a title that is not here', () {
    for (final (where, phone) in [('a TV', null), ('a phone', _phone)]) {
      testWidgets('has the episodes on their way by season on $where', (tester) async {
        final server = OutsideServer(
          series: newMedia(
            3,
            requests: [
              newRequestAnswer(2, seasons: [1, 2]),
            ],
            downloads: [
              _coming(2, 1, timeLeft: '02:00:00'),
              _coming(1, 2, status: 'paused'),
              _coming(1, 1),
            ],
          ),
        );
        final ctx = await openOutside(tester, server, item: newOutsideSeries(), phone: phone);

        expect(find.text('Season 1, on its way'), findsOneWidget);
        expect(find.text('Season 2, on its way'), findsOneWidget);
        expect(find.text('Episode 1 · Night 1'), findsNWidgets(2));
        expect(find.text('On its way · 40% · in about 8 minutes'), findsOneWidget);
        expect(find.text('Paused · 40%'), findsOneWidget);
        expect(find.byType(ProgressLine), findsNWidgets(4));
        await ctx.shoot('coming-outside $where');

        await ctx.press([down, right, select]);
        expect(find.text('Season 1 · Episode 2'), findsOneWidget);
        expect(find.text('Paused: 40%. Whoever runs your server can let it go on.'), findsOneWidget);
        await ctx.finish();
      });
    }

    testWidgets('says that there may be more than the service was told', (tester) async {
      final server = OutsideServer(
        series: newMedia(
          3,
          requests: [
            newRequestAnswer(2, seasons: [1]),
          ],
          downloads: [for (var number = 1; number <= 10; number++) _coming(1, number)],
        ),
      );
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      expect(find.textContaining('There may be more', findRichText: true), findsOneWidget);
      expect(find.textContaining('at least 10 episodes of Season 1'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('follows them also when some of it is there already', (tester) async {
      final server = OutsideServer(series: newMedia(4, downloads: [_coming(1, 2)]));
      final ctx = await openOutside(tester, server, item: newOutsideSeries());
      expect(find.text('On its way · 40% · in about 8 minutes'), findsOneWidget);

      server.series = newMedia(4, downloads: [_coming(1, 2, status: 'paused')]);
      await ctx.settle(titleRefresh);

      expect(find.text('Paused · 40%'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has none of what nobody wants any more', (tester) async {
      final server = OutsideServer(series: newMedia(1, downloads: [_coming(1, 1)]));
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      expect(find.textContaining('on its way'), findsNothing);
      await ctx.finish();
    });
  });

  group('the page of a series of the library', () {
    final some = [_coming(1, 2), _coming(1, 4, status: 'queued', timeLeft: '00:00:00'), _coming(1, 5), _coming(3, 1)];

    for (final (where, phone) in [('a TV', null), ('a phone', _phone)]) {
      testWidgets('the minutes beside an episode go down on $where', (tester) async {
        final ctx = await openOutside(
          tester,
          serverWith([_coming(1, 2, timeLeft: '00:00:08')]),
          item: const BaseItemDto(_series),
          answers: ownSeries([_episode(1)]),
          phone: phone,
        );
        if (phone == null) {
          await ctx.press([down, down]);
        }
        expect(find.textContaining('in about 3 minutes'), findsOneWidget);
        await ctx.settle(const Duration(seconds: 58));
        expect(find.textContaining('in about 2 minutes'), findsOneWidget);
        await ctx.finish();
      });
    }

    for (final (where, phone, name) in [
      ('a TV', null, 'S1 E7 · On its way · in about 8 minutes'),
      ('a phone', _phone, 'Episode 7'),
    ]) {
      testWidgets('calls one without a name by its number on $where', (tester) async {
        final ctx = await openOutside(
          tester,
          serverWith([_coming(1, 7)]),
          item: const BaseItemDto(_series),
          answers: ownSeries([_episode(1)]),
          phone: phone,
        );

        expect(find.text('Episode 7'), findsOneWidget);
        expect(find.text(name), findsOneWidget);
        await ctx.finish();
      });
    }

    testWidgets('has the episodes on their way where they belong, and those of other seasons below', (tester) async {
      final ctx = await openOutside(
        tester,
        serverWith([...some, _coming(1, 3)]),
        item: const BaseItemDto(_series),
        answers: ownSeries([_episode(1), _episode(3), _episode(5, isMissing: true)]),
      );

      expect(cards(tester), ['Night 1', 'Night 2', 'Night 3', 'Night 4', 'Night 5']);
      expect(find.text('S1 E2 · On its way · in about 8 minutes'), findsOneWidget);
      expect(find.text('S1 E4 · Waits its turn'), findsOneWidget);
      expect(find.text('S1 E5 · On its way · in about 8 minutes'), findsOneWidget);
      expect(find.text('Missing'), findsNothing);
      expect(find.byIcon(AppIcons.onItsWay), findsNWidgets(3));
      await ctx.shoot('coming-series a TV');

      await ctx.press([down, down, right, select]);
      expect(find.text('Season 1 · Episode 2'), findsOneWidget);
      expect(find.text('On its way: 40%. You can watch it in about 8 minutes, at 00:09.'), findsOneWidget);
      await ctx.hold(select);
      expect(find.text('Season 1 · Episode 2'), findsOneWidget);
      await ctx.press([down]);
      expect(find.text('Season 3, on its way'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has them below each other on a phone', (tester) async {
      final ctx = await openOutside(
        tester,
        serverWith(some),
        item: const BaseItemDto(_series),
        answers: ownSeries([_episode(1), _episode(3)]),
        phone: _phone,
      );

      expect(find.text('2. Night 2'), findsOneWidget);
      expect(find.text('On its way · in about 8 minutes'), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('2. Night 2')).dy,
        inExclusiveRange(tester.getTopLeft(find.text('1. Night 1')).dy, tester.getTopLeft(find.text('3. Night 3')).dy),
      );
      await ctx.shoot('coming-series a phone');

      await tester.tap(find.text('2. Night 2'));
      await ctx.settle();
      expect(find.text('Season 1 · Episode 2'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('follows them, until they are there', (tester) async {
      final episodes = [_episode(1)];
      final server = serverWith([_coming(1, 2)]);
      final ctx = await openOutside(tester, server, item: const BaseItemDto(_series), answers: ownSeries(episodes));
      final first = asked(ctx);

      server.series = newMedia(4, downloads: [_coming(1, 2, status: 'completed')]);
      await ctx.settle(titleRefresh);
      expect(asked(ctx), first + 1);
      expect(find.text('S1 E2 · Getting ready · in about 2 minutes'), findsOneWidget);

      episodes.add(_episode(2));
      server.series = newMedia(5);
      ctx.session.library.markChanged();
      await ctx.settle();
      expect(cards(tester), ['Night 1', 'Night 2']);
      await ctx.settle(titleRefresh);
      expect(find.textContaining('Getting ready'), findsNothing);

      final after = asked(ctx);
      await ctx.settle(titleRefresh * 3);
      expect(asked(ctx), after);
      await ctx.finish();
    });

    testWidgets('has those that come only in 4K, and follows them', (tester) async {
      final server = OutsideServer(series: newMedia(4, status4k: 4, downloads4k: [_coming(1, 2), _coming(1, 3)]));
      final ctx = await openOutside(
        tester,
        server,
        item: const BaseItemDto(_series),
        answers: ownSeries([_episode(1), _episode(3)]),
      );
      expect(find.text('S1 E2 · On its way · in about 8 minutes'), findsOneWidget);
      expect(cards(tester), ['Night 1', 'Night 2', 'Night 3']);

      server.series = newMedia(4, status4k: 4, downloads4k: [_coming(1, 2, status: 'paused')]);
      await ctx.settle(titleRefresh);

      expect(find.text('S1 E2 · Paused'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has none any more once nobody wants them', (tester) async {
      final server = OutsideServer(
        series: newMedia(
          3,
          requests: [
            newRequestAnswer(2, seasons: [1]),
          ],
          downloads: [_coming(1, 2)],
        ),
      );
      final ctx = await openOutside(
        tester,
        server,
        item: const BaseItemDto(_series),
        answers: ownSeries([_episode(1)]),
      );
      expect(cards(tester), ['Night 1', 'Night 2']);

      server.series = newMedia(1, downloads: [_coming(1, 2)]);
      await ctx.settle(titleRefresh);
      expect(cards(tester), ['Night 1']);

      final after = asked(ctx);
      await ctx.settle(titleRefresh * 2);
      expect(asked(ctx), after);
      await ctx.finish();
    });

    testWidgets('asks once when nothing is on its way', (tester) async {
      final ctx = await openOutside(
        tester,
        serverWith(const []),
        item: const BaseItemDto(_series),
        answers: ownSeries([_episode(1)]),
      );

      await ctx.settle(titleRefresh * 3);

      expect(asked(ctx), 1);
      expect(cards(tester), ['Night 1']);
      await ctx.finish();
    });
  });

  group('the page of a season', () {
    testWidgets('has them where they belong, and counts what is here', (tester) async {
      final ctx = await openOutside(
        tester,
        serverWith([_coming(1, 2), _coming(3, 1)]),
        item: const BaseItemDto(_season),
        answers: ownSeries([_episode(1), _episode(3)]),
      );

      expect(find.byType(SeasonScreen), findsOneWidget);
      expect(find.text('2. Night 2'), findsOneWidget);
      expect(find.text('On its way · in about 8 minutes'), findsOneWidget);
      expect(find.textContaining('2 episodes'), findsOneWidget);
      await ctx.shoot('coming-season a TV');

      await ctx.press([down, select]);
      expect(find.text('Season 1 · Episode 2'), findsOneWidget);
      expect(find.byType(OutsideScreen), findsNothing);
      await ctx.finish();
    });

    for (final (name, media, episodes) in [
      ('has those that come only in 4K', newMedia(4, status4k: 4, downloads4k: [_coming(1, 2)]), findsOneWidget),
      ('has none that nobody wants any more', newMedia(1, downloads: [_coming(1, 2)]), findsNothing),
    ]) {
      testWidgets(name, (tester) async {
        final ctx = await openOutside(
          tester,
          OutsideServer(series: media),
          item: const BaseItemDto(_season),
          answers: ownSeries([_episode(1)]),
        );

        expect(find.text('2. Night 2'), episodes);
        await ctx.finish();
      });
    }

    testWidgets('asks nobody without the service', (tester) async {
      final ctx = TestContext(tester, ownSeries([_episode(1)]));
      await ctx.start();
      await ctx.openPage(const BaseItemDto(_season));

      await ctx.settle(titleRefresh);

      expect(ctx.askedSeerr, isEmpty);
      await ctx.finish();
    });
  });
}
