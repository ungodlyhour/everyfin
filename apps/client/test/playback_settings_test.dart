import 'package:client/platform/platform.dart';
import 'package:client/screens/player/playback_info.dart';
import 'package:client/screens/player/subtitle_view.dart';
import 'package:client/screens/settings/device_formats.dart';
import 'package:core/core.dart';
import 'package:core/device_words.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

const _smallWindow = 'Go on in a small window when you leave the app';
const _screenOff = 'Keep playing with the screen off';
const _levels = 'Pull up or down on a video for brightness and volume';

void main() {
  Future<TestContext> open(
    WidgetTester tester,
    String page, {
    bool canChange = true,
    bool canConvert = true,
    bool hasScreenRates = false,
    void Function(FakePlatform platform)? prepare,
    Map<String, Object?> configuration = const {},
  }) async {
    final ctx = TestContext(tester, {
      'GET /Users/Me': {
        'Id': 'u1',
        'Name': 'Zed',
        'Policy': {'EnableUserPreferenceAccess': canChange, 'EnableVideoPlaybackTranscoding': canConvert},
        'Configuration': {'EnableNextEpisodeAutoPlay': true, ...configuration},
      },
      'GET /DisplayPreferences/usersettings': {
        'Id': 'usersettings',
        'CustomPrefs': {'skipForwardLength': '30000'},
      },
      'POST /DisplayPreferences/usersettings': 204,
      'POST /Users/Configuration': 204,
      'GET /Localization/Cultures': [
        for (final (name, two, three) in [('Afar', 'aa', 'aar'), ('Danish', 'da', 'dan'), ('English', 'en', 'eng')])
          {'DisplayName': name, 'TwoLetterISOLanguageName': two, 'ThreeLetterISOLanguageName': three},
      ],
    });
    ctx.platform.hasScreenRates = hasScreenRates;
    prepare?.call(ctx.platform);
    await ctx.start();
    await ctx.openSettings(page);
    return ctx;
  }

  Map<String, Object?> lastSaved(TestContext ctx, String path) =>
      ctx.server.to(path).where((request) => request.method == 'POST').last.body! as Map<String, Object?>;

  group('playback', () {
    testWidgets('keeps for the person what the server keeps for them', (tester) async {
      final ctx = await open(tester, 'Playback');
      expect(find.text('Quality on mobile data'), findsNothing);
      await ctx.shoot('playback');

      await ctx.choose('Play the next episode by itself');
      expect(lastSaved(ctx, '/Users/Configuration')['EnableNextEpisodeAutoPlay'], isFalse);

      await ctx.choose('Skip forward');
      await ctx.choose('15 seconds');
      final preferences = lastSaved(ctx, '/DisplayPreferences/usersettings');
      expect((preferences['CustomPrefs']! as Map)['skipForwardLength'], '15000');
      expect(ctx.session.profile.skipForwardLength, const Duration(seconds: 15));
      await ctx.finish();
    });

    testWidgets('leaves out what someone may not change, and what the server will not do for them', (tester) async {
      final ctx = await open(tester, 'Playback', canChange: false, canConvert: false);

      for (final row in ['Play the next episode by itself', 'Preferred audio language', 'Quality at home']) {
        expect(find.text(row), findsNothing);
      }
      expect(find.text('Skip back'), findsOneWidget);
      await ctx.choose('Offer the next episode before the end');

      expect(ctx.session.preferences.isNextOffered.value, isFalse);
      await ctx.finish();
    });

    testWidgets('lets the screen follow the film until someone says otherwise, for all on this device', (tester) async {
      final ctx = await open(tester, 'Playback', hasScreenRates: true);
      final isFollowing = ctx.services.preferences.isScreenFollowing;
      expect(isFollowing.value, isTrue);

      await ctx.choose('Match the screen to the film');
      await ctx.shoot('playback-screen-rate');

      expect(isFollowing.value, isFalse);
      expect(ctx.optionOf('Match the screen to the film').isOn, isFalse);
      expect(find.text('Smoother movement, but some screens go black for a moment'), findsOneWidget);
      expect(DevicePreferences(ctx.platform.store).isScreenFollowing.value, isFalse);
      await ctx.finish();
    });

    testWidgets('goes back a little after a long pause until this person says otherwise', (tester) async {
      final ctx = await open(tester, 'Playback');
      final PersonPreferences(:isSteppingBack, :resumeStepBack) = ctx.session.preferences;
      expect(isSteppingBack.value, isTrue);

      await ctx.choose('Go back after a long pause');
      await ctx.shoot('playback-pause');

      expect(isSteppingBack.value, isFalse);
      expect(resumeStepBack.value, 0);
      expect(ctx.optionOf('Go back after a long pause').isOn, isFalse);
      expect(find.text('Up to 10 seconds, to pick up the thread'), findsOneWidget);
      expect(find.text('Go back when you reopen a video'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('says nothing of a screen that has only one rate', (tester) async {
      final ctx = await open(tester, 'Playback');

      await ctx.press([for (var i = 0; i < 20; i++) down]);

      expect(ctx.isHighlighted('Go back when you reopen a video'), isTrue);
      for (final row in ['Match the screen to the film', _smallWindow, _screenOff, _levels]) {
        expect(find.text(row), findsNothing);
      }
      await ctx.finish();
    });

    testWidgets('asks whether a video is still heard with the screen off, where that is up to the app', (tester) async {
      final ctx = await open(tester, 'Playback', prepare: (platform) => platform.whileHidden = WhileHidden.sound);
      final isHeardUnseen = ctx.services.preferences.isHeardUnseen;
      expect(isHeardUnseen.value, isTrue);

      await ctx.choose(_screenOff);

      expect(isHeardUnseen.value, isFalse);
      await ctx.finish();
    });

    testWidgets('asks about mobile data, gestures and the small window where there are any', (tester) async {
      final ctx = await open(
        tester,
        'Playback',
        prepare: (platform) => platform
          ..network = FakeNetwork()
          ..screenCare = FakeScreenCare()
          ..smallWindow = FakeSmallWindow(),
      );
      final DevicePreferences(:quality, :qualityCostly, :isGoingSmall, :hasLevelPulls) = ctx.services.preferences;
      expect(isGoingSmall.value, isTrue);
      expect(find.text('It shows the picture without subtitles.'), findsNothing);
      expect(hasLevelPulls.value, isTrue);

      expect(find.text('Quality on Wi-Fi at home'), findsOneWidget);
      expect(find.text('Quality on Wi-Fi away from home'), findsOneWidget);
      await ctx.choose('Quality on mobile data');
      await ctx.shoot('quality-mobile-data');
      expect(find.text('Up to 3.6 GB an hour'), findsOneWidget);
      expect(find.text('4.5 GB an hour'), findsOneWidget);
      await ctx.choose('Best for this TV');
      await ctx.choose(_smallWindow);
      await ctx.choose(_levels);

      expect(qualityCostly.value, Quality.best);
      expect(quality.value, Quality.best);
      expect(isGoingSmall.value, isFalse);
      expect(hasLevelPulls.value, isFalse);
      await ctx.finish();
    });

    testWidgets('has the quality follow the line wherever someone wants that', (tester) async {
      final ctx = await open(tester, 'Playback');
      expect(find.text('Quality at home'), findsOneWidget);
      final DevicePreferences(:quality, :qualityAway) = ctx.services.preferences;

      await ctx.choose('Quality at home');
      expect(find.textContaining('an hour'), findsNothing);
      await ctx.choose('As fast as the connection allows');
      await ctx.choose('Quality away from home');
      await ctx.choose('Best for this TV');

      expect(quality.value, Quality.automatic);
      expect(qualityAway.value, Quality.best);
      await ctx.finish();
    });

    testWidgets('offers no gesture for a volume that only the keys may change', (tester) async {
      final ctx = await open(
        tester,
        'Playback',
        prepare: (platform) => platform.screenCare = (FakeScreenCare()..volume = null),
      );

      await ctx.press([for (var i = 0; i < 20; i++) down]);

      expect(find.text('Pull up or down on a video for brightness'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('tells what the device plays by itself', (tester) async {
      final ctx = await open(tester, 'Playback');

      await ctx.choose('What this TV can play');
      await ctx.shoot('device-formats');

      expect(find.textContaining("Your TV didn't say what it can play"), findsOneWidget);
      expect(find.text('Up to 3840 × 2160  ·  8 bits'), findsOneWidget);
      const hevc = VideoSupport(
        codec: 'hevc',
        maxBitDepth: 10,
        ranges: [VideoRangeType.sdr, VideoRangeType.hdr10],
        rates: [(above: 0, perSecond: 120), (above: 1920, perSecond: 60)],
      );
      expect(describeVideoSupport(hevc), 'Up to 3840 × 2160  ·  60 fps  ·  10 bits  ·  HDR');
      for (final (layers, words) in [
        (FilmLayers.both, 'Dolby Vision, with both layers'),
        (FilmLayers.rewritten, 'Dolby Vision, rewritten by Everyfin from two layers to one'),
        (FilmLayers.first, 'HDR10, from the first of two layers of Dolby Vision'),
      ]) {
        expect(describeLayers(layers), words);
      }
      for (final (shown, words) in const [
        ((range: VideoRangeType.hdr10, isConverted: false), 'HDR10'),
        ((range: VideoRangeType.dovi, isConverted: false), 'Dolby Vision'),
        ((range: VideoRangeType.sdr, isConverted: false), 'SDR'),
        ((range: VideoRangeType.sdr, isConverted: true), "SDR  ·  This TV doesn't show HDR"),
      ]) {
        expect(describePlayback(const PlaybackState(), null, shown), [('On screen', words)]);
      }
      for (final (decoder, words) in const [
        (PictureDecoder.graphicsChip, 'The graphics chip'),
        (PictureDecoder.processor, 'The processor'),
      ]) {
        final work = (decoder: decoder, name: null, dropped: null, screenRate: null, tries: 1, layers: null);
        expect(describePlayback(const PlaybackState(), null, null, work: work), [('Decoded by', words)]);
      }
      expect(
        describePlayback(
          const PlaybackState(),
          null,
          (range: VideoRangeType.sdr, isConverted: false),
          work: (decoder: null, name: null, dropped: 2, screenRate: null, tries: null, layers: null),
        ),
        [('On screen', 'SDR  ·  2\u00a0dropped')],
        reason: 'a browser does not say what decodes',
      );
      const work = (
        decoder: PictureDecoder.graphicsChip,
        name: 'c2.maker.hevc.decoder',
        dropped: 3,
        screenRate: 23.976024,
        tries: 2,
        layers: null,
      );
      expect(
        describePlayback(const PlaybackState(), null, (range: VideoRangeType.hdr10, isConverted: false), work: work),
        [
          ('On screen', 'HDR10  ·  23.976\u00a0Hz'),
          ('Decoded by', 'The graphics chip  ·  3\u00a0dropped  ·  c2.maker.hevc.decoder  ·  picture on try 2'),
        ],
      );
      for (final (sound, words) in const [
        ((codec: 'aac', channels: 2, sampleRate: 48000), 'AAC  ·  Stereo  ·  48\u00a0kHz'),
        ((codec: 'eac3', channels: 6, sampleRate: 44100), 'EAC3  ·  6\u00a0channels  ·  44.1\u00a0kHz'),
        ((codec: null, channels: 1, sampleRate: null), 'Mono'),
      ]) {
        expect(describePlayback(const PlaybackState(), null, null, sound: sound), [('You hear', words)]);
      }
      for (final (channels, seen, words) in const [
        (6, {'Channels': 6, 'ChannelLayout': '5.1'}, '5.1'),
        (3, {'Channels': 3, 'ChannelLayout': '3.0'}, '3.0'),
        (6, {'Channels': 6}, '6\u00a0channels'),
        (6, {'Channels': 8, 'ChannelLayout': '7.1'}, '6\u00a0channels'),
        (2, {'Channels': 6, 'ChannelLayout': '5.1'}, 'Stereo'),
      ]) {
        final file = MediaSourceInfo({
          'MediaStreams': [
            {'Type': 'Audio', 'Index': 1, ...seen},
          ],
        });
        final heard = (codec: null, channels: channels, sampleRate: null);
        expect(describePlayback(PlaybackState(source: file, audioIndex: 1), null, null, sound: heard).last, (
          'You hear',
          words,
        ), reason: 'the server has seen $seen');
      }
      const sound = (codec: 'aac', channels: 2, sampleRate: 48000);
      expect(
        describePlayback(const PlaybackState(), const TranscodingInfo({'AudioCodec': 'eac3'}), null, sound: sound).last,
        ('Sent as', 'AAC'),
        reason: 'the server goes by what it once saw',
      );
      expect(
        describePlayback(const PlaybackState(), null, null, sound: sound, hasSoundOutput: false).map((row) => row.$1),
        ['Audio'],
      );
      final [(label, words)] = describePlayback(const PlaybackState(), null, null, hasSoundOutput: false);
      expect(label, 'Audio');
      expect(words, startsWith('No speakers or headphones found'));
      for (final (isPictureKept, words) in const [
        (null, 'The original file'),
        (true, 'Repackaged by your server'),
        (false, 'Picture converted by your server'),
      ]) {
        final copy = isPictureKept == null ? null : TitleCopy(recipe: '', size: 1, isPictureKept: isPictureKept);
        final state = PlaybackState(method: PlayMethod.directPlay, copy: copy);
        expect(describePlayback(state, null, null), [('Playing', words)]);
      }
      await ctx.finish();
    });

    testWidgets('says for each part of a video whether to skip it', (tester) async {
      final ctx = await open(tester, 'Playback');

      await ctx.choose('Intros, credits and adverts');
      await ctx.shoot('skipping');
      await ctx.choose('Intros');
      await ctx.choose('Skip');

      expect(ctx.session.preferences.segmentAction(MediaSegmentType.intro).value, SegmentAction.skip);
      expect(ctx.session.preferences.segmentAction(MediaSegmentType.outro).value, SegmentAction.ask);
      await ctx.finish();
    });

    testWidgets('limits what the server converts to', (tester) async {
      final ctx = await open(tester, 'Playback');

      await ctx.choose('Converting videos');
      await ctx.shoot('converting');
      await ctx.choose('Largest picture');
      await ctx.choose('1080p');
      await ctx.choose('Convert sound with more channels too');

      expect(ctx.services.preferences.maxConvertedWidth.value, 1920);
      expect(ctx.services.preferences.areChannelsForAll.value, isTrue);
      await ctx.finish();
    });
  });

  group('other languages', () {
    testWidgets('are asked for once there is a first one, and follow the person', (tester) async {
      final ctx = await open(tester, 'Playback');
      expect(find.text('Other audio languages'), findsNothing);

      await ctx.choose('Preferred audio language');
      await ctx.choose('Danish');
      await ctx.choose('Other audio languages');
      expect(find.textContaining('For videos without audio in Danish'), findsOneWidget);
      await ctx.choose('Second language');
      await ctx.choose('English');
      await ctx.choose('Fourth language');
      await ctx.choose('Afar');
      await ctx.shoot('other_languages');
      await ctx.back();

      expect(find.text('English, Afar'), findsOneWidget);
      expect(ctx.session.preferences.otherAudioLanguages.map((other) => other.value), ['eng', null, 'aar']);
      expect(FollowingSettings.followed, containsAll(['audio_language_2', 'subtitle_language_4']));
      await ctx.finish();
    });

    testWidgets('make no sense for the language a film was made in', (tester) async {
      final ctx = await open(tester, 'Playback', configuration: {'AudioLanguagePreference': originalLanguage});

      expect(find.text('Other audio languages'), findsNothing);
      await ctx.finish();
    });

    testWidgets('are there for subtitles too, also for someone who may not change the first', (tester) async {
      final ctx = await open(
        tester,
        'Subtitles',
        canChange: false,
        configuration: {'SubtitleLanguagePreference': 'dan'},
      );

      await ctx.choose('Other subtitle languages');
      await ctx.choose('Second language');
      await ctx.choose('English');

      expect(ctx.session.preferences.otherSubtitleLanguages.first.value, 'eng');
      await ctx.finish();
    });
  });

  group('subtitles', () {
    testWidgets('show at once what they will look like', (tester) async {
      final ctx = await open(tester, 'Subtitles');
      TextStyle style() => tester
          .widgetList<Text>(find.descendant(of: find.byType(SubtitleView), matching: find.byType(Text)))
          .single
          .style!;
      final before = style();

      await ctx.choose('Size');
      await ctx.choose('200 %');
      await ctx.choose('Colour');
      await ctx.choose('Yellow');
      await ctx.shoot('subtitles');

      expect(style().fontSize, before.fontSize! * 2);
      expect(style().color, subtitleColors[SubtitleColor.yellow]);
      await ctx.finish();
    });

    testWidgets('offer the likely languages first', (tester) async {
      final ctx = await open(tester, 'Subtitles', configuration: {'AudioLanguagePreference': 'dan'});

      await ctx.choose('Preferred subtitle language');
      await ctx.shoot('language');
      await ctx.press([down, select]);

      expect(lastSaved(ctx, '/Users/Configuration')['SubtitleLanguagePreference'], 'dan');
      expect(find.text('Danish'), findsOneWidget);
      await ctx.finish();
    });
  });
}
