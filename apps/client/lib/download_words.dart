import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'constants.dart';
import 'format.dart';
import 'i18n.dart';
import 'quality_words.dart';

/// `Harbour Lights S2 E4`, `Harbour Lights · Season 2`, or the name of anything else.
String nameDownload(BaseItemDto item) => switch (item.episodeCode) {
  final String code => '${item.seriesName ?? item.name ?? ''} $code',
  null when item.type == BaseItemKind.season => nameSeason(item),
  null => item.name ?? '',
};

String nameSeason(BaseItemDto season) => [?season.seriesName, ?season.name].join(' · ');

/// How many of the next episodes are to be ready: `The next 3`, or `Off`.
String describeReadyCount(int count) => count == 0 ? t('off') : plural('download_next', count);

/// In what quality something is taken along.
String describeDownloadQuality(Quality quality) =>
    quality == Quality.best ? t('download_original') : describeQuality(quality);

/// `2.5 of 4.1 GB · 6 min`. Of a copy that the server makes nobody knows the [total] for sure.
String describeProgress({required int received, required int total, required bool isGuess, Duration? left}) {
  return [
    isGuess ? t('download_about', {'size': formatSize(total)}) : describeShare(received, of: total),
    if (left != null) formatMinutes(left),
  ].join(' · ');
}

/// `2.5 of 4.1 GB`. The same unit is said once.
String describeShare(int part, {required int of}) {
  final (some, all) = (part == 0 ? '0' : formatSize(part), formatSize(of));
  final unit = all.substring(all.lastIndexOf(' '));
  return t('download_share', {
    'part': some.endsWith(unit) ? some.substring(0, some.length - unit.length) : some,
    'whole': all,
  });
}

/// What is in the way of a wish, or why it does not go on.
String? describeWaiting(DownloadWish wish, DownloadProgress progress) => switch (progress) {
  _ when wish.isPaused => t('download_paused'),
  (:final problem?, phase: FetchPhase.waiting || FetchPhase.failed, here: _, count: _, received: _, total: _) =>
    switch (problem) {
      FetchProblem.noNetwork => t('download_waits_network'),
      FetchProblem.costlyNetwork => t('download_waits_wifi'),
      FetchProblem.noRoom => t('download_no_room'),
      FetchProblem.placeGone => t('download_waits_card'),
      FetchProblem.serverAway => t('download_waits_server'),
      FetchProblem.tooLarge => t('download_too_large'),
      FetchProblem.notAllowed => t('download_not_allowed'),
      FetchProblem.gone => t('download_gone'),
      FetchProblem.changed => t('download_changed'),
    },
  (phase: FetchPhase.waiting, here: _, count: _, received: _, total: _, problem: _) => t('download_waits_turn'),
  _ => null,
};

/// `4:15 tomorrow`, `23:30` or `4:15 on Thursday`: when something is ready that a server makes beforehand. Null when that
/// should have been by [now].
String? describeReady(DateTime? readyAt, {required DateTime now}) {
  if (readyAt == null || readyAt.isBefore(now)) {
    return null;
  }

  final step = readyStep.inMilliseconds;
  final time = DateTime.fromMillisecondsSinceEpoch((readyAt.millisecondsSinceEpoch / step).ceil() * step);
  final hour = formatTime(time);
  return switch (daysBetween(now, time)) {
    0 => hour,
    1 => t('ready_tomorrow', {'time': hour}),
    final days => t('ready_day', {
      'time': hour,
      'day': days < DateTime.daysPerWeek ? t('weekday_${time.weekday}') : formatNearDate(time),
    }),
  };
}

/// How it stands with what a server makes beforehand: `Overnight · ready by about 4:15 tomorrow`.
String describeNight(NightProgress night, {required DateTime now}) {
  final ready = describeReady(night.readyAt, now: now);
  return [
    switch (night.state) {
      NightState.making => t('download_night_making', {'percent': night.percent}),
      NightState.noRoom => t('download_night_waits_room'),
      NightState.gone => t('download_gone'),
      NightState.notForYou => t('download_not_allowed'),
      final state when state.isStuck => t('download_night_not_made'),
      _ => t(ready == null ? 'download_night_begins' : 'download_overnight'),
    },
    if (ready != null) t('download_night_ready_by', {'time': ready}),
  ].join(' · ');
}

/// Why the server does not make something beforehand, where it could still make it while it is loaded. Else null.
String? describeStuck(NightState state) => switch (state) {
  NightState.failed => t('download_night_failed'),
  NightState.impossible => t('download_night_impossible'),
  NightState.tooMany => t('download_night_too_many'),
  _ => null,
};

/// Whether a title is here as a copy that the server has made of it.
bool isCopied(BaseItemDto title) => title.mediaSources.any((source) => TitleCopy.of(source) != null);

/// `AV1 · 1080p · 3 Mbps`, of these titles as they are here or on their way. Null where nobody knows.
String? describeMade(Iterable<BaseItemDto> titles) {
  final words = describeAllFacts([for (final title in titles) ?findFacts(title.mediaSources.first)]);
  return words.isEmpty ? null : words;
}

/// The same of [item], or of all that was taken along with it. Null as well for what is not here and not on its way.
String? describeTaken(PersonDownloads here, BaseItemDto item) => describeMade(
  here.wishes.where((wish) => wish.item.id == item.id).firstOrNull?.titles ??
      [if (here.hasTitle(item.id!)) here.find(item.id!)!],
);

/// `H.264 instead of AV1`, where that is what the server has made of [title] since somebody was told. Else null.
String? describeInstead(BaseItemDto title) => switch (TitleCopy.of(title.mediaSources.first)) {
  TitleCopy(isAsPromised: false, :final made?, :final promised?) => t('download_instead', _compare(made, promised)),
  _ => null,
};

/// Only what differs.
Map<String, Object> _compare(StreamFacts made, StreamFacts promised) {
  final isCodecSame = made.codec == promised.codec;
  final isSizeSame = made.lines == promised.lines;
  String describe(StreamFacts facts) => describeFacts(
    StreamFacts(
      codec: isCodecSame ? null : facts.codec,
      width: isSizeSame ? null : facts.width,
      height: isSizeSame ? null : facts.height,
      bitrate: isCodecSame && isSizeSame ? facts.bitrate : null,
    ),
  );
  return {'made': describe(made), 'promised': describe(promised)};
}
