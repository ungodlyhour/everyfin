import 'package:core/core.dart';
import 'package:core/playing_words.dart';
import 'package:core/quality_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'decimal_separator': ',',
      'subtitles_earlier': 'Earlier by {seconds}',
      'subtitles_later': 'Later by {seconds}',
      'subtitles_as_written': 'Original',
      'sleep_end_song': 'After the song',
      'sleep_end_movie': 'After the film',
      'quality_automatic': 'According to the connection',
      'next_up': 'Next episode',
    };
  });

  test('One step earlier and a held step later show the direction and a tenth of a second', () {
    expect(describeSubtitleOffset(subtitleStep), 'Earlier by 0,1');
    expect(describeSubtitleOffset(-heldSubtitleStep), 'Later by 0,5');
    expect(describeSubtitleOffset(Duration.zero), 'Original');
  });

  test('The sleep timer names what is playing and the menus use the chosen language', () {
    expect(describeSleepEnd(BaseItemDto({'Type': 'Audio'})), 'After the song');
    expect(describeSleepEnd(BaseItemDto({'Type': 'Movie'})), 'After the film');
    expect(describeQuality(Quality.automatic), 'According to the connection');
    expect(describeHomeSection(HomeSection.nextUp), 'Next episode');
  });
}
