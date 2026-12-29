import 'dart:async';

import '../constants.dart';
import '../library/paged_list.dart';
import '../observable.dart';
import '../ports.dart';
import '../preferences.dart';
import '../same_json.dart';
import 'standing.dart';

/// The first page belongs to the session. A row, the full list and a title page can all be
/// the first to hear of a change, but only an answer about the whole page resets its clock.
class OwnRequests {
  OwnRequests({
    required this.load,
    required this.withdrawn,
    required this.now,
    required this.logger,
    required this.preferences,
  });

  final PageLoader<RequestEntry> load;
  final bool Function(TitleRequest request) withdrawn;

  /// What the service accepted but its list has yet to include.
  final _pending = <({int id, DateTime askedAt}), TitleRequest>{};

  /// How many local entries precede the service's first item, for the next page's offset.
  int get extra => _extra;
  int _extra = 0;

  final DateTime Function() now;
  final Logger logger;
  final PersonPreferences? preferences;
  final revision = Observable(0);

  /// Discover follows the first page. An open list also follows the pages around its highlight.
  final _watching = <Object, Duration?>{};
  late PagedList<RequestEntry> list = _newList();
  DateTime? _askedAt;
  bool _answered = false;
  Timer? _next;

  /// Before Home opens, other pages can ask but no automatic checks run.
  bool? _seen;

  List<RequestEntry> get entries => list.firstPage ?? const [];

  PagedList<RequestEntry> _newList() {
    late final PagedList<RequestEntry> page;
    page = PagedList(
      pageSize: pageSize,
      load: load,
      onFirstPage: (received) {
        if (page == list) {
          _askedAt = now();
          if (received) {
            _answered = true;
            _publish();
          } else {
            _plan();
          }
        }
      },
    );
    return page;
  }

  /// Leaves any answers on the way with the old account.
  void clear() {
    _next?.cancel();
    _askedAt = null;
    _answered = false;
    _pending.clear();
    _extra = 0;
    list = _newList();
    revision.value++;
  }

  set seen(bool value) {
    _seen = value;
    _plan();
  }

  /// Discover and the open list need news sooner than Home.
  void watch(Object page, {required bool visible, Duration? pace}) {
    if (visible == _watching.containsKey(page) && _watching[page] == pace) {
      return;
    }

    if (visible) {
      _watching[page] = pace;
    } else {
      _watching.remove(page);
    }
    _plan();
  }

  Duration? get _pace {
    if (!_answered && _askedAt != null) {
      return requestRefresh;
    }

    final today = now();
    final intervals = {for (final entry in entries) ?entry.refreshAfter(today), ..._watching.values.nonNulls};
    if (intervals.isEmpty) {
      return null;
    }

    if (_watching.isEmpty) {
      return intervals.contains(titleRefresh) ? const Duration(minutes: 1) : waitingLife;
    }

    return intervals.reduce((a, b) => a < b ? a : b);
  }

  void _plan() {
    _next?.cancel();
    if (_seen != true || list.isReadingFirst || _askedAt == null) {
      return;
    }

    if (_pace case final wait?) {
      _next = Timer(_askedAt!.add(wait).difference(now()), keepUp);
    }
  }

  void keepUp() {
    if (_pace != null) {
      unawaited(refresh());
    }
  }

  /// An action invalidates even a question already on the way.
  void changed(TitleRequest? sent) {
    if (sent != null) {
      accepted((request: sent, report: const Report()));
    }
    _pending.removeWhere((_, request) => withdrawn(request));
    if (list.drop((entry) => withdrawn(entry.request))) {
      _publish();
    }
    if (_seen == true || list.isReadingFirst || list.firstPage != null) {
      unawaited(refresh(afterChange: true));
    }
  }

  Future<void> ensure({bool opening = false}) async {
    if (_askedAt == null || opening && !_answered || now().difference(_askedAt!) >= (_pace ?? waitingLife)) {
      await refresh();
    }
  }

