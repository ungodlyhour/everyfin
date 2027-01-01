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
      'next_episode': 'The next one',
      'up_next': 'In {time}',
      'still_watching': 'Are you there?',
      'sleep_ends': 'Ends in {time}',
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

  test('What comes next says how long that takes, unless it waits for somebody', () {
    expect(describeNext(25), 'In 0:25');
    expect(describeNext(null), 'The next one');
    expect(describeUpNext(const QueuePlayerState(phase: QueuePhase.upNext, secondsLeft: 7)), 'In 0:07');
    expect(describeUpNext(const QueuePlayerState(phase: QueuePhase.upNext, isAskingToGoOn: true)), 'Are you there?');
    expect(describeSleepLeft(49), 'Ends in 0:49');
  });
}
