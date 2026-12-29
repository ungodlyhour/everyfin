part of 'folds_test.dart';

const _foldDesk = Size(841, 673);
const _flipDesk = Size(360, 880);
const _edges = EdgeInsets.only(top: 24, bottom: 38);
const _story = 'At the last race of the summer, two friends return to the circuit where they first met.';
final _video = find.byKey(const ValueKey('video'));

Map<String, Object?> _race() => newFilm(
  1,
  extra: {
    'Name': 'The last lap',
    'MediaType': 'Video',
    'Overview': _story,
    'People': [
      {'Id': 'person', 'Name': 'Alex Greenwood', 'Type': 'Actor', 'Role': 'Sam'},
      {'Id': 'director', 'Name': 'Ana Ortiz', 'Type': 'Director'},
    ],
    'Chapters': newEpisode(1)['Chapters'],
    'MediaSources': newEpisode(1)['MediaSources'],
  },
);

TestContext _watchRace(WidgetTester tester) {
  final film = _race();
  return TestContext(tester, {
    ...newSeriesAnswers(),
    'GET /Items/m1': film,
    'POST /Items/m1/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': film['MediaSources']},
    'GET /Videos/m1/e1/Subtitles/3/0/Stream.js': newSubtitleLines('Goddag'),
  })..platform.videoFrame = raceFrame;
}

Finder _tool(IconData icon) => find.ancestor(of: find.byIcon(icon), matching: find.byType(HandButton));

Future<void> _choice(TestContext ctx, String name) => _tap(ctx, find.text(name).hitTestable().first);

