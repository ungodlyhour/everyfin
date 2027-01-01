import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

/// What helps to choose between titles, with how long that takes which begins.
List<ShortFact> describePick(Pick pick, {required DateTime now}) {
  final Pick(:item, :length) = pick;
  final isSeries = item.type == BaseItemKind.series;
  return [
    if (item.years case final String years) ShortFact(years),
    if (length != null)
      ShortFact(isSeries ? t('picks_first_episode', {'time': formatLength(length)}) : formatRuntime(length)),
    if (item.officialRating case final String age when age.isNotEmpty) ShortFact(age),
    ...describeRatings(item),
    if (length != null && !isSeries) ShortFact(t('ends_at', {'time': formatTime(now.add(length))})),
  ];
}

/// Why it is among them. Null when all that can be said is that nobody has seen it yet.
String? describeWhy(Pick pick) => switch (pick.genre) {
  final String genre => t('picks_why', {'genre': genre}),
  null => null,
};

/// For whom it counts as watched when [host] plays it, on the [device] of that name where that is not this one.
String describeCounting(PickKind kind, {required Account host, required bool isUnnoted, String? device}) {
  if (isUnnoted) {
    return t('picks_counts_nobody', {'setting': t('unnoted')});
  }

  if (device != null) {
    return t('picks_counts_elsewhere', {'device': device, 'name': host.userName});
  }

  return kind == PickKind.series ? t('picks_counts_episode') : t('picks_counts');
}

/// For whom what plays counts, where that only turns out then.
String describePickNews(PickNews news, {required Account host}) => switch (news) {
  PickNews.together => t('picks_counts'),
  PickNews.alone => t('picks_alone', {'name': host.userName}),
  PickNews.notCounted => t('picks_not_counted', {'name': host.userName}),
};

/// How long it may take at most.
String describeLongest(Duration? longest) =>
    longest == null ? t('picks_any_length') : t('picks_up_to', {'time': formatLength(longest)});

/// What to do, or why there is nothing to choose from while the server has answered: a title, and more about it where there
/// is any. Somebody of them has [least] left today.
({String title, String? about}) describeNoPicks({required PickPhase phase, PickWish? wish, TimeToday? least}) =>
    switch (phase) {
      PickPhase.alone => (title: t('picks_tick'), about: t('picks_tick_about')),
      _ when least?.isOver ?? false => (title: t('picks_none_today'), about: null),
      _ when wish?.longest == null && least == null => (title: t('picks_none'), about: null),
      _ => (title: t('picks_none_short'), about: null),
    };
