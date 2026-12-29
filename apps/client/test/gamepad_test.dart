import 'dart:async';
import 'dart:typed_data';

import 'package:client/components/desk_text.dart';
import 'package:client/components/digit_pad.dart';
import 'package:client/components/tv_keyboard.dart';
import 'package:client/constants.dart';
import 'package:client/input/gamepad.dart';
import 'package:client/input/hands.dart';
import 'package:client/platform/android/android_gamepads.dart';
import 'package:client/platform/macos/mac_platform.dart';
import 'package:client/platform/windows/windows_gamepads.dart';
import 'package:client/scope.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/form_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/live_tv/channel_list.dart';
import 'package:client/screens/pin_screen.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/screens/search_view.dart';
import 'package:client/screens/settings/settings_view.dart';
import 'package:client/screens/text_entry_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bare_app.dart';
import 'harness.dart';
import 'live_tv_server.dart';

void main() {
  var time = Duration.zero;
  final sent = <(PadAction, PadChange)>[];
  late Gamepads pads;

  setUp(() {
    time = Duration.zero;
    sent.clear();
    pads = Gamepads(now: () => time, send: (key, change) => sent.add((key, change)));
  });

  testWidgets('Windows rests with no controllers until a device arrives', (tester) async {
    final events = <PadReading>[];
    final changes = StreamController<void>.broadcast(sync: true);
    var calls = 0;
    var connected = false;
    final timers = <Timer>[];
    final stop = runZoned(
      () => listenWindowsGamepads(
        events.add,
        changes.stream,
        query: (slot) {
          calls++;
          return connected && slot == 2 ? ByteData(16) : null;
        },
      ),
      zoneSpecification: ZoneSpecification(
        createPeriodicTimer: (self, parent, zone, interval, callback) {
          final timer = parent.createPeriodicTimer(zone, interval, callback);
          timers.add(timer);
          return timer;
        },
      ),
    );
    addTearDown(stop);
    expect(calls, 4);
    await tester.pump(const Duration(seconds: 3));
    expect(calls, 4);
    expect(timers.where((timer) => timer.isActive), isEmpty);
    connected = true;
    changes.add(null);
    expect(events.single.id, 2);
    expect(events.single.isInitial, isFalse);
    connected = false;
    await tester.pump(const Duration(milliseconds: 15));
    expect(events.last.isGone, isTrue);
    expect(timers.where((timer) => timer.isActive), isEmpty);
    connected = true;
    changes.add(null);
    expect(events.last.isGone, isFalse);
    stop();
    expect(changes.hasListener, isFalse);
    expect(timers.where((timer) => timer.isActive), isEmpty);
  });

  testWidgets('Windows finds a pad that XInput exposes after the only device notice', (tester) async {
    final changes = StreamController<void>.broadcast(sync: true);
    final events = <PadReading>[];
    var ready = false;
    var scans = 0;
    final stop = listenWindowsGamepads(
      events.add,
      changes.stream,
      query: (slot) {
        if (slot == 0) scans++;
        return ready && slot == 2 ? ByteData(16) : null;
      },
    );
    addTearDown(stop);
    changes.add(null);
    await tester.pump(const Duration(milliseconds: 250));
    expect(events, isEmpty);
    ready = true;
    await tester.pump(const Duration(seconds: 2));
    expect(events.single.id, 2);
    final before = scans;
    ready = false;
    await tester.pump(const Duration(seconds: 3));
    expect(events.last.isGone, isTrue);
    expect(scans, before);
    changes.add(null);
    await tester.pump(const Duration(seconds: 3));
    final after = scans;
    expect(after - before, inInclusiveRange(3, 6));
    await tester.pump(const Duration(seconds: 5));
    expect(scans, after);
    changes.add(null);
    stop();
    await tester.pump(const Duration(seconds: 2));
    expect(scans, after + 1);
  });

  testWidgets('overlapping Windows notices find both pads as their slots become ready', (tester) async {
    final changes = StreamController<void>.broadcast(sync: true);
    final events = <PadReading>[];
    var ready = 0;
    var emptyQueries = 0;
    final stop = listenWindowsGamepads(
      events.add,
      changes.stream,
      query: (slot) {
        if (slot < ready) return ByteData(16);
        emptyQueries++;
        return null;
      },
    );
    addTearDown(stop);
    changes.add(null);
    await tester.pump(const Duration(milliseconds: 20));
    changes.add(null);
    ready = 1;
    await tester.pump(const Duration(milliseconds: 100));
    expect(events.single.id, 0);
    ready = 2;
    await tester.pump(const Duration(milliseconds: 200));
    expect(events.map((event) => event.id), [0, 1]);
    await tester.pump(const Duration(seconds: 2));
    final before = emptyQueries;
    await tester.pump(const Duration(seconds: 3));
    expect(emptyQueries, before);
    stop();
  });

  test('a stick and triggers eased part way back must still come to rest on return', () {
    void move(double x, double amount, {bool initial = false}) =>
        pads.read(PadReading(1, {}, isInitial: initial, x: x, leftTrigger: amount, rightTrigger: amount), PadUse.video);

    move(0.8, 0.9);
    move(0.45, 0.3);
    pads.clear();
    sent.clear();
    move(0.45, 0.3, initial: true);
    move(0.6, 0.7);
    expect(sent, isEmpty);
    expect(pads.nextRepeat, isNull);
    move(0.34, 0.24);
    move(0.6, 0.7);
    expect(
      sent,
      unorderedEquals([
        (PadAction.right, PadChange.down),
        (PadAction.previous, PadChange.down),
        (PadAction.next, PadChange.down),
      ]),
    );
  });

  testWidgets('Windows reports a button already down on return without pressing it again', (tester) async {
    final bytes = ByteData(16)..setUint16(4, 0x1000, Endian.little);
    final stop = listenWindowsGamepads(
      (reading) => pads.read(reading, PadUse.browsing),
      const Stream.empty(),
      query: (id) => id == 0 ? bytes : null,
    );
    addTearDown(stop);
    expect(sent, isEmpty);
    bytes
      ..setUint32(0, 1, Endian.little)
      ..setUint16(4, 0, Endian.little);
    await tester.pump(const Duration(milliseconds: 12));
    expect(sent, isEmpty);
    bytes
      ..setUint32(0, 2, Endian.little)
      ..setUint16(4, 0x1000, Endian.little);
    await tester.pump(const Duration(milliseconds: 12));
    expect(sent, [(PadAction.select, PadChange.down)]);
    stop();
  });

  test('a resting stick moves nothing, and a diagonal goes only the longer way', () {
    void move(double x, double y) => pads.read(PadReading(1, {}, x: x, y: y), PadUse.browsing);

    move(0.51, 0);
    move(0.9, -0.7);
    move(0.65, -0.65);
    move(0.4, -0.3);
    move(0.25, -0.8);
    move(0, -0.3);
    move(0, -0.45);
    move(-0.55, 0);
    move(0, 0.55);
    expect(sent, [
      (PadAction.right, PadChange.down),
      (PadAction.right, PadChange.up),
      (PadAction.up, PadChange.down),
      (PadAction.up, PadChange.up),
      (PadAction.left, PadChange.down),
      (PadAction.left, PadChange.up),
      (PadAction.down, PadChange.down),
    ]);
  });

  test('the stick must centre and buttons must come up, but a fresh press still works', () {
    void report(double x, double y, {bool initial = false, Set<PadButton> buttons = const {PadButton.east}}) {
      pads.read(PadReading(2, buttons, isInitial: initial, x: x, y: y), PadUse.video);
    }

    report(1, 0, initial: true);
    report(0, -1);
    expect(sent, isEmpty);
    report(0, -1, buttons: {PadButton.east, PadButton.west});
    expect(sent, [(PadAction.playPause, PadChange.down)]);
    pads.interrupt();
    report(0, 0, buttons: {});
    expect(sent.last, (PadAction.playPause, PadChange.cancel));
    report(1, 0);
    expect(sent.skip(2), containsAll([(PadAction.back, PadChange.down), (PadAction.right, PadChange.down)]));
  });

  test('the cross and two sticks can hold the same arrow, with one pause and no burst after sleep', () {
    void tick(int ms) {
      time = Duration(milliseconds: ms);
      pads.repeat();
    }

    pads.read(const PadReading(1, {PadButton.left}, x: -1), PadUse.browsing);
    tick(399);
    expect(pads.nextRepeat, const Duration(milliseconds: 1));
    pads.read(const PadReading(2, {}, x: -1), PadUse.browsing);
    pads.read(const PadReading(1, {}), PadUse.browsing);
    tick(400);
    tick(449);
    tick(450);
    tick(9000);
    pads.read(const PadReading.gone(2), PadUse.browsing);
    tick(10000);
    expect(pads.nextRepeat, isNull);
    expect(sent, [
      (PadAction.left, PadChange.down),
      for (var i = 0; i < 3; i++) (PadAction.left, PadChange.repeat),
      (PadAction.left, PadChange.cancel),
    ]);
  });

  test('the shoulders and Start follow what is playing until they are let go', () {
    for (final (use, l, r, start) in [
      (PadUse.browsing, PadAction.channelUp, PadAction.channelDown, PadAction.menu),
      (PadUse.channel, PadAction.channelDown, PadAction.channelUp, PadAction.tab),
      (PadUse.video, PadAction.rewind, PadAction.forward, PadAction.tab),
      (PadUse.sound, PadAction.rewind, PadAction.forward, PadAction.menu),
    ]) {
      sent.clear();
      const pressed = PadReading(1, {PadButton.l1, PadButton.r1, PadButton.start});
      pads.read(pressed, use);
      pads.read(pressed, PadUse.browsing);
      pads.read(const PadReading(1, {}), PadUse.browsing);
      expect(sent, [
        for (final change in [PadChange.down, PadChange.up])
          for (final action in [l, r, start]) (action, change),
      ]);
    }
  });

  test('squeezing a trigger or holding a face button does just one thing', () {
    const buttons = {PadButton.south, PadButton.east, PadButton.west, PadButton.north, PadButton.view};
    for (final value in [0.1, 0.5, 1.0, 0.4, 0.6]) {
      pads.read(PadReading(1, buttons, leftTrigger: value, rightTrigger: value), PadUse.video);
    }
    expect(pads.nextRepeat, isNull);
    pads.clear();
    expect(sent, [
      for (final change in [PadChange.down, PadChange.cancel])
        for (final key in [
          PadAction.select,
          PadAction.back,
          PadAction.playPause,
          PadAction.search,
          PadAction.tab,
          PadAction.previous,
          PadAction.next,
        ])
          (key, change),
    ]);
  });

  test('the same controller on a Mac and Windows sends the same buttons, axes and triggers', () {
    final bytes = ByteData(16)
      ..setUint32(0, 672, Endian.little)
      ..setUint16(4, 0x5319, Endian.little)
      ..setUint8(6, 255)
      ..setInt16(8, -32768, Endian.little)
      ..setInt16(10, 16384, Endian.little);
    final mac = macReading([
      2,
      ['south', 'west', 'up', 'right', 'l1', 'r1', 'start'],
      -1.0,
      -0.5,
      1.0,
      0.0,
      true,
    ]);
    expect(mac.isInitial, isTrue);
    final windows = xinputReading(2, bytes);
    expect(windows.buttons, mac.buttons);
    for (final reading in [mac, windows]) {
      expect(reading.id, 2);
      expect((reading.x, reading.y), (-1, -0.5));
      expect((reading.leftTrigger, reading.rightTrigger), (1, 0));
    }
    expect(macReading(2).isGone, isTrue);
  });

  const window = Size(1280, 800);
  late TestContext ctx;
  late StreamController<PadReading> input;

  Future<void> start(WidgetTester tester, {bool isSignedIn = true, Size? phone}) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    ctx = TestContext(tester, const {});
    input = StreamController.broadcast(sync: true);
    ctx.platform.gamepads = input.stream;
    await ctx.start(window: phone == null ? window : null, phone: phone, isSignedIn: isSignedIn);
    expect(input.hasListener, isTrue);
  }

  Future<void> tap(PadButton button) async {
    input.add(PadReading(1, {button}));
    input.add(const PadReading(1, {}));
    await ctx.settleMessages();
    await ctx.settle();
  }

  testWidgets('Search takes the first real key in the same field after typing with a controller', (tester) async {
    await start(tester);
    await tap(PadButton.north);
    expect(find.byType(TvKeyboard), findsOneWidget);
    final field = DeskText.inUse!;
    await tap(PadButton.right);
    await tap(PadButton.south);
    expect(field.textEditingValue.text, 'w');
    await ctx.type('film');
    expect(find.byType(TvKeyboard), findsNothing);
    expect(DeskText.inUse, same(field));
    expect(field.textEditingValue.text, 'wfilm');
    await tap(PadButton.south);
    expect(find.byType(TvKeyboard), findsOneWidget);
    await tap(PadButton.east);
    expect(find.byType(TvKeyboard), findsNothing);
    expect(DeskText.inUse, same(field));
    await ctx.finish();
  });

  testWidgets('the controller types a server address with the shortcuts of a TV', (tester) async {
    await start(tester, isSignedIn: false);
    await tap(PadButton.south);
    expect(find.text('https://'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tap(PadButton.down);
    }
    await tap(PadButton.south);
    expect(DeskText.inUse!.textEditingValue.text, 'https://');
    await ctx.finish();
  });

  Future<void> openPassword(WidgetTester tester, Size size) async {
    await start(tester);
    tester.view.physicalSize = size;
    await tap(PadButton.down);
    fillIn(
      tester.element(find.byType(HomeShell)),
      title: 'Sign in',
      lines: const [
        FormLine(label: 'Name', initial: 'Sam'),
        FormLine(label: 'Password', isSecret: true),
      ],
    ).ignore();
    await ctx.settle();
    expect(DeskText.inUse!.widget.obscureText, isTrue);
    expect(find.byType(TvKeyboard), findsOneWidget);
  }

  testWidgets('both bottom corners are painted beside the controller keyboard when the page lifts', (tester) async {
    await openPassword(tester, const Size(1280, 600));
    for (final x in [0.0, 1279.0]) {
      final pixel = await ctx.brightestIn(Rect.fromLTWH(x, 599, 1, 1));
      expect(pixel.a, 1);
    }
    await ctx.finish();
  });

  testWidgets('the password stays above the controller keyboard when the window grows wider', (tester) async {
    await openPassword(tester, const Size(620, 600));
    final field = DeskText.inUse!;
    final keys = find.byType(TvKeyboard);
    final top = tester.getTopLeft(keys).dy;
    expect(tester.getBottomLeft(find.byType(EditableText).last).dy, lessThan(top));
    tester.view.physicalSize = const Size(1280, 600);
    await ctx.settle();
    expect(DeskText.inUse, same(field));
    expect(tester.getTopLeft(keys).dy, lessThan(top));
    expect(tester.getBottomLeft(find.byType(EditableText).last).dy, lessThan(tester.getTopLeft(keys).dy));
    await ctx.finish();
  });

  testWidgets('an Android phone keeps its own keyboard when a controller opens a text field', (tester) async {
    await start(tester, phone: const Size(402, 874));
    await tap(PadButton.down);
    final typed = enterText(tester.element(find.byType(HomeShell)), title: 'Playlist name');
    await ctx.settle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.byType(TvKeyboard), findsNothing);
    tester.testTextInput.enterText('Films');
    await tap(PadButton.south);
    expect(find.byType(TvKeyboard), findsNothing);
    expect(await typed, 'Films');
    await ctx.finish();
  });

  testWidgets('a tablet keeps its usual PIN pad when a controller opens it', (tester) async {
    await start(tester, phone: window);
    await tap(PadButton.down);
    final typed = enterPin(tester.element(find.byType(HomeShell)), title: 'PIN');
    await ctx.settle();
    expect(find.byType(TvKeyboard), findsNothing);
    expect(find.byType(DigitPad), findsOneWidget);
    tester.testTextInput.enterText('2580');
    await ctx.settle();
    expect(await typed, '2580');
    await ctx.finish();
  });

  testWidgets('Done on a controller goes from name to hidden password and then submits both', (tester) async {
    await start(tester);
    await tap(PadButton.down);
    final typed = fillIn(
      tester.element(find.byType(HomeShell)),
      title: 'Sign in',
      lines: const [
        FormLine(label: 'Name'),
        FormLine(label: 'Password', isSecret: true),
      ],
    );
    await ctx.settle();
    for (final secret in [false, true]) {
      expect(DeskText.inUse!.widget.obscureText, secret);
      final field = tester.getRect(find.byType(EditableText).at(secret ? 1 : 0));
      expect(field.bottom, lessThan(tester.getTopLeft(find.byType(TvKeyboard)).dy));
      await tap(PadButton.south);
      expect(DeskText.inUse!.textEditingValue.text, 'q');
      for (var i = 0; i < 3; i++) {
        await tap(PadButton.down);
      }
      for (var i = 0; i < 4; i++) {
        await tap(PadButton.right);
      }
      await tap(PadButton.south);
    }
    expect(find.byType(TvKeyboard), findsNothing);
    expect(await typed, ['q', 'q']);
    await ctx.finish();
  });

  for (final size in [window, const Size(640, 360)]) {
    testWidgets('the PIN pad takes controller digits and then the first digit from a keyboard at $size', (
      tester,
    ) async {
      await start(tester);
      tester.view.physicalSize = size;
      await ctx.settle();
      await tap(PadButton.down);
      final typed = enterPin(tester.element(find.byType(HomeShell)), title: 'PIN');
      await ctx.settle();
      expect(tester.widget<TvKeyboard>(find.byType(TvKeyboard)).layout, KeyboardLayout.digits);
      expect(find.byType(DigitPad), findsNothing);
      await tap(PadButton.right);
      await tap(PadButton.south);
      await ctx.type('5');
      expect(find.byType(TvKeyboard), findsNothing);
      expect(find.byType(DigitPad), findsOneWidget);
      await ctx.type('80');
      expect(await typed, '2580');
      await ctx.finish();
    });
  }

  testWidgets('a controller replaces the selected playlist name and can erase what it typed', (tester) async {
    await start(tester);
    await tap(PadButton.down);
    final typed = enterText(tester.element(find.byType(HomeShell)), title: 'Playlist name', initial: 'Films');
    await ctx.settle();
    await tap(PadButton.south);
    expect(DeskText.inUse!.textEditingValue.text, 'q');
    for (var i = 0; i < 3; i++) {
      await tap(PadButton.down);
    }
    for (var i = 0; i < 3; i++) {
      await tap(PadButton.right);
    }
    await tap(PadButton.south);
    expect(DeskText.inUse!.textEditingValue.text, isEmpty);
    await ctx.enter('shows');
    expect(await typed, 'shows');
    await ctx.finish();
  });

  for (final hand in [Hand.mouse, Hand.finger]) {
    testWidgets('opening a playlist name with a ${hand.name} after the controller leaves the keyboard away', (
      tester,
    ) async {
      await start(tester);
      await tap(PadButton.down);
      final hands = ctx.services.hands!;
      hand == Hand.mouse ? hands.useMouse() : hands.useFinger();
      final typed = enterText(tester.element(find.byType(HomeShell)), title: 'Playlist name', initial: 'Films');
      await ctx.settle();
      expect(find.byType(TvKeyboard), findsNothing);
      await ctx.enter('shows');
      expect(await typed, 'shows');
      await ctx.finish();
    });
  }

  testWidgets('from home the controller opens a film, plays it, pauses and goes back', (tester) async {
    await start(tester);
    await tap(PadButton.down);
    expect(ctx.services.hands!.inUse.value, Hand.keys);
    await tap(PadButton.south);
    expect(find.byType(DetailsScreen), findsOneWidget);
    await tap(PadButton.south);
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);
    await tap(PadButton.west);
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
    await tap(PadButton.east);
    expect(find.byType(DetailsScreen), findsOneWidget);
    await ctx.finish();
    expect(input.hasListener, isFalse);
  });

  testWidgets('unplugging or leaving the window cancels held OK, staying opens the menu', (tester) async {
    await start(tester);
    const ok = PadReading(1, {PadButton.south});
    input.add(ok);
    input.add(const PadReading.gone(1));
    await ctx.settle();
    expect(find.byType(DetailsScreen), findsNothing);
    input.add(ok);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(input.hasListener, isFalse);
    await tap(PadButton.north);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await ctx.settle();
    expect(find.text('Mark as watched'), findsNothing);
    expect(find.byType(SearchView), findsNothing);
    input.add(ok);
    await tester.pump(holdDelay);
    input.add(const PadReading(1, {}));
    await ctx.settle();
    expect(ctx.choices, isNotEmpty);
    await ctx.finish();
  });

  testWidgets('OK held while switching windows cannot open a menu or a title on return', (tester) async {
    await start(tester);
    const held = PadReading(1, {PadButton.south});
    input.add(held);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    input.add(const PadReading(1, {PadButton.south}, isInitial: true));
    input.add(held);
    await ctx.settle();
    input.add(const PadReading(1, {}));
    await ctx.settle();
    expect(find.text('Mark as watched'), findsNothing);
    expect(find.byType(DetailsScreen), findsNothing);
    await tap(PadButton.south);
    expect(find.byType(DetailsScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('remote Select is left to Android while A still opens a title', (tester) async {
    await start(tester);
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonSelect), isFalse);
    await ctx.settle();
    expect(find.byType(DetailsScreen), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    await ctx.settle();
    expect(find.byType(DetailsScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('remote Select leaves text alone and A submits it', (tester) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    var done = 0;
    final context = TestContext(tester, const {});
    await tester.pumpWidget(
      newBareApp(
        ServicesScope(
          services: context.services,
          child: DeskText(controller: text, label: 'Name', onDone: () => done++),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonSelect);
    expect(done, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    expect(done, 1);
  });

  testWidgets('holding Right and Left crosses the Home row through the previews', (tester) async {
    await start(tester);
    await tap(PadButton.up);
    Future<void> hold(PadButton button) async {
      input.add(PadReading(1, {button}));
      await ctx.settle(const Duration(milliseconds: 470));
      input.add(const PadReading(1, {}));
      await ctx.settle();
    }

    await hold(PadButton.right);
    expect(find.byType(SettingsView), findsOneWidget);
    await hold(PadButton.left);
    expect(ctx.isHighlighted('Home'), isTrue);
    await ctx.finish();
  });

  testWidgets('Down enters the Home preview without repeating into its content', (tester) async {
    await start(tester);
    await tap(PadButton.up);
    await tap(PadButton.right);
    final arrows = <Type>[];
    bool hear(KeyEvent event) {
      if (event.logicalKey == down) arrows.add(event.runtimeType);
      return false;
    }

    HardwareKeyboard.instance.addHandler(hear);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(hear));
    input.add(const PadReading(1, {PadButton.down}));
    await ctx.settle();
    input.add(const PadReading(1, {}));
    expect(arrows, [KeyDownEvent, KeyUpEvent]);
    await ctx.finish();
  });

  testWidgets('Down held on Home stops when Search opens on the same route', (tester) async {
    await start(tester);
    final arrows = <Type>[];
    bool hear(KeyEvent event) {
      if (event.logicalKey == down) arrows.add(event.runtimeType);
      return false;
    }

    HardwareKeyboard.instance.addHandler(hear);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(hear));
    const held = PadReading(1, {PadButton.down});
    input.add(held);
    input.add(const PadReading(1, {PadButton.down, PadButton.north}));
    input.add(held);
    await ctx.settle();
    expect(find.byType(SearchView), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    input.add(held);
    input.add(const PadReading(1, {}));
    expect(arrows, [KeyDownEvent, KeyUpEvent]);
    await tap(PadButton.down);
    expect(arrows, [KeyDownEvent, KeyUpEvent, KeyDownEvent, KeyUpEvent]);
    await ctx.finish();
  });

  testWidgets('closing the channel list with a shoulder held leaves the channel alone', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final server = LiveTvServer(tester);
    input = StreamController.broadcast(sync: true);
    server.context.platform.gamepads = input.stream;
    ctx = await server.open();
    await ctx.press([select]);
    await ctx.settle(controlsTimeout * 1.5);
    await ctx.press([down]);
    expect(find.byType(ChannelList), findsOneWidget);
    const held = PadReading(1, {PadButton.r1});
    input.add(held);
    await ctx.settle();
    await ctx.back();
    expect(find.byType(ChannelList), findsNothing);
    input.add(held);
    await ctx.settle();
    input.add(const PadReading(1, {}));
    expect(ctx.session.watch.channel.value!.id, 'c1');
    expect(ctx.server.to('/Items/c2/PlaybackInfo'), isEmpty);
    await tap(PadButton.r1);
    expect(ctx.session.watch.channel.value!.id, 'c2');
    await ctx.finish();
  });

  testWidgets('a controller can open a title while Control is down and leaves the keyboard alone', (tester) async {
    await start(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tap(PadButton.south);
    expect(HardwareKeyboard.instance.isControlPressed, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(find.byType(DetailsScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the controller brings the highlight back after touch, even with a media button', (tester) async {
    await start(tester);
    ctx.services.hands!.useFinger();
    await tap(PadButton.west);
    expect(ctx.services.hands!.inUse.value, Hand.keys);
    await ctx.finish();
  });

  testWidgets('a held stick repeats like an arrow and goes quiet when the controller sleeps', (tester) async {
    await start(tester);
    final heard = <Type>[];
    bool listen(KeyEvent event) {
      if (event.logicalKey == right) {
        heard.add(event.runtimeType);
      }
      return false;
    }

    HardwareKeyboard.instance.addHandler(listen);
    addTearDown(() => HardwareKeyboard.instance.removeHandler(listen));
    input.add(const PadReading(1, {}, x: 1));
    await tester.pump(const Duration(milliseconds: 450));
    input.add(const PadReading.gone(1));
    await ctx.settle();
    expect(heard, [KeyDownEvent, KeyRepeatEvent, KeyRepeatEvent, KeyUpEvent]);
    await ctx.finish();
  });

  Future<void> android(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    ctx = TestContext(tester, const {});
    ctx.platform.gamepads = androidGamepads();
    await ctx.start();
  }

  Future<void> feed(String method, Object arguments) {
    const channel = MethodChannel('client/gamepads');
    return ctx.tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, arguments)),
      (_) {},
    );
  }

  Future<void> button(LogicalKeyboardKey key) async {
    final code = kAndroidToLogicalKey.entries.firstWhere((entry) => entry.value == key).key;
    await feed('down', [4, code]);
    await feed('up', [4, code]);
    await ctx.settleMessages();
    await ctx.settle();
  }

  testWidgets('removing the Android pad during a short OK press leaves the title closed', (tester) async {
    await android(tester);
    await feed('down', [4, 96]);
    await tester.pump(holdDelay * 0.25);
    await feed('cancel', 4);
    await feed('up', [4, 96]);
    await ctx.settle();
    expect(find.byType(DetailsScreen), findsNothing);
    expect(find.text('Mark as watched'), findsNothing);
    await button(LogicalKeyboardKey.gameButtonA);
    expect(find.byType(DetailsScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the buttons Android sends open the menu and control a film without a keyboard', (tester) async {
    await android(tester);
    await button(LogicalKeyboardKey.gameButtonStart);
    expect(ctx.choices, isNotEmpty);
    await button(LogicalKeyboardKey.gameButtonB);
    await button(LogicalKeyboardKey.gameButtonA);
    expect(find.byType(DetailsScreen), findsOneWidget);
    await button(LogicalKeyboardKey.gameButtonA);
    expect(find.byType(PlayerScreen), findsOneWidget);
    await button(LogicalKeyboardKey.gameButtonRight1);
    await ctx.settle(const Duration(seconds: 3));
    expect(ctx.platform.player.sessions.single.log.last, startsWith('seek '));
    await button(LogicalKeyboardKey.gameButtonLeft2);
    expect(ctx.platform.player.sessions.single.log.last, 'seek 0');
    await button(LogicalKeyboardKey.gameButtonX);
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
    await ctx.finish();
  });

  testWidgets('the game buttons Android sends use the same shortcuts', (tester) async {
    await android(tester);
    await button(LogicalKeyboardKey.gameButtonY);
    expect(find.byType(SearchView), findsOneWidget);
    await ctx.finish();
  });
}
