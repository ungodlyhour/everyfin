import 'package:client/i18n.dart';
import 'package:client/screens/track_options.dart';
import 'package:client/track_words.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

Map<String, Object?> _newTrack(int index, String type, [Map<String, Object?> facts = const {}]) => {
  'Type': type,
  'Index': index,
  'Codec': type == 'Audio' ? 'aac' : 'subrip',
  'Language': 'eng',
  'LocalizedLanguage': 'English',
  'IsTextSubtitleStream': type == 'Subtitle',
  ...facts,
};

Map<String, Object?> _newFilmWith(List<Map<String, Object?>> tracks) => newFilm(
  1,
  extra: {
    'MediaSources': [
      {
        'Id': 'm1',
        'Container': 'mkv',
        'SupportsDirectPlay': true,
        'DefaultAudioStreamIndex': 1,
        'MediaStreams': [
          {'Type': 'Video', 'Index': 0, 'Codec': 'h264'},
          ...tracks,
        ],
      },
    ],
  },
);

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    return loadStrings(ReadingPreferences(MemoryStore(), 'zed'));
  });

  group('describeTrack', () {
    for (final (name, words) in [
      (const TrackName(language: 'English'), 'English'),
      (const TrackName(language: 'English', layout: '5.1', channels: 6), 'English, 5.1'),
      (const TrackName(language: 'English', layout: 'stereo', channels: 2), 'English, stereo'),
      (const TrackName(language: 'English', layout: 'mono', channels: 1), 'English, mono'),
      (const TrackName(language: 'English', channels: 6), 'English, 6 channels'),
      (const TrackName(language: 'English', title: 'Commentary', layout: '5.1'), 'English, Commentary, 5.1'),
      (const TrackName(language: 'English', isForced: true), 'English, forced'),
      (const TrackName(language: 'English', isForHardOfHearing: true), 'English, for the hard of hearing'),
      (const TrackName(language: 'English', number: 1), 'English'),
      (const TrackName(language: 'English', number: 2), 'English (2)'),
      (const TrackName(layout: 'stereo'), 'Stereo'),
      (const TrackName(layout: '5.1', isLanguageMissing: true), 'Unknown language, 5.1'),
      (const TrackName(), 'Unknown language'),
      (const TrackName(language: 'Arabic', title: 'ترجمة'), 'Arabic, ترجمة'),
    ]) {
      test('says $words', () => expect(describeTrack(name), words));
    }
  });

  group('describeMaking', () {
    for (final (facts, words) in [
      (const {'Codec': 'subrip'}, ['SRT']),
      (const {'Codec': 'PGSSUB', 'IsExternal': true}, ['PGS', 'In a file of its own']),
      (const {'Codec': 'aac', 'Profile': 'LC'}, ['AAC']),
      (const {'Codec': 'truehd', 'Profile': 'Dolby TrueHD + Dolby Atmos'}, ['Dolby TrueHD + Dolby Atmos']),
      (const <String, Object?>{}, <String>[]),
    ]) {
      test('says $words', () => expect(describeMaking(MediaStream(facts)), words));
    }
  });

  test('describeTrackAt knows one track among all of its kind', () {
    final tracks = [
      for (final index in [2, 3]) MediaStream(_newTrack(index, 'Subtitle')),
    ];

    expect(describeTrackAt(3, tracks), 'English (2)');
    expect(describeTrackAt(4, tracks), isNull);
    expect(describeTrackAt(null, tracks), isNull);
  });

  testWidgets('two that say the same in different ways are told apart by how they are made', (tester) async {
    final ctx = await TestContext.onPageOf(tester, _newFilmWith([_newTrack(1, 'Audio')]), const {});
    // As Jellyfin 10.11 has them.
    final tracks = [
      for (final (index, facts) in const [
        {'DisplayTitle': 'German - SUBRIP'},
        {'Title': 'German', 'DisplayTitle': 'German - SUBRIP - External', 'IsExternal': true},
      ].indexed)
        MediaStream(_newTrack(index + 2, 'Subtitle', {'Language': 'ger', 'LocalizedLanguage': null, ...facts})),
    ];

    final options = trackOptions(ctx.session, tracks, selected: null, isElsewhere: true);

    expect(options.map((option) => (option.label, option.detail)), [
      ('German', 'SRT'),
      ('German (2)', 'SRT · In a file of its own'),
    ]);
    await ctx.finish();
  });

  testWidgets('a track keeps its name where only some of the file can be chosen', (tester) async {
    final ctx = await TestContext.onPageOf(tester, _newFilmWith([_newTrack(1, 'Audio')]), const {});
    final tracks = [
      for (final index in [2, 3]) MediaStream(_newTrack(index, 'Subtitle')),
    ];

    final options = trackOptions(ctx.session, [tracks.last], among: tracks, selected: null, isElsewhere: true);

    expect(options.map((option) => (option.label, option.detail)), [('English (2)', 'SRT')]);
    await ctx.finish();
  });

  testWidgets('how a track is made stands beside it only where nothing else tells it from another', (tester) async {
    final film = _newFilmWith([
      _newTrack(1, 'Audio', {'ChannelLayout': '5.1', 'Channels': 6}),
      _newTrack(2, 'Subtitle', {'IsExternal': true}),
      _newTrack(3, 'Subtitle', {'IsForced': true}),
      _newTrack(4, 'Subtitle', {'Codec': 'ass'}),
    ]);
    final ctx = await TestContext.onPageOf(tester, film, {
      'POST /Items/m1/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': film['MediaSources']},
    });
    await ctx.press([down, select]);

    expect(ctx.choices, ['Off', 'English, forced', 'English', 'English (2)']);
    expect(find.text('ASS'), findsOneWidget);
    expect(find.text('SRT · In a file of its own'), findsOneWidget);
    expect(find.text('SRT'), findsNothing);
    await ctx.finish();
  });
}
