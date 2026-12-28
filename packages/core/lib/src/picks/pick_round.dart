import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../constants.dart';
import '../library/item_source.dart';
import '../library/library.dart';
import '../limits/time_today.dart';
import '../observable.dart';
import '../ports.dart';
import 'pick.dart';

enum PickPhase {
  /// Nobody but the one who is signed in is there yet.
  alone,
  looking,
  ready,

  /// The server has not said what suits them, and [PickState.failure] says why.
  failed,
}

/// What a round has found so far.
class PickState {
  const PickState(this.phase, {this.picks = const [], this.from = 0, this.hasMore = false, this.failure});

  final PickPhase phase;

  /// All of them, in an order that stays.
  final List<Pick> picks;

  /// Where the handful begins that is looked at.
  final int from;

  /// Whether the server has more than these.
  final bool hasMore;

  /// Why nothing has come, or nothing more than these when there are some.
  final Exception? failure;

  /// As many as can be taken in at a glance.
  List<Pick> get handful => [...picks.skip(from).take(handfulOfPicks)];

  /// Whether there are others than those of the [handful].
  bool get hasOthers => hasMore || picks.length > handfulOfPicks;
}

/// People in front of this device who look for something that suits all of them. Each comes in with their own sign-in,
/// and everything about what suits them is up to the server.
class PickRound {
  PickRound({
    required this.host,
    required List<Account> others,
    required JellyfinClient Function(Account account) clientOf,
    required Library library,
    required bool hasLimits,
    required void Function(List<Account> people) onFound,
    required void Function() onGone,
    required void Function(Account account) onRefused,
    required Logger logger,
  }) : _clientOf = clientOf,
       _library = library,
       _hasLimits = hasLimits,
       _onFound = onFound,
       _onGone = onGone,
       _onRefused = onRefused,
       _logger = logger,
       people = Observable(List.unmodifiable([host, ...others])) {
    unawaited(look());
  }

  static const _address = '/everyfin/api/picks/1';
  static const _timeAddress = '/everyfin/api/limits/1/me';

  /// Whoever is signed in, and plays what they choose.
  final Account host;
  final JellyfinClient Function(Account account) _clientOf;
  final Library _library;
  late final _titles = ItemSource(_clientOf(host), fields: describedFields);

  /// Whether the server knows limits of time, so that anybody could have one.
  final bool _hasLimits;

  /// Called with everybody whom something was found for.
  final void Function(List<Account> people) _onFound;

  /// The server has no such feature any more.
  final void Function() _onGone;

  /// The server does not know the sign-in of somebody any more.
  final void Function(Account account) _onRefused;
  final Logger _logger;

  /// Everybody who is there, with the [host] first.
  final Observable<List<Account>> people;
  final state = Observable(const PickState(PickPhase.looking));
  final wish = Observable<PickWish>((kind: PickKind.film, longest: null));

  /// How it stands with the time of whoever has the least left today. Null while nobody has a limit.
  final time = Observable<TimeToday?>(null);

  /// Whoever the server has said is in the round, which has this [_id] there.
  final _arrived = <String>{};

  /// Whoever has asked to be let in, until the server has said that they are out. An answer can get lost.
  final _admitted = <String, Account>{};
  String? _id;

  /// Whoever comes and goes does so one after another, or somebody who has just left could be back.
  Future<void> _gathering = Future.value();
  int _attempt = 0;

  /// Where the server goes on. Null when it has nothing more.
  int? _next = 0;
  Future<void>? _loading;

  /// Whether somebody has come to the end of what there is, and waits.
  bool _isAwaited = false;
  bool _isClosed = false;

  /// For whoever plays something for them. Null before the server has opened the round.
  String? get id => _id;

  /// Whether nobody looks at it any more.
  bool get isClosed => _isClosed;

  /// Who looks for what right now, to compare it with later. Once somebody has come or gone it is another one for good.
  Object get choice => (people.value, wish.value);

  bool has(Account account) => people.value.any((other) => other.id == account.id);

