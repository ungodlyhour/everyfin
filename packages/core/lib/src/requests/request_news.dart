import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/home.dart';
import '../library/item_abilities.dart';
import '../library/item_facts.dart';
import '../library/library.dart';
import '../library/shelf.dart';
import '../observable.dart';
import '../ports.dart';
import '../preferences.dart';
import 'discover.dart';
import 'outside_item.dart';
import 'requests.dart';
import 'seerr_connection.dart';
import 'standing.dart';

typedef RequestArrival = ({TitleRequest request, BaseItemDto item});

/// The part of the person's requests that belongs on Home. Only Jellyfin can say whether
/// an arrival is theirs to watch and whether they have begun it.
class RequestNews {
  RequestNews({
    required this.discover,
    required this.requests,
    required this.connection,
    required this.home,
    required this.preferences,
    required this.library,
    required this.logger,
  });

  final Discover discover;
  final Requests requests;
  final SeerrConnection connection;
  final Home home;
  final PersonPreferences preferences;
  final Library library;
  final Logger logger;

  final _stops = <void Function()>[];
  final _arrived = <String, BaseItemDto>{};
  final _unnamed = <OutsideRef>{};
  final revision = Observable(0);
  int _owners = 0;
  Timer? _expiry;
  Timer? _retry;
  int _turn = 0;
  bool _seen = false;

  bool get _active => _seen && home.isUp.value && connection.state.value == SeerrState.on;

  /// The old and new navigators briefly overlap when the language changes.
  void start({required bool seen}) {
    if (++_owners > 1) {
      return;
    }

    _stops.addAll([
      home.isUp.listen((_) => _start()),
      connection.state.listen((_) => _start()),
      connection.moves.listen((_) => _start()),
      requests.own.revision.listen((_) => _update()),
      preferences.announcesArrivals.listen((_) => requests.own.remember()),
      requests.cards.revision.listen((_) {
        if (_unnamed.any((title) => requests.cards[title]?.name != null)) {
          _update();
        } else {
          _show(fillOnly: true);
        }
      }),
      preferences.hasHomeRequests.listen((_) => _show()),
      library.revision.listen((_) {
        final change = library.change;
        if (change.isContent || change.isAbout(_arrived.values)) {
          _arrived.clear();
          _update();
        }
      }),
    ]);
    _seen = seen;
    requests.cards.isPaused = !seen;
    _start();
  }

  void hide() {
    _seen = false;
    requests.cards.isPaused = true;
    _cancel();
  }

  void show() {
    _seen = true;
    requests.cards.isPaused = false;
    _start(again: true);
  }

  void _cancel() {
    _turn++;
    requests.own.seen = false;
    _unnamed.clear();
    _expiry?.cancel();
    _retry?.cancel();
    requests.cards.want(this, const []);
  }

  void stop() {
    if (--_owners > 0) {
      return;
    }

    hide();
    for (final stop in _stops) {
      stop();
    }
    _stops.clear();
  }

  void _start({bool again = false}) {
    if (!_active) {
      _cancel();
      _arrived.clear();
      home.requests.show(null, offered: SeerrState.withPage.contains(connection.state.value));
      return;
    }

    requests.own.seen = true;
    _update();
    unawaited(again ? requests.own.refresh() : requests.own.ensure());
  }

  List<RequestArrival> get pending {
    if (!_active || !preferences.announcesArrivals.value) {
      return const [];
    }

    return [
      for (final entry in discover.entries.where(_isRecent))
        if ((entry.request.askerId == 0 || entry.request.askerId == connection.person?.id) &&
            requests.own.isNew(entry.request))
          if (_arrived[requests.own.keyOf(entry.request)] case final item?) (request: entry.request, item: item),
    ];
  }

  void told(List<RequestArrival> arrivals) => requests.own.remember(arrivals.map((arrival) => arrival.request));

  bool _isRecent(RequestEntry entry) =>
      entry.standing == Standing.there &&
      requests.own.arrivalOf(entry).isAfter(requests.now().subtract(recentArrivalAge)) &&
      entry.request.status != RequestStatus.declined &&
      entry.request.status != RequestStatus.failed;

  void _update() {
    if (requests.own.list.firstPage == null) {
      _arrived.clear();
      home.requests.show(null, offered: false);
    }
    if (!_active) {
      return;
    }

    _unnamed.clear();
    _expiry?.cancel();
    _retry?.cancel();
    final recent = discover.entries.where(_isRecent).toList();
    if (recent.isNotEmpty) {
      final first = recent.map(requests.own.arrivalOf).reduce((a, b) => a.isBefore(b) ? a : b);
      _expiry = Timer(first.add(recentArrivalAge).difference(requests.now()), _update);
    }
    _arrived.removeWhere((id, _) => !recent.any((entry) => requests.own.keyOf(entry.request) == id));
    _show();
    unawaited(_check(recent, ++_turn));
  }

  Future<void> _check(List<RequestEntry> recent, int turn) async {
    for (final entry in recent) {
      if (!_active || turn != _turn) {
        return;
      }

      final key = requests.own.keyOf(entry.request);
      if (_arrived.containsKey(key)) {
        continue;
      }

      try {
        final item = await requests.findArrival(entry);
        if (!_active || turn != _turn) {
          return;
        }

        if (item != null && item.canPlay) {
          _arrived[key] = item;
        } else if (entry.report.serverId == null && requests.cards[entry.request.title]?.name == null) {
          _unnamed.add(entry.request.title);
        }
      } on Exception catch (error) {
        logger.debug('The arrival is not confirmed: $error');
      }
    }
    if (!_active || turn != _turn) {
      return;
    }

    if (recent.length > _arrived.length) {
      // A scan, or the name we need to find it, may still be missing.
      _retry = Timer(const Duration(minutes: 1), _update);
    }
    if (recent.isNotEmpty) {
      _show();
    }
    if (pending.isNotEmpty) {
      revision.value++;
    }
  }

  bool _wanted(RequestEntry entry) {
    if (requests.isSettled(entry.request)) {
      return false;
    }

    if (entry.standing.isUnderWay) {
      return true;
    }

    final item = _arrived[requests.own.keyOf(entry.request)];
    return _isRecent(entry) &&
        item != null &&
        !item.isPlayed &&
        !item.isInProgress &&
        (item.userData?.playedPercentage ?? 0) == 0 &&
        !home.begun.contains(item.id);
  }

  List<BaseItemDto> _shown = const [];

  void _show({bool fillOnly = false}) {
    if (!_active) {
      return;
    }

    final titles = {
      if (preferences.hasHomeRequests.value)
        for (final entry in discover.entries.where(_wanted)) entry.request.title,
    }.take(shelfLimit).toList();
    if (!fillOnly) {
      requests.cards.want(this, titles);
    }
    final cards = [for (final title in titles) requests.cards[title] ?? newNameless(title)];
    if (fillOnly &&
        cards.length == _shown.length &&
        cards.indexed.every(
          (pair) => pair.$2 == _shown[pair.$1] || pair.$2.name == null && _shown[pair.$1].name == null,
        )) {
      return;
    }

    _shown = cards;
    home.requests.show(
      cards.isEmpty ? null : Shelf.of(cards, id: Home.requestsId, kind: ShelfKind.ownRequests),
      offered: true,
    );
  }
}
