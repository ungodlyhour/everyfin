import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/paged_list.dart';
import 'outside_item.dart';
import 'requests.dart';
import 'standing.dart';
import 'title_cards.dart';

/// A list of requests and the highlight in it.
class RequestLines {
  RequestLines(this.list, this._requests) {
    _cards.retry(_titlesInSight);
    follow();
  }

  /// How many lines there can be in sight on one side of the highlight.
  static const _reach = 8;

  final PagedList<RequestEntry> list;
  final Requests _requests;

  TitleCards get _cards => _requests.cards;

  int get index => _index;
  int _index = 0;

  /// The highlighted request, to find it again when others come or go around it.
  int? _id;

  int get count => list.total ?? 0;

  void close() => _cards.want(this, const []);

  /// Nearest to the highlight first.
  Iterable<OutsideRef> get _titlesInSight => [
    for (var distance = 0; distance <= _reach; distance++)
      for (final index in {_index + distance, _index - distance}) ?list[index]?.request.title,
  ];

  /// After a change of the list. The highlight stays on its request. When that is gone, the next one has it.
  void follow() {
    final near = _index.clamp(0, count == 0 ? 0 : count - 1);
    _index = _id == null ? near : list.find((entry) => entry.request.id == _id, near: near) ?? near;
    _id = list[_index]?.request.id;
    // Without lines nothing else would ask.
    unawaited(list.ensure(_index));
    _cards.want(this, _titlesInSight);
  }

  void highlight(int index) {
    _index = index;
    final entry = list[index];
    _id = entry?.request.id;
    // Moving on is also a reason to ask again for what failed.
    unawaited(list.retry(index));
    _cards
      ..retry([?entry?.request.title])
      ..want(this, _titlesInSight);
  }

  /// The fastest changing request in the pages around the highlight sets it. Null when nothing changes by itself.
  Duration? get pace {
    final now = _requests.now();
    for (final after in [titleRefresh, requestRefresh, searchRefresh]) {
      if (list.find((entry) => entry.refreshAfter(now) == after, near: _index) != null) {
        return after;
      }
    }
    return null;
  }

  BaseItemDto? cardAt(int index) => switch (list[index]) {
    final entry? => _cards[entry.request.title] ?? newNameless(entry.request.title),
    null => null,
  };

  /// Whether OK on it asks for a yes or no. A film that is there already can still wait for one.
  bool isToDecide(RequestEntry entry) =>
      (_requests.person?.canDecide ?? false) &&
      entry.request.status == RequestStatus.waiting &&
      !_requests.isSettled(entry.request);
}
