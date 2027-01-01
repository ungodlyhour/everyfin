import 'package:core/core.dart';
import 'package:core/pick_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'ends_at': 'Ends at {time}',
      'picks_counts': "Once you've seen it to its end, it counts as watched for all of you.",
      'picks_counts_elsewhere': 'This plays on {place}, so it counts as watched for {name} alone.',
      'picks_counts_nobody': 'It counts as watched for nobody, because “{setting}” is on.',
      'picks_first_episode': 'First episode {time}',
      'picks_why': '{genre}, which all of you watch',
      'runtime_hours': '{hours}h {minutes}m',
      'unnoted': "Don't note what I watch",
    };
  });

  const anna = Account(serverId: 's', serverName: 'Home', userId: 'a', userName: 'Anna', token: 'a');
  final now = DateTime(2026, 12, 28, 20);

  Pick pick(String type, {String? genre}) {
    final item = BaseItemDto({'Id': '1', 'Type': type, 'ProductionYear': 2002, 'OfficialRating': 'PG'});
    final start = BaseItemDto({'Id': '2', 'RunTimeTicks': const Duration(minutes: 90).inTicks});
    return Pick(item: item, start: start, versions: const {}, genre: genre);
  }

  group('what helps to choose', () {
    test('is how long a film takes and when it ends', () {
      expect(describePick(pick('Movie'), now: now).map((fact) => fact.text), ['2002', '1h 30m', 'PG', 'Ends at 21:30']);
    });

    test('is how long the first episode of a series takes', () {
      expect(describePick(pick('Series'), now: now).map((fact) => fact.text), ['2002', 'First episode 1h 30m', 'PG']);
    });

    test('is a genre that all of them watch, where there is one', () {
      expect(describeWhy(pick('Movie', genre: 'Crime')), 'Crime, which all of you watch');
      expect(describeWhy(pick('Movie')), isNull);
    });
  });

  for (final (kind, isUnnoted, device, words) in [
    (PickKind.film, false, null, "Once you've seen it to its end, it counts as watched for all of you."),
    (PickKind.film, false, 'Kitchen', 'This plays on Kitchen, so it counts as watched for Anna alone.'),
    (PickKind.film, true, 'Kitchen', "It counts as watched for nobody, because “Don't note what I watch” is on."),
  ]) {
    test(
      'it counts for ${isUnnoted
          ? 'nobody'
          : device == null
          ? 'all of them'
          : 'one alone'}',
      () {
        expect(describeCounting(kind, host: anna, isUnnoted: isUnnoted, device: device), words);
      },
    );
  }

  for (final (phase, longest, least, title) in [
    (PickPhase.alone, null, null, 'picks_tick'),
    (PickPhase.ready, null, null, 'picks_none'),
    (PickPhase.ready, const Duration(hours: 1), null, 'picks_none_short'),
    (PickPhase.ready, null, TimeToday.over, 'picks_none_today'),
  ]) {
    test('without anything to choose from there is $title', () {
      final words = describeNoPicks(phase: phase, wish: (kind: PickKind.film, longest: longest), least: least);

      expect(words.title, t(title));
      expect(words.about, phase == PickPhase.alone ? isNotNull : isNull);
    });
  }
}
