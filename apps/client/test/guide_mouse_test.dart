import 'package:client/components/button_row.dart';
import 'package:client/components/channel_logo.dart';
import 'package:client/i18n.dart';
import 'package:client/screens/live_tv/guide_mouse.dart';
import 'package:client/screens/live_tv/guide_painter.dart';
import 'package:client/screens/live_tv/guide_settings_panel.dart';
import 'package:client/screens/live_tv/guide_view.dart';
import 'package:client/screens/live_tv/programme_band.dart';
import 'package:client/screens/live_tv/programme_sheet.dart';
import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'live_tv_server.dart';
import 'test_mouse.dart';

/// Three hours and ten channels fit in there.
const _window = Size(1280, 800);

/// The guide of a server with 200 channels, and a mouse over it.
class _Guide {
  _Guide(this.server, this.ctx);

  final LiveTvServer server;
  final TestContext ctx;
  late final mouse = TestMouse(ctx);

  static Future<_Guide> open(
    WidgetTester tester, {
    Size? window = _window,
    int channels = 200,
    Pad kind = Pad.native,
  }) async {
    final server = LiveTvServer(tester, channels: channels);
    kind.prepare(server.context);
    return _Guide(server, await server.open(window: window));
  }

  /// Where two fingers move it one way at a time.
  static Future<_Guide> openStraight(WidgetTester tester, {int channels = 200, Pad kind = Pad.native}) async {
    final guide = await open(tester, channels: channels, kind: kind);
    await guide.choose('One direction');
    return guide;
  }

  Future<void> choose(String way) async {
    await mouse.click(find.bySemanticsLabel('Guide settings'));
    await mouse.click(find.text('Trackpad in the guide'));
    await mouse.click(find.text(way));
    await ctx.back();
  }

  Finder get _finder => find.byWidgetPredicate((widget) => widget is CustomPaint && widget.painter is GuidePainter);

  GuidePainter get _painter => ctx.tester.widget<CustomPaint>(_finder).painter! as GuidePainter;

  Rect get grid => ctx.tester.getRect(_finder);

  Rect get hours => ctx.tester.getRect(
    find.byWidgetPredicate((widget) => widget is CustomPaint && widget.painter is GuideHoursPainter),
  );

  GuideWindow get view => _painter.view.at;

  DateTime get start => DateTime.fromMillisecondsSinceEpoch(view.time.round(), isUtc: true);

  double get halfHour => grid.width * guideStep.inMilliseconds / _painter.scene.span;

  /// Half an hour after the beginning of a show, such as 2-1.
  Offset placeOf(int channel, int hour) {
    final time = server.start.add(Duration(hours: hour, minutes: 20)).millisecondsSinceEpoch;
    return Offset(
      grid.left + (time - view.time) / guideStep.inMilliseconds * halfHour,
      grid.top + (channel - 0.5 - view.row) * GuideMetrics.rowHeight,
    );
  }

  Offset channelAt(int channel) => Offset(grid.left - 40, placeOf(channel, 0).dy);

  /// What is said above the guide.
  Finder told(String title) => find.descendant(of: find.byType(ProgrammeBand), matching: find.text(title));

  Finder arrow({required bool isLater}) =>
      find.byWidgetPredicate((widget) => widget is GuideArrow && widget.isLater == isLater);
}

