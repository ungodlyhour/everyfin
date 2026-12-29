import 'dart:async';

import 'package:client/constants.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_launchers.dart';
import 'harness.dart';

void main() {
  const deck = Size(1280, 800);
  const question = 'Put Everyfin in your menu and in Steam?';
  late FakeLauncherDevice device;
  setUp(() => device = FakeLauncherDevice());

  Future<TestContext> open(WidgetTester tester, {Size size = deck, bool isSignedIn = true}) async {
    final ctx = TestContext(tester, {});
    ctx.platform.launchers = Launchers(device, ctx.platform.store);
    await ctx.start(window: size, isSignedIn: isSignedIn);
    expect(find.text(question), findsNothing);
    await ctx.settle(calmDelay * 2);
    return ctx;
  }

  testWidgets('nobody is asked before signing in', (tester) async {
    final ctx = await open(tester, isSignedIn: false);
    expect(find.text(question), findsNothing);
    await ctx.finish();
  });

  testWidgets('a file that arrived while the question was open gets no success message', (tester) async {
    final ctx = await open(tester);
    device.menu = MenuEntry.occupied;
    await ctx.press([select]);
    expect(find.text('It is in Steam'), findsNothing);
    expect(find.text('Open the copy in Applications first'), findsOneWidget);
    expect(device.steps, isEmpty);
    await ctx.finish();
  });

  testWidgets('one answer adds both, with the pictures', (tester) async {
    final ctx = await open(tester);
    expect(find.text(question), findsOneWidget);
    await ctx.shoot('question');
    await ctx.press([select]);
    expect(device.steps, ['menu', 'steam', 'pictures']);
    await ctx.openSettings('On this computer');
    expect(find.textContaining('It is in Steam'), findsOneWidget);
    await ctx.shoot('added');
    await ctx.choose('In the menu');
    expect(device.steps.last, 'remove');
    expect(find.textContaining('It is in Steam'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Not now lasts, and the settings still offer both', (tester) async {
    final ctx = await open(tester);
    await tester.tap(find.text('Not now'));
    await ctx.settle();
    expect(Launchers(device, ctx.platform.store).mayAsk, isFalse);
    expect(device.steps, isEmpty);
    await ctx.openSettings('On this computer');
    await ctx.shoot('settings');
    await ctx.choose('In Steam');
    expect(device.steps, ['menu', 'steam', 'pictures']);
    await ctx.finish();
  });

  testWidgets('Menu only leaves Steam alone even in the smallest window', (tester) async {
    final ctx = await open(tester, size: const Size(640, 360));
    await tester.tap(find.text('Menu only'));
    await ctx.settle();
    expect(device.steps, ['menu']);
    await ctx.finish();
  });

  for (final (steam, message) in [
    (SteamEntry.flatpak, 'Steam from Flatpak'),
    (SteamEntry.unavailable, "Steam isn't installed"),
  ]) {
    testWidgets('the question and the buttons leave out Steam with $steam', (tester) async {
      device.steam = steam;
      final ctx = await open(tester);
      expect(find.text('Put Everyfin in your menu?'), findsOneWidget);
      await ctx.back();
      expect(ctx.platform.launchers!.mayAsk, isFalse);
      await ctx.openSettings('On this computer');
      expect(find.textContaining(message), findsOneWidget);
      await ctx.press([down, select]);
      await tester.tap(find.text('In Steam'));
      expect(device.steps, isEmpty);
      await ctx.finish();
    });
  }

  testWidgets('a package offers just the missing pictures', (tester) async {
    device
      ..isOutside = false
      ..menu = MenuEntry.package
      ..steam = SteamEntry.needsPictures;
    final ctx = await open(tester);
    await ctx.openSettings('On this computer');
    expect(find.text('In the menu'), findsNothing);
    await ctx.choose('In Steam');
    expect(device.steps, ['pictures']);
    await ctx.finish();
  });

  testWidgets('waiting for Steam leaves the page usable and a second press does nothing', (tester) async {
    device
      ..isGameMode = true
      ..wait = Completer();
    final ctx = await open(tester);
    await ctx.openSettings('On this computer');
    await ctx.choose('In Steam');
    expect(find.text('Waiting for Steam'), findsOneWidget);
    await ctx.press([select]);
    expect(device.steps, ['menu', 'steam']);
    device.wait!.completeError(TimeoutException('Steam'));
    await ctx.settle();
    expect(find.textContaining('Check your Steam library'), findsOneWidget);
    expect(find.textContaining('Remove from the menu'), findsOneWidget);
    await ctx.finish();
  });
}
