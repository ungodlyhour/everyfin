import 'package:client/components/button_tiles.dart';
import 'package:client/components/option_menu.dart';
import 'package:client/constants.dart';
import 'package:client/download_words.dart';
import 'package:client/screens/open_item.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'night_home.dart';

/// What the server makes while nobody watches is in the list of what is on its way, and loaded once it is made.
void main() {
  testWidgets('says how it stands with the server, and loads what is made while the app is open', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    await home.take('film');
    openItem(home.around, BaseItemDto(home.items['film']!));
    await home.ctx.settle();
    expect(home.texts, says('Comes overnight: H.264 · 1080p'));
    expect(find.byWidgetPredicate((widget) => widget is ButtonTile && widget.label == 'Overnight'), findsOneWidget);
    await home.ctx.shoot('page');
    await home.ctx.back();

    await home.openList();
    expect(home.texts, says('Overnight · ready by about 04:15 tomorrow'));
    await home.ctx.shoot('list-waiting');
    home.nights.orders['order1']!.addAll({'state': 'making', 'progress': 40});
    await home.ctx.settle(downloadRoomInterval);
    expect(home.texts, says('Being made · 40% · ready by about 04:15 tomorrow'));
    await home.ctx.shoot('list-making');
    home.nights.make('order1', 5000000);
    await home.ctx.settle(downloadRoomInterval);
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.here.sumUp(home.here.wishes.single).phase, FetchPhase.done);
    expect(home.nights.orders, isEmpty);
    await home.finish();
  });

  testWidgets('says all of that beside a long name too', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    home.items['film']!['Name'] = 'The Long Way Home, and Back Again';
    await home.take('film');
    home.nights.orders['order1']!.addAll({'state': 'making', 'progress': 40});
    await home.openList();
    final words = find.textContaining('ready by about', findRichText: true).hitTestable();
    expect(tester.renderObject<RenderParagraph>(words).didExceedMaxLines, isFalse);
    await home.ctx.shoot('list-long');
    await home.finish();
  });

  testWidgets('need not be open for that', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    await home.take('film');
    home.nights.make('order1', 5000);
    await home.wait();
    expect(home.here.sumUp(home.here.wishes.single).phase, FetchPhase.done);
    final asked = home.nights.asked.length;
    await home.wait();
    expect(home.nights.asked, hasLength(asked));
    await home.finish();
  });

  testWidgets('has Now beside it and in its menu, and lets it go again', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    await home.take('film');
    await home.take('e1');
    await home.openList();
    await home.tap(find.bySemanticsLabel('Download now'));
    expect((home.nights.orders.length, home.isConverting), (1, true));

    await home.tap(find.text('Harbour Lights'));
    expect([
      for (final row in tester.widgetList<OptionRow>(find.byType(OptionRow))) row.option.label,
    ], containsAll(['Download now', 'Download as…', 'Remove from this phone']));
    expect(find.text('Pause').hitTestable(), findsNothing);
    await home.ctx.shoot('menu');
    await home.tap(find.text('Remove from this phone'));
    await home.tap(find.text('Remove'));
    expect(home.nights.orders, isEmpty);
    await home.finish();
  });

  for (final (state, words, hasNow) in [
    ('failed', "Your server couldn't make it overnight.", true),
    ('no_room', 'Waits for room on your server', true),
    ('gone', 'No longer on your server', false),
    ('not_for_you', "Your server doesn't allow it", false),
  ]) {
    testWidgets('says plainly what became of one that is $state', (tester) async {
      final home = await NightHome.start(tester, time: DownloadTime.overnight);
      await home.take('film');
      home.nights.say('order1', state);
      await home.openList();
      await home.ctx.settle(downloadRoomInterval);
      expect(home.texts, says(words));
      await home.ctx.shoot('list-$state');
      expect(home.isConverting, isFalse);
      // What comes to nothing by itself can go with one tap.
      expect(
        find.bySemanticsLabel(state == 'no_room' ? 'Download now' : 'Remove from this phone').hitTestable(),
        findsOneWidget,
      );
      await home.tap(find.text('The Long Way Home'));
      expect(find.text('Download now').hitTestable(), hasNow ? findsOneWidget : findsNothing);
      await home.ctx.back();
      if (state == 'failed') {
        await home.tap(find.text('Download now'));
        expect(home.isConverting, isTrue);
      }
      await home.finish();
    });
  }

  testWidgets('says that it comes now where the server does it no more', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    home.conversions.breakAt = (piece: 1, after: 10);
    await home.take('film');
    home.nights.isOn = false;
    home.ctx.server.answers['GET /everyfin/api/about'] = 404;
    await home.openList();
    await home.ctx.settle(downloadRoomInterval);
    expect(home.texts, says('Your server makes no films overnight any more, so it comes now.'));
    expect((home.isConverting, home.ctx.session.plugin.answer.value), (true, null));
    await home.ctx.shoot('list-over');
    await home.finish();
  });

  testWidgets('the system need not keep the app for what the server has still to make', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    await home.take('film');
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.titles.told.last, isNull);
    home.titles.isLineCostly = true;
    home.nights.make('order1', 5000);
    await home.wait();
    expect(home.titles.told.last?.detail, 'Waits for Wi-Fi');
    await home.finish();
  });

  testWidgets('whoever signs out leaves nothing behind for the server to make', (tester) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    await home.take('film');
    expect(home.nights.orders, hasLength(1));
    await home.ctx.services.signOut(home.ctx.services.accounts.active.value!);
    await home.ctx.settle();
    expect(home.nights.orders, isEmpty);
    await home.ctx.finish();
  });

  test('says when something is ready as people say it', () async {
    final now = DateTime(2026, 12, 28, 21);
    String? describe(DateTime time) => describeReady(time, now: now);
    expect(describe(DateTime(2026, 12, 28, 23, 15)), '23:15');
    expect(describe(DateTime(2026, 12, 28, 23, 50)), '00:00 tomorrow');
    expect(describe(DateTime(2026, 12, 29, 4, 1)), '04:15 tomorrow');
    expect(describe(DateTime(2026, 12, 31, 4)), '04:00 on Thursday');
    expect(describe(DateTime(2027, 1, 6, 4)), '04:00 on 6 January');
    expect(describe(DateTime(2026, 12, 28, 20)), isNull);
    expect(describeReady(null, now: now), isNull);
  });
}
