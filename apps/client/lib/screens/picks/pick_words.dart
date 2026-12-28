import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../format.dart';
import '../../i18n.dart';
import '../../scope.dart';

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

/// For whom it counts as watched.
String describeCounting(BuildContext context, {required PickKind kind}) {
  final Session(:player, :devices, :account, :picks) = SessionScope.of(context);
  if (player.isUnnoted.value) {
    return t('picks_counts_nobody', {'setting': t('unnoted')});
  }

  return switch (devices.current.value) {
    final RemotePlayer other when picks.isElsewhere => t('picks_counts_elsewhere', {
      'device': other.name,
      'name': account.userName,
    }),
    _ => t(kind == PickKind.series ? 'picks_counts_episode' : 'picks_counts'),
  };
}
