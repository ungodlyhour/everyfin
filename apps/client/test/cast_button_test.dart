import 'dart:async';
import 'dart:math';

import 'package:client/components/avatar.dart';
import 'package:client/components/button_row.dart';
import 'package:client/components/option_menu.dart';
import 'package:client/components/session_host.dart';
import 'package:client/screens/music/now_playing_screen.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/screens/person_sheet.dart';
import 'package:client/screens/pin_screen.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/screens/remote/cast_button.dart';
import 'package:client/screens/settings/settings_page.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'cast_context.dart';
import 'harness.dart';
import 'live_tv_server.dart';
import 'music_server.dart' show newSong;
import 'test_mouse.dart';

const _phone = Size(390, 844);
const _tablet = Size(1180, 820);
const _window = Size(1280, 800);

void main() {
  final button = find.byType(CastSign).hitTestable();

  Future<CastContext> newContext(
    WidgetTester tester, {
    Size? phone,
    Size? window,
    void Function(CastContext ctx)? begin,
  }) async {
    final ctx = CastContext(
      tester,
      answers: {
        'GET /Items/m1': newFilm(1),
        'POST /Items/m1/PlaybackInfo': {'PlaySessionId': 'p1', 'MediaSources': newFilm(1)['MediaSources']},
      },
    );
    begin?.call(ctx);
    await ctx.start(phone: phone, window: window);
    return ctx;
  }

  NavigatorState navigatorOf(WidgetTester tester) => tester.state(find.byType(Navigator).first);

  Future<void> push(CastContext ctx, void Function(BuildContext context) open) async {
    open(navigatorOf(ctx.tester).context);
    await ctx.settle();
  }

  void openFilm(BuildContext context) => openItem(context, BaseItemDto(newFilm(1)));

  Future<void> tap(CastContext ctx, Finder what) async {
    await ctx.fingers.tap(ctx.tester.getCenter(what));
    await ctx.settle();
  }

  List<String> optionsIn(WidgetTester tester) => [
    for (final row in tester.widgetList<OptionRow>(find.byType(OptionRow))) row.option.label,
  ];

  group('the button is', () {
    for (final (name, phone, window) in [
      ('a phone', _phone, null),
      ('a phone on its side', Size(_phone.height, _phone.width), null),
      ('a tablet', _tablet, null),
      ('a computer', null, _window),
    ]) {
      testWidgets('outermost on $name, with the face to its left on a page', (tester) async {
        final ctx = await newContext(tester, phone: phone, window: window);
        final width = (phone ?? window)!.width;
        expect(button, findsOneWidget);
        expect(width - tester.getRect(button).right, lessThan(80));
        expect(tester.getCenter(button).dy, lessThan(80));

        await push(ctx, openFilm);

        expect(button, findsOneWidget);
        final face = tester.getRect(find.byType(OwnAvatar).hitTestable().last);
        expect(face.right, lessThan(tester.getRect(button).left));
        expect(width - tester.getRect(button).right, lessThan(80));
        await tap(ctx, button);
        expect(find.text('Cast to'), findsOneWidget);
        await ctx.finish();
      });
    }

    for (final (name, phone, window) in [
      ('upright', _phone, null),
      ('low', Size(_phone.height, _phone.width), null),
      ('of a computer', null, _window),
    ]) {
      testWidgets('on the page of the music, $name', (tester) async {
        final ctx = await newContext(tester, phone: phone, window: window);
        await ctx.session.music.playAll([BaseItemDto(newSong(1)), BaseItemDto(newSong(2))]);
        await ctx.settle();
        await push(ctx, SessionHost.showMusic);

        expect(find.byType(NowPlayingScreen).hitTestable(), findsOneWidget);
        expect((phone ?? window)!.width - tester.getRect(button).right, lessThan(90));
        expect(tester.getCenter(button).dy, lessThan(80));
        await tap(ctx, button);
        expect(find.text('Cast to'), findsOneWidget);

        await ctx.back();
        await ctx.session.player.stop();
        await ctx.finish();
      });
    }

    testWidgets('on a TV as well, with only FCast to look for', (tester) async {
      final ctx = await newContext(tester);
      expect(find.byType(CastSign), findsOneWidget);
      await push(ctx, openFilm);
      expect(find.byType(CastSign), findsOneWidget);
      await ctx.press([up, up, up, right, select]);
      expect(find.text('Cast to'), findsOneWidget);
      expect(ctx.search.onlyFCast, isTrue);
      await ctx.finish();
    });

    testWidgets('gone as soon as somebody wants no Chromecasts, and there again', (tester) async {
      final ctx = await newContext(tester, phone: _phone);
      final Setting<bool> usesCasts = ctx.services.preferences.usesCasts;

      usesCasts.value = false;
      await ctx.settle();
      expect(button, findsNothing);

      usesCasts.value = true;
      await ctx.settle();
      expect(button, findsOneWidget);
      await ctx.finish();
    });

    testWidgets('not there where nothing finds a Chromecast', (tester) async {
      final ctx = await newContext(tester, phone: _phone, begin: (ctx) => ctx.platform.castSearch = null);
      expect(button, findsNothing);
      await ctx.finish();
    });

    for (final (name, open) in <(String, void Function(BuildContext))>[
      ('the settings', (context) => openSettings(context, title: 'Playback', groups: const [])),
      ('the digits of a person', (context) => unawaited(enterPin(context, title: 'Zoe'))),
    ]) {
      testWidgets('not on a page for $name', (tester) async {
        final ctx = await newContext(tester, phone: _phone);
        await push(ctx, open);
        expect(button, findsNothing);
        await ctx.back();
        expect(button, findsOneWidget);
        await ctx.finish();
      });
    }

    testWidgets('not in the settings of a wide window either', (tester) async {
      final ctx = await newContext(tester, window: _window);

      ctx.session.places.add(Place.settings);
      await ctx.settle();
      expect(button, findsNothing);

      ctx.session.places.add(Place.home);
      await ctx.settle();
      expect(button, findsOneWidget);
      await ctx.finish();
    });
  });

  testWidgets('it shows and says how it is with the device', (tester) async {
    final ctx = await newContext(tester, phone: _phone);
    ctx.device.proofTime = const Duration(seconds: 3);
    bool isMoving() => tester.hasRunningAnimations;
    expect(find.bySemanticsLabel('Cast to'), findsOneWidget);
    expect(isMoving(), isFalse);

    ctx.session.devices.asker = (_) async => true;
    final choice = ctx.session.devices.cast(den);
    await ctx.settle();
    expect(find.bySemanticsLabel('Connecting to Den'), findsOneWidget);
    expect(isMoving(), isTrue);

    await ctx.settle(const Duration(seconds: 20));
    await choice;
    expect(find.bySemanticsLabel('Casting to Den'), findsOneWidget);
    expect(isMoving(), isFalse);

    ctx.session.devices.release();
    await ctx.settle();
    expect(find.bySemanticsLabel('Cast to'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('it stands still for whoever wants less movement', (tester) async {
    final ctx = await newContext(tester, phone: _phone);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await ctx.settle();
    ctx.device.proofTime = const Duration(seconds: 3);
    ctx.session.devices.asker = (_) async => true;

    final choice = ctx.session.devices.cast(den);
    await ctx.settle();

    expect(find.bySemanticsLabel('Connecting to Den'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    await ctx.settle(const Duration(seconds: 20));
    await choice;
    await ctx.finish();
  });

  for (final tab in [LiveTvTab.channels, LiveTvTab.programmes]) {
    testWidgets('on a phone on its side the line with ${tab.id} ends before it', (tester) async {
      final server = LiveTvServer(tester);
      server.context.platform.castSearch = FakeCastSearch();
      final ctx = await server.open(tab: tab, phone: Size(_phone.height, _phone.width));

      final lines = [for (final row in find.byType(ButtonRow).hitTestable().evaluate()) row.renderObject! as RenderBox];
      final atTop = [
        for (final line in lines)
          if (line.localToGlobal(Offset.zero).dy < tester.getRect(button).bottom)
            line.localToGlobal(Offset(line.size.width, 0)).dx,
      ];
      expect(atTop, isNotEmpty);
      expect(atTop.reduce(max), lessThanOrEqualTo(tester.getRect(button).left));
      await ctx.finish();
    });
  }

  testWidgets('keys get to it past the face', (tester) async {
    final ctx = await newContext(tester, window: _window);
    await push(ctx, openFilm);

    await ctx.press([up, up, up, right, select]);

    expect(find.text('Cast to'), findsOneWidget);
    await ctx.finish();
  });

  group('"Play on another device" is', () {
    testWidgets('not in the menu of the person where the button is', (tester) async {
      final ctx = await newContext(tester, phone: _phone);
      await push(ctx, (context) => unawaited(openPersonMenu(context)));
      expect(optionsIn(tester), isNot(contains('Play on another device')));

      await ctx.back();
      ctx.services.preferences.usesCasts.value = false;
      await push(ctx, (context) => unawaited(openPersonMenu(context)));
      expect(optionsIn(tester), contains('Play on another device'));
      await ctx.finish();
    });

    testWidgets('in the menu of a title, also there', (tester) async {
      final ctx = await newContext(tester, phone: _phone);
      await push(ctx, openFilm);
      await tap(ctx, find.text('More').hitTestable().first);
      expect(find.text('Play on another device'), findsOneWidget);
      await ctx.finish();
    });
  });

  group('over a video', () {
    testWidgets('a phone has it at the corner of the picture, and not in the menu', (tester) async {
      final ctx = await newContext(tester, phone: Size(_phone.height, _phone.width));
      await ctx.play(newFilm(1));
      await ctx.fingers.tap(tester.getCenter(find.byType(PlayerScreen)));
      await ctx.settle();
      expect(button, findsOneWidget);
      expect(_phone.height - tester.getRect(button).right, lessThan(60));

      await tap(ctx, find.text('More').hitTestable().first);
      expect(find.text('Play on another device'), findsNothing);
      await ctx.back();
      await ctx.fingers.tap(tester.getCenter(find.byType(PlayerScreen)));
      await ctx.finish();
    });

    testWidgets('a mouse brings it along, and whoever goes by keys has it in the menu', (tester) async {
      final ctx = await newContext(tester, window: _window);
      await ctx.play(newFilm(1));

      final mouse = TestMouse(ctx);
      await mouse.moveTo(const Offset(600, 300));
      expect(button, findsOneWidget);
      expect(tester.getRect(button).right, greaterThan(_window.width - 80));

      await ctx.press([down]);
      expect(button, findsNothing);
      await ctx.press([LogicalKeyboardKey.tab, down, right, right, enterKey]);
      expect(find.text('Play on another device'), findsOneWidget);
      await ctx.finish();
    });
  });
}