  /// Whoever is in has to have said that it is them.
  void add(Account account) {
    if (!has(account)) {
      _change([...people.value, account]);
    }
  }

  void leave(Account account) {
    if (has(account) && account.id != host.id) {
      _change([...people.value.where((other) => other.id != account.id)]);
    }
  }

  void _change(List<Account> next) {
    people.value = List.unmodifiable(next);
    unawaited(look());
  }

  /// Another [kind] begins with any length, as series have others than films.
  void choose({PickKind? kind, Duration? Function()? longest}) {
    final now = wish.value;
    final next = (
      kind: kind ?? now.kind,
      longest: longest == null ? (kind == null || kind == now.kind ? now.longest : null) : longest(),
    );
    if (next != now) {
      wish.value = next;
      unawaited(look());
    }
  }

  /// Looks for what suits these people, from the beginning. While there is only one of them that is for the server alone,
  /// which has to look through all that somebody may see: it is ready for the next one then.
  Future<void> look() async {
    final attempt = ++_attempt;
    _next = 0;
    _loading = null;
    state.value = PickState(people.value.length < 2 ? PickPhase.alone : PickPhase.looking);
    unawaited(_askTime(attempt));
    try {
      await _load(attempt);
    } on Exception catch (error, stack) {
      if (_isOver(attempt)) {
        return;
      }

      _logger.error('Nobody knows what suits these people', error, stack);
      if (state.value.phase == PickPhase.looking) {
        _fail(error);
      }
    }
  }

  /// Goes on to the next handful, and from the last one to the first again. Returns whether these are others than those
  /// that were there before.
  Future<bool> showOthers() async {
    final PickState(:phase, :picks, :from, :hasMore, :hasOthers) = state.value;
    if (phase != PickPhase.ready || !hasOthers) {
      return true;
    }

    final next = from + handfulOfPicks;
    if (next < picks.length || !hasMore) {
      _show(PickPhase.ready, from: next < picks.length ? next : 0);
      prepare();
      return next < picks.length;
    }

    final attempt = _attempt;
    _show(PickPhase.looking, from: next);
    try {
      await _load(attempt);
      return _isOver(attempt) || state.value.from > 0 || state.value.picks.firstOrNull != picks.first;
    } on Exception catch (error) {
      if (_isOver(attempt)) {
        return true;
      }

      _fail(error, from: from);
      rethrow;
    }
  }

  /// Has more ready for whoever is about to see the next handful, or the one after that at [index]. Behind the last one they
  /// wait for it, and [PickState.failure] says when it does not come. Asking again tries again.
  void prepare([int? index]) {
    final PickState(:phase, :picks, :from, :hasMore, :failure) = state.value;
    final seen = index == null ? from + handfulOfPicks : index + 1;
    _isAwaited = index != null && index >= picks.length;
    if (phase == PickPhase.ready && hasMore && seen + handfulOfPicks > picks.length) {
      failure == null ? null : _show(PickPhase.ready);
      unawaited(_loadAhead(_attempt));
    }
  }

  Future<void> _loadAhead(int attempt) async {
    try {
      await _load(attempt);
    } on Exception catch (error) {
      _logger.debug('Nobody knows what else suits them: $error');
      final PickState(:phase, :picks) = state.value;
      // Whoever has asked for others meanwhile hears of it as well.
      if (!_isOver(attempt) && (phase == PickPhase.ready || picks.isEmpty)) {
        _fail(error);
      }
    }
  }

  /// Takes out what somebody has begun.
  void drop(Pick pick) {
    final PickState(:phase, :picks, :from) = state.value;
    final left = [...picks.where((other) => other.item.id != pick.item.id)];
    if (left.length < picks.length) {
      _show(phase, picks: left, from: from < left.length ? from : 0);
      prepare();
    }
  }

  void _show(PickPhase phase, {List<Pick>? picks, int? from, Exception? failure}) => state.value = PickState(
    phase,
    picks: picks ?? state.value.picks,
    from: from ?? state.value.from,
    hasMore: _next != null,
    failure: failure,
  );

