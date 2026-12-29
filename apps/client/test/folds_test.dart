import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:client/app.dart';
import 'package:client/components/artwork_image.dart';
import 'package:client/components/button_row.dart';
import 'package:client/components/button_tiles.dart';
import 'package:client/components/channel_logo.dart';
import 'package:client/components/desk_field.dart';
import 'package:client/components/dialog.dart';
import 'package:client/components/digit_pad.dart';
import 'package:client/components/fold_page.dart';
import 'package:client/components/hand_button.dart';
import 'package:client/components/item_card.dart';
import 'package:client/components/item_grid.dart';
import 'package:client/components/line_mouse.dart';
import 'package:client/components/option_menu.dart';
import 'package:client/components/panel.dart';
import 'package:client/components/room.dart';
import 'package:client/components/section_column.dart';
import 'package:client/components/toasts.dart';
import 'package:client/components/way_back.dart';
import 'package:client/icons.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/books/comic_page.dart';
import 'package:client/screens/books/text_page.dart';
import 'package:client/screens/details/details_page.dart';
import 'package:client/screens/details/episode_row.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/item_menu.dart';
import 'package:client/screens/live_tv/channel_list.dart';
import 'package:client/screens/live_tv/live_tv_actions.dart';
import 'package:client/screens/live_tv/programme_rows.dart';
import 'package:client/screens/music/album_screen.dart';
import 'package:client/screens/music/cover.dart';
import 'package:client/screens/music/lyrics_panel.dart';
import 'package:client/screens/music/music_list_view.dart';
import 'package:client/screens/music/queue_panel.dart';
import 'package:client/screens/music/song_list.dart';
import 'package:client/screens/music/transport.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/screens/photos/photo_controls.dart';
import 'package:client/screens/photos/photo_info.dart';
import 'package:client/screens/photos/photo_page.dart';
import 'package:client/screens/pin_screen.dart';
import 'package:client/screens/player/about_panel.dart';
import 'package:client/screens/player/below_lists.dart';
import 'package:client/screens/player/hand_controls.dart';
import 'package:client/screens/player/playing_choices.dart';
import 'package:client/screens/player/seek_bubble.dart';
import 'package:client/screens/player/stand.dart';
import 'package:client/screens/player/timeline.dart';
import 'package:client/screens/player/video_lock.dart';
import 'package:client/screens/player/video_stage.dart';
import 'package:client/screens/player/video_subtitles.dart';
import 'package:client/screens/remote/control_timeline.dart';
import 'package:client/screens/remote/hand_pad.dart';
import 'package:client/screens/title_sheet.dart';
import 'package:client/theme.dart';
import 'package:core/core.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'books_test.dart' show newBook, newStory, openBookOf, openComicBook, shownPages;
import 'episodes.dart';
import 'harness.dart';
import 'live_tv_server.dart';
import 'music_server.dart';
import 'other_device.dart';
import 'photos_test.dart' show PhotoServer, newPhoto;
import 'settings_in_hand.dart';
import 'stand_picture.dart';

part 'fold_changes.dart';
part 'stand_checks.dart';

const _flip = Size.square(350);
const _outer = Size(466, 678);
const _inner = Size(669, 951);
const _turned = Size(951, 669);
const _galaxy = Size(673, 841);
const _pixel = Size(841, 701);
const _surface = Size(1114, 720);

ui.DisplayFeature _crease(Size size, {bool across = false, bool flat = false, double gap = 0}) => ui.DisplayFeature(
  bounds: Rect.fromCenter(
    center: size.center(Offset.zero),
    width: across ? size.width : gap,
    height: across ? gap : size.height,
  ),
  type: gap == 0 ? ui.DisplayFeatureType.fold : ui.DisplayFeatureType.hinge,
  state: flat ? ui.DisplayFeatureState.postureFlat : ui.DisplayFeatureState.postureHalfOpened,
);

/// The metrics arrive together. Check the very first frame too.
Future<void> _fold(TestContext ctx, Size size, [ui.DisplayFeature? crease]) async {
  ctx.tester.view
    ..physicalSize = size
    ..displayFeatures = [?crease];
  await ctx.tester.pump();
  expect(ctx.tester.takeException(), isNull);
}

