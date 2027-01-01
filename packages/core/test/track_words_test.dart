import 'package:core/track_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

MediaStream _newSubtitle(int index, String language, {String codec = 'subrip'}) => MediaStream({
  'Type': 'Subtitle',
  'Index': index,
  'Codec': codec,
  'Language': language,
  'LocalizedLanguage': {'eng': 'English', 'ger': 'German'}[language],
});

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {'info_picture_converted': 'Converted'};
  });

  test('listTracks begins with a language somebody knows, and tells two of one name apart', () {
    final tracks = [_newSubtitle(1, 'eng'), _newSubtitle(2, 'eng', codec: 'ass'), _newSubtitle(3, 'ger')];

    final lines = listTracks(tracks, languages: ['ger']);

    expect(lines.map((line) => line.index), [3, 1, 2]);
    expect(lines.first, (index: 3, label: 'German', detail: null));
    expect(lines.skip(1).map((line) => line.detail), ['SRT', 'ASS']);
  });

  test('listTracks says what the server has to convert only where somebody knows that', () {
    final tracks = [_newSubtitle(1, 'eng')];

    expect(listTracks(tracks, languages: const []).single.detail, isNull);
    expect(listTracks(tracks, languages: const [], isConverted: (_) => true).single.detail, 'Converted');
  });
}
