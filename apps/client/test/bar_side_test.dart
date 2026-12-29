import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:client/app.dart';
import 'package:client/components/avatar.dart';
import 'package:client/components/hand_button.dart';
import 'package:client/components/places_bar.dart';
import 'package:client/components/pressable.dart';
import 'package:client/components/section_column.dart';
import 'package:client/components/way_back.dart';
import 'package:client/icons.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/details/details_page.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/libraries_view.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/screens/player/hand_controls.dart';
import 'package:client/screens/remote/cast_button.dart';
import 'package:client/screens/settings/home_settings.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'episodes.dart';
import 'harness.dart';
import 'music_server.dart';
import 'stand_picture.dart';

/// An iPhone Duo in the ways that it can be held, with what the system has beside the page: the clock, the camera and
/// the signal at the top, or the camera alone.
enum _Held {
  shut(Size(466, 678), top: 174, bottom: 654),

  /// With the time that a timer has left, for which the camera grows.
  shutWithTimer(Size(466, 678), top: 245, bottom: 654),
  onItsLeft(Size(678, 466), isLeft: true, top: 82, bottom: 442),
  onItsRight(Size(678, 466), top: 24, bottom: 384),
  open(Size(951, 669), top: 124, bottom: 645),
  openUpright(Size(669, 951));

  const _Held(this.size, {this.isLeft = false, this.top = 0, this.bottom = 0});

  final Size size;
  final bool isLeft;
  final double top;
  final double bottom;

  bool get hasBars => bottom > 0;

  static const _side = 84.0;
  static const _middle = 48.0;

  UprightBars? get bars => hasBars ? (isLeft: isLeft, middle: _middle, top: top, bottom: bottom) : null;

  WindowRegions? get regions => hasBars ? (buttons: null, fold: null, bars: bars) : null;

  double get line => isLeft ? _middle : size.width - _middle;

  EdgeInsets get edges => switch (this) {
    _ when !hasBars => const EdgeInsets.only(top: 82, bottom: 34),
    _ when isLeft => const EdgeInsets.only(left: _side, bottom: 34),
    _ => const EdgeInsets.only(right: _side, bottom: 34),
  };

  /// Of what the system has there.
  Rect get status => this == onItsRight
      ? Rect.fromLTRB(line - 20, bottom + 15, line + 20, size.height - 30)
      : Rect.fromLTRB(line - 20, 30, line + 20, top - 15);

  void hold(TestContext ctx) {
    ctx.platform.windowRegions.value = regions;
    ctx.tester.view.physicalSize = size;
    setDevice(ctx.tester, edges: edges);
  }
}

Future<void> _shoot(TestContext ctx, String name, _Held held) async {
  final folder = Platform.environment['SHOTS'];
  if (folder == null) {
    return;
  }

  final boundary = rootBoundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await ctx.tester.runAsync(() async {
    final screen = await boundary.toImage(pixelRatio: 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawImage(screen, Offset.zero, Paint())
      ..scale(2);
    if (held.hasBars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(held.status, const Radius.circular(20)),
        Paint()..color = const Color(0x88FFFFFF),
      );
    }
    final image = await recorder.endRecording().toImage(screen.width, screen.height);
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await File('$folder/$name-${held.name}.png').writeAsBytes(bytes.buffer.asUint8List());
  });
}

Future<TestContext> _start(WidgetTester tester, _Held held, {double textScale = 1}) async {
  final ctx = TestContext(tester, {
    ...{...MusicServer().all()}..removeWhere((request, _) => defaultAnswers.containsKey(request)),
    ...newSeriesAnswers(),
    'GET /Items/s1': newSong(1, extra: {'AlbumPrimaryImageTag': 'sunset'}),
  });
  ctx.platform
    ..castSearch = FakeCastSearch()
    ..videoFrame = raceFrame;
  await serveCoast(ctx);
  ctx.platform.windowRegions.value = held.regions;
  await ctx.start(phone: held.size, edges: held.edges, textScale: textScale);
  await ctx.settlePictures();
  return ctx;
}

BuildContext _home(WidgetTester tester) => tester.element(find.byType(HomeShell));

final _corner = find.descendant(of: find.byKey(const ValueKey('corner')), matching: find.byType(Pressable));
final _places = find.descendant(of: find.byType(PlacesBar), matching: find.byType(Pressable));