  /// What was there before stays, unless it was of a round that is over.
  void _fail(Exception error, {int? from}) => state.value.picks.isEmpty
      ? state.value = PickState(PickPhase.failed, failure: error)
      : _show(PickPhase.ready, from: from, failure: error);

  bool _isOver(int attempt) => _isClosed || attempt != _attempt;

  /// The next ones, which more than one may wait for.
  Future<void> _load(int attempt) {
    if (_loading case final Future<void> loading) {
      return loading;
    }

    final loading = _loadMore(attempt);
    _loading = loading;
    void end() => _loading = _loading == loading ? null : _loading;
    unawaited(
      loading.then((_) {
        end();
        // Few of them may have suited.
        _isOver(attempt) ? null : prepare();
      }, onError: (_) => end()),
    );
    return loading;
  }

  Future<void> _loadMore(int attempt) async {
    var isNew = _id == null;
    while (!_isOver(attempt) && _next != null) {
      final said = await _ask(attempt);
      if (_isOver(attempt)) {
        return;
      }

      if (said == null) {
        if (isNew) {
          throw const FormatException('The round is over as soon as it is there');
        }

        // The server has started again, or nobody has asked for half an hour. Another round has other titles, and nobody
        // has asked for others while there are some to look at.
        final isReady = state.value.phase == PickPhase.ready;
        if (isReady && !_isAwaited) {
          throw const FormatException('The round is over');
        }

        _forget();
        isNew = true;
        _next = 0;
        _show(isReady ? PickPhase.looking : state.value.phase, picks: const [], from: 0);
        continue;
      }

      final found = await _describe(said.titles);
      if (_isOver(attempt)) {
        return;
      }

      _next = said.next;
      final PickState(:phase, :picks, :from) = state.value;
      if (phase == PickPhase.alone) {
        return;
      }

      if (found.isNotEmpty || _next == null) {
        final all = [...picks, ...found];
        _show(PickPhase.ready, picks: all, from: from < all.length ? from : 0);
        return picks.isEmpty ? _onFound(people.value) : null;
      }
    }
  }

  void _forget() {
    _id = null;
    _arrived.clear();
    _admitted.clear();
  }

  /// Null when there is no such round any more.
  Future<({List<PickAnswer> titles, int? next})?> _ask(int attempt) async {
    try {
      final id = await _gather();
      if (id == null || _isOver(attempt)) {
        return null;
      }

      final (:kind, :longest) = wish.value;
      final said = await _clientOf(
        host,
      ).send('GET', '$_address/$id/titles', query: {'kind': kind.name, 'minutes': longest?.inMinutes, 'from': _next});
      return switch (said) {
        {'state': 'gone'} => null,
        {'state': 'ready', 'titles': final List<Object?> titles, 'next': final int? next} => (
          titles: [...titles.map(PickAnswer.read)],
          next: next,
        ),
        _ => throw FormatException('No titles of the plugin: $said'),
      };
    } on RequestRejected catch (error) {
      if (error.statusCode == 404) {
        _onGone();
      }
      rethrow;
    }
  }

  /// Has exactly those in the round on the server who are there. Returns its ID, and null when it is over.
  Future<String?> _gather() {
    final gathered = _gathering.then((_) => _gatherNow());
    _gathering = gathered.then((_) {}, onError: (_) {});
    return gathered;
  }

  Future<String?> _gatherNow() async {
    if (_id == null) {
      _id = _readId(await _clientOf(host).send('POST', _address));
      _arrived.add(host.id);
    }

    final id = _id!;
    final answers = await Future.wait([
      for (final account in [..._admitted.values.where((account) => !has(account))]) _tell('DELETE', id, account),
      for (final account in [...people.value.where((account) => !_arrived.contains(account.id))])
        _tell('POST', id, account),
    ]);
    return answers.every((isThere) => isThere) ? id : null;
  }

