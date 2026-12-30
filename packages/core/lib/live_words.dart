import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

String describeProgrammes(ProgrammeShelf shelf) => switch (shelf) {
  ProgrammeShelf.onNow => t('on_now'),
  ProgrammeShelf.series => t('series'),
  ProgrammeShelf.movies => t('films'),
  ProgrammeShelf.sports => t('sport'),
  ProgrammeShelf.kids => t('for_children'),
  ProgrammeShelf.news => t('news'),
};

/// Why there are no recordings. How to get some is only for whoever may record.
String describeNoRecordings(LiveTv liveTv) => liveTv.canRecord ? t('recordings_empty') : t('recordings_none');

/// `20:15 – 21:00`.
String formatSpan(DateTime start, DateTime end) => '${formatTime(start.toLocal())} – ${formatTime(end.toLocal())}';

/// The start of the day something is on, by the calendar here.
DateTime dayOf(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// The one thing worth knowing about a showing, if the person wants to know it.
String? badgeOf(Programme programme, GuideSettings settings) => switch (programme) {
  Programme(isLive: true) when settings.isLiveShown.value => t('live'),
  Programme(isPremiere: true) when settings.isPremiereShown.value => t('premiere'),
  Programme(isSeries: true, isRepeat: false) when settings.isNewShown.value => t('new'),
  Programme(isRepeat: true) when settings.isRepeatShown.value => t('rerun'),
  _ => null,
};

String? hdBadgeOf(Programme programme, GuideSettings settings) =>
    programme.isHd && settings.isHdShown.value ? 'HD' : null;

/// `4   Meridian`.
String describeChannel(BaseItemDto channel) => [?channel.channelNumber, channel.name ?? ''].join('   ');

/// `S2 E5 · The storm`, or as much of it as is known.
String? episodeOf(Programme programme) {
  final facts = [?programme.episodeCode, ?programme.episodeTitle].where((fact) => fact.isNotEmpty);
  return facts.isEmpty ? null : facts.join(' · ');
}

/// What will be recorded of it, in a word or two.
String? describePlan(Programme programme, {required DateTime now}) => switch (programme.plan) {
  _ when programme.isRecordingAt(now) => t('recording_now'),
  RecordingPlan.single || RecordingPlan.series => t('recording_will'),
  RecordingPlan.skipped => t('recording_skipped'),
  RecordingPlan.none => null,
};

/// Without sport and news. The server finds no channels for those.
const channelFilters = [
  ChannelFilter.all,
  ChannelFilter.favorites,
  ChannelFilter.movies,
  ChannelFilter.series,
  ChannelFilter.kids,
];

String describeChannelFilter(ChannelFilter filter) => switch (filter) {
  ChannelFilter.favorites => t('channels_favorites'),
  ChannelFilter.movies => t('channels_movies'),
  ChannelFilter.series => t('channels_series'),
  ChannelFilter.kids => t('channels_kids'),
  _ => t('channels_all'),
};

/// The second line above the guide.
String guideFacts(Programme? programme, BaseItemDto? channel) {
  if (programme == null) return channel?.channelNumber ?? '';
  return [
    formatSpan(programme.start, programme.end),
    ?channel?.name,
    ?episodeOf(programme),
    formatRuntime(programme.end.difference(programme.start)),
  ].where((fact) => fact.isNotEmpty).join('   ');
}

/// The line under the programme name while watching a channel.
String liveFacts(Programme? programme, Programme? next, GuideSettings settings) => [
  if (programme != null) ...[?badgeOf(programme, settings), ?episodeOf(programme)],
  if (next != null) t('next_at', {'time': formatTime(next.start.toLocal()), 'name': next.name}),
].join('   ');

/// `Only new episodes   Channel 4   About 20:15`.
String describeSeriesRule(SeriesTimerInfoDto rule) => [
  describeEpisodes(isNewOnly: rule.recordNewOnly ?? false),
  describeRuleChannel(rule, isAny: rule.recordAnyChannel ?? false),
  describeRuleTime(rule, isAny: rule.recordAnyTime ?? false),
].join('   ');

String describeEpisodes({required bool isNewOnly}) => isNewOnly ? t('rule_new_only') : t('rule_all_episodes');

String describeRuleChannel(SeriesTimerInfoDto rule, {required bool isAny}) =>
    isAny || rule.channelName == null ? t('rule_any_channel') : rule.channelName!;

String describeRuleTime(SeriesTimerInfoDto rule, {required bool isAny}) => isAny || rule.startDate == null
    ? t('rule_any_time')
    : t('rule_about_time', {'time': formatTime(rule.startDate!.toLocal())});

/// Minutes to record before the beginning and after the end.
const recordingMinutes = [0, 1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120];

/// How many episodes to keep. Zero keeps all of them.
const episodeLimits = [0, 1, 2, 3, 5, 10, 15, 20, 30, 40, 50];