void _standChecks() {
  test('the bend has priority over full screen and a lower side less than 300 high', () {
    final stage = VideoStage.on(
      const Size(951, 560),
      hinge: const Rect.fromLTWH(0, 280, 951, 8),
      isTouched: true,
      isFilled: true,
    );
    expect(stage.onStand, isTrue);
    expect(stage.rest, const Rect.fromLTWH(0, 288, 951, 272));
  });

  testWidgets('full screen comes back after standing a film up, without replacing the picture', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _inner);
    await ctx.play(_race());
    await _tap(ctx, _tool(AppIcons.fullScreen));
    final session = ctx.playing;
    session.position = const Duration(minutes: 7);
    final log = [...session.log];
    final picture = tester.element(_video);
    final gap = _crease(_turned, across: true);
    await _shot(ctx, 'sequence-1-hand');
    expect(tester.getSize(_video), _inner);
    await _fold(ctx, _turned, gap);
    expect(tester.element(_video), same(picture));
    expect(tester.getRect(_video).bottom, gap.bounds.top);
    await _shot(ctx, 'sequence-2-stand');
    await _fold(ctx, _turned, _crease(_turned, across: true, flat: true));
    expect(tester.element(_video), same(picture));
    expect(tester.getSize(_video), _turned);
    await _shot(ctx, 'sequence-3-flat');
    expect(ctx.platform.player.sessions, [session]);
    expect(session.log, log);
    await ctx.finish();
  });

  testWidgets('a phone held in landscape can stand up and takes its orientation back when opened', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer);
    await ctx.play(_race());
    final care = ctx.platform.screenCare!;
    await _tap(ctx, _tool(AppIcons.fullScreen));
    expect(care.turned, ScreenTurn.lying);
    await _fold(ctx, _foldDesk, _crease(_foldDesk, flat: true));
    await _fold(ctx, _inner, _crease(_inner));
    expect(care.turned, ScreenTurn.free);
    await _fold(ctx, _flipDesk, _crease(_flipDesk, across: true));
    expect(care.turned, ScreenTurn.free);
    await _fold(ctx, _inner, _crease(_inner, flat: true));
    expect(tester.getSize(_video), _inner);
    await _fold(ctx, _foldDesk, _crease(_foldDesk, flat: true));
    expect(care.turned, ScreenTurn.lying);
    await ctx.finish();
  });

  testWidgets('menus and messages leave even the edges of the film untouched on a stand', (tester) async {
    final ctx = _watchRace(tester);
    await ctx.start(phone: _outer, edges: const EdgeInsets.only(bottom: 48));
    await ctx.play(_race());
    final hinge = _crease(_turned, across: true, gap: 12);
    await _fold(ctx, _turned, hinge);
    await ctx.settle();

    // Compare the whole picture, including the corners where the shade and the arrow used to be.
    Future<List<int>?> picture() => tester.runAsync(() async {
      final boundary = rootBoundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData();
      final size = image.width * hinge.bounds.top.floor() * 4;
      image.dispose();
      return bytes!.buffer.asUint8List(0, size);
    });

    final before = await picture();
    expect(before, isNotEmpty);
    for (final label in ['Audio', 'Speed', 'More']) {
      await _tap(ctx, find.widgetWithText(ButtonTile, label));
      final menu = find.byWidgetPredicate((widget) => widget is OptionList);
      expect(tester.getRect(menu).top, greaterThanOrEqualTo(hinge.bounds.bottom));
      expect(listEquals(before, await picture()), isTrue, reason: label);
      await _shot(ctx, 'stand-duo-${label.toLowerCase()}');
      await ctx.back();
    }
    ctx.services.toasts.show(const Toast('A message'));
    await _shot(ctx, 'stand-duo-message');
    expect(tester.getRect(find.text('A message')).top, greaterThanOrEqualTo(hinge.bounds.bottom));
    expect(listEquals(before, await picture()), isTrue);
    await ctx.finish();
  });

  for (final (device, size) in const [('fold', _foldDesk), ('flip', _flipDesk), ('duo', _turned)]) {
    final wide = size != _flipDesk;
    final hinge = _crease(size, across: true);
    Future<void> show(TestContext ctx, String kind, String label, Finder view) async {
      await ctx.settle();
      if (!wide) await _choice(ctx, label);
      final tester = ctx.tester;
      expect(view, findsWidgets);
      expect(tester.getRect(view.first).top, greaterThanOrEqualTo(hinge.bounds.bottom));
      if (kind == 'episode') expect(find.text('2. Episode 2').hitTestable(), findsOneWidget);
      await _shot(ctx, 'stand-$device-$kind-info');
      await _choice(ctx, wide ? label : 'Controls');
      expect(view, findsNothing);
      await _shot(ctx, 'stand-$device-$kind-controls');
      final remembered = PersonPreferences(ctx.platform.store, 's1/u1');
      final key = kind == 'lyrics' || kind == 'queue' ? 'music' : kind;
      expect(remembered.standPanel(key).value, 'controls');
      expect(remembered.standPanel(key == 'film' ? 'music' : 'film').value, isNull);
    }

    for (final episode in [false, true]) {
      final name = episode ? 'episode' : 'film';
      testWidgets(
        'a${episode ? 'n' : ''} $name on the $device keeps only the picture and subtitles above the controls',
        (tester) async {
          final ctx = _watchRace(tester);
          await ctx.start(phone: _outer, edges: _edges);
          await ctx.play(episode ? newEpisode(1) : _race());
          await _fold(ctx, size, hinge);
          await show(
            ctx,
            name,
            episode ? 'Episodes' : 'About',
            episode ? find.byType(EpisodeRow) : find.byType(AboutTitle),
          );
          final picture = tester.getRect(_video);
          expect(picture, Rect.fromLTWH(0, 0, size.width, hinge.bounds.top));
          for (final button in [...find.byType(BackArrow).evaluate(), ...find.byType(HandButton).evaluate()]) {
            expect(
              tester.getRect(find.byElementPredicate((element) => element == button)).top,
              greaterThanOrEqualTo(hinge.bounds.bottom),
            );
          }
          expect(tester.getSize(_tool(AppIcons.pause)).width, greaterThan(76));
          await ctx.fingers.tap(picture.center);
          await ctx.settle();
          expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
          await ctx.fingers.tap(picture.center);
          await ctx.settle();
          expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);
          await _tap(ctx, find.widgetWithText(ButtonTile, 'Subtitles'));
          final options = find.byWidgetPredicate((widget) => widget is OptionList);
          expect(tester.getRect(options.first).top, greaterThanOrEqualTo(hinge.bounds.bottom));
          await _shot(ctx, 'stand-$device-$name-tracks');
          await ctx.choose('Danish');
          ctx.playing.position = const Duration(seconds: 5);
          await _shot(ctx, 'stand-$device-$name-subtitles');
          expect(tester.getRect(find.text('Goddag')).bottom, lessThanOrEqualTo(picture.bottom));
          if (!episode) {
            await _choice(ctx, 'Chapters');
            expect(find.byType(ChapterList), findsOneWidget);
            await _shot(ctx, 'stand-$device-chapters');
            await _fold(ctx, _outer);
            await _fold(ctx, size, hinge);
            await ctx.settle();
            expect(find.byType(ChapterList), findsOneWidget);
            await _choice(ctx, 'The harbour');
            expect(ctx.playing.log, contains('seek 600'));
          }
          await ctx.finish();
        },
      );
    }

    testWidgets('the $device shows the other channels and the story of the current programme', (tester) async {
      final server = LiveTvServer(
        tester,
        answers: {
          'POST /Items/c2/PlaybackInfo': {
            'PlaySessionId': 'session2',
            'MediaSources': [
              {
                'Id': 'source2',
                'LiveStreamId': 'tuner2',
                'IsInfiniteStream': true,
                'TranscodingUrl': '/videos/c2/master.m3u8',
                'MediaStreams': [newSubtitle(3, 'Danish')],
              },
            ],
          },
          'GET /Videos/c2/source2/Subtitles/3/0/Stream.js': newSubtitleLines('Sidste omgang'),
        },
      );
      server.changed['2-0'] = {'Name': 'Grand Prix', 'Overview': _story};
      final ctx = server.context..platform.videoFrame = raceFrame;
      await ctx.start(phone: _outer, edges: _edges);
      await ctx.play(newChannel(2));
      await _fold(ctx, size, hinge);
      await show(ctx, 'live', 'Channels', find.byType(ChannelList));
      await _choice(ctx, 'About');
      await _shot(ctx, 'stand-$device-programme');
      expect(find.text(_story), findsOneWidget);
      await _choice(ctx, wide ? 'About' : 'Controls');
      await _tap(ctx, find.widgetWithText(ButtonTile, 'More'));
      await ctx.choose('Subtitles');
      await ctx.choose('Danish');
      ctx.playing.position = const Duration(seconds: 5);
      await _shot(ctx, 'stand-$device-live-subtitles');
      expect(tester.getRect(find.text('Sidste omgang')).bottom, lessThanOrEqualTo(hinge.bounds.top));
      await ctx.finish();
    });

    for (final words in [true, false]) {
      final name = words ? 'lyrics' : 'queue';
      testWidgets('music on the $device shows the cover above and the $name below', (tester) async {
        final extra = {'HasLyrics': words, 'AlbumPrimaryImageTag': 'sunset', 'Name': 'Sailing home'};
        final ctx = TestContext(tester, {
          ...MusicServer(songs: 6).all(),
          'GET /Items/s1': newSong(1, extra: extra),
          if (words)
            'GET /Audio/s1/Lyrics': {
              'Lyrics': [
                for (final (i, line) in [
                  'The sky above the bay',
                  'Turns from gold to blue',
                  'The boats have all come home',
                  'I am coming too',
                ].indexed)
                  {'Text': line, 'Start': Duration(seconds: i * 5).inTicks},
              ],
            },
        });
        await serveCoast(ctx);
        await ctx.start(phone: _outer, edges: _edges);
        final songs = ['Sailing home', 'The ferry', 'The harbour', 'Sea birds', 'The bay', 'High water'];
        await ctx.session.music.playAll([
          for (final (i, title) in songs.indexed) BaseItemDto(newSong(i + 1, extra: {...extra, 'Name': title})),
        ]);
        await ctx.settle();
        await _fold(ctx, size, hinge);
        await ctx.settlePictures();
        await show(ctx, name, words ? 'Lyrics' : 'Queue', words ? find.byType(LyricsPanel) : find.byType(QueuePanel));
        expect(tester.getRect(find.byType(Cover)).bottom, lessThanOrEqualTo(hinge.bounds.top));
        expect(tester.getRect(find.byType(TransportRow)).top, greaterThanOrEqualTo(hinge.bounds.bottom));
        await ctx.finish();
      });
    }

    testWidgets('a photo on the $device has details and slideshow controls under it', (tester) async {
      final ctx = TestContext(tester, {
        ...PhotoServer(folders: 0).answers,
        'GET /Items/p1': {
          ...newPhoto(1),
          'CameraMake': 'Cove',
          'CameraModel': 'S2',
          'Overview': 'The evening ferry',
          'Width': 900,
          'Height': 600,
        },
      });
      await serveCoast(ctx);
      await ctx.start(phone: _outer, edges: _edges);
      await ctx.openPlace('Photos');
      await ctx.settlePictures();
      await _tap(ctx, find.bySemanticsLabel('Photo 1').first);
      await ctx.settlePictures();
      await _fold(ctx, size, hinge);
      await show(ctx, 'photo', 'Details', find.byType(PhotoInfo));
      expect(tester.getRect(find.byType(BackArrow)).top, greaterThanOrEqualTo(hinge.bounds.bottom));
      await _tap(ctx, _tool(AppIcons.next));
      expect(find.text('Photo 2'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('radio on the $device has its station above the fold and other channels below', (tester) async {
      final radio = newChannel(
        2,
        extra: {
          'MediaType': 'Audio',
          'ChannelType': 'Radio',
          'Name': 'Coast Radio',
          'ImageTags': {'Primary': 'coast'},
        },
      );
      final ctx = LiveTvServer(tester, answers: {'GET /Items/c2': radio, 'GET /LiveTv/Channels/c2': radio}).context;
      await serveCoast(ctx);
      await ctx.start(phone: _outer, edges: _edges);
      await ctx.play(radio);
      await _fold(ctx, size, hinge);
      await ctx.settlePictures();
      await show(ctx, 'radio', 'Channels', find.byType(ChannelList));
      expect(tester.getRect(find.byType(ChannelLogo).first).bottom, lessThanOrEqualTo(hinge.bounds.top));
      await ctx.finish();
    });
  }
}
