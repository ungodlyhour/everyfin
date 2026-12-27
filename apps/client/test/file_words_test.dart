import 'package:client/file_words.dart';
import 'package:client/i18n.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

const _picture = <String, Object?>{'Type': 'Video', 'Index': 0, 'Codec': 'h264', 'Width': 1920, 'Height': 1080};
const _sound = <String, Object?>{'Type': 'Audio', 'Index': 1, 'Codec': 'aac', 'Channels': 2, 'ChannelLayout': 'stereo'};

Map<String, Object?> _newSubtitles(int index, [String? language]) => {
  'Type': 'Subtitle',
  'Index': index,
  'Codec': 'subrip',
  'Language': language == null ? null : 'eng',
  'LocalizedLanguage': language,
};

List<String> _describe(
  List<Map<String, Object?>> streams, {
  Map<String, Object?> file = const {'Container': 'mkv', 'Bitrate': 8200000},
  bool is3D = false,
}) {
  final source = MediaSourceInfo({...file, 'MediaStreams': streams});
  return [for (final badge in describeFile(source, sound: source.audioStreams.firstOrNull, is3D: is3D)) badge.text];
}

MediaStream _newSong([Map<String, Object?> facts = const {}]) => MediaStream({
  'Type': 'Audio',
  'Codec': 'flac',
  'Channels': 2,
  'ChannelLayout': 'stereo',
  'BitDepth': 24,
  'SampleRate': 96000,
  'BitRate': 2900000,
  ...facts,
});

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    return loadStrings(ReadingPreferences(MemoryStore(), 'zed'));
  });

  group('describeFile', () {
    for (final (name, streams, expected) in [
      (
        'all there is to say, in its order',
        [
          {..._picture, 'Codec': 'hevc', 'Width': 3840, 'Height': 1600, 'VideoRangeType': 'HDR10Plus'},
          {..._sound, 'Codec': 'eac3', 'AudioSpatialFormat': 'DolbyAtmos', 'Channels': 6, 'ChannelLayout': '5.1'},
          for (var i = 2; i < 45; i++) _newSubtitles(i),
        ],
        ['4K', 'HEVC', 'HDR10+', 'Dolby Atmos 5.1', '43 subtitles', 'MKV · 8.2 Mbps'],
      ),
      ('an ordinary film', [_picture, _sound], ['1080p', 'H.264', 'AAC Stereo', 'MKV · 8.2 Mbps']),
      (
        'the language of the only subtitles',
        [_picture, _newSubtitles(1, 'English')],
        ['1080p', 'H.264', 'English subtitles', 'MKV · 8.2 Mbps'],
      ),
      (
        'the language of subtitles whose title has it as well',
        [
          _picture,
          {..._newSubtitles(1, 'English'), 'Title': 'English Commentary'},
        ],
        ['1080p', 'H.264', 'English subtitles', 'MKV · 8.2 Mbps'],
      ),
      (
        'only the number of them when nobody knows the language',
        [_picture, _newSubtitles(1)],
        ['1080p', 'H.264', '1 subtitle', 'MKV · 8.2 Mbps'],
      ),
      (
        'nothing of a picture that nobody has looked at',
        [
          {'Type': 'Video', 'Index': 0},
        ],
        ['MKV · 8.2 Mbps'],
      ),
      ('only the file when nothing is known of what is in it', <Map<String, Object?>>[], ['MKV · 8.2 Mbps']),
      (
        'an audiobook as a song',
        [
          {..._sound, 'SampleRate': 44100, 'BitRate': 64000},
        ],
        ['AAC', '44.1 kHz', '64 kbps'],
      ),
    ]) {
      test('says $name', () => expect(_describe(streams), expected));
    }

    for (final (file, expected) in [
      (const <String, Object?>{}, <String>[]),
      (const {'Container': '', 'Bitrate': 0}, <String>[]),
      (const {'Container': 'ts'}, ['TS']),
      (const {'Container': 'webm', 'Bitrate': 900000}, ['WebM · 900 kbps']),
      (const {'Bitrate': 25900000}, ['25.9 Mbps']),
    ]) {
      test('says $expected for $file', () => expect(_describe(const [], file: file), expected));
    }

    test('ends with 3D', () => expect(_describe(const [_picture], is3D: true).last, '3D'));

    for (final (name, facts, expected, isSpecial) in const <(String, Map<String, Object?>, String?, bool)>[
      (
        'Atmos',
        {'Codec': 'truehd', 'AudioSpatialFormat': 'DolbyAtmos', 'ChannelLayout': '7.1'},
        'Dolby Atmos 7.1',
        true,
      ),
      ('DTS:X', {'Codec': 'dts', 'AudioSpatialFormat': 'DTSX', 'ChannelLayout': '7.1'}, 'DTS:X 7.1', true),
      (
        'no Atmos by its title alone',
        {'Codec': 'truehd', 'AudioSpatialFormat': 'None', 'Title': 'Dolby Atmos', 'ChannelLayout': '7.1'},
        'TrueHD 7.1',
        true,
      ),
      ('Dolby Digital', {'Codec': 'ac3', 'ChannelLayout': '5.1'}, 'Dolby Digital 5.1', true),
      ('Dolby Digital+', {'Codec': 'eac3', 'ChannelLayout': '5.1'}, 'Dolby Digital+ 5.1', true),
      ('DTS', {'Codec': 'dts', 'Profile': 'DTS', 'ChannelLayout': '5.1'}, 'DTS 5.1', true),
      ('the better DTS', {'Codec': 'dts', 'Profile': 'DTS-HD MA', 'ChannelLayout': '5.1'}, 'DTS-HD MA 5.1', true),
      ('PCM', {'Codec': 'pcm_s24le', 'ChannelLayout': 'mono'}, 'PCM Mono', false),
      ('channels without a layout', {'Codec': 'aac', 'ChannelLayout': null, 'Channels': 6}, 'AAC 6 channels', false),
      ('channels of an empty layout', {'Codec': 'aac', 'ChannelLayout': ''}, 'AAC Stereo', false),
      ('no channels', {'Codec': 'opus', 'ChannelLayout': null, 'Channels': null}, 'Opus', false),
      ('no codec', {'Codec': null}, null, false),
    ]) {
      test('says of the sound $name', () {
        final source = MediaSourceInfo({
          'MediaStreams': [
            _picture,
            {..._sound, ...facts},
          ],
        });

        final badges = describeFile(source, sound: source.audioStreams.single);

        final sound = badges.where((badge) => badge.kind == BadgeKind.sound).firstOrNull;
        expect((sound?.text, sound?.isSpecial ?? false), (expected, isSpecial));
      });
    }

    test('has a colour for HDR, and none for the rest of the picture', () {
      final source = MediaSourceInfo({
        'MediaStreams': [
          {..._picture, 'VideoRangeType': 'HLG'},
        ],
      });

      expect(
        [
          for (final badge in describeFile(source))
            if (badge.isSpecial) badge.text,
        ],
        ['HLG'],
      );
    });
  });

  group('describeSongs', () {
    for (final (name, songs, expected) in [
      ('how a song was recorded', [_newSong()], ['FLAC', '24-bit / 96 kHz', '2.9 Mbps']),
      ('what all have in common', [_newSong(), _newSong()], ['FLAC', '24-bit / 96 kHz', '2.9 Mbps']),
      (
        'nothing of the bitrate where each has its own',
        [
          _newSong(),
          _newSong(const {'BitRate': 3100000}),
        ],
        ['FLAC', '24-bit / 96 kHz'],
      ),
      (
        'nothing of bitrates that are only alike when rounded',
        [
          _newSong(const {'BitRate': 2860000}),
          _newSong(const {'BitRate': 2940000}),
        ],
        ['FLAC', '24-bit / 96 kHz'],
      ),
      (
        'the bitrate of songs that are a few bits apart',
        [
          _newSong(const {'Codec': 'aac', 'BitDepth': null, 'SampleRate': 44100, 'BitRate': 192533}),
          _newSong(const {'Codec': 'aac', 'BitDepth': null, 'SampleRate': 44100, 'BitRate': 192238}),
        ],
        ['AAC', '44.1 kHz', '192 kbps'],
      ),
      (
        'only the part of the recording that they share',
        [
          _newSong(),
          _newSong(const {'BitDepth': 16, 'BitRate': 900000}),
        ],
        ['FLAC', '96 kHz'],
      ),
      (
        'no kind where there are two',
        [
          _newSong(),
          _newSong(const {'Codec': 'mp3', 'BitDepth': 0, 'SampleRate': 44100, 'BitRate': 320000}),
        ],
        <String>[],
      ),
      ('nothing when nothing is known of one', [_newSong(), null], <String>[]),
      ('nothing without songs', <MediaStream?>[], <String>[]),
      (
        'more channels than two',
        [
          _newSong(const {
            'Channels': 6,
            'ChannelLayout': '5.1',
            'BitDepth': null,
            'SampleRate': null,
            'BitRate': null,
          }),
        ],
        ['FLAC 5.1'],
      ),
      (
        'Atmos',
        [
          _newSong(const {
            'Codec': 'eac3',
            'AudioSpatialFormat': 'DolbyAtmos',
            'Channels': 6,
            'ChannelLayout': '5.1',
            'BitDepth': null,
            'SampleRate': 48000,
            'BitRate': 768000,
          }),
        ],
        ['Dolby Atmos 5.1', '48 kHz', '768 kbps'],
      ),
    ]) {
      test('says $name', () => expect([for (final badge in describeSongs(songs)) badge.text], expected));
    }
  });
}
