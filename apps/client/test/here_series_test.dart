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

  testWidgets('has a picture that goes on counting without the server', (tester) async {
    final home = homeWith(tester, others: 1)..have(['season']);
    await leave(home);
    openHere(shellOf(home));
    await home.ctx.settle();
    expect(pictures(tester), [('series', 3, false)]);
    await watch(home, 'e1');
    expect(pictures(tester), [('series', 2, false)]);
    await watch(home, 'e2');
    expect(pictures(tester), [('series', 1, false)]);
    await home.ctx.shoot('watched-here');
    await home.finish();
  });

  testWidgets('counts as well on the picture of what is still on its way', (tester) async {
    final home = homeWith(tester)..have(['season'], missing: {'e2'}, isPaused: true);
    await leave(home);
    openHere(shellOf(home));
    await home.ctx.settle();
    expect(pictures(tester), [('season', 2, false), ('series', 2, false)]);
    await watch(home, 'e1');
    expect(pictures(tester), [('season', 1, false), ('series', 1, false)]);
    await home.finish();
  });
}
