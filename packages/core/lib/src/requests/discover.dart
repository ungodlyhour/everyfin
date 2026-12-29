import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/paged_list.dart';
import '../library/shelf.dart';
import '../observable.dart';
import '../ports.dart';
import 'mixed_suggestions.dart';
import 'outside_item.dart';
import 'requests.dart';
import 'seerr_connection.dart';
import 'standing.dart';

/// The rows of the page of what there is elsewhere. Kept so that they are still there when someone comes back to them.
class Discover {
  Discover({required SeerrConnection connection, required Requests requests, required Logger logger, this.mixed})
    : _connection = connection,
      _requests = requests,
      _logger = logger {
    mixed?.row.listen((_) => _arrange());
    connection.state.listen(_onState);
    requests.own.revision.listen((_) => _receive());
    connection.moves.listen((_) => _reset());
    connection.rights.listen((_) => _lists.removeWhere((filter, _) => !filter.allows(connection.person)));
    requests.waiting.listen((_) => _onCount());
    requests.acts.listen((_) => _onAct());
    requests.cards.revision.listen((_) => _onCard());
  }

  /// What someone looks for first in what they asked for. Between those that stand the same, the newest.
  static const _ownOrder = [
    Standing.there,
    Standing.loading,
    Standing.approved,
    Standing.waiting,
    Standing.declined,
    Standing.failed,
  ];

  /// What is only news for a while.
  static const _passing = {Standing.there, Standing.declined};

  final SeerrConnection _connection;
  final Requests _requests;
  final Logger _logger;

  final shelves = Shelves();
  final MixedSuggestions? mixed;

  /// Those that whoever runs the service set up. Null until the first answer.
  List<Shelf>? _rows;
  DateTime? _askedAt;
  Future<void>? _loading;
  int _turn = 0;

  /// Only there while they have something in them.
  _RequestRow? _waiting;
  _RequestRow? _own;
  final own = Observable<Shelf?>(null);

  /// In display order. The first page of the list itself is newest first.
  List<RequestEntry> get entries {
    final since = _requests.now().subtract(recentRequestAge);
    return [
      for (final standing in _ownOrder)
        for (final entry in _requests.own.entries)
          if (entry.standing == standing &&
              (!_passing.contains(standing) || _requests.own.arrivalOf(entry).isAfter(since)) &&
              !_requests.isSettled(entry.request))
            entry,
    ];
  }

  /// What the rows of requests were last taken from.
  final _lists = <RequestFilter, PagedList<RequestEntry>>{};

  /// Asks which rows there are. With rows from before it is done at once, and renews them behind when they are old.
  Future<void> load() async {
    // Someone who was signed out has to hear of it.
    if (_rows == null || _connection.state.value != SeerrState.on) {
      return _loadRows();
    }

    unawaited(mixed?.load());
    unawaited(
      _isOld
          ? _renew()
          : Future.wait([
              _requests.countWaiting(),
              shelves.reload(const {ShelfKind.waitingRequests}),
              ensureOwn(),
            ]),
    );
  }

  void revisit() {
    if (_rows != null && _isOld) {
      unawaited(_renew());
    }
    mixed?.checkDay();
  }

  bool get _isOld => _requests.now().difference(_askedAt!) >= discoverLife;

  Future<void> _renew() async {
    try {
      await _loadRows();
      await shelves.renew();
    } on Exception catch (error) {
      _logger.debug('The rows from before have to do: $error');
    }
  }

  Future<void> _loadRows() {
    final turn = _turn;
    return _loading ??= _getRows(turn).whenComplete(() {
      if (turn == _turn) {
        _loading = null;
      }
    });
  }

  /// Everything at once, with what they could do before. That can have changed since.
  Future<void> _getRows(int turn) async {
    final couldDecide = _connection.person?.canDecide;
    unawaited(_connection.prepare());
    if (_rows == null && _requests.waiting.value > 0) {
      _waiting = _newWaiting();
      unawaited(_waiting!.shelf.ensure());
    }
    final rows = _openRows();
    await Future.wait([rows, _connection.refresh(), _requests.countWaiting(), ensureOwn()]);
    if (couldDecide != null && couldDecide != _connection.person?.canDecide) {
      await _requests.countWaiting();
    }
    if (turn == _turn && _connection.state.value == SeerrState.on) {
      _rows = await rows;
      unawaited(mixed?.load());
      _askedAt = _requests.now();
      _arrange();
    }
  }

  Future<List<Shelf>> _openRows() async => [
    for (final row in await _connection.runWithoutPictures((service) => service.getRows())) _requests.newShelf(row),
  ];

  Future<void> renewSuggestions() => Future.wait([refreshOwn(), ?mixed?.load(renew: true)]);

  /// After something was asked for or decided. A row that has nothing left goes.
  Future<void> reloadRequests() => Future.wait([
    shelves.reload(const {ShelfKind.waitingRequests}),
    refreshOwn(),
  ]);

  Future<void> ensureOwn() => _requests.own.ensure();

  Future<void> refreshOwn() async {
    await _requests.own.refresh();
    if (_own?.shelf.items.value != null) {
      await _own!.shelf.ensure();
    }
  }

