part of 'folds_test.dart';

const _square = Size(900, 860);
const _low = Size(840, 600);
const _three = EdgeInsets.only(bottom: 48);
const _longTitle = 'At the last race of the summer two old friends meet again, and discover what happened to the boat';

Future<void> _stand(TestContext ctx, [Size size = _foldDesk]) async {
  await _fold(ctx, size, _crease(size, across: true));
  await ctx.settle();
}

Future<void> _openDuo(TestContext ctx, Size size, {required bool across, bool bent = true}) async {
  if (ctx.tester.view.physicalSize != size) ctx.tester.view.physicalSize = size;
  final crease = _crease(size, across: across, flat: !bent, gap: bent ? 40 : 0);
  ctx.platform.windowRegions.value = (
    buttons: null,
    fold: ui.DisplayFeature(bounds: crease.bounds, type: ui.DisplayFeatureType.fold, state: crease.state),
    bars: null,
  );
  await ctx.tester.pump();
  expect(ctx.tester.takeException(), isNull);
}

void _foldChanges() {
  for (final mode in [
    'Episodes open',
    'Episodes closed',
    'full screen',
    'Speed open',
    'a narrow stand',
    'the lock on',
  ]) {
    testWidgets('a screen reader follows an episode from book to stand and back with $mode', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        accessibleNavigation: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final ctx = _watchRace(tester);
      final locked = mode == 'the lock on';
      final narrow = mode == 'a narrow stand';
      final closed = mode == 'Episodes closed';
      final book = narrow ? _turned : _inner;
      await ctx.start(phone: locked ? const Size(880, 400) : _outer);
      await ctx.play(newEpisode(1));
      final picture = tester.element(_video);
      if (mode == 'full screen') await _tap(ctx, _tool(AppIcons.fullScreen));
      if (locked) await _tap(ctx, _tool(AppIcons.lockOpen));

      Future<void> turn(Size size) async {
        await _openDuo(ctx, size, across: size != book);
        expect(tester.element(_video), same(picture));
        expect(find.ancestor(of: _video, matching: find.byType(ExcludeSemantics)), findsWidgets);
        expect(find.byType(Stand), size == book ? findsNothing : findsOneWidget);
        await ctx.settle(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      }

      void check({bool standing = false, bool menu = false}) {
        final words = [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            if (node.label.isNotEmpty) ...node.label.split('\n'),
        ];
        if (locked) {
          expect(words, ['Unlock']);
        } else if (menu) {
          expect(words, ['Speed', '0.5×', 'Normal', '1.5×', '2×', 'Close']);
        } else {
          expect(words, containsAllInOrder(['Back', 'Pause', 'More', 'Episodes', 'Queue']));
          expect(words.where((word) => word == 'Pause'), hasLength(1));
          if (closed || standing && narrow) {
            expect(words, isNot(contains('2. Episode 2')));
          } else {
            expect(words, containsAllInOrder(['Queue', '1. Episode 1', '2. Episode 2']));
          }
        }
      }

      await turn(book);
      if (closed) await _choice(ctx, 'Episodes');
      final menu = mode == 'Speed open';
      if (menu) await _tap(ctx, find.widgetWithText(ButtonTile, 'Speed'));
      check(menu: menu);
      await turn(book.flipped);
      check(standing: true, menu: menu);
      await turn(book);
      check(menu: menu);
      if (menu) {
        await ctx.back();
        check();
      }
      semantics.dispose();
      await ctx.finish();
    });
  }

  testWidgets('the same full screen film goes from stand to book and back to flat on the iPhone', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    await _tap(ctx, _tool(AppIcons.fullScreen));
    final picture = tester.element(_video);
    final session = ctx.playing;
    final log = [...session.log];

    Future<void> open(Size size, {required bool bent}) async {
      await _openDuo(ctx, size, across: size == _inner, bent: bent);
      expect(tester.element(_video), same(picture));
    }

    await open(_inner, bent: false);
    expect(tester.getSize(_video), _inner);
    await open(_inner, bent: true);
    expect(tester.getRect(_video).bottom, closeTo(455.5, .01));
    expect(tester.getRect(find.byType(Stand)).top, closeTo(495.5, .01));
    await open(_turned, bent: true);
    expect(tester.getRect(_video).right, closeTo(455.5, .01));
    await open(_inner, bent: false);
    expect(tester.getSize(_video), _inner);
    expect(ctx.platform.player.sessions, [session]);
    expect(session.log, log);
    await ctx.finish();
  });

  testWidgets('a lock over both pages stops a change of episode and opens from the right', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: const Size(880, 400));
    await ctx.play(newEpisode(1));
    await _tap(ctx, _tool(AppIcons.lockOpen));
    await _fold(ctx, _pixel, _crease(_pixel));
    await ctx.settle();
    final other = tester.getCenter(find.text('2. Episode 2'));
    await ctx.fingers.tap(other);
    await tester.pump();
    expect(ctx.session.player.state.value.item?.id, 'e1');
    expect(tester.getSize(find.byType(VideoLock)), _pixel);
    expect(tester.getRect(find.text('Hold to unlock')).right, lessThanOrEqualTo(_pixel.width / 2));
    await _shot(ctx, 'facing-locked', steps: 4);
    await ctx.press([down, select]);
    expect(ctx.session.player.state.value.item?.id, 'e1');
    await ctx.fingers.hold(other);
    await ctx.settle();
    expect(find.byType(VideoLock), findsNothing);
    await _choice(ctx, '2. Episode 2');
    expect(ctx.session.player.state.value.item?.id, 'e2');
    await ctx.finish();
  });

  testWidgets('a lock on a stand opens from the picture too', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: const Size(880, 400));
    await ctx.play(_race());
    await _tap(ctx, _tool(AppIcons.lockOpen));
    await _stand(ctx);
    await ctx.fingers.tap(tester.getCenter(_video));
    await tester.pump();
    expect(tester.getRect(find.text('Hold to unlock')).top, greaterThan(_foldDesk.height / 2));
    await ctx.fingers.hold(tester.getCenter(_video));
    await ctx.settle();
    expect(find.byType(VideoLock), findsNothing);
    await ctx.finish();
  });

  testWidgets('a menu opposite the film takes no room from subtitles', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    await _fold(ctx, _pixel, _crease(_pixel));
    await ctx.settle();
    await _tap(ctx, find.widgetWithText(ButtonTile, 'Subtitles'));
    await ctx.choose('Danish');
    ctx.playing.position = const Duration(seconds: 5);
    await ctx.settle();
    final before = tester.getRect(find.text('Goddag'));
    await _tap(ctx, find.widgetWithText(ButtonTile, 'Audio'));
    expect(tester.widget<VideoSubtitles>(find.byType(VideoSubtitles)).insets.horizontal, 0);
    expect(tester.getRect(find.text('Goddag')), before);
    await _shot(ctx, 'facing-audio');
    // The same menu covers part of the picture once the crease lies flat.
    await _fold(ctx, _pixel, _crease(_pixel, flat: true));
    await ctx.settle();
    final words = tester.widget<VideoSubtitles>(find.byType(VideoSubtitles));
    expect(words.insets.right, panelWidthIn(tester.element(_video)));
    const split = Size(1600, 800);
    await _fold(ctx, split, _crease(split, flat: true, gap: 40));
    await ctx.settle();
    expect(tester.widget<VideoSubtitles>(find.byType(VideoSubtitles)).insets.horizontal, 0);
    await ctx.finish();
  });

  for (final action in ['skip', 'pause', 'speed up']) {
    testWidgets('with the facing list closed the whole picture takes gestures to $action', (tester) async {
      final ctx = _watchRace(tester);
      await ctx.start(phone: _outer);
      await ctx.play(_race());
      await _fold(ctx, _pixel, _crease(_pixel));
      await ctx.settle();
      await _choice(ctx, 'About');
      final point = Offset(_pixel.width * (action == 'pause' ? .45 : .9), _pixel.height * .3);
      final playback = ctx.session.player.playback;
      if (action == 'speed up') {
        final finger = await ctx.fingers.touch(point);
        await ctx.settle(const Duration(milliseconds: 700));
        expect(playback.state.value.speed, 2);
        final sign = tester.getRect(find.widgetWithText(Row, '2×'));
        expect(sign.left >= _pixel.width / 2 || sign.right <= _pixel.width / 2, isTrue);
        await _shot(ctx, 'facing-speed');
        await finger.up();
        await ctx.settle();
        expect(playback.state.value.speed, 1);
      } else {
        await ctx.fingers.tap(point);
        await tester.pump(const Duration(milliseconds: 100));
        await ctx.fingers.tap(point);
        await ctx.settle(const Duration(seconds: 1));
        if (action == 'skip') {
          expect(ctx.playing.log, contains('seek 30'));
        } else {
          expect(playback.state.value.phase, PlaybackPhase.paused);
        }
      }
      await ctx.finish();
    });
  }

  for (final setting in ['order', 'direction', 'filter']) {
    testWidgets('undoing the $setting chosen beside an album lasts after reopening the library', (tester) async {
      final ctx = TestContext(tester, MusicServer().all());
      await ctx.start(phone: _outer);
      Future<void> open() async {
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
      }

      String? saved() {
        final query = ctx.server
            .to('/Items')
            .map((r) => r.uri.queryParametersAll)
            .lastWhere((q) => q['includeItemTypes']?.single == 'MusicAlbum');
        return query[switch (setting) {
              'order' => 'sortBy',
              'direction' => 'sortOrder',
              _ => 'filters',
            }]
            ?.join(',');
      }

      Future<void> tool(IconData icon) => _tap(ctx, find.byIcon(icon).hitTestable().first);
      await open();
      final original = saved();
      await _choice(ctx, 'Harbour');
      await _fold(ctx, _inner, _crease(_inner));
      await ctx.settle();
      if (setting == 'filter') {
        await tool(AppIcons.filter);
        await ctx.press([select, select]);
        await ctx.back();
        await ctx.back();
      } else {
        await tool(AppIcons.ascending);
        await ctx.choose(setting == 'order' ? 'Album artist' : 'Name');
      }
      expect(saved(), isNot(original));
      await ctx.back();
      if (setting == 'filter') {
        await tool(AppIcons.filter);
        await ctx.choose('Clear filters');
        await ctx.back();
      } else {
        await tool(setting == 'direction' ? AppIcons.descending : AppIcons.ascending);
        await ctx.choose('Name');
      }
      expect(saved(), original);
      await ctx.back();
      await open();
      expect(saved(), original);
      await ctx.finish();
    });
  }

  testWidgets('the toolbar clears the hinge and the story starts below its edge', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    await _stand(ctx);
    final top = tester.getRect(find.byType(Stand)).top;
    final bar = tester.getRect(find.byType(BackArrow));
    expect(bar.top - top, greaterThanOrEqualTo(6));
    final info = tester.getRect(find.byType(AboutTitle));
    expect(info.top - bar.bottom, greaterThanOrEqualTo(8));
    await ctx.finish();
  });

  testWidgets('a message stays at the foot of the stand', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer, edges: _edges);
    await ctx.play(_race());
    await _stand(ctx);
    ctx.services.toasts.show(const Toast('A message'));
    await ctx.settle();
    final message = tester.getRect(find.text('A message'));
    expect(message.bottom, greaterThan(_foldDesk.height - _edges.bottom - 55));
    await ctx.finish();
  });

  testWidgets('a narrow stand leaves space below Pause', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    await _stand(ctx, _flipDesk);
    final button = tester.getRect(_tool(AppIcons.pause));
    expect(tester.getRect(find.byType(ButtonTile).first).top - button.bottom, greaterThanOrEqualTo(10));
    await ctx.finish();
  });

  testWidgets('the main music button has no word hanging over the next row', (tester) async {
    final ctx = TestContext(tester, MusicServer().all());
    await ctx.start(phone: _outer);
    await ctx.playSongs(3);
    await _stand(ctx, _flipDesk);
    final row = find.byType(TransportRow);
    tester.widget<TransportRow>(row).focusNode.requestFocus();
    await ctx.settle();
    expect(find.descendant(of: row, matching: find.byType(Text)), findsNothing);
    expect(tester.getRect(find.byType(ButtonTile).first).top - tester.getRect(row).bottom, greaterThanOrEqualTo(10));
    await ctx.finish();
  });

  testWidgets('full screen survives opening flat into a nearly square landscape', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    await _tap(ctx, _tool(AppIcons.fullScreen));
    await _stand(ctx);
    await _fold(ctx, _square, _crease(_square, flat: true));
    expect(tester.getSize(_video), _square);
    await ctx.back();
    expect(tester.getSize(_video).height, lessThan(_square.height));
    await ctx.finish();
  });

  testWidgets('full screen survives going straight from the outside screen to a flat fold', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    await _tap(ctx, _tool(AppIcons.fullScreen));
    await _fold(ctx, _square, _crease(_square, flat: true));
    expect(tester.getSize(_video), _square);
    await _fold(ctx, _outer, null);
    expect(tester.getSize(_video), _outer);
    await ctx.back();
    expect(tester.getSize(_video).height, lessThan(_outer.height));
    await ctx.finish();
  });

  testWidgets('only playable episodes are offered beside a film', (tester) async {
    final ctx = _watchRace(tester);
    ctx.server.answers['GET /Shows/series/Episodes'] = newPage([
      newEpisode(1),
      {...newEpisode(2), 'LocationType': 'Virtual', 'MediaSources': null},
      newEpisode(3),
    ]);
    await ctx.start(phone: _outer);
    await ctx.play(newEpisode(1));
    await _stand(ctx);
    expect(find.text('2. Episode 2'), findsNothing);
    expect(find.text('3. Episode 3').hitTestable(), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the season marks the playing episode', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(newEpisode(1));
    await _stand(ctx);
    Color? colour(String name) => tester.widget<Text>(find.text(name)).style?.color;
    expect(colour('1. Episode 1'), Palette.accent);
    expect(colour('2. Episode 2'), isNot(Palette.accent));
    await ctx.finish();
  });

  for (final asking in [false, true]) {
    testWidgets('the buttons for ${asking ? 'still watching' : 'up next'} fit under a low fold', (tester) async {
      final ctx = TestContext(tester, {})..platform.videoFrame = raceFrame;
      await serveCoast(ctx);
      await ctx.start(phone: _outer, edges: _three, textScale: 2);
      ctx.session.preferences.stillWatching.value = asking ? StillWatchingLimit.short : StillWatchingLimit.never;
      final items = [
        for (var n = 1; n <= 2; n++)
          BaseItemDto(
            newFilm(
              n,
              extra: {
                'Type': 'Episode',
                'Name': _longTitle,
                'ImageTags': {'Primary': 'coast'},
                'ParentIndexNumber': 1,
                'IndexNumber': n,
              },
            ),
          ),
      ];
      ctx.server.answers['GET /Items/m1'] = items.first.json;
      unawaited(ctx.session.player.playAll(items, start: 0));
      await ctx.settle();
      final session = ctx.playing;
      const step = Duration(seconds: 4);
      for (var i = 0; asking && i < StillWatchingLimit.short.duration.inSeconds ~/ step.inSeconds; i++) {
        session.position = step * (i % 2);
        await tester.pump(step);
      }
      await _stand(ctx, _low);
      session.position = const Duration(minutes: 89, seconds: 59);
      await ctx.settle(const Duration(seconds: 3));
      session.sink.add(const PlayerEnded());
      await ctx.settle();
      final button = find.text(asking ? 'Keep watching' : 'Play');
      await tester.ensureVisible(button);
      await ctx.settlePictures();
      final art = find.byWidgetPredicate((w) => w is ArtworkImage && w.artwork?.itemId == 'm2');
      expect(tester.getRect(art), tester.getRect(_video));
      await _shot(ctx, asking ? 'stand-still-watching' : 'stand-up-next');
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(_low.height - _three.bottom));
      await ctx.finish();
    });
  }

  testWidgets('the seek preview cannot reach across the fold', (tester) async {
    final ctx = _watchRace(tester);
    final film = {
      ..._race(),
      'Trickplay': {
        'e1': {
          '320': {
            'Width': 320,
            'Height': 180,
            'TileWidth': 2,
            'TileHeight': 2,
            'ThumbnailCount': 20,
            'Interval': 30000,
          },
        },
      },
    };
    ctx.server.answers['GET /Items/m1'] = film;
    await ctx.start(phone: _outer);
    await ctx.play(film);
    await _stand(ctx);
    final line = tester.getRect(find.descendant(of: find.byType(Timeline), matching: find.byType(LineMouse)));
    await ctx.fingers.pull(
      line.center,
      line.centerRight - const Offset(10, 0),
      meanwhile: () async {
        await _shot(ctx, 'stand-scrub');
        final bubble = tester.getRect(find.byType(SeekBubble));
        expect(bubble.top, greaterThanOrEqualTo(_foldDesk.height / 2));
        expect(bubble.bottom, lessThanOrEqualTo(line.center.dy));
      },
    );
    await ctx.finish();
  });

  testWidgets('a channel that fails leaves the list and both channel buttons in reach', (tester) async {
    final ctx = LiveTvServer(tester, answers: const {'POST /Items/c2/PlaybackInfo': 500}).context;
    await ctx.start(phone: _outer, edges: _three, textScale: 1.3);
    await ctx.play(newChannel(2));
    await _stand(ctx);
    await ctx.settle(const Duration(seconds: 5));
    expect(find.text('Try again'), findsOneWidget);
    await _shot(ctx, 'stand-channel-error');
    expect(find.byType(ChannelList), findsOneWidget);
    for (final icon in [AppIcons.arrowDown, AppIcons.arrowUp]) {
      expect(_tool(icon).hitTestable(), findsOneWidget);
    }
    await _tap(ctx, _tool(AppIcons.arrowUp));
    await ctx.settle();
    expect(ctx.session.player.playback.state.value.item?.id, 'c3');
    await ctx.finish();
  });

  testWidgets('every action on a channel error is reachable with the largest text', (tester) async {
    final ctx = LiveTvServer(tester, answers: const {'POST /Items/c2/PlaybackInfo': 500}).context;
    await ctx.start(phone: _outer, edges: _three, textScale: 2);
    await ctx.play(newChannel(2));
    await _stand(ctx, _low);
    for (final title in ['Try again', 'Play it another way', 'Send a report']) {
      final button = find.text(title);
      await tester.ensureVisible(button);
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(_low.height - _three.bottom));
    }
    await _shot(ctx, 'stand-channel-error-large');
    await ctx.finish();
  });

  testWidgets('the open settings subject is ticked, also after choosing another', (tester) async {
    final ctx = await openAllSettings(tester, phone: _outer);
    await ctx.tapRow('Display');
    await _fold(ctx, _inner, _crease(_inner));
    await ctx.settle();
    bool marked(String name) => tester.widget<OptionRow>(ctx.rowOf(name)).isSelected;
    expect(marked('Display'), isTrue);
    await ctx.tapRow('Subtitles');
    expect(marked('Display'), isFalse);
    expect(marked('Subtitles'), isTrue);
    await ctx.finish();
  });

  testWidgets('the album in sight stays there beside its songs and on the way back', (tester) async {
    final ctx = TestContext(
      tester,
      MusicServer(
        albums: 48,
        answers: {
          for (var i = 6; i <= 48; i++) ...{
            'GET /Items/al$i': newAlbum(i),
            'GET /Items/al$i/Similar': newPage(const []),
          },
        },
      ).all(),
    );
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
    final grid = find.byType(ItemGrid);
    Future<String> move() async {
      await tester.drag(grid, const Offset(0, -610));
      await ctx.settle();
      final names = find.descendant(of: grid, matching: find.textContaining('Album '));
      return tester.widget<Text>(names.hitTestable().first).data!;
    }

    final album = await move();
    await _tap(ctx, find.text(album).hitTestable().first);
    await _fold(ctx, _inner, _crease(_inner));
    await ctx.settle();
    expect(find.descendant(of: grid, matching: find.text(album)).hitTestable(), findsWidgets);
    final another = await move();
    await _shot(ctx, 'facing-album-scrolled');
    expect(another, isNot(album));
    await ctx.back();
    await _shot(ctx, 'facing-album-return');
    expect(find.descendant(of: grid, matching: find.text(another)).hitTestable(), findsWidgets);
    await ctx.finish();
  });

  testWidgets('the genre list keeps the same albums and shuffle scope', (tester) async {
    final ctx = TestContext(tester, MusicServer(albums: 36, songs: 8).all());
    await ctx.start(phone: _outer);
    unawaited(
      Navigator.of(_home(tester)).push(
        screenRoute<void>(
          const MusicListScreen(
            title: 'Shanty',
            query: MusicQuery(MusicKind.albums, genreId: 'g1'),
            whole: BaseItemDto({'Id': 'g1', 'Name': 'Shanty', 'Type': 'MusicGenre'}),
          ),
        ),
      ),
    );
    await ctx.settle();
    final grid = find.byType(ItemGrid);
    final items = tester.widget<ItemGrid>(grid).items;
    await _tap(ctx, find.text('Harbour').first);
    await _fold(ctx, _inner, _crease(_inner));
    await ctx.settle();
    expect(tester.widget<MusicListView>(find.byType(MusicListView)).whole?.id, 'g1');
    expect(tester.widget<ItemGrid>(grid).items, same(items));
    expect(find.descendant(of: find.byType(MusicListView), matching: find.byType(ButtonRow)), findsWidgets);
    final tools = tester.widget<ButtonRow>(
      find.descendant(of: find.byType(MusicListView), matching: find.byType(ButtonRow)).first,
    );
    expect(tools.actions.map((a) => a.icon), containsAll([AppIcons.play, AppIcons.mix, AppIcons.shuffle]));
    tools.actions.singleWhere((a) => a.icon == AppIcons.shuffle).onSelect();
    await ctx.settle();
    expect(ctx.server.to('/Items').map((r) => r.uri.queryParameters['includeItemTypes']), contains('Audio'));
    expect(
      ctx.server
          .to('/Items')
          .where((r) => r.uri.queryParameters['includeItemTypes'] == 'Audio')
          .last
          .uri
          .queryParameters['genreIds'],
      'g1',
    );
    await ctx.finish();
  });

  testWidgets('the same section stays in sight when facing pages appear or go away', (tester) async {
    final ctx = TestContext(tester, {});
    await ctx.start(phone: _outer);
    unawaited(
      Navigator.of(_home(tester)).push(
        screenRoute<void>(
          DetailsPage(
            backdrop: null,
            heading: (_) => const SizedBox(height: 160),
            actions: const [],
            canOpenHeading: false,
            sections: [
              for (var i = 0; i < 40; i++)
                Section(
                  id: 'section$i',
                  height: 140,
                  builder: (_, {required isAutofocused}) => Center(child: Text('Section $i')),
                ),
            ],
          ),
          fold: FoldUse.book,
        ),
      ),
    );
    await ctx.settle();
    for (final (size, feature) in [(_inner, _crease(_inner)), (_outer, null)]) {
      final column = find.byType(SectionColumn).first;
      await tester.drag(column, const Offset(0, -1050));
      await ctx.settle();
      final visible = find.textContaining('Section ').hitTestable();
      final title = tester.widget<Text>(visible.at(1)).data!;
      await _fold(ctx, size, feature);
      await ctx.settle();
      expect(find.text(title).hitTestable(), findsOneWidget);
    }
    await ctx.finish();
  });

  for (final (kind, label) in [('film', 'About'), ('episode', 'Episodes'), ('live', 'Channels')]) {
    testWidgets('a book gives the right page to the $kind list and keeps the picture', (tester) async {
      final ctx = kind == 'live' ? LiveTvServer(tester).context : _watchRace(tester);
      ctx.platform.videoFrame = raceFrame;
      await ctx.start(phone: _outer);
      await ctx.play(switch (kind) {
        'live' => newChannel(2),
        'episode' => newEpisode(1),
        _ => _race(),
      });
      final picture = tester.element(_video);
      final gap = _crease(_pixel);
      await _fold(ctx, _pixel, gap);
      await _shot(ctx, 'facing-$kind');
      expect(tester.element(_video), same(picture));
      expect(tester.getRect(find.text(label).hitTestable().first).left, greaterThanOrEqualTo(gap.bounds.right));
      expect(tester.getRect(_video).right, lessThanOrEqualTo(gap.bounds.left));
      if (kind == 'episode') {
        expect(find.byType(QueueBelow), findsNothing);
        await _choice(ctx, 'Queue');
        expect(find.byType(QueueBelow), findsOneWidget);
        await _shot(ctx, 'facing-queue');
        await _choice(ctx, label);
      }
      await _choice(ctx, label);
      expect(tester.getRect(_video).width, _pixel.width);
      expect(tester.element(_video), same(picture));
      await _shot(ctx, 'facing-$kind-closed');
      await _stand(ctx);
      expect(tester.element(_video), same(picture));
      await _choice(ctx, label);
      await _fold(ctx, _pixel, gap);
      expect(tester.getRect(_video).right, lessThanOrEqualTo(gap.bounds.left));
      expect(tester.element(_video), same(picture));
      await ctx.finish();
    });
  }
}
