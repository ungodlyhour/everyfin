import 'package:client/components/option_menu.dart';
import 'package:client/components/panel.dart';
import 'package:client/screens/settings/settings_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fingers.dart';
import 'harness.dart';
import 'settings_in_hand.dart';
import 'test_mouse.dart';

/// Pages of settings beside the list of them, where a screen has the room.
void main() {
  Finder pageOf(String title) => find.widgetWithText(SettingsPage, title);

  Rect placeOf(TestContext ctx, String row) => ctx.tester.getRect(ctx.rowOf(row));

  Future<void> type(TestContext ctx, String words) async {
    await ctx.tester.enterText(find.byType(EditableText), words);
    await ctx.settle();
  }

  group('with a remote', () {
    testWidgets('the page of whatever the highlight rests on is beside the list', (tester) async {
      final ctx = await openAllSettings(tester, phone: null);
      expect(ctx.isHighlighted('Profile'), isTrue);
      expect(ctx.rows, containsAll(['Change password', 'Sign out']));

      await sendKey(tester, down);
      await tester.pump(const Duration(milliseconds: 50));
      expect(ctx.isHighlighted('Home'), isTrue);
      expect(pageOf('Show both in one row'), findsNothing, reason: 'they may be on their way to another');
      await tester.pump(const Duration(milliseconds: 100));

      expect(pageOf('Show both in one row'), findsOneWidget);
      expect(placeOf(ctx, 'Rows').left, greaterThan(placeOf(ctx, 'Home').right));
      expect(ctx.isHighlighted('Rows'), isFalse, reason: 'nobody went there');
      await ctx.finish();
    });

    testWidgets('right and OK lead to the page, left and Back to the list', (tester) async {
      final ctx = await openAllSettings(tester, phone: null);
      await ctx.press([down, down]);
      for (final (there, back) in [
        (right, () => ctx.press([left])),
        (select, ctx.back),
      ]) {
        await ctx.press([there]);
        expect(ctx.isHighlighted('Text and picture size'), isTrue);
        expect(ctx.isHighlighted('Display'), isFalse);

        await back();
        expect(ctx.isHighlighted('Display'), isTrue);
        expect(pageOf('Typeface'), findsOneWidget);
      }

      await ctx.back();
      expect(ctx.isHighlighted('Display'), isFalse, reason: 'from the list it leads to the places above');
      expect(pageOf('Typeface'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('right leads to the page of the highlight at once, however short it was there', (tester) async {
      final ctx = await openAllSettings(tester, phone: null);
      await sendKey(tester, down);
      await sendKey(tester, down);
      await sendKey(tester, right);
      await ctx.settle();

      expect(ctx.isHighlighted('Text and picture size'), isTrue);
      await ctx.finish();
    });

    testWidgets('whoever was on a page before is where they were, also after a page that it led to', (tester) async {
      final ctx = await openAllSettings(tester, phone: null);
      await ctx.choose('Playback');
      await ctx.choose('Converting videos');
      expect(find.text('Largest picture'), findsOneWidget);
      expect(find.text('Screensaver').hitTestable(), findsNothing, reason: 'it has the screen to itself');

      await ctx.back();
      expect(ctx.isHighlighted('Converting videos'), isTrue);
      await ctx.press([left, right]);
      expect(ctx.isHighlighted('Converting videos'), isTrue);
      await ctx.finish();
    });

    testWidgets('OK turns a switch, which says so', (tester) async {
      final semantics = tester.ensureSemantics();
      final ctx = await openAllSettings(tester, phone: null);
      await ctx.choose('Playback');
      const label = 'Offer the next episode before the end';
      for (final isOn in [false, true]) {
        await ctx.choose(label);

        expect(ctx.session.preferences.isNextOffered.value, isOn);
        expect(ctx.optionOf(label).isOn, isOn);
        expect(tester.getSemantics(ctx.rowOf(label)), isSemantics(hasToggledState: true, isToggled: isOn));
      }
      semantics.dispose();
      await ctx.finish();
    });
  });

  testWidgets('a mouse opens a page with a click, and passes over others on its way', (tester) async {
    final ctx = await openAllSettings(tester, phone: null, window: const Size(1280, 800));
    final mouse = TestMouse(ctx);
    await mouse.moveTo(placeOf(ctx, 'Music').center);
    await tester.pump(const Duration(seconds: 1));
    expect(ctx.isHighlighted('Music'), isTrue);
    expect(pageOf('Change password'), findsOneWidget);

    await mouse.press();
    expect(pageOf('Show lyrics while music plays'), findsOneWidget);
    final before = ctx.session.preferences.isShowingLyrics.value;
    await mouse.moveTo(placeOf(ctx, 'Show lyrics while music plays').center);
    await mouse.press();

    expect(ctx.session.preferences.isShowingLyrics.value, !before);
    expect(pageOf('Show lyrics while music plays'), findsOneWidget);
    await ctx.finish();
  });

  for (final (how, size) in [('upright', tabletSize), ('on its side', tabletSize.flipped)]) {
    testWidgets('fingers find both on a tablet that is $how', (tester) async {
      final ctx = await openAllSettings(tester, phone: size);
      await ctx.tapRow('Display');
      expect(placeOf(ctx, 'Theme songs').left, greaterThan(placeOf(ctx, 'Display').right));
      expectTargets(tester);

      await ctx.tapRow('Theme songs');

      expect(ctx.session.preferences.hasThemeSongs.value, isTrue);
      expect(ctx.rows, containsAll(['Profile', 'Theme songs']));
      await ctx.finish();
    });
  }

  testWidgets('a page stays when a tablet is turned, and has the screen to itself where there is no more room', (
    tester,
  ) async {
    final ctx = await openAllSettings(tester, phone: tabletSize);
    await ctx.tapRow('Display');

    tester.view.physicalSize = tabletSize.flipped;
    await ctx.settle();
    expect(ctx.rows, contains('Theme songs'));
    tester.view.physicalSize = const Size(600, 1180);
    await ctx.settle();
    expect(ctx.rows, contains('Theme songs'));
    expect(ctx.rows, isNot(contains('Display')));

    await ctx.back();
    expect(ctx.rows, contains('Display'));
    expect(ctx.rows, isNot(contains('Theme songs')));
    await ctx.finish();
  });

  testWidgets('the list stays where nobody chose a page of it, and has the highlight', (tester) async {
    final ctx = await openAllSettings(tester, phone: null, window: const Size(1280, 800));
    await ctx.press([down, down]);
    expect(pageOf('Typeface'), findsOneWidget);

    tester.view.physicalSize = const Size(600, 800);
    await ctx.settle();

    expect(ctx.isHighlighted('Display'), isTrue);
    expect(ctx.rows, isNot(contains('Typeface')));
    await ctx.finish();
  });

  group('where there is no more room beside the list', () {
    const small = Size(600, 800);
    Future<TestContext> open(WidgetTester tester) =>
        openAllSettings(tester, phone: null, window: const Size(1280, 800));

    testWidgets('the page that was open from the start stays for whoever went to it', (tester) async {
      final ctx = await open(tester);
      await ctx.press([right]);

      tester.view.physicalSize = small;
      await ctx.settle();

      expect(ctx.rows, contains('Change password'));
      expect(ctx.rows, isNot(contains('Display')));
      await ctx.finish();
    });

    testWidgets('what the page led to stays, and the page comes behind it', (tester) async {
      final ctx = await open(tester);
      await ctx.choose('Playback');
      await ctx.choose('Converting videos');

      tester.view.physicalSize = small;
      await ctx.settle();
      expect(find.text('Largest picture'), findsOneWidget);
      await ctx.back();

      expect(ctx.rows, contains('Converting videos'));
      await ctx.back();
      expect(ctx.rows, contains('Playback'));
      await ctx.finish();
    });

    testWidgets('a search goes on, whatever was open before', (tester) async {
      final ctx = await open(tester);
      await ctx.choose('Display');
      await ctx.press([left]);
      await type(ctx, 'subtitle');

      tester.view.physicalSize = small;
      await ctx.settle();

      expect(ctx.rows, containsAll(['Subtitles', 'Show subtitles']));
      expect(find.byType(SettingsPage), findsNothing);
      await ctx.finish();
    });

    testWidgets('the highlight is on the list, also once the page is back', (tester) async {
      final ctx = await open(tester);
      await ctx.choose('Display');
      tester.view.physicalSize = small;
      await ctx.settle();
      await ctx.back();
      expect(ctx.isHighlighted('Display'), isTrue);

      tester.view.physicalSize = const Size(1280, 800);
      await ctx.settle();

      expect(ctx.isHighlighted('Display'), isTrue);
      expect(ctx.isHighlighted('Text and picture size'), isFalse);
      await ctx.finish();
    });
  });

  group('the search beside the list', () {
    testWidgets('begins at its best match again with every letter', (tester) async {
      final ctx = await openAllSettings(tester, phone: null, window: const Size(1280, 800));
      await type(ctx, 'sub');
      await ctx.press([down, down, down]);
      final further = ctx.rows.firstWhere(ctx.isHighlighted);
      await ctx.press([for (var i = 0; i < 3; i++) up]);

      await type(ctx, 'subt');
      await ctx.press([down]);

      expect(ctx.isHighlighted(further), isFalse);
      expect(ctx.isHighlighted('Subtitles'), isTrue);
      await ctx.finish();
    });

    testWidgets('leads to a page, and left from there to its name', (tester) async {
      final ctx = await openAllSettings(tester, phone: null, window: const Size(1280, 800));
      await ctx.press([down, up, up]);
      await type(ctx, 'subtitles');
      await ctx.press([down, select]);
      expect(pageOf('How they look'), findsOneWidget);

      await ctx.press([left]);

      expect(ctx.isHighlighted('Subtitles'), isTrue);
      expect(ctx.isHighlighted('Profile'), isFalse);
      await ctx.finish();
    });

    testWidgets('keeps the field for whoever found nothing', (tester) async {
      final ctx = await openAllSettings(tester, phone: null, window: const Size(1280, 800));
      await type(ctx, 'qqq');
      await ctx.press([down]);

      expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
      await ctx.finish();
    });
  });

  testWidgets('a double press of OK opens a page, and leaves its first setting alone', (tester) async {
    final ctx = await openAllSettings(tester, phone: null);
    await ctx.press([down, down, down, down, down, down]);
    expect(ctx.isHighlighted('Music'), isTrue);

    await sendKey(tester, select);
    await tester.pump(const Duration(milliseconds: 100));
    await sendKey(tester, select);
    await ctx.settle();

    expect(ctx.isHighlighted('Same loudness for all music'), isTrue);
    expect(find.byType(Panel), findsNothing);
    await ctx.press([select]);
    expect(find.byType(Panel), findsOneWidget);
    await ctx.back();
    await ctx.finish();
  });

  testWidgets('every subject says in words what is there where the list stands alone', (tester) async {
    final ctx = await openAllSettings(tester);
    final details = tester.widgetList<OptionRow>(find.byType(OptionRow)).map((row) => row.option.detail);
    expect(details, everyElement(isNot(matches(RegExp(r'^[a-z]+(_[a-z]+)+$')))));
    await ctx.finish();
  });

  testWidgets('what is chosen is at the end of a row, and below the name where that leaves no room', (tester) async {
    final ctx = await openAllSettings(tester);
    await ctx.tapRow('Playback');
    Rect wordsIn(String row, String words) =>
        tester.getRect(find.descendant(of: ctx.rowOf(row), matching: find.text(words)));

    const short = 'Quality at home';
    const long = 'Ask whether I\'m still watching';
    final chosen = ctx.optionOf(short).chosen!;
    expect(wordsIn(short, chosen).left, greaterThan(wordsIn(short, short).right));
    expect(wordsIn(short, chosen).center.dy, closeTo(wordsIn(short, short).center.dy, 1));
    final Option(chosen: limit, :detail) = ctx.optionOf(long);
    expect(wordsIn(long, '$limit  ·  $detail').topLeft, wordsIn(long, long).bottomLeft);
    await ctx.finish();
  });
}