  void _receive() {
    final previous = _own;
    _own = entries.isEmpty ? null : previous ?? _newOwn();
    if (_own != null && _own == previous) {
      unawaited(_own!.shelf.renew());
    }
    own.value = _own?.shelf;
    _arrange();
  }

  Future<List<RequestEntry>> _startList(RequestFilter filter, {required int limit}) async {
    final turn = _turn;
    final list = _requests.newRequestList(filter);
    final entries = await list.take(limit);
    if (turn == _turn && filter.allows(_connection.person)) {
      _lists[filter] = list;
    }
    return entries;
  }

  /// Keep the current lines visible while renewing an old answer.
  PagedList<RequestEntry> openList(RequestFilter filter) {
    if (filter == RequestFilter.own) {
      unawaited(_requests.own.ensure(opening: true));
      return _requests.own.list;
    }

    final list = _lists.putIfAbsent(filter, () => _requests.newRequestList(filter));
    _requests.renewList(list, filter);
    return list;
  }

  void _arrange() {
    final rows = _rows;
    if (rows == null) {
      return;
    }

    if (_requests.waiting.value > 0) {
      _waiting ??= _newWaiting();
    } else {
      // Shelves can still be showing this row until the next one loads.
      _waiting?.shelf.items.value = const [];
      _waiting = null;
    }
    shelves.show([?_waiting?.shelf, ?_own?.shelf, ?mixed?.row.value, ...rows]);
  }

  /// It first asks everything that downloads for it, which can take long.
  _RequestRow _newWaiting() => _RequestRow(
    ShelfKind.waitingRequests,
    ask: () => _startList(RequestFilter.waiting, limit: shelfLimit),
    requests: _requests,
    logger: _logger,
  );

  _RequestRow _newOwn() =>
      _RequestRow(ShelfKind.ownRequests, ask: () async => entries, requests: _requests, logger: _logger);

  void _onState(SeerrState state) {
    if (state != SeerrState.on) {
      _reset();
    }
  }

  void _reset() {
    _turn++;
    _loading = null;
    _rows = _waiting = _own = null;
    own.value = null;
    _lists.clear();
    shelves.show(const []);
  }

  /// Somebody asked for something, or decided, wherever that was.
  void _onCount() {
    _arrange();
    unawaited(shelves.reload(const {ShelfKind.waitingRequests}));
  }

  void _onAct() {
    _waiting?.dropSettled();
    _own?.dropSettled();
    if (_rows != null || _loading != null) {
      unawaited(shelves.reload(const {ShelfKind.waitingRequests}));
    }
  }

  void _onCard() {
    _waiting?.fill();
    _own?.fill();
  }

  /// What stands behind a card of the row that waits.
  RequestEntry? waitingFor(BaseItemDto item) => _waiting?.entries[item.id];

  /// The title page may have heard of an approval since the list came.
  RequestEntry? ownFor(BaseItemDto item) {
    final entry = entries.where((entry) => entry.request.title == item.outside).firstOrNull;
    if (entry != null && entry.standing == Standing.waiting) {
      final report = _requests.reportOf(item);
      for (final request in report.requests) {
        if (request.isSame(entry.request) && request.status == RequestStatus.approved) {
          return (request: request, report: report);
        }
      }
    }
    return entry;
  }
}

/// A row of titles that were asked for. One of which there are several requests is one card, about the first. It is
/// there as soon as the requests are, and the names follow.
class _RequestRow {
  _RequestRow(
    ShelfKind kind, {
    required Future<List<RequestEntry>> Function() ask,
    required Requests requests,
    required Logger logger,
  }) : _ask = ask,
       _requests = requests {
    shelf = Shelf(id: kind.name, kind: kind, isLazy: true, logger: logger, load: _load)
      // One can come just before the row does.
      ..items.listen((_) => fill());
  }

  final Future<List<RequestEntry>> Function() _ask;
  final Requests _requests;
  late final Shelf shelf;

  /// By the id of the card.
  Map<String?, RequestEntry> entries = const {};
  int _attempt = 0;

  /// They go at once, because the next answer can take long.
  void dropSettled() {
    final cards = shelf.items.value ?? const [];
    final left = [
      for (final card in cards)
        if (entries[card.id] case final entry? when !_requests.isSettled(entry.request)) card,
    ];
    if (left.length < cards.length) {
      shelf.items.value = left;
    }
  }

  /// Puts in the cards that have come since.
  void fill() {
    final cards = shelf.items.value ?? const [];
    final filled = [for (final card in cards) _requests.cards[card.outside!] ?? card];
    if (cards.indexed.any((at) => !identical(at.$2, filled[at.$1]))) {
      shelf.items.value = filled;
    }
  }

  Future<List<BaseItemDto>> _load() async {
    final attempt = ++_attempt;
    final titles = <OutsideRef, RequestEntry>{};
    for (final entry in await _ask()) {
      if (titles.length < shelfLimit && !_requests.isSettled(entry.request)) {
        titles.putIfAbsent(entry.request.title, () => entry);
      }
    }
    if (attempt == _attempt) {
      entries = {for (final MapEntry(:key, :value) in titles.entries) outsideId(key.kind, key.number): value};
      _requests.cards
        ..retry(titles.keys)
        ..want(shelf.kind, titles.keys);
    }
    return [for (final title in titles.keys) _requests.cards[title] ?? newNameless(title)];
  }
}
