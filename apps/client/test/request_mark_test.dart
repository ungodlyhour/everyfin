import 'dart:async';

import 'package:client/components/item_card.dart';
import 'package:client/icons.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/requests/outside_list.dart';
import 'package:client/screens/requests/outside_screen.dart';
import 'package:client/screens/requests/request_actions.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'outside.dart';
import 'outside_server.dart';
import 'seerr_server.dart';

void main() {
  final ours = {
    ...newFilm(1),
    'Name': 'Low Tide',
    'ProviderIds': {'Tmdb': '11'},
  };

  Future<TestContext> openRow(WidgetTester tester, OutsideServer server, {BaseItemDto? item}) async {
    final ctx = TestContext(tester, server.answers);
    await ctx.connectSeerr();
    await ctx.start();
    await ctx.openRow([item ?? newOutsideFilm()]);
    return ctx;
  }

  group('a card says in a sign and a word how it stands with', () {
    final cases = [
      ('something free', null, AppIcons.add, '2019'),
      ('something that waits', newMedia(2), AppIcons.schedule, 'Requested · 2019'),
      ('something approved', newMedia(3), AppIcons.schedule, 'Approved · 2019'),
      ('a download', newMedia(3, downloads: [halfThere]), AppIcons.onItsWay, 'in about 8 minutes'),
      ('something partly there', newMedia(4), null, 'Partly there · 2019'),
      ('something there', newMedia(5), null, '2019'),
      ('something declined', newMedia(1, requests: [newRequestAnswer(3)]), AppIcons.add, '2019'),
      ('something blocked', newMedia(6), null, '2019'),
    ];
    for (final (name, media, sign, detail) in cases) {
      testWidgets(name, (tester) async {
        final ctx = await openRow(tester, OutsideServer(film: media));

        final signs = find.descendant(of: find.byType(ItemPicture), matching: find.byType(Icon));
        expect(tester.widgetList<Icon>(signs).map((icon) => icon.icon).where((icon) => icon != AppIcons.movie), [
          ?sign,
        ]);
        if (sign == AppIcons.add) {
          expect(tester.widget<Icon>(find.byIcon(AppIcons.add).first).semanticLabel, 'Not in your library');
        }
        expect(find.text(detail), findsOneWidget);
        expect(find.byType(ProgressLine), sign == AppIcons.onItsWay ? findsOneWidget : findsNothing);
        await ctx.finish();
      });
    }
  });

  testWidgets('a grid counts down without a new answer or rebuilding the pictures', (tester) async {
    final server = OutsideServer(
      film: newMedia(
        3,
        downloads: [
          {...halfThere, 'timeLeft': '00:00:20'},
        ],
      ),
    );
    final ctx = TestContext(tester, server.answers);
    await ctx.connectSeerr();
    await ctx.start();
    final item = newOutsideFilm();
    await ctx.session.requests.getTitle(item);
    openOutsideList(tester.element(find.byType(HomeShell)), title: 'Films', items: PagedList.of([item]));
    await ctx.settle();
    expect(find.text('in about 3 minutes'), findsOneWidget);
    final picture = tester.widget<ItemPicture>(find.byType(ItemPicture));
    for (final shown in ['in about 2 minutes', 'in about a minute']) {
      await ctx.settle(const Duration(minutes: 1));
      expect(find.text(shown), findsOneWidget);
    }
    await ctx.settle(const Duration(minutes: 1));
    expect(find.text('On its way · 40%'), findsOneWidget);
    expect(tester.widget<ItemPicture>(find.byType(ItemPicture)), same(picture));
    expect(ctx.server.to('/api/v1/movie/11'), hasLength(1));
    await ctx.finish();
  });

  group('for someone with tags, a card of something', () {
    for (final (name, media, sign, detail) in [
      ('that is kept from them has a lock', newMedia(5, serverId: 'kept'), AppIcons.lock, 'Not shared with you'),
      (
        'that is partly there and kept from them has a lock',
        newMedia(4, serverId: 'kept'),
        AppIcons.lock,
        'Not shared with you',
      ),
      ('that came a moment ago says no more than that', newMedia(5), null, 'Arrived · 2019'),
      ('that waits says so', newMedia(2), AppIcons.schedule, 'Requested · 2019'),
    ]) {
      testWidgets(name, (tester) async {
        final ctx = await openRow(tester, OutsideServer(film: media, policy: withTags));

        final signs = find.descendant(of: find.byType(ItemPicture), matching: find.byType(Icon));
        expect(tester.widgetList<Icon>(signs).map((icon) => icon.icon).where((icon) => icon != AppIcons.movie), [
          ?sign,
        ]);
        expect(find.text(detail), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('In your library')), findsNothing);
        await ctx.finish();
      });
    }

    testWidgets('that is kept from them leads to its page, and nowhere else', (tester) async {
      final ctx = await openRow(
        tester,
        OutsideServer(
          film: newMedia(5, serverId: 'kept'),
          policy: withTags,
        ),
      );

      await ctx.press([LogicalKeyboardKey.mediaPlayPause]);
      expect(find.text("It's on your server, but not shared with you."), findsOneWidget);
      await ctx.hold(select);
      expect(ctx.choices, ['Details']);
      await ctx.press([select]);

      expect(find.byType(OutsideScreen), findsOneWidget);
      await ctx.finish();
    });
  });

  testWidgets('a plus says that the title is missing', (tester) async {
    final ctx = await openRow(tester, OutsideServer());
    expect(tester.widget<Icon>(find.byIcon(AppIcons.add)).semanticLabel, 'Not in your library');
    await ctx.finish();
  });

  testWidgets('without permission there is no plus', (tester) async {
    final ctx = await openRow(tester, OutsideServer(permissions: 0));
    expect(find.byIcon(AppIcons.add), findsNothing);
    await ctx.finish();
  });

  testWidgets('a card without a name has something to call it', (tester) async {
    final ctx = await openRow(
      tester,
      OutsideServer(),
      item: BaseItemDto.of(id: newOutsideFilm().id, type: BaseItemKind.movie),
    );

    expect(find.text('Unknown title'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('holding OK offers what its page does, and the sign follows', (tester) async {
    final server = OutsideServer();
    final ctx = await openRow(tester, server);

    await ctx.hold(select);
    expect(ctx.choices, ['Details', 'Request']);
    await ctx.press([down, select]);

    expect(server.sent, hasLength(1));
    expect(find.byIcon(AppIcons.schedule), findsOneWidget);
    expect(find.text('Requested · 2019'), findsOneWidget);
    await ctx.hold(select);
    expect(ctx.choices, ['Details', 'Take back']);
    await ctx.press([select]);
    expect(find.byType(OutsideScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the words follow as well when the answer comes after the menu has gone', (tester) async {
    final ctx = await openRow(tester, OutsideServer());
    final title = ctx.server.answers['GET /api/v1/movie/11']! as Object? Function(ApiRequest);
    await ctx.hold(select);
    final isThere = Completer<void>();
    ctx.server.answers['GET /api/v1/movie/11'] = (ApiRequest request) => isThere.future.then((_) => title(request));
    await ctx.press([down, select]);
    expect(find.text('2019'), findsOneWidget);

    isThere.complete();
    await ctx.settle();

    expect(find.byIcon(AppIcons.schedule), findsOneWidget);
    expect(find.text('Requested · 2019'), findsOneWidget);
    await ctx.finish();
  });

  for (final (name, status) in [('there', 5), ('partly there', 4)]) {
    testWidgets('the menu of a film that is $name has a yes and a no for whoever decides', (tester) async {
      final asked = newMedia(status, status4k: 2, requests: [newRequestAnswer(1, askerId: 2, is4k: true)]);
      final ctx = await openRow(tester, OutsideServer(permissions: 16, film: asked)..library = [ours]);

      await ctx.hold(select);
      expect(ctx.choices, containsAll(['Play', 'Details', 'Approve · In 4K', 'Decline · In 4K']));
      await ctx.choose('Approve · In 4K');

      expect(ctx.askedSeerr, contains('POST /request/7/approve'));
      await ctx.finish();
    });
  }

  group('an age limit that comes meanwhile', () {
    testWidgets('closes the menu', (tester) async {
      final ctx = await openRow(tester, OutsideServer());
      await ctx.hold(select);
      expect(ctx.choices, contains('Details'));

      ctx.limit();
      await ctx.settle();

      expect(find.text('Details'), findsNothing);
      await ctx.finish();
    });

    testWidgets('closes the question about what someone requested', (tester) async {
      final server = OutsideServer(film: newMedia(2, requests: [newRequestAnswer(1, askerId: 2)]), permissions: 2);
      final ctx = await openRow(tester, server);
      final entry = (await ctx.session.requests.getTitle(newOutsideFilm())).normal;
      unawaited(
        decideOn(tester.element(find.byType(ItemPicture)), newOutsideFilm(), (
          request: entry.requests.single,
          report: entry,
        )),
      );
      await ctx.settle();
      expect(find.text('Approve'), findsOneWidget);

      ctx.limit();
      await ctx.settle();

      expect(find.text('Approve'), findsNothing);
      await ctx.finish();
    });

    testWidgets('leaves out which series it is, when that is only known by then', (tester) async {
      final found = Completer<Object?>();
      final server = OutsideServer(number: null);
      final ctx = await openRow(tester, server, item: newOutsideSeries());
      final matches = server.answers['GET /api/v1/service/sonarr/lookup/12'];
      ctx.server.answers['GET /api/v1/service/sonarr/lookup/12'] = found;
      await ctx.hold(select);
      await ctx.press([down, select]);

      ctx.limit();
      found.complete(matches);
      await ctx.settle();

      expect(ctx.askedSeerr, contains('GET /service/sonarr/lookup/12'));
      expect(find.text('Which series is it?'), findsNothing);
      await ctx.finish();
    });
  });

  testWidgets('without the service the menu still leads to the page', (tester) async {
    final ctx = await openRow(tester, OutsideServer());
    ctx.server.answers['GET /api/v1/movie/11'] = const ServerUnreachable('away');

    await ctx.hold(select);

    expect(ctx.choices, ['Details']);
    await ctx.finish();
  });

  testWidgets('play does nothing for what is not there', (tester) async {
    final server = OutsideServer();
    final ctx = await openRow(tester, server);

    await ctx.press([LogicalKeyboardKey.mediaPlayPause]);

    expect(server.sent, isEmpty);
    expect(ctx.session.player.isIdle, isTrue);
    await ctx.finish();
  });

  testWidgets('what is there plays, and has the menu of the library', (tester) async {
    final ctx = await openRow(tester, OutsideServer(film: newMedia(5))..library = [ours]);

    await ctx.hold(select);
    expect(ctx.choices, containsAll(['Play', 'Details', 'Mark as watched']));
    await ctx.back();
    await ctx.press([LogicalKeyboardKey.mediaPlayPause]);

    expect(ctx.session.player.isIdle, isFalse);
    await ctx.finish();
  });

  testWidgets('what is there but cannot be seen says so', (tester) async {
    final ctx = await openRow(tester, OutsideServer(film: newMedia(5)));

    await ctx.press([LogicalKeyboardKey.mediaPlayPause]);

    expect(find.text('There is nothing to play here'), findsOneWidget);
    await ctx.finish();
  });
}
