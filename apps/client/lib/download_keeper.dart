import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'constants.dart';
import 'download_words.dart';
import 'i18n.dart';
import 'platform/platform.dart';
import 'scope.dart';

/// Only does what titles need: tells servers what they have not heard yet, and orders more.
void keepTitles(Services services) {
  if ((services.downloads, services.platform.titles) case (final Downloads downloads, final TitleKeeping keeping)) {
    DownloadKeeper(services, downloads: downloads, keeping: keeping, session: Observable(null), isSeen: () => false);
  }
}

typedef _Missing = ({Account account, PersonDownloads person, DownloadWish wish, DownloadProgress progress});

/// Who has a title come: somebody who pressed for it, or the app by itself. Or somebody who has ordered it for the night, and who
/// has not looked at the app since it was made.
enum _Wisher { person, app, night }

/// See [TitleKeeping.tell].
typedef _AllNews = ({DownloadNews? asked, DownloadNews? unasked});

/// Keeps going what people take along, whoever is watching and also without a page: opens what is here, goes on when
/// something may be different by now, and tells the system how far it is.
class DownloadKeeper {
  DownloadKeeper(
    this._services, {
    required Downloads downloads,
    required TitleKeeping keeping,
    required Observable<Session?> session,
    required bool Function() isSeen,
  }) : _downloads = downloads,
       _keeping = keeping,
       _session = session,
       _isSeen = isSeen {
    _downloads
      ..isSeen = isSeen
      ..mayLoadUnseen = () => _keeping.mayLoadUnseen.value;
    _stops = [
      session.listen((_) => unawaited(_enter())),
      if (_services.platform.network case Network(:final way))
        way.listen((way) => way.kind == NetworkKind.none ? null : _try(_downloads.retry)),
      _downloads.revision.listen((_) {
        _tellSoon();
        _watchNights();
      }),
      _downloads.progress.listen((_) => _tellSoon()),
      _keeping.placeChanges.listen((_) => _isOpen ? _try(_downloads.recount) : null).cancel,
      _services.preferences.downloadPlace.listen((_) => _isOpen ? _try(_downloads.retry) : null),
      _keeping.pauses.listen((_) => _try(_pauseAll)).cancel,
      _keeping.wakes.listen((_) => _isOpen ? _refresh() : null).cancel,
      _keeping.mayLoadUnseen.listen((_) => _isOpen && _downloads.unseen.isNotEmpty ? _try(_downloads.settle) : null),
      // One that is just being told is not kept waiting.
      _downloads.hasUntold.listen((_) => _isOpen && _refreshing == null ? _tellWaiting() : null),
    ];
    unawaited(_enter());
  }

  final Services _services;
  final Downloads _downloads;
  final TitleKeeping _keeping;
  final Observable<Session?> _session;
  final bool Function() _isSeen;
  late final List<void Function()> _stops;
  var _ofSession = <void Function()>[];
  bool _isOpen = false;

  /// Whether this person has anything here, for the next start.
  Setting<bool>? _hasDownloads;

  /// Whether that was known soon enough to look for the server first.
  bool _hasLooked = false;
  Future<void>? _refreshing;
  Timer? _opening;
  Timer? _looks;
  Timer? _nights;
  Timer? _telling;

  /// What the system knows. It keeps that when the program ends, so at the start nobody can say.
  _AllNews _told = (asked: null, unasked: null);
  bool _hasTold = false;

  /// The same of what servers make while nobody watches.
  NightNews? _toldNight;
  bool _hasToldNight = false;

  void close() {
    for (final stop in [..._stops, ..._ofSession]) {
      stop();
    }
    _opening?.cancel();
    _looks?.cancel();
    _nights?.cancel();
    _telling?.cancel();
  }

  /// Someone sees the app again.
  void show() {
    _onSeen();
    unawaited(_isOpen ? _refresh() : _open());
    unawaited(_removeWatched());
    unawaited(_findServer());
    _look();
  }

  /// They see by themselves what has come meanwhile.
  void _onSeen() {
    if (_downloads.unseen.isNotEmpty) {
      unawaited(_try(_downloads.see));
      unawaited(_try(() => _keeping.tellArrived(null)));
    }
  }

