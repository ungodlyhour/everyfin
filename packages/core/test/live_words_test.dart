import 'package:core/core.dart';
import 'package:core/live_words.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'live_tv_context.dart';

void main() {
  final start = DateTime(2026, 2, 1, 19, 15);
  final end = start.add(const Duration(minutes: 30));
  final show = Programme(
    id: 'p',
    channelId: 'c',
    name: 'Report',
    start: start,
    end: end,
    episodeTitle: 'Election',
    episodeCode: 'S2 E1',
    isLive: true,
    isSeries: true,
    isHd: true,
  );

  test('The guide gives the times and episode, or just the number on a channel', () {
    final previous = english;
    addTearDown(() => english = previous);
    english = {'runtime_minutes': '{minutes} min'};
    final channel = BaseItemDto(newChannel(4));
    expect(guideFacts(null, channel), '4');
    expect(guideFacts(show, channel), '19:15 – 19:45   Channel 4   S2 E1 · Election   30 min');
    expect(guideFacts(show, null), '19:15 – 19:45   S2 E1 · Election   30 min');
  });

  test('Series says which episodes to record, on which channel and when', () {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'rule_new_only': 'Only new episodes',
      'rule_all_episodes': 'Every episode',
      'rule_any_channel': 'Any channel',
      'rule_any_time': 'Any time',
      'rule_about_time': 'About {time}',
    };
    final rule = SeriesTimerInfoDto.of(recordNewOnly: true, channelName: 'Channel 4', startDate: start);
    expect(describeSeriesRule(rule), 'Only new episodes   Channel 4   About 19:15');
    expect(describeSeriesRule(SeriesTimerInfoDto.of()), 'Every episode   Any channel   Any time');
    expect(describeRuleChannel(rule, isAny: true), 'Any channel');
    expect(describeRuleTime(rule, isAny: true), 'Any time');
  });

  test('The strip shows the first enabled badge, episode and what follows', () {
    final previous = english;
    addTearDown(() => english = previous);
    english = {'next_at': '{name} ({time})'};
    final settings = LiveTvContext().liveTv.settings;
    final next = Programme(
      id: 'n',
      channelId: 'c',
      name: 'Weather',
      start: end,
      end: end.add(const Duration(hours: 1)),
    );
    expect(liveFacts(show, next, settings), 'live   S2 E1 · Election   Weather (19:45)');
    expect(liveFacts(null, next, settings), 'Weather (19:45)');
    expect(hdBadgeOf(show, settings), isNull);
    settings.isLiveShown.value = false;
    settings.isHdShown.value = true;
    expect(liveFacts(show, null, settings), 'new   S2 E1 · Election');
    expect(hdBadgeOf(show, settings), 'HD');
  });
}