/// From the side where the bars are, whichever that is.
void _expectStacked(WidgetTester tester, _Held held, List<Finder> buttons) {
  var end = held.top;
  for (final button in buttons) {
    for (var i = 0; i < button.evaluate().length; i++) {
      final rect = tester.getRect(button.at(i));
      expect(rect.center.dx, moreOrLessEquals(held.line, epsilon: 1));
      expect(rect.top, greaterThan(end - 0.01));
      end = rect.bottom;
    }
  }
  expect(end, lessThanOrEqualTo(held.bottom));
}

Finder _tool(IconData icon) => find.ancestor(of: find.byIcon(icon), matching: find.byType(HandButton));

final _cast = find.ancestor(of: find.byType(CastSign), matching: find.byType(HandButton));

Finder _columnOf(Type page) => find.descendant(of: find.byType(page), matching: find.byType(SectionColumn));

Future<void> _open(TestContext ctx, String place) async {
  await ctx.openPlace(place);
  await ctx.settlePictures();
}

void main() {
  for (final held in _Held.values.where((held) => held.hasBars)) {
    for (final textScale in [1.0, 1.3]) {
      testWidgets('${held.name} at $textScale: what is above and below other pages stands beside them', (tester) async {
        final ctx = await _start(tester, held, textScale: textScale);
        final shoots = textScale == 1;
        if (shoots) await _shoot(ctx, 'home', held);
        _expectStacked(tester, held, [_corner, _places]);

        for (final place in shoots ? ['Libraries', 'Films', 'Search'] : <String>[]) {
          await _open(ctx, place);
          await _shoot(ctx, place.toLowerCase(), held);
        }
        openItem(_home(tester), BaseItemDto(newFilm(1)));
        await ctx.settle();
        await ctx.settlePictures();
        if (shoots) await _shoot(ctx, 'film', held);
        expect(find.byType(BackArrow), findsOneWidget);
        expect(_corner, findsNWidgets(2));
        _expectStacked(tester, held, [find.byType(BackArrow), _corner]);
        await ctx.finish();
      });
    }

    testWidgets('${held.name}: music has the way back and the button for casting there', (tester) async {
      final ctx = await _start(tester, held);
      await ctx.playSongs(3, extra: {'AlbumPrimaryImageTag': 'sunset'});
      await ctx.settlePictures();
      await _shoot(ctx, 'music', held);
      expect(_cast, findsOneWidget);
      _expectStacked(tester, held, [find.byType(BackArrow), _cast]);
      await ctx.finish();
    });
  }

  testWidgets('below a video its buttons stand there too, and the picture is free of them', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    await ctx.play(newEpisode(1));
    await ctx.settlePictures();
    await _shoot(ctx, 'video', _Held.shut);

    _expectStacked(tester, _Held.shut, [find.byType(BackArrow), _tool(AppIcons.fullScreen), _cast]);
    await ctx.fingers.tap(tester.getCenter(find.byType(BackArrow)));
    await ctx.settleMessages();
    await ctx.settle();
    expect(find.byType(HandControls), findsNothing);
    await ctx.finish();
  });

  testWidgets('a list that scrolls takes nothing of it along', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    await _open(ctx, 'Films');
    await ctx.fingers.pull(const Offset(200, 500), const Offset(200, 100));
    await ctx.settle();
    final corner = tester.widget<AnimatedOpacity>(find.byKey(const ValueKey('corner')));
    expect(corner.opacity, 1);
    await ctx.finish();
  });

  testWidgets('opening, turning and shutting the phone moves them and keeps the page', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    openItem(_home(tester), BaseItemDto(newFilm(1)));
    await ctx.settle();
    final page = tester.element(find.byType(DetailsPage));
    for (final held in [_Held.open, _Held.openUpright, _Held.onItsLeft, _Held.onItsRight, _Held.shut]) {
      held.hold(ctx);
      await ctx.settle();
      expect(tester.takeException(), isNull);
      expect(tester.element(find.byType(DetailsPage)), same(page));
      if (held.hasBars) {
        _expectStacked(tester, held, [find.byType(BackArrow), _corner]);
      } else {
        expect(tester.getRect(find.byType(BackArrow)).left, lessThan(60));
        expect(tester.getRect(_corner.first).top, lessThan(120));
      }
    }
    await ctx.finish();
  });

  testWidgets('it stays beside the camera where people read from right to left', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    final page = screenRoute<void>(const HomeSettings(), direction: TextDirection.rtl);
    unawaited(Navigator.of(_home(tester)).push(page));
    await ctx.settle();
    await _shoot(ctx, 'settings-rtl', _Held.shut);
    _expectStacked(tester, _Held.shut, [find.byType(BackArrow), _corner]);
    expect(tester.getRect(find.text('Rows')).right, lessThan(_Held.shut.size.width - _Held._side));
    await ctx.finish();
  });

  testWidgets('keys lead from the end of a page to the places, along them and back', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    final places = tester.widget<PlacesBar>(find.byType(PlacesBar)).focusNode!;
    await ctx.press([down, down]);
    expect(places.hasFocus, isTrue);
    await ctx.press([left]);
    expect(places.hasFocus, isFalse);

    await ctx.press([down, down, select]);
    expect(find.text('Favourites').hitTestable(), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('keys go down along what is beside another page, and sideways back to it', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    openItem(_home(tester), BaseItemDto(newFilm(1)));
    await ctx.settle();
    final corner = Focus.of(tester.element(find.byType(OwnAvatar).last));
    await ctx.press([up]);
    expect(corner.hasFocus, isTrue);
    await ctx.press([left]);
    expect(corner.hasFocus, isFalse);

    await ctx.press([up, down, select]);
    expect(find.text('Cast to'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('keys lead up from the places to what stands above them', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    final places = tester.widget<PlacesBar>(find.byType(PlacesBar)).focusNode!;
    await ctx.press([up]);
    expect(places.hasFocus, isTrue);
    await ctx.press([up, select]);
    expect(find.text('Cast to'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Libraries stays open in every way the phone is held', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    await _open(ctx, 'Libraries');
    final page = tester.state(_columnOf(LibrariesView));
    for (final held in [_Held.open, _Held.openUpright, _Held.open, _Held.shut]) {
      held.hold(ctx);
      await ctx.settle();
      expect(tester.takeException(), isNull);
      expect(tester.state(_columnOf(LibrariesView)), same(page), reason: held.name);
      await _shoot(ctx, 'libraries-kept', held);
      if (!held.hasBars) {
        expect(tester.getRect(find.text('Libraries')).top, greaterThan(tester.getRect(find.text('Home')).bottom));
      }
    }
    await ctx.finish();
  });

  for (final held in _Held.values.where((held) => held.hasBars)) {
    for (final (name, zoom, textScale) in [('zoom level', 300, 1.0), ('text size', DisplayZoom.automatic, 2.5)]) {
      testWidgets('${held.name}: at the highest $name nothing there is cut off or stands on anything else', (
        tester,
      ) async {
        final ctx = await _start(tester, held, textScale: textScale);
        ctx.services.preferences.zoom.value = zoom;
        await ctx.settle();
        await _shoot(ctx, 'large-${name.split(' ').first}', held);
        _expectStacked(tester, held, [_corner, _places]);
        openItem(_home(tester), BaseItemDto(newFilm(1)));
        await ctx.settle();
        await _shoot(ctx, 'large-${name.split(' ').first}-film', held);
        _expectStacked(tester, held, [find.byType(BackArrow), _corner]);
        for (final button in [find.byType(BackArrow), _corner.last]) {
          final Rect(:left, :right) = tester.getRect(button);
          expect(left, greaterThanOrEqualTo(held.isLeft ? 0 : held.size.width - _Held._side));
          expect(right, lessThanOrEqualTo(held.isLeft ? _Held._side : held.size.width));
        }
        await ctx.finish();
      });
    }
  }

  testWidgets('five buttons below a video end before what stands beside them', (tester) async {
    final ctx = await _start(tester, _Held.shut);
    ctx.services.preferences.zoom.value = 125;
    await ctx.play(newEpisode(1));
    await ctx.settlePictures();
    await _shoot(ctx, 'video-large', _Held.shut);

    expect(_tool(AppIcons.next), findsOneWidget);
    expect(tester.getRect(_tool(AppIcons.previous)).left, greaterThanOrEqualTo(0));
    expect(tester.getRect(_tool(AppIcons.next)).right, lessThanOrEqualTo(tester.getRect(find.byType(BackArrow)).left));
    await ctx.finish();
  });
}
