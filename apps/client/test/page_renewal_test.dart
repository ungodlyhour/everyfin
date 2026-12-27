import 'package:client/constants.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'music_server.dart';

/// A tab that stays open while the plugin that hands out its page is updated.
void main() {
  Future<(TestContext, FakeBrowserPage)> open(
    WidgetTester tester, {
    bool hasNewer = false,
    Duration after = Duration.zero,
  }) async {
    final ctx = TestContext(tester, const {});
    final page = FakeBrowserPage(
      server: ServerInfo(id: 's1', name: 'Home', version: '12.4.0', baseUrl: Uri.parse('http://server')),
    )..hasNewer = hasNewer;
    ctx.platform
      ..page = page
      ..wayOut = Observable(false);
    // From now on it counts.
    expect(ctx.platform.clock.uptime, Duration.zero);
    await tester.pump(after);
    await ctx.start();
    return (ctx, page);
  }

  /// The server starts again, and answers once more.
  Future<void> restart(TestContext ctx) async {
    final gaps = ctx.session.events.gaps.value;
    ctx.socket.hangUp();
    while (ctx.session.events.gaps.value == gaps) {
      await ctx.tester.pump(const Duration(milliseconds: 100));
    }
    await ctx.settle();
  }

  testWidgets('is loaded anew once the server is back and has another page', (tester) async {
    final (ctx, page) = await open(tester);
    expect((page.questions, page.loads), (0, 0));

    await restart(ctx);
    expect((page.questions, page.loads), (1, 0));

    page.hasNewer = true;
    await restart(ctx);
    expect((page.questions, page.loads), (2, 1));
    await ctx.finish();
  });

  for (final item in [newFilm(1), newSong(1)]) {
    testWidgets('goes on with ${item['Type']} until that is closed, also while it is paused', (tester) async {
      final (ctx, page) = await open(tester, hasNewer: true);
      await ctx.play(item);
      await restart(ctx);
      await ctx.session.player.pause();
      await ctx.settle();
      expect((page.questions, page.loads), (1, 0));

      await ctx.session.player.stop();
      await ctx.settle();

      expect(page.loads, 1);
      await ctx.finish();
    });
  }

  // Nobody has been signed in there, so there was no line that could be cut.
  testWidgets('that was open for long before somebody signed in is looked at then', (tester) async {
    final (ctx, page) = await open(tester, hasNewer: true, after: newPageLimit);

    expect((page.questions, page.loads), (1, 1));
    await ctx.finish();
  });
}
