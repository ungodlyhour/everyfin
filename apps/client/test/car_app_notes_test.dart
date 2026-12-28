import 'package:client/constants.dart';
import 'package:client/i18n.dart';
import 'package:client/platform/platform.dart';
import 'package:flutter_test/flutter_test.dart';

import 'guests.dart';
import 'harness.dart';
import 'music_server.dart';

const _restart = 'Restart this phone once, so that Android Auto finds Everyfin video';
const _apart = 'The car has an app of its own now';

void main() {
  Future<TestContext> start(
    WidgetTester tester, {
    required bool isForCar,
    bool isMissed = false,
    bool wait = true,
    CarState car = CarState.away,
    MemoryStore? before,
  }) async {
    isCarApp = isForCar;
    addTearDown(() => isCarApp = false);
    final ctx = TestContext(tester, {});
    ctx.platform.store.values.addAll(before?.values ?? const {});
    ctx.platform
      ..sibling = (FakeSibling()..isGone = isMissed)
      ..car = FakeCar(car)
      ..otherApps = FakeApps();
    await ctx.start(phone: phoneSize);
    if (wait) {
      await ctx.settle(calmDelay * 2);
    }
    return ctx;
  }

  testWidgets('the app for the screen of a car says once that the phone has to be started anew', (tester) async {
    final ctx = await start(tester, isForCar: true);
    expect(find.text(_restart), findsOneWidget);
    await tester.tap(find.text('OK'));
    await ctx.settle();
    expect(find.text(_restart), findsNothing);
    await ctx.finish();

    final again = await start(tester, isForCar: true, before: ctx.platform.store);
    expect(find.text(_restart), findsNothing);
    await again.finish();
  });

  testWidgets('it says nothing of that in the car, where it is by then, nor later on', (tester) async {
    final ctx = await start(tester, isForCar: true, car: CarState.parked);
    expect(find.text(_restart), findsNothing);
    expect(ctx.services.preferences.isCarAppExplained.value, isTrue);
    await ctx.finish();
  });

  testWidgets('its word goes when somebody takes the app to the car meanwhile', (tester) async {
    final ctx = await start(tester, isForCar: true);
    ctx.platform.car!.state.value = CarState.parked;
    await ctx.settle();

    expect(find.text(_restart), findsNothing);
    await ctx.finish();
  });

  testWidgets('a usual app that had the screen of a car in it leads once to the app for that', (tester) async {
    final ctx = await start(tester, isForCar: false, isMissed: true);
    expect(find.text(_apart), findsOneWidget);
    await tester.tap(find.text('Download it'));
    await ctx.settle();
    expect(ctx.platform.otherApps!.opened, [carAppAddress]);
    await ctx.finish();

    final again = await start(tester, isForCar: false, isMissed: true, before: ctx.platform.store);
    expect(find.text(_apart), findsNothing);
    await again.finish();
  });

  testWidgets('waits for someone who left the home page to come back', (tester) async {
    final ctx = await start(tester, isForCar: false, isMissed: true, wait: false);
    await ctx.fingers.tap(tester.getCenter(find.text('Zed').last));
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsNothing);

    await ctx.back();
    await ctx.settle(calmDelay);
    expect(find.text(_apart), findsOneWidget);
    await tester.tap(find.text('OK'));
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsNothing);
    await ctx.finish();
  });

  testWidgets('waits on another tab and while music plays at home', (tester) async {
    final ctx = await start(tester, isForCar: false, isMissed: true, wait: false);
    await ctx.fingers.tap(tester.getCenter(find.text('Search').last));
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsNothing);

    ctx.server.answers.addAll(songAnswers);
    await ctx.playSongs(1);
    await ctx.back();
    expect(ctx.session.player.isIdle, isFalse);
    await ctx.fingers.tap(tester.getCenter(find.text('Home').last));
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsNothing);

    await ctx.session.player.stop();
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('waits while the app is out of sight', (tester) async {
    final ctx = await start(tester, isForCar: false, isMissed: true, wait: false);
    hideApp(tester);
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsNothing);
    showApp(tester);
    await ctx.settle(calmDelay * 2);
    expect(find.text(_apart), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('remembers what it still has to say after an ordinary update', (tester) async {
    final ctx = await start(tester, isForCar: false, isMissed: true, wait: false);
    expect(find.text(_apart), findsNothing);
    await ctx.finish();

    final again = await start(tester, isForCar: false, before: ctx.platform.store);
    expect(find.text(_apart), findsOneWidget);
    await again.finish();

    final last = await start(tester, isForCar: false, before: again.platform.store);
    expect(find.text(_apart), findsNothing);
    await last.finish();
  });

  testWidgets('any other usual app says nothing of it', (tester) async {
    final ctx = await start(tester, isForCar: false);
    expect(find.text(_apart), findsNothing);
    await ctx.finish();
  });
}