void main() {
  testWidgets('pointing at something says what it is, and moves nothing', (tester) async {
    final guide = await _Guide.open(tester);
    final view = guide.view;

    await guide.mouse.moveTo(guide.placeOf(9, 1));

    expect(guide.told('Show 9-1'), findsOneWidget);
    expect(guide.view, view);
    expect(guide.mouse.cursor, SystemMouseCursors.click);

    await guide.mouse.moveTo(guide.channelAt(4));

    expect(guide.told('Channel 4'), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('pointing builds what is said and the two channels it is between, and no more', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(2, 0));

    Future<void> point() => guide.mouse.moveTo(guide.placeOf(6, 1));

    expect(await countBuilt<ChannelLogo>(point), 2);
    for (final other in [2, 3]) {
      Future<void> pointElsewhere() => guide.mouse.moveTo(guide.placeOf(other, other - 2));
      expect(await countBuilt<GuideView>(pointElsewhere), 0);
      expect(await countBuilt<ButtonRow>(point), 0);
    }
    await guide.mouse.moveTo(guide.placeOf(6, 1) + const Offset(3, 3));
    expect(await countBuilt<Widget>(point), 0);
    await guide.ctx.finish();
  });

  testWidgets('a click opens what is there', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(5, 1));

    await guide.mouse.press();

    expect(find.text('Show 5-1'), findsOneWidget);
    expect(find.text(t('record')), findsOneWidget);

    await guide.ctx.back();
    expect(guide.told('Show 5-1'), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a click on what is on watches it', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(3, 0));

    await guide.mouse.press();
    await guide.ctx.settle();

    expect(guide.ctx.platform.player.sessions, hasLength(1));
    await guide.ctx.finish();
  });

  testWidgets('a click below the last channel does nothing', (tester) async {
    final guide = await _Guide.open(tester, channels: 3);
    await guide.mouse.moveTo(guide.placeOf(6, 1));

    await guide.mouse.press();
    await guide.mouse.press(button: kSecondaryButton);

    expect(guide.told('Show 1-0'), findsOneWidget);
    expect(find.text(t('open_details')), findsNothing);
    expect(guide.mouse.cursor, isNot(SystemMouseCursors.click));
    await guide.ctx.finish();
  });

  testWidgets('the other button does what holding OK does', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(5, 1));

    await guide.mouse.press(button: kSecondaryButton);

    expect(find.text(t('open_details')), findsOneWidget);
    expect(find.text(t('record')), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a finger that stays does the same, and lifting it presses nothing', (tester) async {
    final guide = await _Guide.open(tester);

    final finger = await tester.startGesture(guide.placeOf(5, 1));
    // None is ever quite still.
    await finger.moveBy(const Offset(8, 4));
    await guide.ctx.settle();
    expect(find.text(t('open_details')), findsOneWidget);
    await finger.up();
    await guide.ctx.settle();

    expect(find.text(t('open_details')), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a finger that is lifted at once opens what is there', (tester) async {
    final guide = await _Guide.open(tester);

    await tester.tapAt(guide.placeOf(5, 1));
    await guide.ctx.settle();

    expect(find.descendant(of: find.byType(ProgrammeSheet), matching: find.text('Show 5-1')), findsOneWidget);
    expect(find.text(t('record')), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a finger that pulls opens nothing, however long it stays', (tester) async {
    final guide = await _Guide.open(tester);

    final finger = await tester.startGesture(guide.placeOf(5, 1));
    // Until it is clear which way it goes.
    await finger.moveBy(const Offset(0, -kTouchSlop - 1));
    await finger.moveBy(const Offset(0, -2.0 * GuideMetrics.rowHeight));
    await guide.ctx.settle();
    expect(guide.view.row, closeTo(2, 0.01));
    await finger.up();
    await guide.ctx.settle();

    expect(find.text(t('open_details')), findsNothing);
    expect(guide.told('Show 5-1'), findsOneWidget);
    await guide.ctx.finish();
  });

  for (final (name, button) in [('middle', kMiddleMouseButton), ('forward', kForwardMouseButton)]) {
    testWidgets('the $name button does nothing', (tester) async {
      final guide = await _Guide.open(tester);
      await guide.mouse.moveTo(guide.placeOf(5, 1));

      await guide.mouse.press(button: button);

      expect(find.text(t('open_details')), findsNothing);
      expect(guide.told('Show 5-1'), findsOneWidget);
      await guide.ctx.finish();
    });
  }

  testWidgets('the wheel goes through the channels, and points at what comes under the mouse', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(2, 1));

    await guide.mouse.scroll(5 * 53);

    expect(guide.view.row, 5);
    expect(guide.told('Show 7-1'), findsOneWidget);

    await guide.mouse.scroll(-20 * 53);
    expect(guide.view.row, 0);
    expect(guide.told('Show 2-1'), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('the wheel works from what is said above as well', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.pointAt(guide.told('Show 1-0'));

    await guide.mouse.scroll(5 * 53);

    expect(guide.view.row, 5);
    expect(guide.told('Show 6-0'), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a wheel that turns sideways goes through time', (tester) async {
    final guide = await _Guide.open(tester);
    final start = guide.start;
    await guide.mouse.moveTo(guide.placeOf(2, 1));

    await guide.mouse.scroll(4 * 53, axis: Axis.horizontal);

    expect(guide.start, start.add(guideStep * 4));
    expect(guide.view.row, 0);
    expect(guide.told('Show 2-3'), findsOneWidget);

    await guide.mouse.scroll(-9 * 53, axis: Axis.horizontal);
    expect(guide.start, start);
    await guide.ctx.finish();
  });

  testWidgets('Shift and the wheel go through time', (tester) async {
    final guide = await _Guide.open(tester);
    final start = guide.start;
    await guide.mouse.moveTo(guide.placeOf(2, 1));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await guide.mouse.scroll(2 * 53);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

    expect(guide.start, start.add(guideStep * 2));
    expect(guide.mouse.isShown, isTrue);
    await guide.ctx.finish();
  });

  testWidgets('a pull moves the guide both ways, and what was taken stays with the mouse', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(9, 2));
    final (start, halfHour) = (guide.start, guide.halfHour);

    final hand = await guide.mouse.hold(guide.placeOf(9, 2));
    final by = Offset(-1.7 * halfHour, -3.4 * GuideMetrics.rowHeight);
    for (final share in [0.3, 0.6, 1.0]) {
      await hand.moveTo(guide.mouse.place + by * share);
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Exactly as far as the hand.
    expect(guide.view.row, closeTo(3.4, 0.01));
    expect((guide.view.time - start.millisecondsSinceEpoch) / guideStep.inMilliseconds, closeTo(1.7, 0.01));
    expect(guide.told('Show 9-2'), findsOneWidget);
    expect(guide.mouse.cursor, SystemMouseCursors.grabbing);
    expect(guide.ctx.platform.player.sessions, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await hand.release();

    expect(guide.start, start.add(guideStep * 2));
    expect(guide.view.row, 3);
    expect(guide.told('Show 9-2'), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a pull that is let go on the way goes on a little', (tester) async {
    final guide = await _Guide.open(tester);

    final hand = await guide.mouse.hold(guide.placeOf(9, 1));
    for (var i = 1; i <= 8; i++) {
      await hand.moveTo(guide.mouse.place - Offset(0, 20.0 * i), at: Duration(milliseconds: 10 * i));
    }
    final row = guide.view.row;
    await hand.release(at: const Duration(milliseconds: 81));

    expect(row, closeTo(160 / GuideMetrics.rowHeight, 0.01));
    expect(guide.view.row, greaterThan(row + 3));
    await guide.ctx.finish();
  });

  for (final kind in Pad.values) {
    testWidgets('the guide follows two fingers through a turn on ${kind.name}', (tester) async {
      final guide = await _Guide.openStraight(tester, kind: kind, channels: 300);
      final pad = TestPad(guide.ctx, guide.grid.center, kind);
      final start = guide.view;
      double across() => (guide.view.time - start.time) * guide.halfHour / guideStep.inMilliseconds;
      double down() => (guide.view.row - start.row) * GuideMetrics.rowHeight;

      await pad.start();
      await pad.move(1, 0, times: 2);
      await pad.move(0, 0.5, times: 12);
      final slow = down();
      await pad.move(1, 8, times: 10);
      final straight = (across(), down());
      await pad.slant(10);
      final slant = (across(), down());
      await pad.move(8, 0, times: 10);
      final turn = (across(), down());
      await pad.lift();
      await guide.ctx.settle(const Duration(seconds: 4));

      expect(slow, closeTo(6, 0.01));
      expect(straight.$1, closeTo(0, 0.01));
      expect(straight.$2, closeTo(86, 0.01));
      expect(slant.$1, closeTo(0, 0.01));
      expect(slant.$2, closeTo(146, 0.01));
      expect(turn.$1, closeTo(80, 0.01));
      expect(turn.$2, 3 * GuideMetrics.rowHeight);
      expect(guide.view.row, 3);
      expect(across() / guide.halfHour, closeTo((across() / guide.halfHour).round(), 0.001));
      if (kind != Pad.native) {
        expect(across(), closeTo((80 / guide.halfHour).round() * guide.halfHour, 0.01));
      }
      await guide.ctx.finish();
    });

    testWidgets('the guide only takes a turn where there is more, and back on ${kind.name}', (tester) async {
      final guide = await _Guide.openStraight(tester, kind: kind);
      final start = guide.view;
      final pad = TestPad(guide.ctx, guide.grid.center, kind);
      await pad.start();
      await pad.move(0, 7, times: 8);
      await pad.move(-8, 1, times: 4);
      expect(guide.view.row * GuideMetrics.rowHeight, closeTo(60, 0.01));
      expect(guide.view.time, start.time);
      await pad.move(10, 0, times: 12);
      expect(guide.view.row, 1);
      expect((guide.view.time - start.time) * guide.halfHour / guideStep.inMilliseconds, closeTo(120, 0.01));
      await pad.move(0, 8, times: 6);
      expect(guide.view.row * GuideMetrics.rowHeight, closeTo(104, 0.01));
      expect(guide.view.time - start.time, guideStep.inMilliseconds);
      await pad.lift();
      await guide.ctx.settle(const Duration(seconds: 3));
      expect(guide.view.time - start.time, guideStep.inMilliseconds);
      await guide.ctx.finish();
    });

    testWidgets('the guide follows two fingers in all directions on ${kind.name}', (tester) async {
      final guide = await _Guide.open(tester, kind: kind);
      final pad = TestPad(guide.ctx, guide.grid.center, kind);
      final start = guide.view;
      await pad.start();
      await pad.move(1, 0);
      await pad.move(-1, 0);
      await pad.move(0, 0.5, times: 8);
      expect(guide.view.row * GuideMetrics.rowHeight, closeTo(4, 0.01));
      await pad.move(1, 8, times: 10);
      expect(guide.view.time, start.time);
      await pad.move(5, 0, times: 4);
      expect((guide.view.time - start.time) * guide.halfHour / guideStep.inMilliseconds, closeTo(20, 0.01));
      await pad.move(-5, 0, times: 4);
      await pad.move(8, 8, times: 10);
      expect((guide.view.time - start.time) * guide.halfHour / guideStep.inMilliseconds, closeTo(80, 0.01));
      expect(guide.view.row * GuideMetrics.rowHeight, closeTo(164, 0.01));
      await pad.lift();
      await guide.ctx.settle(const Duration(seconds: 3));
      if (kind == Pad.native) {
        expect(guide.view.row, greaterThan(3));
        expect(guide.view.time - start.time, greaterThan(guideStep.inMilliseconds));
      } else {
        expect(guide.view.row, 3);
        expect(guide.view.time - start.time, (80 / guide.halfHour).round() * guideStep.inMilliseconds);
      }
      await guide.ctx.finish();
    });
  }

  testWidgets('the way two fingers move the guide can be chosen, and the choice stays', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.click(find.bySemanticsLabel('Guide settings'));
    expect(find.text('All directions'), findsOneWidget);
    await guide.ctx.back();
    for (final (way, isFree) in [('One direction', false), ('All directions', true)]) {
      await guide.choose(way);
      expect(DevicePreferences(guide.ctx.platform.store).isGuideFree.value, isFree);
    }
    await guide.ctx.finish();
  });

  for (final phone in [null, const Size(390, 844)]) {
    testWidgets('the trackpad setting stays away on a ${phone == null ? 'TV' : 'phone without a pointer'}', (
      tester,
    ) async {
      final ctx = await LiveTvServer(tester).open(tab: LiveTvTab.guide, phone: phone);
      showGuideSettings(tester.element(find.byType(GuideView))).ignore();
      await ctx.settle();
      expect(find.text('Guide settings'), findsOneWidget);
      expect(find.text('Trackpad in the guide'), findsNothing);
      await ctx.finish();
    });
  }

  testWidgets('a touch without a pan stops a Mac throw at the nearest channel', (tester) async {
    final guide = await _Guide.open(tester);
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    await pad.move(0, 24, times: 10);
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 32));
    final caught = guide.view.row;
    await tester.sendEventToBinding(PointerScrollInertiaCancelEvent(position: guide.grid.center));
    await guide.ctx.settle();
    expect(guide.view.row, caught.roundToDouble());
    await guide.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('moving inside a guide of 300 channels builds no page', (tester) async {
    final guide = await _Guide.open(tester, channels: 300);
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    expect(await countBuilt<GuideView>(() => pad.move(1, 6, times: 24)), 0);
    await pad.lift();
    await guide.ctx.finish();
  });

  for (final kind in [Pad.chromium, Pad.firefox]) {
    testWidgets('a quick throw on ${kind.name} takes only the momentum sent by the browser', (tester) async {
      final guide = await _Guide.openStraight(tester, kind: kind);
      final pad = TestPad(guide.ctx, guide.grid.center, kind);
      final start = guide.view;
      await pad.move(0, 32, times: 10);
      await pad.move(10, 24);
      await pad.move(9, 8);
      await pad.move(8, 2);
      await pad.move(6, 1, times: 3);
      expect(guide.view.row * GuideMetrics.rowHeight, closeTo(357, 0.01));
      expect(guide.view.time, start.time);
      await guide.ctx.settle();
      expect(guide.view.row, 6);
      await guide.ctx.finish();
    });
  }

  testWidgets('Shift and a Firefox pixel wheel move the guide through time', (tester) async {
    final guide = await _Guide.open(tester, kind: Pad.firefox);
    final start = guide.view;
    final pad = TestPad(guide.ctx, guide.grid.center, Pad.firefox);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await pad.move(0, 53);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await guide.ctx.settle();
    expect((guide.view.time - start.time, guide.view.row - start.row), (guideStep.inMilliseconds, 0));
    await guide.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('slowing sharply into the channels never throws the guide backwards', (tester) async {
    final guide = await _Guide.openStraight(tester);
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    await pad.move(8, 0, times: 4);
    await pad.move(0, 24);
    await pad.move(0, 4);
    expect(guide.view.row * GuideMetrics.rowHeight, closeTo(28, 0.01));
    await pad.lift();
    await guide.ctx.settle();
    expect(guide.view.row, 1);
    await guide.ctx.finish();
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.linux}));

  testWidgets('small line turns of a Firefox wheel still add up after a pause', (tester) async {
    final guide = await _Guide.open(tester, kind: Pad.firefox);
    await guide.mouse.moveTo(guide.grid.center);
    guide.ctx.platform.page!.wheelInPixels = false;
    for (var i = 0; i < 5; i++) {
      await guide.mouse.scroll(12);
    }
    expect(guide.view.row, 1);
    await guide.ctx.finish();
  });

  testWidgets('a large first pixel report in Firefox still follows the fingers', (tester) async {
    final guide = await _Guide.open(tester, kind: Pad.firefox);
    final pad = TestPad(guide.ctx, guide.grid.center, Pad.firefox);
    await pad.move(0, 74);
    expect(guide.view.row * GuideMetrics.rowHeight, closeTo(74, 0.01));
    await guide.ctx.finish();
  });

  testWidgets('two half turns of a mouse wheel on Chromium still make a notch', (tester) async {
    final guide = await _Guide.open(tester, kind: Pad.chromium);
    await guide.mouse.moveTo(guide.grid.center);
    await guide.mouse.scroll(25);
    expect(guide.view.row, 0);
    await guide.mouse.scroll(25);
    expect(guide.view.row, 1);
    await guide.ctx.finish();
  });

  testWidgets('a browser settles after a pause and starts afresh, and still takes the wheel', (tester) async {
    final guide = await _Guide.open(tester, kind: Pad.firefox);
    final start = guide.view;
    final pad = TestPad(guide.ctx, guide.grid.center, Pad.firefox);
    await pad.move(0, 6, times: 6);
    await tester.pump(const Duration(milliseconds: 56));
    expect(guide.view.row * GuideMetrics.rowHeight, closeTo(36, 0.01));
    await guide.ctx.settle();
    expect(guide.view.row, 1);
    await pad.move(8, 0);
    expect((guide.view.time - start.time) * guide.halfHour / guideStep.inMilliseconds, closeTo(8, 0.01));
    await guide.ctx.settle();
    await guide.mouse.moveTo(guide.grid.center);
    guide.ctx.platform.page!.wheelInPixels = false;
    await guide.mouse.scroll(53);
    expect(guide.view.row, 2);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await guide.mouse.scroll(53);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(guide.view.time - start.time, guideStep.inMilliseconds);
    await guide.ctx.finish();
  });

  for (final action in ['point', 'leave', 'wheel', 'key']) {
    testWidgets('the guide remembers the last selection during a throw ($action)', (tester) async {
      final guide = await _Guide.open(tester);
      final from = guide.channelAt(2);
      final mouse = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.addPointer(location: Offset.zero));
      await tester.sendEventToBinding(mouse.hover(from));
      final pad = TestPad(guide.ctx, from);
      await pad.start();
      await pad.move(24, 0, times: 10);
      await pad.lift();
      await tester.pump(const Duration(milliseconds: 32));
      if (action == 'key') {
        await guide.ctx.press([down]);
      } else {
        await tester.sendEventToBinding(mouse.hover(guide.channelAt(5)));
        await tester.pump();
        if (action == 'leave') {
          await tester.sendEventToBinding(mouse.hover(const Offset(10, 20)));
        } else if (action == 'wheel') {
          await tester.sendEventToBinding(mouse.scroll(const Offset(0, 1)));
        }
      }
      await guide.ctx.settle(const Duration(seconds: 3));
      expect(guide.told(action == 'key' ? 'Channel 3' : 'Channel 5'), findsOneWidget);
      await guide.ctx.finish();
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('a rest at an unfinished turn leaves the guide on the nearest channel', (tester) async {
    final guide = await _Guide.open(tester);
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    await pad.move(0, 32, times: 8);
    await pad.move(8, 1);
    await tester.pump(const Duration(milliseconds: 200));
    await pad.lift();
    await guide.ctx.settle(const Duration(seconds: 3));
    expect(guide.view.row, 5);
    await guide.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a flick back in time carries the guide back after the turn', (tester) async {
    final guide = await _Guide.open(tester);
    final start = guide.view.time;
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    await pad.move(32, 0, times: 8);
    await pad.move(0, 6, times: 2);
    await pad.move(-14, 0, times: 2);
    final atLift = (guide.view.time - start) / guideStep.inMilliseconds;
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 48));
    expect((guide.view.time - start) / guideStep.inMilliseconds, lessThan(atLift));
    await guide.ctx.settle(const Duration(seconds: 3));
    expect(guide.view.time, start);
    await guide.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('a flick carries the guide as far as a list on a Mac', (tester) async {
    final guide = await _Guide.open(tester, channels: 300);
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    await pad.move(0, 32, times: 10);
    final atLift = guide.view.row * GuideMetrics.rowHeight;
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 300));
    final later = guide.view.row * GuideMetrics.rowHeight;
    await guide.ctx.settle(const Duration(seconds: 3));
    final atRest = guide.view.row * GuideMetrics.rowHeight;
    expect(atLift, closeTo(320, 0.01));
    expect(later - atLift, closeTo(839, 1));
    expect(atRest, greaterThan(later));
    expect(guide.view.row, guide.view.row.roundToDouble());
    await guide.ctx.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('two fingers at rest catch the guide, and a pinch does not scroll it', (tester) async {
    final guide = await _Guide.open(tester);
    final pad = TestPad(guide.ctx, guide.grid.center);
    await pad.start();
    await pad.move(0, 20, times: 10);
    await pad.lift();
    await tester.pump(const Duration(milliseconds: 48));
    await pad.start();
    final caught = guide.view;
    await tester.pump(const Duration(milliseconds: 150));
    expect(guide.view, caught);
    await pad.move(0, 8, times: 10, scale: 1.2);
    expect(guide.view, caught);
    await pad.lift();
    await guide.ctx.settle();
    expect(guide.view.row, caught.row.roundToDouble());
    await guide.ctx.finish();
  });

  testWidgets('two fingers going through time do not drift through channels', (tester) async {
    final guide = await _Guide.open(tester);
    final start = guide.start;

    await pan(guide.ctx, guide.placeOf(5, 1), by: Offset(-2 * guide.halfHour, -30));

    expect(guide.start.isAfter(start), isTrue);
    expect(guide.view.row, 0);
    await guide.ctx.finish();
  });

  testWidgets('a pull ends with the page', (tester) async {
    final guide = await _Guide.open(tester);
    final hand = await guide.mouse.hold(guide.placeOf(9, 2));
    await hand.moveTo(guide.mouse.place - const Offset(0, 100));

    await guide.ctx.back();
    expect(find.byType(GuideView), findsNothing);
    await hand.moveTo(guide.mouse.place - const Offset(0, 200));
    await hand.release();

    await guide.ctx.finish();
  });

  testWidgets('so do two fingers', (tester) async {
    final guide = await _Guide.open(tester);
    final fingers = TestPointer(90, PointerDeviceKind.trackpad);
    final place = guide.placeOf(5, 1);
    await tester.sendEventToBinding(fingers.panZoomStart(place));
    await tester.sendEventToBinding(fingers.panZoomUpdate(place, pan: const Offset(0, -50)));

    await guide.ctx.back();
    expect(find.byType(GuideView), findsNothing);
    await tester.sendEventToBinding(fingers.panZoomUpdate(place, pan: const Offset(0, -90)));
    await tester.sendEventToBinding(fingers.panZoomEnd());

    await guide.ctx.finish();
  });

  testWidgets('its arrows go through time, and stay where they are', (tester) async {
    final guide = await _Guide.open(tester);
    final start = guide.start;
    final later = guide.arrow(isLater: true);
    final place = tester.getCenter(later);

    await guide.mouse.click(later);
    // Half an hour of what was there is still there.
    expect(guide.start, start.add(guideStep * 5));

    await guide.mouse.press();
    expect(guide.start, start.add(guideStep * 10));
    expect(tester.getCenter(later), place);

    await guide.mouse.click(guide.arrow(isLater: false));
    await guide.mouse.press();
    expect(guide.start, start);

    await guide.mouse.press();
    expect(guide.start, start);
    expect(guide.mouse.cursor, isNot(SystemMouseCursors.click));
    await guide.ctx.finish();
  });

  testWidgets('a click on a time goes there', (tester) async {
    final guide = await _Guide.open(tester);
    final start = guide.start;

    await guide.mouse.moveTo(guide.hours.centerLeft + Offset(2.4 * guide.halfHour, 0));
    await guide.mouse.press();

    expect(guide.start, start.add(guideStep * 2));
    await guide.ctx.finish();
  });

  testWidgets('the keys go on from what the mouse has put on the screen', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(2, 1));
    await guide.mouse.scroll(50 * 53);
    await guide.mouse.moveTo(Offset(guide.grid.center.dx, 40));

    await guide.ctx.press([down]);
    expect(guide.told('Show 53-1'), findsOneWidget);
    expect(guide.view.row, 50);

    await guide.mouse.moveTo(guide.placeOf(56, 1));
    await guide.ctx.press([up]);
    expect(guide.told('Show 55-1'), findsOneWidget);
    await guide.ctx.finish();
  });

  testWidgets('a mouse at rest leaves the highlight to the keys', (tester) async {
    final guide = await _Guide.open(tester);
    await guide.mouse.moveTo(guide.placeOf(5, 1));

    await guide.ctx.press([for (var i = 0; i < 12; i++) down]);

    expect(guide.told('Show 17-1'), findsOneWidget);
    expect(guide.mouse.isShown, isFalse);
    await guide.ctx.finish();
  });

  testWidgets('on a TV a click opens what is there or goes to a time, and nothing else is new', (tester) async {
    final guide = await _Guide.open(tester, window: null);
    final start = guide.start;
    expect(find.byType(GuideArrow), findsNothing);

    await tester.tapAt(guide.hours.centerLeft + Offset(2.4 * guide.halfHour, 0));
    await guide.ctx.settle();
    expect(guide.start, start.add(guideStep * 2));

    await tester.tapAt(guide.placeOf(4, 1));
    await guide.ctx.settle();
    expect(find.text('Show 4-1'), findsOneWidget);
    expect(find.text(t('record')), findsOneWidget);
    await guide.ctx.finish();
  });
}