  /// Someone who has something here hears within a second that the server is away. When it is there, nothing waits for it
  /// any longer.
  Future<void> _findServer() async {
    final session = _session.value;
    if (session case Session(client: final HereClient client, :final here?) when here.hasAny && _isSeen()) {
      if (await client.look()) {
        await _try(_downloads.retryAway);
      }
    }
  }

  /// Another person, or nobody.
  Future<void> _enter() async {
    for (final stop in _ofSession) {
      stop();
    }
    _ofSession = [];
    final session = _session.value;
    if (session case Session(client: final HereClient client, :final here?)) {
      final hasDownloads = _hasDownloads = Setting.flag(
        _services.platform.store,
        '${session.account.id}/has_downloads',
        initial: false,
      );
      _ofSession = [
        client.isAway.listen((isAway) {
          _follow(session);
          if (!isAway && _isOpen) {
            unawaited(_refresh());
            unawaited(_try(_downloads.retryAway));
          }
        }),
        _downloads.revision.listen((_) => _follow(session)),
        session.player.state.listen((_) => session.player.isIdle ? unawaited(_removeWatched()) : null),
        here.changes.listen(session.changes.add).cancel,
        here.nightsEnd.listen((_) => unawaited(session.plugin.ask())).cancel,
        session.library.revision.listen((_) => _onMarked(session)),
      ];
      if (_isOpen) {
        _follow(session);
        return _findServer();
      }

      // Whoever has something here sees it within a second without the server, and with it nothing comes before the page.
      final isAwaited = _isSeen() && (!hasDownloads.value || await client.look());
      _hasLooked = hasDownloads.value;
      if (isAwaited && !_isOpen) {
        _opening ??= Timer(downloadsDelay, () => unawaited(_open()));
        return;
      }
    }
    await _open();
  }

  /// Someone watched or marked something of a series that is here. The number on that has to be right by the time that the
  /// server is gone, also when it was an episode that is not here.
  void _onMarked(Session session) {
    final change = session.library.change;
    final here = session.here!;
    if (!session.isWithoutServer.value && !change.isAnything && change.isAbout(here.parents)) {
      unawaited(here.refreshAgain());
    }
  }

  Future<void> _open() async {
    _opening?.cancel();
    await _try(_downloads.open);
    _isOpen = true;
    if (_isSeen()) {
      _onSeen();
    }
    _tellSoon();
    if (_session.value case final Session session) {
      _follow(session);
    }
    if (!_hasLooked) {
      unawaited(_findServer());
    }
    await _refresh();
  }

  /// Also tells servers what they have missed. Those that were watched elsewhere are known by then.
  Future<void> _refresh() => _refreshing ??=
      _try(() async {
        await _downloads.refresh();
        await _removeWatched();
      }).whenComplete(() {
        _refreshing = null;
        _tellWaiting();
      });

  /// The device may end the program as soon as it hears that all is told, so what is on its way comes first.
  void _tellWaiting() => unawaited(
    _try(() async {
      await _try(_tellNow);
      await _services.platform.store.flush();
      await _keeping.tellWaiting(isWaiting: _downloads.hasUntold.value);
    }),
  );

  Future<void> _try(Future<void> Function() work) async {
    try {
      await work();
    } on Exception catch (error, stack) {
      _services.logger.error('Downloads failed', error, stack);
    }
  }

  void _follow(Session session) {
    if (!_isOpen || session != _session.value) {
      return;
    }

    final has = session.here!.wishes.isNotEmpty;
    _hasDownloads!.value = has;
    final isAway = has && (session.client as HereClient).isAway.value;
    final wasAway = session.isWithoutServer.value;
    session.isWithoutServer.value = isAway;
    if (wasAway && !isAway) {
      // Meanwhile lists had no more than what is here.
      session.home.viewsRevision.value++;
      session.changes.add(const LibraryChange.anything());
    }
    _look();
  }