Future<void> _shot(TestContext ctx, String name, {int steps = 10}) async {
  const step = Duration(milliseconds: 100);
  for (var i = 0; i < steps; i++) {
    final playing = ctx.platform.player.sessions.lastOrNull;
    if (playing != null) playing.position += step;
    await ctx.tester.pump(step);
  }
  final folder = Platform.environment['SHOTS'];
  if (folder == null) {
    return;
  }
  final boundary = rootBoundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await ctx.tester.runAsync(() async {
    final screen = await boundary.toImage();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..drawImage(screen, Offset.zero, Paint());
    for (final feature in ctx.tester.view.displayFeatures) {
      canvas.drawRect(feature.bounds.inflate(1), Paint()..color = const Color(0x66A7CFEB));
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(screen.width, screen.height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(folder).create(recursive: true);
    await File('$folder/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
    picture.dispose();
    screen.dispose();
  });
}

Future<void> _tap(TestContext ctx, Finder what) async {
  await ctx.fingers.tap(ctx.tester.getCenter(what));
  await ctx.settle();
}

BuildContext _home(WidgetTester tester) => tester.element(find.byType(HomeShell));

void main() {
  group('fold changes', _foldChanges);
  _standChecks();
  for (final (name, outside, inside, across) in const [
    ('Galaxy Z Fold', Size(344, 882), _galaxy, false),
    ('Pixel Fold', Size(408, 816), _pixel, false),
    ('Galaxy Z Flip', _flip, Size(360, 880), true),
    ('iPhone Duo', _outer, _inner, false),
    ('iPhone Duo turned', _outer, _turned, true),
  ]) {
    test('$name has one outside, the whole screen when flat and two sides halfway', () {
      expect(Fold.on(outside, []).posture, Posture.closed);
      final flat = Fold.on(inside, [_crease(inside, across: across, flat: true)]);
      expect(flat.posture, Posture.flat);
      expect(flat.hinge, isNull);
      final half = _crease(inside, across: across);
      final fold = Fold.on(inside, [half]);
      expect(fold.posture, across ? Posture.table : Posture.book);
      expect(fold.hinge, half.bounds);
    });
  }

  test('the gap of a Surface Duo stays even when flat and vanishes outside the window', () {
    final gap = _crease(_surface, gap: 34, flat: true);
    expect(Fold.on(_surface, [gap]).hinge, gap.bounds);
    expect(Fold.on(_outer, [gap]).posture, Posture.closed);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('home, a film and playback fit on the outside of a Flip at $scale', (tester) async {
      final ctx = TestContext(tester, {});
      await ctx.start(phone: _flip, textScale: scale);
      expect(find.byType(ItemCard).hitTestable(), findsWidgets);
      await _shot(ctx, 'flip-home-$scale');
      openItem(_home(tester), BaseItemDto(newFilm(1)));
      await _shot(ctx, 'flip-film-$scale');
      expect(find.text('Play').hitTestable(), findsOneWidget);
      ctx.platform.videoFrame = raceFrame;
      await ctx.play(newFilm(1));
      await _shot(ctx, 'flip-video-$scale');
      expect(find.byType(HandControls), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('songs fit on the Flip at $scale and play below the cover on a table', (tester) async {
      final ctx = TestContext(tester, {
        ...MusicServer().all(),
        'GET /Items/s1': newSong(1, extra: {'AlbumPrimaryImageTag': 'sunset'}),
      });
      await serveCoast(ctx);
      await ctx.start(phone: _flip, textScale: scale);
      await ctx.playSongs(3, extra: {'AlbumPrimaryImageTag': 'sunset'});
      await ctx.settlePictures();
      await _shot(ctx, 'flip-music-$scale');
      final buttons = find.byType(TransportRow);
      expect(buttons.hitTestable(), findsOneWidget);
      final table = _crease(_turned, across: true);
      await _fold(ctx, _turned, table);
      await ctx.settlePictures();
      await _shot(ctx, 'table-music-$scale');
      expect(tester.getRect(find.byType(Cover)).bottom, lessThanOrEqualTo(table.bounds.top));
      expect(tester.getRect(buttons).top, greaterThanOrEqualTo(table.bounds.bottom));
      await ctx.finish();
    });

    testWidgets('the remote scrolls on the Flip at $scale and has the pad below the fold', (tester) async {
      final ctx = TestContext(tester, {
        'GET /Sessions': [
          newDevice(item: newPlayingFilm(3), commands: [for (final command in RemoteCommands.supported) command.value]),
        ],
      });
      await ctx.start(phone: _flip, textScale: scale);
      await _tap(ctx, find.text('Bedroom'));
      await _shot(ctx, 'flip-remote-$scale');
      expect(find.byType(ControlTimeline), findsOneWidget);
      await ctx.fingers.pull(const Offset(40, 290), const Offset(40, 60));
      await _shot(ctx, 'flip-remote-end-$scale');
      expect(find.byType(HandPad).hitTestable(), findsOneWidget);
      final table = _crease(_turned, across: true);
      await _fold(ctx, _turned, table);
      await _shot(ctx, 'table-remote-$scale');
      expect(tester.getRect(find.byType(ControlTimeline)).bottom, lessThanOrEqualTo(table.bounds.top));
      expect(tester.getRect(find.byType(HandPad)).top, greaterThanOrEqualTo(table.bounds.bottom));
      await ctx.finish();
    });
  }

  testWidgets('a remote without arrows puts the timeline below the gap and clear of the system bars', (tester) async {
    final ctx = TestContext(tester, {
      'GET /Sessions': [
        newDevice(item: newPlayingFilm(3), commands: const ['SetVolume', 'Mute', 'Unmute']),
      ],
    });
    await ctx.start(phone: _outer, edges: const EdgeInsets.fromLTRB(0, 26, 0, 20));
    await _tap(ctx, find.text('Bedroom'));
    final table = _crease(_turned, across: true, gap: 12);
    await _fold(ctx, _turned, table);
    await _shot(ctx, 'table-remote-simple');
    expect(find.byType(HandPad), findsNothing);
    expect(tester.getRect(find.text('Film 3').first).bottom, lessThanOrEqualTo(table.bounds.top));
    expect(tester.getRect(find.byType(ControlTimeline)).top, greaterThanOrEqualTo(table.bounds.bottom));
    expect(tester.getRect(find.text('Continue on this phone')).bottom, lessThan(_turned.height - 20));
    await ctx.finish();
  });

  for (final live in [false, true]) {
    final name = live ? 'live' : 'film';
    testWidgets('$name playback keeps the same picture and plays straight through folding', (tester) async {
      final ctx = live ? LiveTvServer(tester).context : _watchRace(tester);
      ctx.platform.videoFrame = raceFrame;
      await ctx.start(phone: _outer);
      await ctx.play(live ? newChannel(2) : _race());
      final video = find.byKey(const ValueKey('video'));
      final picture = tester.element(video);
      final session = ctx.platform.player.sessions.single;
      final log = [...session.log];
      for (final (size, feature, form) in [
        (_inner, _crease(_inner, flat: true), 'flat'),
        (_turned, _crease(_turned, across: true), 'table'),
        (_galaxy, _crease(_galaxy), 'book'),
        (const Size(344, 882), null, 'galaxy-outside'),
        (const Size(408, 816), null, 'pixel-outside'),
        (const Size(360, 880), _crease(const Size(360, 880), across: true), 'flip-table'),
        (_outer, null, 'outside'),
      ]) {
        await _fold(ctx, size, feature);
        expect(tester.element(video), same(picture));
        final rect = tester.getRect(video);
        expect(rect.isEmpty, isFalse);
        if (form.endsWith('table')) {
          expect(rect.bottom, closeTo(feature!.bounds.top, 0.01));
        }
        if (form == 'book') {
          expect(rect.right, lessThanOrEqualTo(feature!.bounds.left));
        }
        await _shot(ctx, '$form-$name');
        expect(ctx.platform.player.sessions, [session]);
        expect(session.log, log);
      }
      await ctx.finish();
    });
  }

  testWidgets('the speed menu stays on the other side of the fold as the picture moves', (tester) async {
    final ctx = TestContext(tester, {});
    await ctx.start(phone: _outer);
    ctx.platform.videoFrame = raceFrame;
    await ctx.play(newFilm(1));
    await _tap(ctx, find.widgetWithText(ButtonTile, 'Speed'));
    final menu = find.byWidgetPredicate((widget) => widget is OptionList);
    final table = _crease(_turned, across: true);
    await _fold(ctx, _turned, table);
    await _shot(ctx, 'table-speed');
    expect(tester.getRect(menu).top, greaterThanOrEqualTo(table.bounds.bottom));
    expect(menu.hitTestable(), findsOneWidget);
    final book = _crease(_galaxy);
    await _fold(ctx, _galaxy, book);
    await _shot(ctx, 'book-speed');
    expect(tester.getRect(menu).left, greaterThanOrEqualTo(book.bounds.right));
    expect(menu.hitTestable(), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a photo and its buttons stay on opposite sides on a table', (tester) async {
    final ctx = TestContext(tester, PhotoServer(folders: 0).answers);
    await serveCoast(ctx);
    await ctx.start(phone: _outer);
    await ctx.openPlace('Photos');
    await ctx.settlePictures();
    await _tap(ctx, find.bySemanticsLabel('Photo 1').first);
    await ctx.settlePictures();
    final table = _crease(_turned, across: true, gap: 12);
    await _fold(ctx, _turned, table);
    await _shot(ctx, 'table-photo');
    expect(tester.getRect(find.byType(PhotoPage).first).bottom, lessThanOrEqualTo(table.bounds.top));
    expect(tester.getRect(find.byType(PhotoControls)).top, greaterThanOrEqualTo(table.bounds.bottom));
    await ctx.finish();
  });

  testWidgets('the search keeps what was typed as the screen changes', (tester) async {
    final ctx = TestContext(tester, {});
    await ctx.start(phone: _outer);
    await _tap(ctx, find.text('Search').last);
    tester.testTextInput.enterText('Harb');
    await tester.pump();
    final field = tester.widget<DeskField>(find.byType(DeskField)).controller;
    for (final (size, feature) in [(_pixel, _crease(_pixel)), (_inner, _crease(_inner, flat: true)), (_outer, null)]) {
      await _fold(ctx, size, feature);
      expect(tester.widget<DeskField>(find.byType(DeskField)).controller, same(field));
      expect(field.text, 'Harb');
    }
    await ctx.finish();
  });

  testWidgets('a question stays open on one side and a PIN keeps its first digits', (tester) async {
    final ctx = TestContext(tester, {});
    await ctx.start(phone: _outer);
    final answer = confirm(_home(tester), question: 'Start again?', yes: 'Start');
    await ctx.settle();
    final panel = tester.state(find.byType(Panel));
    final book = _crease(_inner);
    await _fold(ctx, _inner, book);
    await _shot(ctx, 'book-question');
    expect(tester.state(find.byType(Panel)), same(panel));
    expect(tester.getRect(find.byType(Panel)).left, greaterThanOrEqualTo(book.bounds.right));
    await _tap(ctx, find.text('Start'));
    expect(await answer, isTrue);
    final pin = enterPin(_home(tester), title: 'Enter PIN');
    await ctx.settle();
    for (final digit in ['1', '2']) {
      await _tap(ctx, find.text(digit).last);
    }
    await _fold(ctx, _outer);
    await _fold(ctx, _inner, book);
    await _shot(ctx, 'book-pin');
    expect(tester.getRect(find.byType(DigitPad)).right, lessThanOrEqualTo(book.bounds.left));
    for (final digit in ['3', '4']) {
      await _tap(ctx, find.text(digit).last);
    }
    expect(await pin, '1234');
    await ctx.finish();
  });

  testWidgets('an open book keeps the passage and puts text on either side of the gap', (tester) async {
    final ctx = await openBookOf(
      tester,
      item: newBook('b1', ticks: textTicks(0.5)),
      file: newStory(),
      phone: _outer,
    );
    TextPageView page() => tester.widget(find.byType(TextPageView));
    final start = page().page.start;
    for (final (size, feature, name) in [
      (_inner, _crease(_inner), 'book'),
      (_surface, _crease(_surface, gap: 34, flat: true), 'surface'),
    ]) {
      await _fold(ctx, size, feature);
      await _shot(ctx, '$name-text');
      final shown = page().page;
      expect(shown.start, lessThanOrEqualTo(start));
      expect(shown.end, greaterThan(start));
      expect(shown.look.columns, 2);
      for (final piece in shown.pieces) {
        expect(piece.place.right <= feature.bounds.left || piece.place.left >= feature.bounds.right, isTrue);
      }
    }
    ctx.session.books.preferences.hasTwoColumns.value = false;
    await ctx.settle();
    expect(page().page.look.columns, 1);
    expect(page().page.look.singlePage.right, lessThan(_surface.width / 2));
    await _fold(ctx, _surface, _crease(_surface, flat: true));
    await _shot(ctx, 'flat-text-single');
    expect(page().page.look.singlePage, page().page.look.pageArea);
    await ctx.finish();
  });

  testWidgets('comics follow the choice of one or two pages', (tester) async {
    final ctx = await openComicBook(tester, phone: _outer, page: 2);
    await _fold(ctx, _inner, _crease(_inner));
    await ctx.settlePictures();
    await _shot(ctx, 'book-comic');
    expect(shownPages(tester), contains(2));
    expect(shownPages(tester), hasLength(2));
    ctx.session.books.preferences.comicView.value = ComicView.page;
    await ctx.settle();
    expect(tester.widget<ComicSpread>(find.byType(ComicSpread)).pages, hasLength(1));
    await ctx.settlePictures();
    await _shot(ctx, 'book-comic-single');
    await ctx.finish();
  });

  testWidgets('the same films are in sight and a title sheet stays open', (tester) async {
    final ctx = TestContext(tester, {});
    await ctx.start(phone: _outer);
    await ctx.openPlace('Films');
    ctx.services.hands!.useFinger();
    await ctx.fingers.pull(const Offset(150, 540), const Offset(150, 160));
    await ctx.settle();
    Set<String> visible() => {
      for (final card in tester.widgetList<ItemCard>(find.byType(ItemCard).hitTestable())) card.item.id!,
    };
    final before = visible();
    expect(before, isNot(contains('m0')));
    final book = _crease(_galaxy);
    await _fold(ctx, _galaxy, book);
    await _shot(ctx, 'book-library');
    expect(tester.getRect(find.byType(ItemGrid)).right, lessThanOrEqualTo(book.bounds.left));
    expect(visible().intersection(before), isNotEmpty);
    unawaited(showItemMenu(tester.element(find.byType(ItemGrid)), BaseItemDto(newFilm(4))));
    await _shot(ctx, 'book-menu');
    final sheet = tester.state(find.byType(TitleSheet));
    expect(tester.getRect(find.byType(TitleSheet)).left, greaterThanOrEqualTo(book.bounds.right));
    await _fold(ctx, _turned, _crease(_turned, across: true));
    await _shot(ctx, 'table-menu');
    expect(tester.state(find.byType(TitleSheet)), same(sheet));
    await _fold(ctx, _outer);
    expect(tester.state(find.byType(TitleSheet)), same(sheet));
    await ctx.finish();
  });

  testWidgets('settings subjects stay beside the open list', (tester) async {
    final ctx = await openAllSettings(tester, phone: _outer);
    await ctx.tapRow('Display');
    final gap = _crease(_inner);
    await _fold(ctx, _inner, gap);
    await _shot(ctx, 'book-settings');
    expect(tester.getRect(ctx.rowOf('Playback')).right, lessThanOrEqualTo(gap.bounds.left));
    expect(tester.getRect(ctx.rowOf('Text and picture size')).left, greaterThanOrEqualTo(gap.bounds.right));
    await ctx.tapRow('Subtitles');
    await _shot(ctx, 'book-subtitles');
    expect(tester.getRect(ctx.rowOf('Show subtitles')).left, greaterThanOrEqualTo(gap.bounds.right));
    await _fold(ctx, _outer);
    expect(ctx.rowOf('Show subtitles'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the channel list changes what is on beside it', (tester) async {
    final ctx = LiveTvServer(tester).context;
    await ctx.start(phone: _outer);
    openChannel(_home(tester), 'c1');
    await ctx.settle();
    final gap = _crease(_pixel, flat: true);
    await _fold(ctx, _pixel, gap);
    await _shot(ctx, 'flat-channels');
    expect(tester.getRect(find.byType(ChannelList)).right, lessThanOrEqualTo(gap.bounds.left));
    expect(tester.getRect(find.byType(ProgrammeRows)).left, greaterThanOrEqualTo(gap.bounds.right));
    await _tap(ctx, find.descendant(of: find.byType(ChannelList), matching: find.text('Channel 2')).first);
    await _fold(ctx, _galaxy, _crease(_galaxy));
    await _shot(ctx, 'book-channels');
    expect(find.descendant(of: find.byType(ProgrammeRows), matching: find.text('Show 2-0')), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('an album and its songs share the screen with the library it came from', (tester) async {
    final ctx = TestContext(tester, MusicServer(songs: 8).all());
    await ctx.start(phone: _outer);
    unawaited(
      Navigator.of(_home(tester)).push(
        screenRoute<void>(
          const MusicListScreen(
            title: 'Albums',
            query: MusicQuery(MusicKind.albums, parentId: 'music'),
          ),
        ),
      ),
    );
    await ctx.settle();
    await _tap(ctx, find.text('Harbour').first);
    final gap = _crease(_inner);
    await _fold(ctx, _inner, gap);
    await _shot(ctx, 'book-albums');
    expect(tester.getRect(find.byType(ItemGrid)).right, lessThanOrEqualTo(gap.bounds.left));
    expect(tester.getRect(find.byType(SongRow).first).left, greaterThanOrEqualTo(gap.bounds.right));
    await _tap(ctx, find.descendant(of: find.byType(MusicListView), matching: find.text('Album 2')).first);
    expect(find.descendant(of: find.byType(AlbumScreen), matching: find.text('Album 2')), findsWidgets);
    await _fold(ctx, _outer);
    await ctx.settle();
    expect(find.text('Album 2'), findsWidgets);
    await ctx.finish();
  });

  testWidgets('the album cover faces the songs even with a gap', (tester) async {
    final ctx = TestContext(tester, MusicServer(songs: 8).all());
    await ctx.start(phone: _outer);
    openItem(_home(tester), BaseItemDto(newAlbum(1)));
    await ctx.settle();
    final gap = _crease(_surface, gap: 34, flat: true);
    await _fold(ctx, _surface, gap);
    await _shot(ctx, 'surface-album');
    expect(find.text('Song 1').hitTestable(), findsOneWidget);
    expect(tester.getRect(find.byType(Cover)).right, lessThanOrEqualTo(gap.bounds.left));
    expect(tester.getRect(find.byType(SongRow).first).left, greaterThanOrEqualTo(gap.bounds.right));
    await ctx.finish();
  });

  testWidgets('a person faces the films they were in', (tester) async {
    const person = {'Id': 'p1', 'Type': 'Person', 'Name': 'Ada Moor', 'Overview': 'Grew up by the sea.'};
    final ctx = TestContext(tester, {
      'GET /Items/p1': person,
      'GET /Items': (ApiRequest request) => newPage([
        if (request.uri.queryParameters['includeItemTypes'] == 'Movie') ...[newFilm(1), newFilm(2)],
      ]),
    });
    await ctx.start(phone: _outer);
    openItem(_home(tester), const BaseItemDto(person));
    final book = _crease(_inner);
    await _fold(ctx, _inner, book);
    await _shot(ctx, 'book-person');
    expect(tester.getRect(find.text('Ada Moor').first).right, lessThanOrEqualTo(book.bounds.left));
    expect(tester.getRect(find.byType(ItemCard).first).left, greaterThanOrEqualTo(book.bounds.right));
    await ctx.finish();
  });

  testWidgets('a series and its seasons face the episodes', (tester) async {
    const series = {'Id': 'series', 'Name': 'Harbour', 'Type': 'Series'};
    const season = {'Id': 'season', 'Name': 'Season 1', 'SeriesId': 'series', 'IndexNumber': 1, 'Type': 'Season'};
    final ctx = TestContext(tester, {
      ...newSeriesAnswers(),
      'GET /Items/series': series,
      'GET /Items/season': season,
      'GET /Shows/series/Seasons': newPage([season]),
    });
    await ctx.start(phone: _outer);
    openItem(_home(tester), const BaseItemDto(series));
    await ctx.settle();
    final gap = _crease(_galaxy);
    await _fold(ctx, _galaxy, gap);
    await _shot(ctx, 'book-series');
    expect(tester.getRect(find.text('Season 1').first).right, lessThanOrEqualTo(gap.bounds.left));
    expect(tester.getRect(find.byType(EpisodeRow).first).left, greaterThanOrEqualTo(gap.bounds.right));
    await _tap(ctx, find.text('Season 1').first);
    await _shot(ctx, 'book-season');
    expect(tester.getRect(find.byType(EpisodeRow).first).left, greaterThanOrEqualTo(gap.bounds.right));
    await ctx.finish();
  });
}
