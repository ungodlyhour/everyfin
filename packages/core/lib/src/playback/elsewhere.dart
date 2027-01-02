import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import '../music/music_facts.dart';

/// What the server has noted of a title: where somebody is in it, and whether they have seen it.
typedef TitleNote = ({Duration place, bool isPlayed});

TitleNote readNote(UserItemDataDto? note) =>
    (place: (note?.playbackPositionTicks ?? 0).ticks, isPlayed: note?.played ?? false);

/// Since version 12 each version of a film has a note of its own, and the others keep theirs. Before, all of them go by that
/// of the film, and one of their own is from another day. So the one that was played last counts.
UserItemDataDto? pickNote(Map<String, UserItemDataDto> notes, {required String itemId, String? versionId}) {
  final (film, version) = (notes[itemId], notes[versionId]);
  final (playedAt, versionPlayedAt) = (film?.lastPlayedDate, version?.lastPlayedDate);
  final isFilmLater =
      playedAt != null && (versionPlayedAt == null || playedAt.difference(versionPlayedAt) > leastElsewhere);
  return version == null || isFilmLater ? film : version;
}

/// What the server makes of [place] in something of this [length], unless its owner has chosen other limits. It keeps no
/// place at either end, and calls seen what was left close to its end.
TitleNote expectNote(BaseItemDto item, Duration place, {required Duration length, required bool isPlayed}) {
  if (length < minimumResumeRuntime) {
    return (place: Duration.zero, isPlayed: true);
  }

  final isBook = item.type == BaseItemKind.audioBook;
  final first = isBook ? leastHeardOfBook : length * begunShare;
  final last = isBook ? length - leastHeardOfBook : length * watchedShare;
  return (place: place >= first && place < last ? place : Duration.zero, isPlayed: isPlayed || place >= last);
}

/// What became of a title on other devices while it waited here.
enum Elsewhere {
  /// Nothing that anybody would notice.
  unchanged,

  /// Someone has got to another place in it.
  moved,

  /// Someone saw it to its end, or said so.
  over,

  /// Someone began it anew, or wants to go on with it no more. The server has no place of it.
  forgotten,
}

/// Compares what the server had [before], when it had heard last where this waits here, with what it has [now]. Close to
/// the place that it was [told] says nothing new either, because it may have heard no more than that.
Elsewhere judgeElsewhere({required TitleNote before, required TitleNote now, Duration? told}) {
  final isKept = now.place > Duration.zero;
  if (isKept && [before.place, ?told].every((place) => (now.place - place).abs() >= leastElsewhere)) {
    return Elsewhere.moved;
  }

  final isTakenAway = before.place > Duration.zero && !isKept;
  if (now.isPlayed && (isTakenAway || !before.isPlayed)) {
    return Elsewhere.over;
  }

  return isTakenAway ? Elsewhere.forgotten : Elsewhere.unchanged;
}

/// A place that the server was told of something that plays, and when.
typedef LeftPlaying = ({Duration place, DateTime at});

/// What is known here of a title that waits, to compare with what the server has of it later.
class TitleTrace {
  const TitleTrace({
    required this.note,
    required this.length,
    this.told,
    this.isKept = true,
    this.isForgotten = false,
    this.opened,
    this.count,
    this.leftPlaying,
  });

  factory TitleTrace.fromJson(Map<String, Object?> json) => TitleTrace(
    note: (place: _readTime(json['place'])!, isPlayed: json['played']! as bool),
    length: _readTime(json['length'])!,
    told: _readTime(json['told']),
    isKept: json['kept']! as bool,
    isForgotten: json['forgotten']! as bool,
    opened: _readTime(json['opened']),
    count: json['count'] as int?,
    leftPlaying: switch (json['playing']) {
      {'place': final int place, 'at': final int at} => (
        place: Duration(milliseconds: place),
        at: DateTime.fromMillisecondsSinceEpoch(at),
      ),
      _ => null,
    },
  );

  static Duration? _readTime(Object? json) => json is int ? Duration(milliseconds: json) : null;

  /// What the server has of it, or is to have once it has heard of the end.
  final TitleNote note;
  final Duration length;

  /// The last place that it took from here. Where it took none, the one that it had.
  final Duration? told;

  /// Whether it had a place of it by then. Otherwise nobody can have taken that away since.
  final bool isKept;

  /// Whether somebody wants to go on with it no more, and has not done so here since.
  final bool isForgotten;

  /// The place that the server had when this was opened here.
  final Duration? opened;

  /// How often it was begun, here and elsewhere. Null where nobody knows.
  final int? count;

  /// Where the last that the server heard was of something that plays.
  final LeftPlaying? leftPlaying;

  /// What the server has [now] says about other devices. Some servers are [isCounting] while something plays.
  Elsewhere judge(UserItemDataDto now, {required DateTime at, required bool isCounting}) {
    final there = readNote(now);
    if (isForgotten && there == (place: Duration.zero, isPlayed: false)) {
      return Elsewhere.forgotten;
    }

    return switch (judgeElsewhere(before: note, now: there, told: told)) {
      Elsewhere.forgotten when !isKept => Elsewhere.unchanged,
      Elsewhere.moved || Elsewhere.over
          when !_isBegunSince(now) && (_isBackWhereOpened(there) || (isCounting && _isCounted(there, at: at))) =>
        Elsewhere.unchanged,
      final news => news,
    };
  }

  /// Someone who had it open before then begins nothing, so this does not say that nobody has gone on.
  bool _isBegunSince(UserItemDataDto now) => switch ((count, now.playCount)) {
    (final int before, final int after) => after > before,
    _ => true,
  };

  /// A device that went without a word, or only waits, has its old place noted once its session ends. That is where this was
  /// opened here.
  bool _isBackWhereOpened(TitleNote there) =>
      opened != null && there.place > Duration.zero && (there.place - opened!).abs() < leastElsewhere;

  /// Whether the server may have counted on to there by itself, until it had heard nothing for a while.
  bool _isCounted(TitleNote there, {required DateTime at}) {
    if (leftPlaying == null) {
      return false;
    }

    final (:place, :isPlayed) = there;
    final silence = at.difference(leftPlaying!.at);
    final counted = leftPlaying!.place + (silence < silentSessionLimit ? silence : silentSessionLimit) + leastElsewhere;
    return place > Duration.zero
        ? place > leftPlaying!.place && place <= counted
        : isPlayed && counted >= length * watchedShare;
  }

  Map<String, Object?> toJson() => {
    'place': note.place.inMilliseconds,
    'played': note.isPlayed,
    'length': length.inMilliseconds,
    'told': ?told?.inMilliseconds,
    'kept': isKept,
    'forgotten': isForgotten,
    'opened': ?opened?.inMilliseconds,
    'count': ?count,
    if (leftPlaying case (:final place, :final at))
      'playing': {'place': place.inMilliseconds, 'at': at.millisecondsSinceEpoch},
  };
}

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

  return max(0, findUnseen(items, since: items[last].userData?.lastPlayedDate, start: last + 1));
}

/// The first of [items] that is left for someone who saw the one before them at [since]. What they knew before that comes
/// once more. Less than 0 when there is none.
int findUnseen(List<BaseItemDto> items, {required DateTime? since, int start = 0}) {
  bool isSince(DateTime? other) => since != null && other != null && other.isAfter(since);
  return items.indexWhere((item) => !isSeenToEnd(item) || !isSince(item.userData?.lastPlayedDate), start);
}