  static String _readId(Object? said) => switch (said) {
    {'state': 'ready', 'id': final String id} => id,
    _ => throw FormatException('No round of the plugin: $said'),
  };

  /// Somebody comes or goes by themselves. Returns whether the round is there. Without an answer they may be in it or not,
  /// so the next time they come or go once more.
  Future<bool> _tell(String method, String id, Account account) async {
    final mayBeIn = _admitted.containsKey(account.id);
    _admitted[account.id] = account;
    _arrived.remove(account.id);
    try {
      final said = await _clientOf(account).send(method, '$_address/$id/people');
      if (said case {'state': 'gone'}) {
        return false;
      }

      _readId(said);
      method == 'POST' ? _arrived.add(account.id) : _admitted.remove(account.id);
      return true;
    } on RequestRejected catch (error) {
      if (!error.isUnauthorized) {
        rethrow;
      }

      // Nobody can come in for them, and nobody can take them out either: that needs another round.
      _admitted.remove(account.id);
      _logger.debug('Somebody has no sign-in any more: $error');
      people.value = List.unmodifiable(people.value.where((other) => other.id != account.id));
      _onRefused(account);
      if (people.value.length < 2 && state.value.phase == PickPhase.looking) {
        state.value = const PickState(PickPhase.alone);
      }
      return !mayBeIn;
    }
  }

  /// What there is to show of each, by the ID that the plugin has given. What is gone since is left out.
  Future<List<Pick>> _describe(List<PickAnswer> titles) async {
    final others = [
      for (final PickAnswer(:id, :start) in titles)
        if (start != id) start,
    ];
    final [items, starts] = await Future.wait([
      _titles.getInOrder([for (final title in titles) title.id]),
      _library.getItems(others),
    ]);
    final known = {
      for (final item in [...items, ...starts]) item.id!: item,
    };
    // Jellyfin 12 names no version of a film in a list but the first, and only by itself.
    final hidden = others.where((id) => !known.containsKey(id));
    for (final item in await Future.wait(hidden.map(_findHidden))) {
      if (item != null) {
        known[item.id!] = item;
      }
    }
    return [
      for (final PickAnswer(:id, :start, :versions, :genre) in titles)
        if ((known[id], known[start]) case (final BaseItemDto item, final BaseItemDto first))
          Pick(item: item, start: first, versions: versions, genre: genre),
    ];
  }

  Future<BaseItemDto?> _findHidden(String id) async {
    try {
      return await _library.getItem(id);
    } on RequestRejected catch (error) {
      _logger.debug('A version is gone: $error');
      return null;
    }
  }

  /// Each is asked with their own sign-in, so nobody hears more than what they could look up here anyway.
  Future<void> _askTime(int attempt) async {
    if (!_hasLimits) {
      return;
    }

    final all = await Future.wait(people.value.map(_askTimeOf));
    if (attempt == _attempt && !_isClosed) {
      final limited = [...all.nonNulls.where((today) => !today.isWholeDay)]
        ..sort((a, b) => _leftOf(a).compareTo(_leftOf(b)));
      time.value = limited.firstOrNull;
    }
  }

  static Duration _leftOf(TimeToday today) => today.isOver ? Duration.zero : today.left;

  Future<TimeToday?> _askTimeOf(Account account) async {
    try {
      return TimeToday.read(await _clientOf(account).send('GET', _timeAddress));
    } on Exception catch (error) {
      _logger.debug('Nobody knows how much time is left: $error');
      return null;
    }
  }

  /// Keeps it from ending on the server while people still look at it.
  Future<void> keep() async {
    if (_id case final String id) {
      try {
        await _clientOf(host).send('POST', '$_address/$id/people');
      } on Exception catch (error) {
        _logger.debug('The round may be over: $error');
      }
    }
  }

  /// Nobody looks at it any more. On the server it ends by itself, as a film may still go on that was chosen in it.
  void close() {
    _isClosed = true;
    _attempt++;
  }
}
