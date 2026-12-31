import 'package:jellyfin_api/jellyfin_api.dart';

import 'outside_facts.dart';
import 'requests.dart';
import 'standing.dart';

/// The page about a request while it is open, for whoever decides.
class RequestVisit {
  RequestVisit(this._card, this._opened, this._requests);

  final BaseItemDto _card;
  final RequestEntry _opened;
  final Requests _requests;
  OutsideFacts? _facts;
  int _turn = 0;

  /// From the press until the page goes. It keeps its looks for as long.
  bool isDeciding = false;

  Future<OutsideFacts> load() async {
    final turn = ++_turn;
    final facts = await _requests.getFacts(_card);
    if (turn != _turn) {
      return facts;
    }

    _facts = facts;
    if (isOver) {
      _requests.noteDecided(_opened.request);
    }
    return facts;
  }

  /// What it is about.
  BaseItemDto get item => _facts?.title.item ?? _requests.cards[_opened.request.title] ?? _card;

  RequestEntry get entry => _found ?? _opened;

  /// As it stands now: more seasons can have been added since the list came that the page was opened from. Null when the
  /// service does not have it any more.
  RequestEntry? get _found {
    final title = _facts?.title;
    if (title == null || !title.isAnswered) {
      return _opened;
    }

    final report = title.report(is4k: _opened.request.is4k);
    final request = report.requests.where(_opened.request.isSame).firstOrNull;
    return request == null ? null : (request: request, report: report);
  }

  /// Whether somebody has decided it since then, or this person did and had left before the answer came.
  bool get isOver {
    final request = _found?.request;
    return request?.status != RequestStatus.waiting || (!isDeciding && _requests.isSettled(request!));
  }
}
