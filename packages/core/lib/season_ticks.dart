import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'request_words.dart';
import 'words.dart';

typedef SeasonAnswer = ({List<int> seasons, bool is4k});

/// Which seasons someone is about to ask for. In the list of them the first line stands for all that are missing.
class SeasonTicks {
  /// Starts with those of [ticked], or on the first of them that cannot be asked for, to say why. With [canAsk4k] they
  /// choose the quality as well.
  SeasonTicks({
    required this.title,
    required this.me,
    required this.allowance,
    required this.now,
    List<int> ticked = const [],
    bool is4k = false,
    this.canAsk4k = false,
  }) : _isOnly4k = is4k,
       _is4k = is4k {
    _ticked.addAll(ticked.where(open.contains).take(allowance.left ?? open.length));
    final wanted = ticked.firstOrNull;
    if (wanted == null) {
      return;
    }

    line = 1 + max(0, seasons.indexWhere((season) => season.indexNumber == wanted));
    if (_ticked.isEmpty) {
      _reason = _explain(seasonAt(line)!);
    }
  }

  final OutsideTitle title;
  final SeerrPerson me;
  final Allowance allowance;
  final DateTime Function() now;
  final bool canAsk4k;
  final bool _isOnly4k;
  bool _is4k;

  /// The highlighted one.
  int line = 0;

  final _ticked = <int>{};

  /// Why the season someone pressed cannot be ticked.
  String? _reason;

  bool get is4k => _is4k;

  bool get isEmpty => _ticked.isEmpty;

  int get lineCount => seasons.length + 1;

  List<BaseItemDto> get seasons => title.seasons;

  List<int> get open => title.openSeasons(is4k: _is4k);

  /// Those of the first line. Few want the specials with them.
  List<int> get missing => [...open.where((number) => number > 0)];

  /// As many of them as someone may still ask for, oldest first.
  List<int> get _fitting {
    final left = allowance.left;
    return left == null ? missing : [...missing.take(max(0, left - (_ticked.contains(specialsSeason) ? 1 : 0)))];
  }

  bool get isAllTicked => _fitting.isNotEmpty && _ticked.containsAll(_fitting);

  /// The season on a line. Null for the first line.
  BaseItemDto? seasonAt(int line) => line == 0 ? null : seasons[line - 1];

  bool canTick(BaseItemDto season) => open.contains(season.indexNumber);

  bool isTicked(BaseItemDto season) => _ticked.contains(season.indexNumber);

  Standing standingOf(BaseItemDto season) => title.report(is4k: _is4k).seasons[season.indexNumber] ?? Standing.free;

  bool isKept(BaseItemDto season) => title.isSeasonKept(season.indexNumber, is4k: _is4k);

  bool get _isFull => !allowance.allows(_ticked.length + 1);

  void moveTo(int next) {
    line = next;
    _reason = null;
  }

  void toggle(int line) {
    final season = seasonAt(line);
    final number = season?.indexNumber;
    _reason = null;
    if (season == null) {
      _toggleAll();
    } else if (_ticked.remove(number)) {
      return;
    } else if (open.contains(number) && !_isFull) {
      _ticked.add(number!);
    } else {
      _reason = _explain(season);
    }
  }

  void _toggleAll() {
    if (isAllTicked) {
      return _ticked.clear();
    }

    _reason = switch (missing) {
      // Without specials to choose either, that is already said.
      [] => open.isEmpty ? null : t('request_error_no_seasons'),
      _ when _fitting.isEmpty => t('request_season_limit'),
      _ => null,
    };
    _ticked
      ..removeWhere((number) => number > 0)
      ..addAll(_fitting);
  }

  void changeQuality() {
    _is4k = !_is4k;
    _reason = null;
    _ticked.retainAll(open);
  }

  SeasonAnswer get answer => (seasons: [..._ticked]..sort(), is4k: _is4k);

  String get question => _isOnly4k ? t('request_which_seasons_4k') : t('request_which_seasons');

  /// What stands at the end of a line that [canTick]. As [isShort] it leaves out what the date is about.
  String describe(BaseItemDto season, {bool isShort = false}) => switch (season.premiereDay) {
    final DateTime release when release.isAfter(now()) =>
      isShort ? formatDate(release) : t('comes_out_on', {'date': formatDate(release)}),
    _ => plural('episode_count', season.childCount ?? 0),
  };

  String get seasonCount => plural('season_count', _ticked.length);

  /// In all that are ticked.
  String get episodeCount =>
      plural('episode_count', seasons.where(isTicked).fold(0, (sum, season) => sum + (season.childCount ?? 0)));

  /// Null without a limit.
  String? get left => describeAllowance(allowance, isSeries: true);

  bool get hasReason => _reason != null;

  /// Why something cannot be ticked, or what will happen.
  String? get note {
    if (_reason ?? (_isFull && _ticked.length < open.length ? t('request_season_limit') : null)
        case final String reason) {
      return reason;
    }

    return me.isApprovedAtOnce(OutsideKind.series, is4k: _is4k) ? t('request_right_away') : null;
  }

  String _explain(BaseItemDto season) {
    final name = {'season': nameSeason(season)};
    return switch (standingOf(season)) {
      Standing.there => isKept(season) ? t('request_season_not_shared', name) : t('request_season_here', name),
      Standing.partlyThere => t('request_season_partly', name),
      Standing.free || Standing.declined => t('request_season_limit'),
      Standing.failed => t('request_not_passed_on'),
      _ => t('request_season_requested', name),
    };
  }
}