  /// Without the server somebody has to notice that it is back, also on pages that ask it nothing.
  void _look() {
    if (!(_session.value?.isWithoutServer.value ?? false)) {
      _looks?.cancel();
      _looks = null;
      return;
    }

    _looks ??= Timer.periodic(hereLookInterval, (_) {
      if (_isSeen()) {
        unawaited((_session.value!.client as HereClient).look());
      }
    });
  }

  /// Whoever has the app open gets what a server makes for them beforehand as soon as it is made. Nobody is asked anything
  /// while nothing of the kind is to come.
  void _watchNights() {
    if (!_downloads.hasNights) {
      _nights?.cancel();
      _nights = null;
      return;
    }

    _nights ??= Timer.periodic(nightInterval, (_) => _isSeen() ? unawaited(_try(_downloads.askNights)) : null);
  }

  /// Only once nothing plays: a player opens its file anew for each jump. While nobody is chosen, it is done for all.
  Future<void> _removeWatched() async {
    final session = _session.value;
    if (!_isOpen || !(session?.player.isIdle ?? true)) {
      return;
    }

    final isUsual = _services.preferences.removesWatched.value;
    for (final person in session == null ? _services.accounts.all.value.map(_downloads.of).toList() : [session.here!]) {
      final watched = {for (final title in person.listOutworn(isUsual: isUsual)) title.id!};
      if (watched.isNotEmpty) {
        await _try(() => person.removeTitles(watched));
      }
    }
  }

  /// What is on its way, each wish with only those titles that this [wisher] has come. One that the app has found by itself and
  /// that somebody pressed for as well is theirs. The system need not keep the app for what a server has still to make.
  Iterable<_Missing> _listMissing(_Wisher wisher) sync* {
    for (final account in _services.accounts.all.value) {
      final person = _downloads.of(account);
      for (final wish in person.wishes.where((wish) => !wish.isPaused)) {
        final part = wish.copyWith(
          titles: [
            ...wish.titles.where((title) => _findWisher(person, wish, title) == wisher && !person.isMadeLater(title)),
          ],
        );
        final progress = person.sumUp(part);
        if (progress.phase == FetchPhase.running || progress.phase == FetchPhase.waiting) {
          yield (account: account, person: person, wish: part, progress: progress);
        }
      }
    }
  }

  /// Null where the same title is on its way for another wish.
  static _Wisher? _findWisher(PersonDownloads person, DownloadWish wish, BaseItemDto title) {
    if (person.isUnseen(title)) {
      return _Wisher.night;
    }

    if (!wish.unasked.contains(title.id)) {
      return _Wisher.person;
    }

    return person.isAsked(title) ? null : _Wisher.app;
  }

  Future<void> _pauseAll() async {
    for (final (:person, :wish, account: _, progress: _) in [
      ..._listMissing(_Wisher.person),
      ..._listMissing(_Wisher.app),
    ]) {
      await person.pause(wish, isPaused: true);
    }
  }

  void _tellSoon() {
    if (_isOpen) {
      _telling ??= Timer(downloadNewsInterval, () => unawaited(_try(_tellNow)));
    }
  }

  Future<void> _tellNow() async {
    _telling?.cancel();
    _telling = null;
    // The system may end the program as soon as it hears that something is over, so that goes last.
    await _tellArrived();
    final news = _findAllNews();
    if ((news.asked ?? news.unasked) == null) {
      await _tellNight();
      await _tellNews(news);
    } else {
      await _tellNews(news);
      await _tellNight();
    }
  }

  Future<void> _tellNews(_AllNews news) async {
    if (news != _told || !_hasTold) {
      _told = news;
      _hasTold = true;
      await _keeping.tell(asked: news.asked, unasked: news.unasked);
    }
  }

  /// The system may let the app go as soon as it hears when to begin it next. Until servers were asked nobody knows that.
  Future<void> _tellNight() async {
    final news = _findNightNews();
    if (_refreshing == null && (news != _toldNight || !_hasToldNight)) {
      _toldNight = news;
      _hasToldNight = true;
      _services.logger.debug('Made by servers for later: ${news ?? 'nothing'}');
      await _keeping.tellNight(news);
    }
  }

