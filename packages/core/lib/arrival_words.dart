import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import 'captions.dart';
import 'core.dart';
import 'format.dart';
import 'words.dart';

/// What happens to it, in a word or two.
String nameStage(Download? download) => switch (download?.stage) {
  DownloadStage.loading || null => t('on_its_way'),
  DownloadStage.importing => download!.isLate ? t('coming_late') : t('coming_importing'),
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

/// Rounded up. Null from an hour on.
int? _minutesUntil(DateTime arrival, {required DateTime now}) {
  final left = arrival.difference(now);
  if (left <= Duration.zero || left >= const Duration(hours: 1)) {
    return null;
  }
  final step = left <= nearArrival ? 1 : 5;
  return (left.inMicroseconds / Duration.microsecondsPerMinute / step).ceil() * step;
}

/// `in about 4 minutes`, `about 9:40 pm`, `about 1:00 am tomorrow` or `on Thursday`: the further away, the rougher. Null
/// when that should have been by [now].
String? describeArrival(DateTime? arrival, {required DateTime now, bool withClock = false}) {
  if (arrival == null || !arrival.isAfter(now)) {
    return null;
  }

  if (_minutesUntil(arrival, now: now) case final minutes?) {
    final when = plural('arrival_minutes', minutes);
    if (!withClock) {
      return when;
    }
    final time = _roundUp(arrival.toLocal(), step: const Duration(minutes: 1));
    final clock = formatTime(time);
    return t('arrival_at', {
      'when': when,
      'time': daysBetween(now.toLocal(), time) == 0 ? clock : t('ready_tomorrow', {'time': clock}),
    });
  }

  final time = _roundUp(arrival.toLocal(), step: _stepAt(arrival.difference(now)));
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

/// Of all else, what happens to it matters more.
String? _firstToWatch(Download? download, {required DateTime now}) => describeArrival(briefArrival(download), now: now);

DateTime? briefArrival(Download? download) => switch (download?.stage) {
  DownloadStage.loading || DownloadStage.importing => download!.firstArrival,
  _ => null,
};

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

/// When the last thing we heard was that a file was complete or close to it.
String describeImport(DateTime endedAt, {required DateTime now}) {
  final when = describeArrival(endedAt.add(importTime), now: now, withClock: true);
  return [
    '${t('coming_importing')}.',
    if (when != null) plural('coming_watch', 1, {'when': when}),
  ].join(' ');
}

/// In sentences, for the page of a title: what happens to it, how far it is, and about when it is here, or else why nobody
/// knows. It names [what] is on its way, where that is not all of it.
String describeDownload(Download? download, {String? what, required DateTime now}) {
  final facts = [?what, ?describeShareOf(download)].join(', ');
  return [
    '${[nameStage(download), if (facts.isNotEmpty) facts].join(': ')}.',
    if (download != null) ?_describeArrivals(download, now: now) ?? _explain(download),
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
  final first = describeArrival(download.firstArrival, now: now, withClock: true);
  final last = describeArrival(download.lastArrival, now: now, withClock: true);
  final isNear = (download.firstArrival?.difference(now) ?? longestArrival) < const Duration(hours: 1);
  final count = max(1, download.episodes.length);
  return switch ((first, last)) {
    (null, _) => null,
    (final first?, null) => t('coming_first_arrives', {'when': first}),
    (final first?, final last?) when first == last && isNear => plural('coming_watch', count, {'when': first}),
    (final first?, final last?) when first == last => plural('coming_arrives', count, {'when': first}),
    (final first?, final last?) => t('coming_first_and_last', {'first': first, 'last': last}),
  };
}

String? _explain(Download download) => switch (download.stage) {
  DownloadStage.loading => t('coming_no_telling'),
  DownloadStage.importing => download.isLate ? t('coming_late_detail') : null,
  DownloadStage.waiting => t('coming_waiting_detail'),
  DownloadStage.delayed => t('coming_delayed_detail'),
  DownloadStage.stalled => t('coming_stalled_detail'),
  DownloadStage.paused => t('coming_paused_detail'),
  DownloadStage.unreachable => t('coming_unreachable_detail'),
  DownloadStage.failed => t('coming_failed_detail'),
};

/// Of an episode that has no name yet.
String nameByNumber(int number) => t('episode_named', {'number': number});

/// Like any episode of its series, or when it comes out or is here if there is nothing to watch yet.
Caption captionEpisode(BaseItemDto episode, DateTime now, {Download? coming}) => episode.isMissing
    ? (
        title: episode.name ?? (coming == null ? '' : nameByNumber(episode.indexNumber!)),
        detail: [?episode.episodeCode, describeMissing(episode, now, coming: coming)].join(' · '),
      )
    : captionInSeries(episode);

/// Of an episode that is not here, or not yet.
String describeMissing(BaseItemDto episode, DateTime now, {Download? coming}) => switch (coming) {
  final coming? => describeComingShortly(coming, now: now).join(' · '),
  null when episode.isUnaired(now) => t('airs_on', {'date': formatDate(episode.premiereDate!)}),
  null => t('not_on_server'),
};

/// Under the others of its season, where its number says where it stands. That one [hasLeft] says how much there is to watch
/// instead of how long it is.
Caption captionListed(
  BaseItemDto episode,
  DateTime now, {
  Download? coming,
  bool hasLeft = false,
  bool hasRating = true,
}) {
  final rating = episode.communityRating ?? 0;
  return (
    title: episode.isComing && episode.name == null
        ? nameByNumber(episode.indexNumber!)
        : [?episode.indexNumber?.toString(), ?episode.name].join('. '),
    detail: episode.isMissing
        ? describeMissing(episode, now, coming: coming)
        : [
            if (hasLeft && episode.remaining != null)
              formatLeft(episode.remaining!)
            else if (episode.runtime case final Duration runtime)
              formatRuntime(runtime),
            if (episode.premiereDate case final DateTime date) formatDate(date),
            if (hasRating && rating > 0) t('rating', {'rating': formatNumber(rating, decimals: 1)}),
          ].join(' · '),
  );
}
