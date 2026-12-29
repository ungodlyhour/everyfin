import 'package:client/components/item_card.dart';
import 'package:client/components/picture_card.dart';
import 'package:client/components/row_ends.dart';
import 'package:client/icons.dart';
import 'package:client/scope.dart';
import 'package:client/screens/home_view.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'home_rows_test.dart' show countRows, newLibraries;
import 'home_view_test.dart' show highlighted;
import 'test_mouse.dart';

const _window = Size(1280, 800);

void main() {
  Finder card(String name) => find.byWidgetPredicate((widget) => widget is ItemCard && widget.item.name == name);

  ScrollPosition positionOf(WidgetTester tester, Finder inside, Axis axis) =>
      Scrollable.of(tester.element(inside.first), axis: axis).position;

  Future<TestContext> openLibrary(WidgetTester tester, {Size? window = _window}) async {
    final ctx = TestContext(tester, const {});
    await ctx.start(window: window);
    await ctx.press([up, right, select]);
    return ctx;
  }

  Future<(TestPad, ScrollPosition, ScrollPosition)> onRow(WidgetTester tester, [Pad kind = Pad.native]) async {
    final ctx = TestContext(tester, newLibraries(20));
    kind.prepare(ctx);
    await ctx.start(window: _window);
    final film = card('Film 2').hitTestable().first;
    final pad = TestPad(ctx, tester.getCenter(film), kind);
    return (pad, positionOf(tester, film, Axis.horizontal), positionOf(tester, film, Axis.vertical));
  }

  testWidgets('slowing sharply into a row never throws it backwards', (tester) async {
    final (pad, row, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 8, times: 4);
    await pad.move(24, 0);
    await pad.move(4, 0);
    expect((row.pixels, page.pixels), (28, 32));
    await pad.lift();
    await pad.ctx.settle();
    expect((row.pixels, page.pixels), (28, 32));
    await pad.ctx.finish();
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.linux}));

  const apple = TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.iOS});

  testWidgets('a final step back stops a throw even if the earlier steps were faster', (tester) async {
    final (pad, _, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 16, times: 6);
    await pad.move(0, -2);
    await pad.lift();
    await pad.ctx.settle();
    expect(page.pixels, 94);
    await pad.ctx.finish();
  }, variant: apple);

  testWidgets('a picture that took long between two steps takes nothing from the throw', (tester) async {
    final (pad, _, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 16, times: 6);
    await tester.pump(const Duration(milliseconds: 200));
    await pad.move(0, 16);
    await pad.lift();
    await pad.ctx.settle();
    expect(page.pixels, greaterThan(300));
    await pad.ctx.finish();
  }, variant: apple);

  testWidgets('a sideways nudge after a rest cannot throw the page', (tester) async {
    final (pad, row, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 16, times: 6);
    await pad.rest(const Duration(milliseconds: 200));
    await pad.move(2, 0);
    expect((row.pixels, page.pixels), (0, 96));
    await pad.lift();
    await pad.ctx.settle(const Duration(seconds: 3));
    expect((row.pixels, page.pixels), (0, 96));
    await pad.ctx.finish();
  }, variant: apple);

  testWidgets('a rest during a turn forgets the speed of the first step', (tester) async {
    final (pad, row, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 8, times: 4);
    await pad.move(24, 0);
    await pad.rest(const Duration(milliseconds: 80));
    await pad.move(2, 0);
    expect((row.pixels, page.pixels), (26, 32));
    await pad.lift();
    await pad.ctx.settle(const Duration(seconds: 3));
    expect((row.pixels, page.pixels), (26, 32));
    await pad.ctx.finish();
  }, variant: apple);

  testWidgets('Shift and a Firefox pixel wheel move the row without the page', (tester) async {
    final (pad, row, page) = await onRow(tester, Pad.firefox);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await pad.move(0, 53);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await pad.ctx.settle();
    expect((row.pixels, page.pixels), (53, 0));
    await pad.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a rest before lifting counts the last pixel without throwing the page', (tester) async {
    final (pad, row, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 32, times: 8);
    await pad.move(8, 1);
    await tester.pump(const Duration(milliseconds: 200));
    await pad.lift();
    expect(page.pixels, 257);
    await pad.ctx.settle(const Duration(seconds: 3));
    expect((row.pixels, page.pixels), (0, 257));
    await pad.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a late lift stops the page even when the last reports arrive together', (tester) async {
    final (pad, _, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 32, times: 8);
    await pad.lift(after: const Duration(milliseconds: 200));
    await pad.ctx.settle();
    expect(page.pixels, 256);
    await pad.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  for (final step in [6.0, 14.0]) {
    testWidgets('a quick turn back along the row by ${2 * step} pixels never throws it the old way', (tester) async {
      final (pad, row, page) = await onRow(tester);
      await pad.start();
      await pad.move(32, 0, times: 6);
      await pad.move(0, 6, times: 2);
      await pad.move(-step, 0, times: 2);
      final atLift = 192 - 2 * step;
      expect((row.pixels, page.pixels), (atLift, 12));
      await pad.lift();
      await tester.pump(const Duration(milliseconds: 48));
      expect(row.pixels, step == 6 ? atLift : lessThan(atLift));
      expect(page.pixels, 12);
      await pad.ctx.finish();
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('the same two steps throw a row just as far turning as from rest', (tester) async {
    final (pad, row, _) = await onRow(tester);
    Future<double> flick() async {
      await pad.move(-16, 0, every: const Duration(milliseconds: 12));
      await pad.move(-10, 0, every: const Duration(milliseconds: 5));
      expect(row.pixels, 166);
      await pad.lift();
      await tester.pump(const Duration(milliseconds: 48));
      return row.pixels;
    }

    await pad.start();
    await pad.move(32, 0, times: 6);
    await pad.move(0, 6, times: 2);
    final turning = await flick();
    await pad.ctx.settle(const Duration(seconds: 3));
    row.jumpTo(192);
    await tester.pump();
    await pad.start();
    expect(await flick(), closeTo(turning, 0.01));
    expect(turning, lessThan(166));
    await pad.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('cancelling while the fingers hold a moving page leaves it at rest', (tester) async {
    final (pad, _, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 12, times: 6);
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 32));
    await pad.start();
    expect(page.activity, isA<HoldScrollActivity>());
    await pad.cancel();
    expect(page.activity, isA<IdleScrollActivity>());
    await pad.ctx.finish();
  });

  for (final interruption in ['cancellation', 'leaving the window', 'switching apps', 'opening a page']) {
    testWidgets('a trackpad drag stops on $interruption without counting a possible turn', (tester) async {
      final (pad, row, page) = await onRow(tester);
      final mouse = TestMouse(pad.ctx);
      await mouse.moveTo(pad.place);
      await pad.start();
      await pad.move(0, 8, times: 6);
      await pad.move(8, 1);
      expect(page.isScrollingNotifier.value, isTrue);
      switch (interruption) {
        case 'cancellation':
          await pad.cancel();
        case 'leaving the window':
          await mouse.leave();
        case 'switching apps':
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        case 'opening a page':
          Navigator.of(
            tester.element(find.byType(HomeView)),
          ).push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox())).ignore();
          await tester.pump();
      }
      expect(page.isScrollingNotifier.value, isFalse);
      if (interruption != 'cancellation') {
        await pad.move(0, 8, times: 2);
        await pad.lift();
      }
      await pad.ctx.settle();
      expect((row.pixels, page.pixels), (0, 48));
      await pad.ctx.finish();
    });
  }

  for (final kind in Pad.values) {
    testWidgets('two fingers can turn between home and a row on ${kind.name}', (tester) async {
      final (pad, row, page) = await onRow(tester, kind);
      final from = Offset(row.pixels, page.pixels);
      Offset moved() => Offset(row.pixels, page.pixels) - from;

      await pad.start();
      await pad.move(1, 0);
      await pad.move(0, 0.5, times: 12);
      final slow = moved();
      await pad.move(1, 8, times: 8);
      final straight = moved();
      await pad.slant(5);
      final slant = moved();
      await pad.move(8, 1, times: 10);
      final turn = moved();
      await pad.lift();
      await pad.ctx.settle(const Duration(seconds: 2));

      expect(slow, const Offset(0, 6));
      expect(straight, const Offset(0, 70));
      expect(slant, const Offset(0, 100));
      expect(turn, const Offset(80, 100));
      expect(moved().dy, 100);
      expect(moved().dx, kind == Pad.native ? greaterThan(80) : 80);
      await pad.ctx.finish();
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('a row only takes a turn where it goes on, and gives it back on ${kind.name}', (tester) async {
      final (pad, row, page) = await onRow(tester, kind);
      await pad.start();
      await pad.move(0, 8, times: 3);
      await pad.move(-8, 1, times: 4);
      expect((row.pixels, page.pixels), (0, 28));
      await pad.move(8, 0, times: 6);
      expect((row.pixels, page.pixels), (48, 28));
      await pad.move(0, -6, times: 4);
      expect((row.pixels, page.pixels), (48, 4));
      await pad.lift();
      await pad.ctx.settle();
      expect(row.pixels, 48);
      await pad.ctx.finish();
    });
  }

  for (final kind in [Pad.chromium, Pad.firefox]) {
    testWidgets('a row thrown on ${kind.name} comes to a stop without moving the page', (tester) async {
      final (pad, row, page) = await onRow(tester, kind);
      await pad.move(32, 0, times: 10);
      await pad.move(24, 10);
      await pad.move(8, 9);
      await pad.move(2, 8);
      await pad.move(1, 6, times: 3);
      await pad.ctx.settle();
      expect((row.pixels, page.pixels), (357, 0));
      await pad.ctx.finish();
    });
  }

  testWidgets('a list counts the first half pixels and a flick carries it on a Mac', (tester) async {
    final (pad, _, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 0.5, times: 8);
    final first = page.pixels;
    await pad.move(0, 32, times: 10);
    final atLift = page.pixels;
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 300));
    final later = page.pixels;
    await pad.ctx.settle(const Duration(seconds: 3));
    expect(first, 4);
    expect(atLift, 324);
    expect(later - atLift, closeTo(839, 1));
    expect(page.pixels, greaterThan(later));
    await pad.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('moving inside a row and its page builds neither', (tester) async {
    final (pad, _, _) = await onRow(tester);
    await pad.start();
    await pad.move(0, 5);
    expect(await countRows(() => pad.move(0, 4, times: 4)), 0);
    expect(await countBuilt<HomeView>(() => pad.move(8, 0, times: 6)), 0);
    expect(await countRows(() => pad.move(8, 0, times: 6)), 0);
    await pad.lift();
    await pad.ctx.finish();
  });

  testWidgets('a row stays on the row past the top of the page, and gives way at its own end', (tester) async {
    final (pad, row, page) = await onRow(tester);
    await pad.start();
    await pad.move(6, 0, times: 4);
    await pad.move(1, -8, times: 4);
    expect((row.pixels, page.pixels), (28, 0));
    await pad.move(-8, 0, times: 8);
    expect(row.pixels, isNegative);
    await pad.lift();
    await pad.ctx.settle(const Duration(seconds: 2));
    expect((row.pixels, page.pixels), (0, 0));
    await pad.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a rest stops a list and pinching over it leaves it where it is', (tester) async {
    final (pad, _, page) = await onRow(tester);
    await pad.start();
    await pad.move(0, 8, times: 10);
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 32));
    expect(page.pixels, greaterThan(80));
    await pad.start();
    final at = page.pixels;
    await tester.pump(const Duration(milliseconds: 120));
    await pad.move(0, 20, times: 8, scale: 1.5);
    await pad.lift();
    await pad.ctx.settle();
    expect(page.pixels, at);
    await pad.ctx.finish();
  });

  group('a row that is longer than the screen', () {
    final before = find.byIcon(AppIcons.arrowLeft);
    final after = find.byIcon(AppIcons.arrowRight);

    /// The first row with twelve films in it.
    Finder inRow() => card('Film 2').hitTestable();

    testWidgets('has arrows where it goes on, while the mouse is over it', (tester) async {
      final ctx = TestContext(tester, const {});
      await ctx.start(window: _window);
      final mouse = TestMouse(ctx);
      expect(after, findsNothing);

      await mouse.pointAt(inRow());
      expect(before, findsNothing);
      expect(after, findsOneWidget);
      expect(tester.getRect(after).left, greaterThan(_window.width - 56));

      final row = positionOf(tester, inRow(), Axis.horizontal);
      await mouse.click(after);
      expect(row.pixels, greaterThan(500));
      expect(before, findsOneWidget);
      // The next press of a key goes on from here.
      expect(tester.getRect(card(highlighted(tester)!)).left, inInclusiveRange(-10, _window.width));

      while (after.evaluate().isNotEmpty) {
        await mouse.click(after);
      }
      expect(row.pixels, row.maxScrollExtent);
      await mouse.moveTo(const Offset(640, 20));
      expect(before, findsNothing);
      await ctx.finish();
    });

    testWidgets('has them beside the camera of a phone that lies on its side', (tester) async {
      const phone = Size(844, 390);
      final ctx = TestContext(tester, const {});
      await ctx.start(phone: phone, edges: const EdgeInsets.symmetric(horizontal: 59));
      await ctx.press([down]);
      final mouse = TestMouse(ctx);

      await mouse.pointAt(inRow());
      expect(tester.getRect(after).right, lessThan(phone.width - 59));
      await mouse.click(after);
      expect(tester.getRect(before).left, greaterThan(59));
      await ctx.finish();
    });

    testWidgets('builds no other card for that', (tester) async {
      final ctx = TestContext(tester, const {});
      await ctx.start(window: _window);
      final mouse = TestMouse(ctx);
      await mouse.pointAt(inRow());

      final built = await countBuilt<PictureCard>(() => mouse.moveTo(tester.getCenter(after)));

      expect(built, 0);
      await ctx.finish();
    });

    testWidgets('has them the other way round where people read from the right', (tester) async {
      final ctx = TestContext(tester, const {});
      ctx.platform.isNear = true;
      await tester.pumpWidget(
        ServicesScope(
          services: ctx.services,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: RowEnds(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [for (var i = 0; i < 20; i++) SizedBox(width: 100, child: Text('$i'))],
              ),
            ),
          ),
        ),
      );
      final mouse = TestMouse(ctx);
      await mouse.moveTo(const Offset(400, 300));
      expect(after, findsNothing);

      await mouse.click(before);

      expect(tester.getRect(before).left, lessThan(50));
      expect(tester.getRect(after).right, greaterThan(750));
      expect(positionOf(tester, find.text('9'), Axis.horizontal).pixels, 640);
      await ctx.finish();
    });

    testWidgets('has none on a TV', (tester) async {
      final ctx = TestContext(tester, const {});
      await ctx.start();
      final mouse = TestMouse(ctx);
      await mouse.pointAt(card('Film 2').first);

      expect(after, findsNothing);
      await ctx.finish();
    });
  });

  testWidgets('the wheel turns the bar at the top, which has no page around it', (tester) async {
    final ctx = TestContext(tester, newLibraries(20));
    await ctx.start(window: _window);
    final mouse = TestMouse(ctx);
    final tab = find.text('Library 3').hitTestable();
    final bar = positionOf(tester, tab, Axis.horizontal);
    await mouse.pointAt(tab);

    await mouse.scroll(300);

    expect(bar.pixels, 300);
    expect(find.byType(HomeView), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the wheel moves the page also from where there is no list', (tester) async {
    final ctx = TestContext(tester, newLibraries(12));
    await ctx.start(window: _window);
    final mouse = TestMouse(ctx);
    // What is said about the title is above the rows.
    await mouse.moveTo(const Offset(640, 200));

    await mouse.scroll(500);

    expect(positionOf(tester, find.byType(ItemCard).hitTestable(), Axis.vertical).pixels, 500);
    await ctx.finish();
  });

  testWidgets('a list has a bar at a desk, and the highlight comes along with it', (tester) async {
    final ctx = await openLibrary(tester);
    final bar = find.byType(RawScrollbar);
    expect(bar, findsOneWidget);
    final list = positionOf(tester, find.byType(ItemCard), Axis.vertical);
    final before = highlighted(tester);

    final edge = tester.getTopRight(bar);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: edge + const Offset(-8, 20));
    await mouse.moveTo(edge + const Offset(-8, 22));
    await ctx.settle();
    await mouse.down(edge + const Offset(-8, 22));
    for (var i = 0; i < 10; i++) {
      await mouse.moveBy(const Offset(0, 20));
      await tester.pump();
    }
    await mouse.up();
    await ctx.settle();

    expect(list.pixels, greaterThan(500));
    expect(highlighted(tester), isNot(before));
    expect(tester.getRect(card(highlighted(tester)!)).top, inInclusiveRange(0, _window.height));
    await mouse.removePointer();
    await ctx.finish();
  });

  testWidgets('a list has none on a TV', (tester) async {
    final ctx = await openLibrary(tester, window: null);

    expect(find.byType(RawScrollbar), findsNothing);
    await ctx.finish();
  });

  for (final (name, phone, isStretched) in const [
    ('in a hand gives way at its ends, as elsewhere on such a device', Size(390, 844), true),
    ('across the room lights up there', null, false),
  ]) {
    testWidgets('a list $name', (tester) async {
      final ctx = TestContext(tester, const {});
      await ctx.start(phone: phone);

      expect(find.byType(StretchingOverscrollIndicator), isStretched ? findsWidgets : findsNothing);
      expect(find.byType(GlowingOverscrollIndicator), isStretched ? findsNothing : findsWidgets);
      await ctx.finish();
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }
}
