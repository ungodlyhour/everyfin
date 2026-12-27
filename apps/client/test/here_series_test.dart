import 'package:client/components/item_card.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/downloads/here_view.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/open_item.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'downloads_home.dart';

/// A series on a phone, and what of it was watched there.
void main() {
  /// With one season of two episodes and [others] on the server alone.
  DownloadsHome homeWith(WidgetTester tester, {int others = 0}) {
    final home = DownloadsHome(tester);
    for (final id in ['series', 'season']) {
      home.items[id]!['UserData'] = {'Key': id, 'UnplayedItemCount': 2 + others, 'Played': false};
    }
    for (var i = 1; i <= 2; i++) {
      home.items['e$i']!['UserData'] = {'Key': 'series00100$i', 'Played': false};
    }
    return home;
  }

  Future<void> leave(DownloadsHome home) async {
    home.ctx.server.isAway = true;
    home.titles.source.isAway = true;
    await home.start();
    expect(home.ctx.session.isWithoutServer.value, isTrue);
  }

  Future<void> watch(DownloadsHome home, String id) async {
    await home.ctx.session.library.setPlayed(id, isPlayed: true);
    await home.ctx.settle();
  }

  /// How often the server was asked for all that is here.
  int comparisons(DownloadsHome home) => home.ctx.server
      .to('/Items')
      .where((request) => request.uri.queryParametersAll['ids']?.contains('e1') ?? false)
      .length;

  BuildContext shellOf(DownloadsHome home) => home.ctx.tester.element(find.byType(HomeShell, skipOffstage: false));

  /// What stands on the pictures of the series and its season.
  List<(String?, int, bool)> pictures(WidgetTester tester) => [
    for (final ItemPicture(:item) in tester.widgetList<ItemPicture>(find.byType(ItemPicture)))
      if (item.unplayedCount > 0 || item.isPlayed) (item.id, item.unplayedCount, item.isPlayed),
  ];

  testWidgets('still plays without the server once all of it was watched', (tester) async {
    final home = homeWith(tester)..have(['season']);
    await leave(home);
    openItem(shellOf(home), BaseItemDto(home.items['series']!));
    await home.ctx.settle();
    expect(find.text('Play S1 E1'), findsOneWidget);
    await watch(home, 'e1');
    expect(find.text('Play S1 E2'), findsOneWidget);

    await watch(home, 'e2');
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(find.text('Play S1 E1'), findsOneWidget);
    await home.ctx.shoot('finished-series');
    await home.finish();
  });

  testWidgets('counts only unwatched episodes on this phone', (tester) async {
    final home = homeWith(tester, others: 1)..have(['season']);
    await leave(home);
    openHere(shellOf(home));
    await home.ctx.settle();
    expect(pictures(tester), [('series', 2, false)]);
    await watch(home, 'e1');
    expect(pictures(tester), [('series', 1, false)]);
    await watch(home, 'e2');
    expect(pictures(tester), isEmpty);
    expect(home.here.find('series')!.unplayedCount, 1);
    await home.ctx.shoot('watched-here');
    await home.finish();
  });

  testWidgets('counts as well on the picture of what is still on its way', (tester) async {
    final home = homeWith(tester)..have(['season'], missing: {'e2'}, isPaused: true);
    await leave(home);
    openHere(shellOf(home));
    await home.ctx.settle();
    expect(pictures(tester), [('season', 2, false), ('series', 1, false)]);
    await watch(home, 'e1');
    expect(pictures(tester), [('season', 1, false)]);
    await home.finish();
  });

  group('with the server there', () {
    for (final (name, :here, :marked) in [
      ('its season is marked as a whole', here: 'season', marked: 'season'),
      ('one of it is watched that is not here, or on another device', here: 'e1', marked: 'series001003'),
    ]) {
      testWidgets('the number is new when $name', (tester) async {
        final home = homeWith(tester, others: 1)..have([here]);
        await home.start();
        expect(home.here.find('series')?.unplayedCount, 3);

        home.items['series']!['UserData'] = {'Key': 'series', 'UnplayedItemCount': 1, 'Played': false};
        home.ctx.session.changes.add(LibraryChange.marked({marked}));
        await home.ctx.settle();
        expect(home.here.find('series')?.unplayedCount, 1);
        await home.finish();
      });
    }

    testWidgets('nothing is asked about what is not here', (tester) async {
      final home = homeWith(tester)..have(['e1']);
      await home.start();
      final before = comparisons(home);
      home.ctx.session.changes.add(const LibraryChange.marked({'film0'}));
      await home.ctx.settle();
      expect(comparisons(home), before);
      await home.finish();
    });
  });

  testWidgets('has nobody look for the server when something is watched without it', (tester) async {
    final home = homeWith(tester)..have(['season']);
    await leave(home);
    final before = comparisons(home);
    await watch(home, 'e1');
    expect(comparisons(home), before);
    await home.finish();
  });
}
