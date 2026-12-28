import 'package:client/components/while_seen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

void main() {
  const every = Duration(minutes: 1);

  testWidgets('nothing is done while nobody sees the app, and once what came due meanwhile', (tester) async {
    final ctx = TestContext(tester, const {});
    await ctx.start();
    var turns = 0;
    final page = WhileSeen(every: every, onTurn: () => turns++, child: const SizedBox());
    Navigator.of(
      tester.element(find.byType(HomeShell)),
    ).push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => page)).ignore();
    await ctx.settle();
    await tester.pump(every);
    expect(turns, 1);

    hideApp(tester);
    await tester.pump(every * 4.9);
    expect(turns, 1);
    showApp(tester);
    expect(turns, 2);

    hideApp(tester);
    await tester.pump(every * 0.9);
    showApp(tester);
    expect(turns, 2);
    await tester.pump(every * 0.1);
    expect(turns, 3);
    await ctx.finish();
  });
}
