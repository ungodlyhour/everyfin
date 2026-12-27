import 'dart:async';

import 'package:client/platform/platform.dart';
import 'package:client/screens/connect_screen.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/screens/people_screen.dart';
import 'package:client/screens/person_sheet.dart';
import 'package:client/screens/sign_in_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

/// The app in the window of a browser on a computer.
void main() {
  final films = {'Id': 'films', 'Name': 'Films', 'Type': 'CollectionFolder', 'CollectionType': 'movies'};
  final server = ServerInfo(id: 's1', name: 'Home', version: '12.4.0', baseUrl: Uri.parse('http://server'));

  Future<(TestContext, FakeBrowserPage)> open(
    WidgetTester tester, {
    String address = '',
    bool isSignedIn = true,
    ServerInfo? server,
  }) async {
    final ctx = TestContext(tester, {
      'GET /UserViews': newPage([films]),
      for (var id = 1; id <= 3; id++) 'GET /Items/m$id': newFilm(id),
    });
    final page = ctx.platform.page = FakeBrowserPage(address: address, server: server);
    ctx.platform.wayOut = Observable(false);
    await ctx.begin(isSignedIn: isSignedIn, window: const Size(1280, 800));
    ctx.platform.backAtStart = BackAtStart.hides;
    await ctx.openApp();
    return (ctx, page);
  }

  BuildContext pagesOf(WidgetTester tester) => tester.element(find.byType(HomeShell, skipOffstage: false));

  Future<void> openFilm(TestContext ctx, int id) async {
    openItem(pagesOf(ctx.tester), BaseItemDto(newFilm(id)));
    await ctx.settle();
  }

  testWidgets('the first page has nothing to say, and the browser leads away from it', (tester) async {
    final (ctx, page) = await open(tester);

    expect(page.addresses, ['']);
    await ctx.finish();
  });

  testWidgets('a title has an address of its own, and what lies over it has the same', (tester) async {
    final (ctx, page) = await open(tester);

    await openFilm(ctx, 1);
    expect(page.addresses, ['', 'title/s1/m1']);
    openPersonMenu(tester.element(find.byType(DetailsScreen))).ignore();
    await ctx.settle();

    expect(page.addresses, ['', 'title/s1/m1', 'title/s1/m1']);
    await ctx.finish();
  });

  testWidgets('each page stays the same one for as long as it is there', (tester) async {
    final (ctx, page) = await open(tester);
    await openFilm(ctx, 1);
    final before = [...page.pages];
    await openFilm(ctx, 2);

    expect([for (final page in page.pages.take(2)) page.key], [for (final page in before) page.key]);
    await ctx.finish();
  });

  testWidgets('going back in the browser closes the page in front', (tester) async {
    final (ctx, page) = await open(tester);
    await openFilm(ctx, 1);

    var left = <String>[];
    unawaited(page.goBack().then((_) => left = page.addresses));
    await ctx.settleMessages();
    await ctx.settle();
    expect(left, [''], reason: 'the browser goes by this as soon as it is told that it is done');

    expect(find.byType(DetailsScreen), findsNothing);
    await ctx.finish();
  });

  testWidgets('another place has its address, and one step to go back from', (tester) async {
    final (ctx, page) = await open(tester);

    await ctx.openPlace('Settings');
    expect(page.addresses, ['place/settings', 'place/settings']);
    ctx.session.places.add(Place.home);
    await ctx.settle();

    expect(page.addresses, ['']);
    await ctx.finish();
  });

  testWidgets('nobody is there for the browser while the app asks who is', (tester) async {
    final (ctx, page) = await open(tester);
    expect(page.isStillThere(), isTrue);

    await ctx.services.accounts.activate(null);

    expect(page.isStillThere(), isFalse);
    await ctx.finish();
  });

  testWidgets('whoever has something playing is still there after hours, and nobody is without that', (tester) async {
    final (ctx, page) = await open(tester);
    final accounts = ctx.services.accounts;
    await accounts.update(accounts.active.value!, (known) => known.copyWith(pin: () => '1234'));
    ctx.services.noticePress(ctx.session);
    final film = ctx.services.idle.stayAwake();
    await tester.pump(visitLimit);
    expect(page.isStillThere(), isTrue);

    film();
    await tester.pump(visitLimit);

    expect(page.isStillThere(), isFalse);
    await ctx.finish();
  });

  group('opened at an address', () {
    testWidgets('it is where that leads: a place', (tester) async {
      final (ctx, page) = await open(tester, address: 'place/settings');

      expect(page.addresses, ['place/settings', 'place/settings']);
      expect(find.text('Display'), findsWidgets);
      await ctx.finish();
    });

    testWidgets('a library, which only the server knows', (tester) async {
      final (ctx, page) = await open(tester, address: 'place/films');

      expect(page.addresses, ['place/films', 'place/films']);
      await ctx.finish();
    });

    testWidgets('a place that is no longer there is the first page', (tester) async {
      final (ctx, _) = await open(tester, address: 'place/gone');

      expect(find.byType(HomeShell), findsOneWidget);
      expect(tester.takeException(), isNull);
      await ctx.finish();
    });

    testWidgets('a title, over the first page', (tester) async {
      final (ctx, page) = await open(tester, address: 'title/s1/m1');

      expect(find.byType(DetailsScreen), findsOneWidget);
      expect(page.addresses, ['', 'title/s1/m1']);
      await ctx.finish();
    });
  });

  testWidgets('an address that somebody comes to later opens as well', (tester) async {
    final (ctx, page) = await open(tester);
    await openFilm(ctx, 1);

    page.open('place/settings');
    await ctx.settle();
    expect(page.addresses, ['place/settings', 'place/settings']);
    page.open('title/s1/m2');
    await ctx.settle();
    expect(page.addresses.last, 'title/s1/m2');
    page.open('');
    await ctx.settle();

    expect(page.addresses, ['']);
    await ctx.finish();
  });

  testWidgets('somebody else starts at the first page', (tester) async {
    final (ctx, page) = await open(tester);
    await ctx.openPlace('Settings');

    await ctx.services.accounts.activate(null);
    await ctx.settle();
    expect(find.byType(PeopleScreen), findsOneWidget);
    expect(page.addresses, ['']);
    await ctx.services.accounts.activate(ctx.services.accounts.all.value.single);
    await ctx.settle();

    expect(page.addresses, ['']);
    await ctx.finish();
  });

  for (final (what, key, left) in [
    ('whoever signs out in another tab is', AccountStore.accountsKey, '[]'),
    ('with all that the browser has kept everybody is', null, null),
  ]) {
    testWidgets('$what out here too', (tester) async {
      final (ctx, page) = await open(tester);

      await ctx.platform.store.write(AccountStore.accountsKey, left);
      page.otherTab.add(key);
      await ctx.settle();

      expect(find.byType(HomeShell), findsNothing);
      expect(ctx.services.accounts.all.value, isEmpty);
      await ctx.finish();
    });
  }

  group('without anybody here', () {
    testWidgets('a page that a server hands out goes straight to signing in there', (tester) async {
      final (ctx, _) = await open(tester, isSignedIn: false, server: server);

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Another server'), findsNothing);
      await ctx.finish();
    });

    testWidgets('any other page asks for a server', (tester) async {
      final (ctx, _) = await open(tester, isSignedIn: false);

      expect(find.byType(ConnectScreen), findsOneWidget);
      await ctx.finish();
    });
  });
}
