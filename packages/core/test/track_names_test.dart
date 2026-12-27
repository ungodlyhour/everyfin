import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

MediaStream _newSound(Map<String, Object?> facts, {int index = 1}) =>
    MediaStream({'Type': 'Audio', 'Index': index, 'Codec': 'ac3', 'ChannelLayout': '5.1', 'Channels': 6, ...facts});

MediaStream _newSubtitle(Map<String, Object?> facts, {int index = 1}) =>
    MediaStream({'Type': 'Subtitle', 'Index': index, 'Codec': 'subrip', ...facts});

const _english = {'Language': 'eng', 'LocalizedLanguage': 'English'};
const _german = {'Language': 'ger', 'LocalizedLanguage': 'German'};

/// All that is said of a track, in short.
String _say(TrackName name) => [
  if (name.isLanguageMissing) '?',
  ?name.language,
  ?name.layout,
  ?name.title,
  if (name.isForced) 'forced',
  if (name.isForHardOfHearing) 'hard of hearing',
  if (name.number case final int number) '#$number',
].join(', ');

String _sayOne(MediaStream track) => _say(nameTracks([track]).values.single);

void main() {
  test('compareTracks puts what is in the file first, then forced and default ones', () {
    final tracks = [
      _newSubtitle(const {'IsExternal': true, 'IsDefault': true}, index: 0),
      _newSubtitle(const {}, index: 2),
      _newSubtitle(const {'IsDefault': true}, index: 3),
      _newSubtitle(const {'IsForced': true}, index: 4),
      _newSubtitle(const {}, index: 5),
    ]..sort(compareTracks);

    expect(tracks.map((track) => track.index), [4, 3, 2, 5, 0]);
  });

  group('nameTracks', () {
    test('numbers those with the same speakers, whether they are named or counted', () {
      const counted = {..._english, 'ChannelLayout': null};
      for (final (layout, channels) in [('mono', 1), ('stereo', 2)]) {
        final names = nameTracks([
          _newSound({..._english, 'ChannelLayout': layout, 'Channels': channels}),
          _newSound({...counted, 'Channels': channels}, index: 2),
        ]);
        expect(names.values.map(_say), ['English, $layout, #1', 'English, $layout, #2']);
      }
    });

    for (final (track, name) in [
      (_newSubtitle(_english), 'English'),
      (_newSubtitle({..._english, 'IsForced': true, 'IsDefault': true, 'IsExternal': true}), 'English, forced'),
      (_newSubtitle({..._english, 'IsHearingImpaired': true}), 'English, hard of hearing'),
      (_newSubtitle(const {}), '?'),
      (_newSubtitle(const {'Language': 'und', 'LocalizedLanguage': 'Undetermined'}), '?'),
      (_newSubtitle(const {'Title': 'Signs and songs'}), 'Signs and songs'),
      (_newSound(_english), 'English, 5.1'),
      (_newSound(const {}), '5.1'),
      (_newSound({..._english, 'Title': "Director's commentary"}), "English, 5.1, Director's commentary"),
    ]) {
      test('says $name', () => expect(_sayOne(track), name));
    }

    for (final (title, name) in [
      ('English', 'English'),
      ('ENG', 'English'),
      ('English (SDH)', 'English, hard of hearing'),
      ('SDH', 'English, hard of hearing'),
      ('English [Forced]', 'English, forced'),
      ('English subtitles (SRT)', 'English'),
      ('Track 2', 'English'),
      ('For the hard of hearing', 'English, hard of hearing'),
      ('2nd version', 'English, 2nd version'),
      ('English Commentary', 'English Commentary'),
      ('字幕（SDH）', 'English, 字幕（SDH）'),
      ('Forced (signs only)', 'English, Forced (signs only)'),
      ('  ', 'English'),
    ]) {
      test(
        'makes of the title "$title" $name',
        () => expect(_sayOne(_newSubtitle({..._english, 'Title': title})), name),
      );
    }

    for (final title in [
      'DTS-HD MA 5.1',
      'Dolby Atmos',
      'AC-3 5.1 @ 640 kbps',
      '5.1ch 24bit',
      'E-AC-3',
      'Surround',
      'DD+ 5.1',
      'Stereo',
    ]) {
      test('leaves out the title "$title"', () {
        expect(_sayOne(_newSound({..._english, 'Title': title})), 'English, 5.1');
      });
    }

    for (final (language, title) in [('ger', 'Deutsch'), ('jpn', '日本語'), ('ara', 'العربية')]) {
      test('leaves out $title, which is the language itself', () {
        final track = _newSubtitle({'Language': language, 'LocalizedLanguage': 'The language', 'Title': title});
        expect(_sayOne(track), 'The language');
      });
    }

    test('counts those that would be called the same, in the order they are listed in', () {
      final names = nameTracks([
        _newSubtitle(_english, index: 5),
        _newSubtitle(_german, index: 4),
        _newSubtitle(_english, index: 3),
        _newSubtitle({..._english, 'IsForced': true}, index: 2),
        // Files beside the video come first in the count of the server.
        _newSubtitle({..._english, 'IsExternal': true}, index: 0),
      ]);

      expect(names.map((index, name) => MapEntry(index, _say(name))), {
        2: 'English, forced',
        3: 'English, #1',
        4: 'German',
        5: 'English, #2',
        0: 'English, #3',
      });
    });

    // The language of the first stands in a field of its own, and in the title of the second.
    for (final (what, first, second, names) in [
      (
        'a language',
        const {'Language': 'ger', 'DisplayTitle': 'German - SUBRIP'},
        const {'Language': 'ger', 'Title': 'German', 'DisplayTitle': 'German - SUBRIP - External'},
        ['German, #1', 'German, #2'],
      ),
      (
        'a language and a title',
        const {..._english, 'Title': 'Commentary'},
        const {..._english, 'Title': 'English, commentary'},
        ['English, Commentary, #1', 'English, commentary, #2'],
      ),
      ('a title in small letters', const {'Title': 'Signs'}, const {'Title': 'signs'}, ['Signs, #1', 'signs, #2']),
    ]) {
      test('counts two that say $what in different ways', () {
        final tracks = [_newSubtitle(first), _newSubtitle(second, index: 2)];
        expect(nameTracks(tracks).values.map(_say), names);
      });
    }

    test('tells sounds apart by where they come from', () {
      final names = nameTracks([
        _newSound(_english),
        _newSound({..._english, 'ChannelLayout': 'stereo', 'Channels': 2}, index: 2),
        _newSound(const {}, index: 3),
      ]);

      expect(names.values.map(_say), ['English, 5.1', 'English, stereo', '?, 5.1']);
    });

    // As Jellyfin 10.11 has it.
    for (final (track, name) in [
      (_newSubtitle(const {'Language': 'eng', 'DisplayTitle': 'English - SUBRIP - External'}), 'English'),
      (_newSubtitle(const {'Language': 'spa', 'DisplayTitle': 'Spanish; Castilian - SUBRIP'}), 'Spanish'),
      (
        _newSubtitle(const {'Language': 'ger', 'Title': 'Deutsch', 'DisplayTitle': 'Deutsch - German - SUBRIP'}),
        'German',
      ),
      (
        _newSubtitle(const {'Language': 'eng', 'Title': 'English SDH', 'DisplayTitle': 'English SDH - SUBRIP'}),
        'English, hard of hearing',
      ),
      (
        _newSubtitle(const {'Language': 'ger', 'Title': 'German', 'DisplayTitle': 'German - SUBRIP - External'}),
        'German',
      ),
      (
        _newSound(const {'Language': 'eng', 'Title': 'English', 'DisplayTitle': 'English - Dolby Digital - 5.1'}),
        'English, 5.1',
      ),
      (
        _newSound(const {'Language': 'fre', 'Title': 'Commentary', 'DisplayTitle': 'Commentary - French - DTS - 5.1'}),
        'French, 5.1, Commentary',
      ),
      (_newSound(const {'Language': 'fre'}), 'Français, 5.1'),
      (_newSound(const {'Language': 'xyz'}), 'xyz, 5.1'),
    ]) {
      test('finds $name in "${track.displayTitle}" where the server does not name the language', () {
        expect(_sayOne(track), name);
      });
    }
  });
}