  /// Once for each that has come while nobody looked, together with the others. Also when the program that had it come was ended
  /// before it could say so.
  Future<void> _tellArrived() async {
    final arrivals = _downloads.arrivals;
    final here = [
      if (arrivals.isNotEmpty)
        for (final account in _services.accounts.all.value)
          for (final title in _downloads.of(account).unseenHere) (account: account, title: title),
    ];
    if (here.isEmpty) {
      return;
    }

    final count = {for (final (account: _, :title) in here) title.id}.length;
    _services.logger.debug('Here since nobody looks: $count');
    final (:account, :title) = here.first;
    final now = _services.now().toLocal();
    final told = _keeping.tellArrived((
      title: count == 1 && account.pin == null ? nameDownload(title) : plural('downloads', count),
      detail: t('ready_here'),
      kind: t('downloads'),
      at: DateTime(now.year, now.month, now.day + (now.hour < arrivalHour ? 0 : 1), arrivalHour),
    ));
    // At once, as something else may come before the device has answered.
    await _downloads.noteAnnounced(arrivals);
    await told;
  }

  NightNews? _findNightNews() {
    final next = _downloads.findNextNight();
    final loading = [if (_downloads.unseen.isNotEmpty) ..._listMissing(_Wisher.night)];
    if (next == null && loading.isEmpty) {
      return null;
    }

    return NightNews(
      next: next,
      isLoading: loading.isNotEmpty,
      isRunning: loading.any((one) => one.progress.phase == FetchPhase.running),
      mayCost: _services.accounts.all.value.map(_downloads.of).any(_mayNightCost),
    );
  }

  bool _mayNightCost(PersonDownloads person) => person.wishes.any(
    (wish) =>
        !wish.isPaused &&
        (wish.isMovingOn && _downloads.mayCost(wish) ||
            wish.titles.any(
              (title) => person.isMadeLater(title)
                  ? _downloads.mayCost(wish)
                  : person.isUnseen(title) && _mayCostNow(person, title),
            )),
  );

  /// Nothing is said of what comes by itself while it waits for what somebody pressed for. The device has the app there for
  /// that, and would only keep it for the other as well.
  _AllNews _findAllNews() {
    final asked = _findNews([..._listMissing(_Wisher.person)]);
    final unasked = _findNews([..._listMissing(_Wisher.app)]);
    final isHeldBack = (asked?.isRunning ?? false) && !(unasked?.isRunning ?? false);
    return (asked: asked, unasked: isHeldBack ? null : unasked);
  }

  DownloadNews? _findNews(List<_Missing> missing) {
    if (missing.isEmpty) {
      return null;
    }

    final (:account, :person, :wish, :progress) = missing.first;
    final received = missing.fold(0, (sum, one) => sum + one.progress.received);
    final total = missing.fold(0, (sum, one) => sum + one.progress.total);
    final isAlone = missing.length == 1;
    final isRunning = missing.any((one) => one.progress.phase == FetchPhase.running);
    return DownloadNews(
      // What someone has behind a PIN nobody else gets to see here either.
      title: isAlone && account.pin == null ? nameDownload(wish.item) : plural('downloads', missing.length),
      detail:
          (isRunning ? null : describeWaiting(wish, progress)) ??
          describeProgress(
            received: received,
            total: total,
            left: isAlone ? person.getTimeLeft(wish) : null,
            isGuess: missing.any((one) => one.wish.titles.any(isCopied)),
          ),
      kind: t('downloads'),
      pause: t('pause'),
      share: total == 0 ? null : received / total,
      isRunning: isRunning,
      mayCost: missing.any((one) => one.wish.titles.any((title) => _mayCostNow(one.person, title))),
    );
  }

  /// Another wish may have the same file come over any network. What is here or will not come needs none.
  static bool _mayCostNow(PersonDownloads person, BaseItemDto title) =>
      person.mayCost(title) &&
      switch (person.reportOf(title).phase) {
        FetchPhase.running || FetchPhase.waiting => true,
        FetchPhase.done || FetchPhase.failed => false,
      };
}
