import 'dart:async';

import 'package:client/components/option_menu.dart';
import 'package:client/components/row_list.dart';
import 'package:client/screens/downloads/here_view.dart';
import 'package:client/screens/downloads/take_along.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/item_menu.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'downloads_home.dart';
import 'harness.dart';
import 'night_home.dart';

const _keep = 'Keep the next episodes ready';
const _remove = 'Remove episodes once watched';

/// The next episodes of a series that somebody takes along: how many are to be ready, and what becomes of those they have seen.
void main() {
  BuildContext aroundOf(WidgetTester tester) => tester.element(find.byType(HomeShell, skipOffstage: false));

  Future<void> tap(TestContext ctx, Finder what) async {
    await ctx.fingers.tap(ctx.tester.getCenter(what.hitTestable().first));
    await ctx.settle();
  }

  Map<String, String?> rows(WidgetTester tester) => {
    for (final row in tester.widgetList<OptionRow>(find.byType(OptionRow).hitTestable()))
      row.option.label: row.option.detail,
  };

  Finder row(String label) => find.widgetWithText(OptionRow, label);

  Future<void> openMenu(DownloadsHome home, String id) async {
    unawaited(showItemMenu(aroundOf(home.ctx.tester), BaseItemDto(home.items[id]!)));
    await home.ctx.settle();
  }

  Iterable<(DownloadKind, String?)> wishesOf(PersonDownloads here) =>
      here.wishes.map((wish) => (wish.kind, wish.item.id));

  group('with an episode', () {
    testWidgets('come only once somebody wants them, and in the night like that', (tester) async {
      final home = await NightHome.start(tester);
      await home.take('e1', isAsked: true);
      await home.ctx.shoot('asked');
      expect(rows(tester)[_keep], 'Off');
      expect(rows(tester), isNot(contains(_remove)));

      await home.tap(row(_keep));
      expect(rows(tester).keys, ['Off', 'The next one', 'The next 2', 'The next 3', 'The next 5', 'The next 10']);
      await home.tap(find.text('The next 2'));
      expect((rows(tester)[_keep], rows(tester)[_remove]), ('The next 2 · More come overnight as you watch', 'Off'));
      expect(home.texts, says('Overnight, the first is ready by about 04:15 tomorrow, and the others after it.'));
      await home.tap(row(_remove));
      await home.ctx.shoot('sheet');

      await home.tap(home.button('Overnight'));
      expect(wishesOf(home.here), [(DownloadKind.title, 'e1'), (DownloadKind.next, 'series')]);
      final DownloadWish(:readyCount, :removesWatched) = home.here.wishes.last;
      expect((readyCount, removesWatched), (2, true));
      expect([for (final wish in home.nights.wishes) wish['source']], ['e1', 'e2']);
      expect(home.ctx.session.preferences.readyCount.value, 2);
      await home.finish();
    });

    testWidgets('are not asked about with one tap', (tester) async {
      final home = DownloadsHome(tester);
      await home.start();
      unawaited(takeAlong(aroundOf(tester), [BaseItemDto(home.items['e1']!)]));
      await home.ctx.settle();
      expect(find.byType(OptionRow), findsNothing);
      expect(wishesOf(home.here), [(DownloadKind.title, 'e1')]);
      await home.finish();
    });

    testWidgets('can be left out again before anything comes', (tester) async {
      final home = await NightHome.start(tester, quality: Quality.best);
      await home.take('e1', isAsked: true);
      expect(home.buttons, ['Download 4 MB']);
      await home.tap(row(_keep));
      await home.tap(find.text('The next 5'));
      expect(home.buttons, ['Download 8 MB']);
      expect(rows(tester)[_keep], 'The next 5 · More come as you watch');
      await home.tap(row(_keep));
      await home.tap(find.text('Off'));
      expect(home.buttons, ['Download 4 MB']);
      expect(rows(tester)[_keep], 'Off');
      await home.finish();
    });
  });

  testWidgets('have no size where all of them come with their season, in whatever quality', (tester) async {
    final home = await NightHome.start(tester);
    for (final id in ['e1', 'e2']) {
      (home.items[id]!['MediaSources']! as List<Map<String, Object?>>).single['Bitrate'] = 4000000;
    }
    await home.take('season');
    await home.tap(home.button('Now'));
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.here.titles, hasLength(2));

    await home.take('series', isAsked: true);
    await home.tap(row(_keep));
    await home.tap(find.text('As it is on your server'));
    await home.ctx.shoot('with-season');
    expect(home.buttons, ['Download']);
    expect(home.texts, says('Episodes that are here already, or on their way, stay as they are.'));
    expect(home.texts, isNot(says('You have seen every episode')));
    await home.finish();
  });

  testWidgets('one that came by itself as well goes at once, and stays away', (tester) async {
    final home = DownloadsHome(tester)..have(['e1', 'series']);
    await home.start();
    await openMenu(home, 'e1');
    await tap(home.ctx, find.text('On this phone'));
    await tap(home.ctx, find.text('Remove'));
    expect(home.here.titles.map((title) => title.id), ['e2']);
    final DownloadWish(:kind, :refused) = home.here.wishes.single;
    expect((kind, refused.single), (DownloadKind.next, 'e1'));
    await home.finish();
  });

  testWidgets('of a series are as many as somebody last wanted', (tester) async {
    final home = DownloadsHome(tester);
    await home.start();
    final series = BaseItemDto(home.items['series']!);
    unawaited(takeAlong(aroundOf(tester), [series]));
    await home.ctx.settle();
    expect(rows(tester)[_keep], 'The next 3 · More come as you watch');
    await tap(home.ctx, row(_keep));
    expect(home.here.wishes.single.readyCount, 3);

    await openMenu(home, 'series');
    await tap(home.ctx, find.text(_keep));
    await tap(home.ctx, find.text('The next one'));
    expect(home.here.wishes.single.readyCount, 1);
    await home.here.removeAll();
    unawaited(takeAlong(aroundOf(tester), [series]));
    await home.ctx.settle();
    expect(rows(tester)[_keep], 'The next one · More come as you watch');
    await home.finish();
  });

  group('the menu of a series', () {
    testWidgets('says nothing of them while none of it is here', (tester) async {
      final home = DownloadsHome(tester)..have(['film1']);
      await home.start();
      for (final id in ['series', 'e1', 'film1']) {
        await openMenu(home, id);
        expect(find.text(_keep), findsNothing, reason: id);
        await home.ctx.press([LogicalKeyboardKey.escape]);
      }
      await home.finish();
    });

    testWidgets('has them kept ready from then on, in the quality of what is here, and turns that off', (tester) async {
      final home = DownloadsHome(tester)..have(['e1']);
      await home.start();
      await openMenu(home, 'e1');
      expect(find.text(_remove), findsNothing);
      await tap(home.ctx, find.text(_keep));
      await tap(home.ctx, find.text('The next 3'));
      expect(wishesOf(home.here), [(DownloadKind.title, 'e1'), (DownloadKind.next, 'series')]);
      expect(home.here.wishes.last.titles, hasLength(2));

      await openMenu(home, 'series');
      await tap(home.ctx, find.text(_remove));
      expect(home.here.wishes.last.removesWatched, isTrue);
      await openMenu(home, 'season');
      await tap(home.ctx, find.text(_remove));
      expect(home.here.wishes.last.removesWatched, isFalse);

      await openMenu(home, 'series');
      await tap(home.ctx, find.text(_keep));
      await tap(home.ctx, find.text('Off'));
      expect(home.here.wishes.last.isMovingOn, isFalse);
      expect(home.here.titles, hasLength(2));
      await openMenu(home, 'series');
      expect((find.text('Off').evaluate().length, find.text(_remove).evaluate().length), (1, 0));
      await home.finish();
    });

    testWidgets('offers as many as are ready of this one, whatever was wanted of another', (tester) async {
      final home = DownloadsHome.converting(tester)..have(['series']);
      await home.start();
      home.ctx.session.preferences.readyCount.value = 1;
      unawaited(takeAlong(aroundOf(tester), [BaseItemDto(home.items['series']!)], isAsked: true));
      await home.ctx.settle();
      expect(rows(tester)[_keep], 'The next 3 · More come as you watch');
      await tap(home.ctx, row(_keep));
      expect(rows(tester)[_keep], 'The next 3 · More come as you watch');
      expect(rows(tester), contains('As it is on your server'));
      await home.finish();
    });

    testWidgets('goes by what holds on this device until somebody says otherwise', (tester) async {
      final home = DownloadsHome(tester)..have(['series']);
      home.ctx.services.preferences.removesWatched.value = true;
      await home.start();
      await openMenu(home, 'series');
      expect(find.text('On'), findsOneWidget);
      await tap(home.ctx, find.text(_remove));
      expect(home.here.wishes.single.removesWatched, isFalse);
      await home.finish();
    });
  });

  group('on the page of the device', () {
    Future<List<(String, String?)>> openPage(DownloadsHome home) async {
      openHere(aroundOf(home.ctx.tester));
      await home.ctx.settle();
      final rows = home.ctx.tester.widgetList<PictureRow>(find.byType(PictureRow));
      return [for (final row in rows) (row.title, row.detail)];
    }

    testWidgets('it says of a series that they are kept ready', (tester) async {
      final home = DownloadsHome(tester)..have(['series']);
      await home.start();
      expect(await openPage(home), contains(('Harbour Lights', '2 episodes · 8 MB · keeps 3 ready · H.264 · 1080p')));
      await home.finish();
    });

    testWidgets('they have no second line while they come with their season', (tester) async {
      final home = DownloadsHome(tester)..have(['season', 'series'], missing: {'e2'}, isPaused: true);
      await home.start();
      final rows = await openPage(home);
      expect([for (final (title, _) in rows) title], ['Harbour Lights · Season 1', 'Harbour Lights']);
      await home.here.remove(home.here.wishes.first);
      await home.ctx.settle();
      expect(find.text('1 of 2 · Paused'), findsOneWidget);
      await home.finish();
    });
  });
}
