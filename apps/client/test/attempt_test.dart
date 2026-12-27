import 'dart:async';

import 'package:client/components/toasts.dart';
import 'package:client/screens/attempt.dart';
import 'package:client/screens/home_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

void main() {
  for (final (reason, fail) in [('that worked', false), ('that failed', true)]) {
    testWidgets('the next person does not hear of something $reason', (tester) async {
      final ctx = TestContext(tester, const {});
      await ctx.start();
      final answer = Completer<void>();
      final context = tester.element(find.byType(HomeView));
      final attempted = attempt(context, () => answer.future, done: 'Requested');
      await ctx.services.accounts.activate(null);
      await ctx.settle();

      fail ? answer.completeError(const ServerUnreachable('silent')) : answer.complete();
      await ctx.settle();

      expect(await attempted, !fail);
      expect(find.text('Requested'), findsNothing);
      expect(find.textContaining('server'), findsNothing);
      await ctx.finish();
    });
  }

  testWidgets('what was said to someone goes with them, and what is about their sign-in stays', (tester) async {
    final ctx = TestContext(tester, const {});
    await ctx.start();
    await attempt(tester.element(find.byType(HomeView)), () async {}, done: 'Requested');
    ctx.services.toasts.show(const Toast('Zed was signed out', isAboutPeople: true));
    await tester.pump();
    expect(find.text('Requested'), findsOneWidget);

    await ctx.services.accounts.activate(null);
    await tester.pump();

    expect(find.text('Requested'), findsNothing);
    expect(find.text('Zed was signed out'), findsOneWidget);
    await ctx.finish();
  });
}
