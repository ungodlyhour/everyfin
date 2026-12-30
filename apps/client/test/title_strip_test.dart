import 'package:client/components/title_strip.dart';
import 'package:client/platform/platform.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _window = Size(1280, 720);
const _nothing = Offset(760, 40);
const _way = Offset(28, 47);

class _MacLike extends FakePlatform implements WithTitleBar {
  _MacLike(WidgetTester tester) : super(now: () => testNow(tester));

  int times = 0;

  @override
  void pressTitleBar() => times++;
}

/// A mouse whose clicks come [_pace] after each other.
class _Mouse {
  _Mouse(this.tester);

  static const _pace = Duration(milliseconds: 150);

  final WidgetTester tester;
  Duration _now = Duration.zero;

  Future<void> click(Offset at, {Duration after = _pace}) async {
    _now += after;
    final hand = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await hand.down(at, timeStamp: _now);
    await hand.up(timeStamp: _now);
    await tester.pump();
  }
}

void main() {
  Future<(TestContext, _MacLike, _Mouse)> start(WidgetTester tester) async {
    final platform = _MacLike(tester);
    final ctx = TestContext(tester, const {}, platform: platform);
    await ctx.start(window: _window);
    return (ctx, platform, _Mouse(tester));
  }

  testWidgets('two clicks beside everything at the top are two on the bar of the window', (tester) async {
    final (ctx, platform, mouse) = await start(tester);

    await mouse.click(_nothing);
    expect(platform.times, 0);
    await mouse.click(_nothing);
    expect(platform.times, 1);

    await mouse.click(_nothing);
    expect(platform.times, 1, reason: 'the third is the first of the next two');
    await ctx.finish();
  });

  testWidgets('two that do not belong together are nothing', (tester) async {
    final (ctx, platform, mouse) = await start(tester);

    await mouse.click(_nothing);
    await mouse.click(_nothing, after: const Duration(seconds: 1));
    await mouse.click(_nothing + const Offset(200, 0));

    expect(platform.times, 0);
    await ctx.finish();
  });

  testWidgets('clicks on something there are for that alone', (tester) async {
    final (ctx, platform, mouse) = await start(tester);
    final films = tester.getCenter(find.text('Films').first);

    await mouse.click(films);
    await mouse.click(films);
    await ctx.settle();

    expect(platform.times, 0);
    await ctx.finish();
  });

  testWidgets('clicks further down are nothing', (tester) async {
    final (ctx, platform, mouse) = await start(tester);

    await mouse.click(const Offset(760, 130));
    await mouse.click(const Offset(760, 130));

    expect(platform.times, 0);
    await ctx.finish();
  });

  testWidgets('clicks on a film that plays are for that', (tester) async {
    final (ctx, platform, mouse) = await start(tester);
    await mouse.click(const Offset(180, 410));
    await ctx.settle();

    await mouse.click(_nothing);
    await mouse.click(_nothing);

    expect(platform.times, 0);
    await ctx.finish();
  });

  testWidgets('the page of a film has it too, and a click that goes back is not the first of two', (tester) async {
    final (ctx, platform, mouse) = await start(tester);
    await mouse.click(const Offset(129, 680));
    await ctx.settle();
    await mouse.click(_nothing);
    await mouse.click(_nothing);
    expect(platform.times, 1);

    await mouse.click(_way);
    await ctx.settleMessages();
    await ctx.settle();
    expect(find.text('Continue watching'), findsOneWidget);
    await mouse.click(_way);
    expect(platform.times, 1);
    await ctx.finish();
  });

  testWidgets('something that goes by the press itself is left alone', (tester) async {
    var times = 0;
    var presses = 0;
    await tester.pumpWidget(
      TitleStrip(
        onDoublePress: () => times++,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(behavior: HitTestBehavior.opaque, onHorizontalDragDown: (_) => presses++),
        ),
      ),
    );
    final mouse = _Mouse(tester);

    await mouse.click(const Offset(40, 20));
    await mouse.click(const Offset(40, 20));

    expect((presses, times), (2, 0));
  });
}
