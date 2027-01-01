import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:core/format.dart';
import 'package:core/title_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'date_day_first': '{day} {month} {year}',
      'decimal_separator': '.',
      'extra_behind_the_scenes': 'Behind the scenes',
      'extra_clip': 'Clip',
      'month_2': 'February',
      'month_5': 'May',
      'not_on_server': 'Not on your server',
      'part_number': 'Part {number}',
      'rating': '{rating} out of 10',
      'runtime_minutes': '{minutes}m',
      'time_left': '{time} left',
    };
  });

  BaseItemDto read(Map<String, Object?> facts) => BaseItemDto({'Type': 'Episode', ...facts});
  final now = DateTime(2026, 5, 4, 20);

  group('an episode under the others of its season', () {
    final whole = read({
      'Name': 'Salt',
      'IndexNumber': 5,
      'RunTimeTicks': const Duration(minutes: 45).inTicks,
      'PremiereDate': '2022-02-07T00:00:00.000Z',
      'CommunityRating': 7.5,
      'UserData': {'PlaybackPositionTicks': const Duration(minutes: 15).inTicks},
    });

    test('has its number, its length, its day and what people think of it', () {
      expect(captionListed(whole, now), (title: '5. Salt', detail: '45m · 7 February 2022 · 7.5 out of 10'));
    });

    test('says how much is left and nothing of what people think where that was asked for', () {
      expect(
        captionListed(whole, now, hasLeft: true, hasRating: false).detail,
        '${formatLeft(const Duration(minutes: 30))} · 7 February 2022',
      );
    });

    test('says so when it is not there', () {
      expect(captionListed(read({'Name': 'Salt', 'IndexNumber': 5, 'LocationType': 'Virtual'}), now), (
        title: '5. Salt',
        detail: 'Not on your server',
      ));
    });

    test('has nothing to say when nobody knows anything', () {
      expect(captionListed(read({'Name': 'Salt'}), now), (title: 'Salt', detail: ''));
    });
  });

  test('the other files of a film go by their number, for the film itself is the first', () {
    final parts = [
      read({'Id': 'a', 'Name': 'Film', 'RunTimeTicks': const Duration(minutes: 51).inTicks}),
      read({'Id': 'b', 'Name': 'Film'}),
    ];
    expect(
      [for (final part in parts) captionPart(part, parts)],
      [(title: 'Part 2', detail: '51m'), (title: 'Part 3', detail: null)],
    );
  });

  test('a showing says which episode it is, when and where', () {
    final start = DateTime(2026, 5, 6, 21, 15);
    final showing = read({
      'Name': 'The Long Watch',
      'EpisodeTitle': 'Salt',
      'StartDate': start.toUtc().toIso8601String(),
      'ChannelName': 'One',
    });
    expect(captionShowing(showing), (title: 'Salt', detail: '${formatDate(start)}, ${formatTime(start)} · One'));
    expect(captionShowing(read({'Name': 'The Long Watch'})), (title: 'The Long Watch', detail: ''));
  });

  test('an extra says what kind it is', () {
    expect(captionExtra(read({'Name': 'Four winters', 'ExtraType': 'BehindTheScenes'})).detail, 'Behind the scenes');
    expect(captionExtra(read({'Name': 'Something'})).detail, 'Clip');
  });
}
