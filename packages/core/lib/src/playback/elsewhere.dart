import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import '../music/music_facts.dart';

/// Whether someone saw or heard [item] to its end. While they are in it, the server has it as not played.
bool isSeenToEnd(BaseItemDto item) =>
    !item.isSong &&
    item.isPlayed &&
    item.resumePosition == Duration.zero &&
    (item.runtime ?? Duration.zero) >= minimumResumeRuntime;

/// Where to go on in [items], of which the one at [left] was on last here. Someone may have finished that elsewhere, and
/// some of those after it. Once there is nothing left, all of them begin anew.
int findNextUnseen(List<BaseItemDto> items, int left, {required bool isBegun}) {
  final last = isBegun ? left : left - 1;
  if (last < 0 || (isBegun && !isSeenToEnd(items[last]))) {
    return left;
  }

  final heardAt = items[last].userData?.lastPlayedDate;
  bool isSince(DateTime? other) => heardAt != null && other != null && other.isAfter(heardAt);
  // What they knew before that comes once more.
  return max(0, items.indexWhere((item) => !isSeenToEnd(item) || !isSince(item.userData?.lastPlayedDate), last + 1));
}
