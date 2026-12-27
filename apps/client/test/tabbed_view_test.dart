import 'package:client/components/button_row.dart';
import 'package:client/components/room.dart';
import 'package:client/components/tabbed_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  Future<FocusNode> show(
    WidgetTester tester, {
    FocusNode? content,
    String? initialId,
    List<String> tabs = const ['films', 'genres', 'studios'],
  }) async {
    final focusNode = content ?? FocusNode();
    if (content == null) {
      addTearDown(focusNode.dispose);
    }
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: TabbedView(
          focusNode: focusNode,
          initialId: initialId,
          tabs: [
            for (final id in tabs)
              ViewTab(
                id: id,
                label: id,
                builder: (node) => ButtonRow(
                  focusNode: node,
                  isAutofocused: true,
                  actions: [RowAction(label: 'inside $id', onSelect: () {})],
                ),
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    return focusNode;
  }

  Future<void> press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final key in keys) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
  }

  testWidgets('starts on the tab asked for, with the content focused', (tester) async {
    final content = await show(tester, initialId: 'genres');

    expect(find.text('inside genres'), findsOneWidget);
    expect(content.hasFocus, isTrue);
  });

  testWidgets('starts on the first tab when the one asked for is gone', (tester) async {
    await show(tester, initialId: 'playlists');

    expect(find.text('inside films'), findsOneWidget);
  });

  testWidgets('stays on its tab when they come in another order', (tester) async {
    final content = await show(tester, initialId: 'genres');
    await show(tester, content: content, tabs: ['genres', 'films', 'studios']);

    expect(find.text('inside genres'), findsOneWidget);
    await press(tester, [up, right, down]);
    expect(find.text('inside films'), findsOneWidget);
  });

  group('while the highlight has moved on to a tab', () {
    /// Goes from films to studios, without a rest there.
    Future<FocusNode> highlightStudios(WidgetTester tester) async {
      final content = await show(tester);
      await press(tester, [up]);
      for (final key in [right, right]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      return content;
    }

    for (final (change, tabs, opened) in const [
      ('one that comes before it', ['films', 'genres', 'playlists', 'studios'], 'studios'),
      ('one before the open tab', ['playlists', 'films', 'genres', 'studios'], 'studios'),
      ('the going of one before it', ['films', 'studios'], 'studios'),
      ('its own going', ['films', 'genres'], 'genres'),
      ('the going of the open tab', ['genres', 'studios'], 'genres'),
    ]) {
      testWidgets('$change leaves the view to where the highlight is', (tester) async {
        final content = await highlightStudios(tester);

        await show(tester, content: content, tabs: tabs);
        await press(tester, []);

        expect(find.text('inside $opened'), findsOneWidget);
        await press(tester, [down]);
        expect(find.text('inside $opened'), findsOneWidget);
        expect(content.hasFocus, isTrue);
      });
    }
  });

  group('on a low page', () {
    /// Films have tools, genres have none.
    Future<FocusNode> showLow(WidgetTester tester) async {
      final content = FocusNode();
      addTearDown(content.dispose);
      await tester.pumpWidget(
        RoomScope(
          room: const Room(step: RoomStep.middle, isLow: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TabbedView(
              focusNode: content,
              tabs: [
                ViewTab(
                  id: 'films',
                  label: 'films',
                  hasTools: true,
                  builder: (node) => Align(
                    alignment: Alignment.topCenter,
                    child: ToolLine(
                      child: ButtonRow(
                        focusNode: node,
                        actions: [RowAction(label: 'filter', onSelect: () {})],
                      ),
                    ),
                  ),
                ),
                ViewTab(
                  id: 'genres',
                  label: 'genres',
                  builder: (node) => Focus(focusNode: node, child: const SizedBox()),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return content;
    }

    testWidgets('the tabs and the tools of a view share a line, and other views have the tabs alone', (tester) async {
      final content = await showLow(tester);
      final height = tester.getCenter(find.text('films')).dy;

      expect(tester.getCenter(find.text('filter')).dy, height);
      expect(tester.getRect(find.text('filter')).left, greaterThan(tester.getRect(find.text('genres')).right));

      await tester.tap(find.text('genres'));
      await tester.pumpAndSettle();
      expect(find.text('filter'), findsNothing);
      expect((tester.getCenter(find.text('films')).dy, content.hasFocus), (height, true));
    });

    testWidgets('the keys go from the tools to the tabs, and stay there while the line changes', (tester) async {
      final content = await showLow(tester);
      content.requestFocus();
      await tester.pumpAndSettle();

      await press(tester, [up, right]);
      expect((find.text('filter').evaluate().isEmpty, content.hasFocus), (true, false));
      await press(tester, [left]);
      expect((find.text('filter').evaluate().isEmpty, content.hasFocus), (false, false));
      await press(tester, [down]);
      expect(content.hasFocus, isTrue);
    });
  });

  testWidgets('goes to the first tab when its own is gone', (tester) async {
    final content = await show(tester, initialId: 'studios');
    await show(tester, content: content, tabs: ['films', 'genres']);

    expect(find.text('inside films'), findsOneWidget);
  });

  testWidgets('up goes to the row, and down opens the highlighted tab at once', (tester) async {
    final content = await show(tester);

    await press(tester, [up]);
    expect(content.hasFocus, isFalse);
    await press(tester, [right, right, down]);

    expect(find.text('inside studios'), findsOneWidget);
    expect(content.hasFocus, isTrue);
  });

  testWidgets('leaves the content alone when the remote goes to the row and comes back', (tester) async {
    final content = await show(tester);

    final built = await countBuilt<TabbedView>(() async {
      await press(tester, [up]);
      await press(tester, [right, left]);
      await press(tester, [down]);
    });

    expect((built, content.hasFocus), (0, true));
  });
}
