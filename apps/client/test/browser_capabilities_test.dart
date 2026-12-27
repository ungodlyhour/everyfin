import 'dart:convert';
import 'dart:io';

import 'package:client/platform/web/browser_capabilities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

/// What browsers without a window said on Linux on 27 December 2026, asked as `BrowserAbilities` does.
final _recorded = (jsonDecode(File('test/browsers.json').readAsStringSync()) as Map<String, Object?>)
    .cast<String, Map<String, Object?>>();

BrowserAnswers _answersOf(String browser, {bool hasHdrScreen = false}) {
  Set<String> read(String key) => {...(_recorded[browser]![key]! as List<Object?>).cast<String>()};

  final videos = read('videos');
  return (
    videos: {
      for (final asked in videoQuestions)
        if (videos.contains('${asked.type} ${asked.height}p${asked.rate}${asked.isHdr ? ' hdr' : ''}')) asked,
    },
    types: read('types'),
    pieces: read('pieces'),
    hasHdrScreen: hasHdrScreen,
  );
}

void main() {
  for (final (browser, video, isHdrShown, sounds, inPieces) in [
    (
      'Chromium',
      {'h264': 10, 'av1': 10, 'vp9': 10, 'vp8': 8},
      {'h264'},
      ['aac', 'mp3', 'opus', 'flac', 'vorbis', 'pcm_s16le'],
      (['h264', 'av1', 'vp9'], ['aac', 'opus', 'flac']),
    ),
    (
      'Firefox',
      {'h264': 8, 'hevc': 10, 'av1': 10, 'vp9': 10, 'vp8': 8},
      {'hevc', 'av1'},
      ['aac', 'mp3', 'opus', 'flac', 'vorbis', 'pcm_s16le'],
      (['h264', 'hevc', 'av1', 'vp9'], ['aac', 'opus', 'flac']),
    ),
    (
      'WebKit',
      {'h264': 10, 'hevc': 10, 'av1': 10, 'vp9': 10, 'vp8': 8},
      <String>{},
      ['aac', 'mp3', 'ac3', 'eac3', 'opus', 'flac', 'vorbis', 'pcm_s16le'],
      (['h264', 'hevc', 'av1', 'vp9'], ['aac', 'ac3', 'eac3', 'opus', 'flac']),
    ),
  ]) {
    test('$browser plays what it says, and nothing else', () {
      final sut = readBrowser(_answersOf(browser));

      expect({for (final support in sut.video) support.codec: support.maxBitDepth}, video);
      expect({
        for (final support in sut.video)
          if (support.ranges.contains(VideoRangeType.hdr10)) support.codec,
      }, isHdrShown);
      expect(sut.audioCodecs, sounds);
      expect(sut.segmentVideoCodecs, inPieces.$1);
      expect(sut.segmentAudioCodecs, inPieces.$2);
      expect(sut.containers, containsAll(['mp4', 'webm', 'mkv']));
      expect(sut.isReported, isTrue);
    });
  }

  test('a size is the largest that plays, with its level', () {
    final h264 = readBrowser(_answersOf('Chromium')).video.first;

    expect((h264.maxWidth, h264.maxHeight, h264.maxLevel), (3840, 2160, 52));
  });

  test('names of HEVC that a browser refuses are left to the server', () {
    final answers = _answersOf('WebKit');
    Set<String> refused(BrowserAnswers answers) => {
      for (final support in readBrowser(answers).video) ...support.refusedTags,
    };

    expect(refused(answers), isEmpty);
    expect(
      refused((
        videos: answers.videos,
        types: {...answers.types}..removeWhere((type) => type.contains('hev1')),
        pieces: answers.pieces,
        hasHdrScreen: false,
      )),
      {'hev1'},
    );
  });

  test('only a screen with HDR counts as one', () {
    expect(readBrowser(_answersOf('Firefox')).hdr, isEmpty);
    expect(readBrowser(_answersOf('Firefox', hasHdrScreen: true)).hdr, contains(VideoRangeType.hdr10));
  });

  test('a browser that plays nothing says so', () {
    final sut = readBrowser((videos: const {}, types: const {}, pieces: const {}, hasHdrScreen: false));

    expect([...sut.video, ...sut.audioCodecs, ...sut.containers], isEmpty);
  });
}
