import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../observable.dart';
import 'outside_facts.dart';
import 'outside_item.dart';
import 'requests.dart';
import 'seerr_connection.dart';
import 'standing.dart';

enum _Need { title, allowance }

/// The page of something outside while it is open: what is on it, and when that has to be asked for again.
class OutsideVisit {
  /// With what is [shown] already, for a page that somebody comes back to.
  OutsideVisit(
    this.item, {
    required Requests requests,
    required SeerrConnection connection,
    required void Function(BaseItemDto? ours) onArrival,
    OutsideFacts? shown,
    Future<void>? Function()? untilFree,
  }) : _requests = requests,
       _onArrival = onArrival,
       _facts = shown,
       _untilFree = untilFree {
    _stops = [
      requests.revision.listen((_) => _compare()),
      connection.state.listen((state) => state == SeerrState.on ? _askAgain() : null),
      // It can end long after someone stopped waiting for it. After a no the page may have been behind.
      if (item.type != BaseItemKind.person) ...[
        requests.watchTitle(item.outside!, (changed, sent) {
          if (changed == item.outside) {
            _pending = sent;
            _askAgain();
          } else if (_facts?.allowance.limit != null) {
            _needed ??= _Need.allowance;
            reload.value++;
          }
        }),
        connection.moves.listen((_) {
          _pending = null;
          _askAgain();
        }),
      ],
    ];
  }

  final BaseItemDto item;
  final Requests _requests;

  /// Told what the library has of it, once, before the page shows anything.
  final void Function(BaseItemDto? ours) _onArrival;

  /// For a page where a new answer must not put another button under a finger. Null while there is none.
  final Future<void>? Function()? _untilFree;
  late final List<void Function()> _stops;

  /// Goes up whenever the page has to [load] again.
  final reload = Observable(0);

  /// What is on the page.
  OutsideFacts? _facts;

  /// What has changed since then.
  _Need? _needed;

  /// The request the service accepted but has not yet shown on the page.
  TitleRequest? _pending;
  Future<OutsideFacts>? _asking;
  bool _isOver = false;

  void close() {
    _isOver = true;
    for (final stop in _stops) {
      stop();
    }
  }

  void _askAgain() {
    _needed = _Need.title;
    reload.value++;
  }

  Duration? get _pace =>
      _facts!.title.refreshAfter(_requests.now(), pending: _pending) ??
      (_needed == _Need.title ? requestRefresh : null);

  /// How long to wait before the next [keepUp], for a page with facts on it.
  Duration get pace => _pace ?? requestRefresh;

  void keepUp() {
    if (_asking == null && _pace != null) {
      _askAgain();
    }
  }

  /// Something else may know better by now, such as the menu of a card, or a request that was still on its way when
  /// the page asked.
  void _compare() {
    final shown = _facts?.title;
    if (shown != null &&
        _asking == null &&
        summarize(shown.normal, shown.in4k).standing != _requests.reportOf(item).standing) {
      _askAgain();
    }
  }

  Future<OutsideFacts> load() => _asking ??= _read().whenComplete(() => _asking = null);

  Future<OutsideFacts> _read() async {
    final shown = _facts;
    // Only a change while waiting needs a second look. Each network call has its own deadline.
    while (true) {
      final turn = reload.value;
      final OutsideFacts facts;
      try {
        if (shown != null && _needed == _Need.allowance) {
          final allowance = await _requests.getAllowance(item.outside!.kind);
          facts = (title: shown.title, me: shown.me, allowance: allowance);
        } else {
          facts = await _requests.getFacts(item, shown: shown?.title);
        }
      } on Exception {
        if (!_isOver && turn != reload.value) {
          continue;
        }
        rethrow;
      }
      if (!_isOver) {
        await _untilFree?.call();
      }
      if (_isOver) {
        return facts;
      }
      if (turn != reload.value) {
        continue;
      }

      final title = facts.title;
      if (shown == null) {
        _onArrival(title.inLibrary);
      }
      if (_pending case final sent? when !title.stillWaitingFor(sent)) {
        _pending = null;
      }
      // Check an unexplained gap once even when the request was made elsewhere.
      final gap =
          (shown?.title.isUnderWay ?? false) &&
          title.inLibrary == null &&
          title.normal.standing == Standing.free &&
          title.in4k.standing == Standing.free;
      _needed = gap ? _Need.title : null;
      return _facts = facts;
    }
  }

  Future<BaseItemDto> loadPerson() async {
    final person = await _requests.getPerson(item);
    if (!_isOver) {
      _onArrival(person.isOutside ? null : person);
    }
    return person;
  }
}
