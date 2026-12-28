import 'dart:math';

import 'package:core/core.dart';

import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';

/// What happens to it, in a word or two.
String nameStage(Download? download) => switch (download?.stage) {
  DownloadStage.loading || null => t('on_its_way'),
  DownloadStage.importing => t(download!.isLate ? 'coming_late' : 'coming_importing'),
  DownloadStage.waiting => t('download_waits_turn'),
  DownloadStage.delayed => t('coming_delayed'),
  DownloadStage.stalled => t('coming_stalled'),
  DownloadStage.paused => t('download_paused'),
  DownloadStage.unreachable => t('coming_unreachable'),
  DownloadStage.failed => t('coming_failed'),
};

/// How far it is, where that says something.
String? describeShareOf(Download? download) => switch (download?.progress) {
  final double progress when _saysHowFar(download!.stage, progress) => t('percent', {
    'number': (progress * 100).round(),
  }),
  _ => null,
};

bool _saysHowFar(DownloadStage stage, double progress) => switch (stage) {
  DownloadStage.loading => true,
  // All of it is here.
  DownloadStage.importing => false,
  _ => progress > 0,
};

/// `about 9:40 pm`, `in a few minutes`, `about 1:00 am tomorrow` or `on Thursday`: the further away, the rougher. Null
/// when that should have been by [now].
String? describeArrival(DateTime? arrival, {required DateTime now}) {
  if (arrival == null || arrival.isBefore(now)) {
    return null;
  }

  final left = arrival.difference(now);
  if (left < soonArrival) {
    return t('arrival_soon');
  }

  final time = _roundUp(arrival.toLocal(), step: _stepAt(left));
  return switch (daysBetween(now.toLocal(), time)) {
    0 => t('arrival_about', {'time': formatTime(time)}),
    // Few would know which day a midnight of tomorrow belongs to.
    1 when time.hour == 0 && time.minute == 0 => t('arrival_midnight'),
    1 => t('arrival_about', {
      'time': t('ready_tomorrow', {'time': formatTime(time)}),
    }),
    final days => t('when_on', {
      'date': days < DateTime.daysPerWeek ? t('weekday_${time.weekday}') : formatNearDate(time),
    }),
  };
}

Duration _stepAt(Duration left) =>
    arrivalSteps.where((step) => left <= step.within).map((step) => step.step).firstOrNull ?? roughArrivalStep;

DateTime _roundUp(DateTime time, {required Duration step}) {
  // The clocks went back, and all of this hour has been once already. Only its end is not.
  if (time.subtract(const Duration(hours: 1)).hour == time.hour) {
    return DateTime(time.year, time.month, time.day, time.hour + 1);
  }

  final minutes = time.hour * Duration.minutesPerHour + time.minute + (time.second > 0 ? 1 : 0);
  return DateTime(time.year, time.month, time.day, 0, (minutes / step.inMinutes).ceil() * step.inMinutes);
}

/// `On its way`, `40%` and `about 9:40 pm`, for a line in a list. Of several files it says when the first of them comes.
List<String> describeComing(Download? download, {required DateTime now}) {
  final first = describeArrival(download?.firstArrival, now: now);
  final isAlone = first == describeArrival(download?.lastArrival, now: now);
  return [
    nameStage(download),
    ?describeShareOf(download),
    if (first != null) isAlone ? first : t('coming_first', {'when': first}),
  ];
}

/// The same where there is less room, beside a sign for what is on its way. It says when one can begin to watch.
List<String> describeComingBriefly(Download? download, {required DateTime now}) {
  final first = _firstToWatch(download, now: now);
  return [if (first == null) nameStage(download), ?describeShareOf(download), ?first];
}

/// The same below a card, which has room for one of them. Its line says how far it is.
List<String> captionComing(Download? download, {required DateTime now}) => switch (_firstToWatch(download, now: now)) {
  final String first => [first],
  null => [nameStage(download), ?describeShareOf(download)],
};

/// Only of what is being loaded. Of all else, what happens to it matters more.
String? _firstToWatch(Download? download, {required DateTime now}) =>
    download?.stage == DownloadStage.loading ? describeArrival(download!.firstArrival, now: now) : null;

/// What happens to it and how far it is, for a screen reader, as far as [said] leaves that to a sign and a line.
String? describeUnsaid(Download? download, {required List<String> said}) {
  final unsaid = [nameStage(download), ?describeShareOf(download)].where((word) => !said.contains(word));
  return unsaid.isEmpty ? null : unsaid.join(' · ');
}

/// The same without how far it is, where a line shows that.
List<String> describeComingShortly(Download download, {required DateTime now}) => [
  nameStage(download),
  ?describeArrival(download.firstArrival, now: now),
];

/// In sentences, for the page of a title: what happens to it, how far it is, and about when it is here, or else why nobody
/// knows. It names [what] is on its way, where that is not all of it.
String describeDownload(Download? download, {String? what, required DateTime now}) {
  final facts = [?what, ?describeShareOf(download)].join(', ');
  return [
    '${[nameStage(download), if (facts.isNotEmpty) facts].join(': ')}.',
    if (download != null) _describeArrivals(download, now: now) ?? _explain(download),
  ].join(' ');
}

/// `3 episodes`, or `3 episodes of Season 2` with [seasons]. Null for a film.
String? countEpisodes(Download? download, {String? seasons}) {
  final count = download?.episodes.length ?? 0;
  if (count == 0) {
    return seasons;
  }

  final some = plural('episode_count', count);
  final all = download!.isCut ? t('coming_at_least', {'episodes': some}) : some;
  return seasons == null ? all : t('request_episodes_of', {'episodes': all, 'seasons': seasons});
}

/// Null when that is not known of any.
String? _describeArrivals(Download download, {required DateTime now}) {
  final first = describeArrival(download.firstArrival, now: now);
  final last = describeArrival(download.lastArrival, now: now);
  return switch ((first, last)) {
    (null, _) => null,
    (final first?, null) => t('coming_first_arrives', {'when': first}),
    (final first?, final last?) when first == last => plural('coming_arrives', max(1, download.episodes.length), {
      'when': first,
    }),
    (final first?, final last?) => t('coming_first_and_last', {'first': first, 'last': last}),
  };
}

String _explain(Download download) => switch (download.stage) {
  DownloadStage.loading || DownloadStage.importing when !download.isLate => t('coming_no_telling'),
  DownloadStage.loading || DownloadStage.importing => t('coming_late_detail'),
  DownloadStage.waiting => t('coming_waiting_detail'),
  DownloadStage.delayed => t('coming_delayed_detail'),
  DownloadStage.stalled => t('coming_stalled_detail'),
  DownloadStage.paused => t('coming_paused_detail'),
  DownloadStage.unreachable => t('coming_unreachable_detail'),
  DownloadStage.failed => t('coming_failed_detail'),
};
