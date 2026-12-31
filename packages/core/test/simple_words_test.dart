import 'package:core/core.dart';
import 'package:core/simple_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 31, 9);
  SimplePlace place({BaseItemDto? title, BaseItemDto? start, bool isCarryOn = false, String? from}) =>
      SimplePlace(number: 1, now: () => now, title: title, start: start ?? title, isCarryOn: isCarryOn, from: from);

  setUp(() {
    final before = english;
    addTearDown(() => english = before);
    english = {
      'simple_morning': 'Morning {name}',
      'simple_afternoon': 'Afternoon {name}',
      'simple_evening': 'Evening {name}',
      'simple_carry': 'Carry on',
      'simple_choose': 'Choose',
      'care_empty': 'Empty',
      'simple_left_one': '{count} minute left',
      'simple_left_other': '{count} minutes left',
      'simple_next': 'Next: {title}',
      'simple_from': 'New from {name}',
      'simple_all_films': 'All films',
      'music': 'Music',
      'minutes_other': '{count} minutes',
    };
  });

  test('the greeting goes with the time of day', () {
    for (final (hour, words) in [
      (0, 'Morning Rose'),
      (12, 'Afternoon Rose'),
      (17, 'Afternoon Rose'),
      (18, 'Evening Rose'),
    ]) {
      expect(greet('Rose', DateTime(2026, 12, 31, hour)), words);
    }
  });

  test('a place without a title says what it is for, to the person and to a helper', () {
    expect(placeName(place()), 'Choose');
    expect(placeName(place(), helper: true), 'Empty');
    const film = BaseItemDto({'Id': 'a', 'Name': 'Spring', 'Type': 'Movie'});
    final carryOn = place(title: film, isCarryOn: true);
    expect(placeName(carryOn), 'Spring');
    expect(placeName(carryOn, choosing: true), 'Carry on');
    expect(placeName(carryOn, helper: true), 'Carry on');
  });

  test('the last minute is still one minute', () {
    expect(timeLeft(const Duration(seconds: 3)), '1 minute left');
    expect(timeLeft(const Duration(minutes: 1, seconds: 1)), '2 minutes left');
  });

  test('a place says what comes next, and who has filled it for as long as that is new', () {
    const series = BaseItemDto({'Id': 's', 'Name': 'Harbour', 'Type': 'Series'});
    const episode = BaseItemDto({'Id': 'e', 'Name': 'The storm', 'Type': 'Episode', 'RunTimeTicks': 6000000000});
    expect(describePlace(place(title: series, start: episode)), 'Next: The storm');
    expect(describePlace(place(title: series, start: episode, from: 'Anna')), 'New from Anna');
    expect(describePlace(place()), isNull);
  });

  test('films have a heading of their own, and a series has no length', () {
    expect(describeWhole(SimpleLibrary.films), 'All films');
    expect(describeWhole(SimpleLibrary.music), 'Music');
    const film = {'Id': 'a', 'Type': 'Movie', 'RunTimeTicks': 6000000000, 'ProductionYear': 2020};
    expect(describeSimply(const BaseItemDto(film)), '10 minutes, 2020');
    expect(describeSimply(BaseItemDto({...film, 'Type': 'Series'})), '2020');
  });
}