  Future<void> refresh({bool afterChange = false}) async {
    _next?.cancel();
    if (_seen == false) {
      return;
    }

    if (list.isReadingFirst && !afterChange) {
      return list.ensure(0);
    }

    try {
      await list.renew(firstOnly: !afterChange && _watching.isEmpty);
    } on Exception catch (error) {
      logger.debug('Nobody knows what they asked for: $error');
    }
  }

  /// Either the submission itself or the title after a lost reply confirmed this request.
  void accepted(RequestEntry entry) {
    final sent = entry.request;
    if (withdrawn(sent)) {
      return;
    }

    _pending[sent.key] = sent;
    final index = entries.indexWhere((known) => sent.isSame(known.request));
    if (index < 0) {
      _extra++;
      replace([entry, ...entries]);
    } else {
      replace([...entries]..[index] = entry);
    }
  }

  /// Keep what a title page learned since this read began. An accepted request stays
  /// until the list has it too, including any seasons just added to it.
  List<RequestEntry> reconcile(List<RequestEntry>? before, List<RequestEntry> answer) {
    final kept = answer.where((entry) => !withdrawn(entry.request));
    if (before == null) {
      return kept.toList();
    }

    for (final (:request, report: _) in kept) {
      final sent = _pending[request.key];
      if (sent != null && request.confirms(sent)) {
        _pending.remove(request.key);
      }
    }
    final latest = {
      for (final entry in entries)
        if (!before.contains(entry) || _pending.containsKey(entry.request.key)) entry.request.key: entry,
    };
    final result = [for (final entry in kept) latest.remove(entry.request.key) ?? entry];
    _extra = latest.length;
    return [...latest.values, ...result];
  }

  void replace(List<RequestEntry> items) {
    list.replaceFirst(items);
    _publish();
  }

  void _publish() {
    remember();
    revision.value++;
    _plan();
  }

  /// Some services keep the date of approval even after a download finishes. Remember the
  /// transition before filtering old entries for display, also across a restart.
  String keyOf(TitleRequest request) => '${request.askerId}/${request.id}/${request.askedAt.millisecondsSinceEpoch}';

  DateTime arrivalOf(RequestEntry entry) => switch (preferences?.arrivals.value[keyOf(entry.request)]) {
    {'at': final int at} => DateTime.fromMillisecondsSinceEpoch(at),
    _ => entry.request.changedAt,
  };

  bool isNew(TitleRequest request) => switch (preferences?.arrivals.value[keyOf(request)]) {
    {'new': true} => true,
    _ => false,
  };

  void remember([Iterable<TitleRequest> shown = const []]) {
    final settings = preferences;
    if (settings == null || list.firstPage == null) {
      return;
    }

    final old = settings.arrivals.value;
    final time = now().millisecondsSinceEpoch;
    final since = switch (old['since']) {
      final int start => start,
      _ => time,
    };
    final cutoff = time - recentRequestAge.inMilliseconds;
    final told = shown.map(keyOf).toSet();
    // An arrival can leave the first page and come back after a withdrawal.
    final next = <String, Object?>{
      'since': since,
      for (final MapEntry(:key, :value) in old.entries)
        if (value case {'told': true}) key: value else if (value case {'at': final int at} when at > cutoff) key: value,
    };
    for (final entry in entries) {
      final key = keyOf(entry.request);
      if (old[key] case {'told': true}) {
        continue;
      }

      final changed = entry.request.changedAt.millisecondsSinceEpoch;
      if (entry.standing.isUnderWay) {
        next[key] ??= {'waiting': changed};
      } else if (entry.standing == Standing.there) {
        final (at, fresh) = switch (old[key]) {
          {'at': final int at, 'new': final bool fresh} => (at, fresh),
          {'waiting': final int previous} => (changed <= previous ? time : changed, true),
          _ => (changed, old.isNotEmpty && changed > since),
        };
        if (at > cutoff) {
          next[key] = {
            'at': at,
            'new': fresh && settings.announcesArrivals.value && !told.contains(key),
            if (told.contains(key)) 'told': true,
          };
        }
      }
    }
    if (!isSameJson(old, next)) {
      settings.arrivals.value = next;
    }
  }
}
