import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/library.dart';
import '../music/music.dart';
import '../music/music_facts.dart';
import '../observable.dart';
import '../playback/playback.dart';
import '../playback/queue_player.dart';
import '../ports.dart';
import '../realtime/server_events.dart';
import '../sync_play/sync_play.dart';
import 'cast_news.dart';
import 'cast_way.dart';
import 'casts.dart';
import 'fcast_link.dart';
import 'playing_elsewhere.dart';
import 'remote_link.dart';
import 'remote_player.dart';
import 'remote_question.dart';
import 'server_link.dart';
import 'session_news.dart';

class RemoteDeviceNotice {
  const RemoteDeviceNotice(this.problem, {required this.name});

  final RemotePlayerProblem problem;

  /// Of the device.
  final String name;
}

/// Something that is to begin on a device in place of what plays here.
class Instead {
  const Instead(this.item, this.begin);

  final BaseItemDto item;

  /// Has it play, which is on the device by then.
  final Future<void> Function() begin;
}

/// A Chromecast on its way to be the device chosen. Without something [instead], what plays here moves there.
class ComingCast {
  const ComingCast(this.device, {this.instead});

  final CastNeighbour device;
  final Instead? instead;
}

/// What came of choosing a device.
class DeviceChoice {
  const DeviceChoice.made() : isMade = true, news = null;

  const DeviceChoice.missed([this.news]) : isMade = false;

  final bool isMade;

  /// Why not, where a Chromecast is the reason. Null when something else was chosen meanwhile, or the person said no.
  final CastNews? news;
}

/// Playing on another device. Once one is chosen, everything someone plays here goes there.
class RemoteDevices {
  RemoteDevices({
    required JellyfinClient client,
    required ServerEvents events,
    required QueuePlayer player,
    required Library library,
    required Music music,
    SyncPlay? syncPlay,
    required String userId,
    required Duration Function() steady,
    required Logger logger,
    Casts? casts,
  }) : _client = client,
       _events = events,
       _player = player,
       _library = library,
       _music = music,
       _syncPlay = syncPlay,
       _userId = userId,
       _steady = steady,
       _logger = logger,
       _casts = casts;

  final JellyfinClient _client;
  final ServerEvents _events;
  final QueuePlayer _player;
  final Library _library;
  final Music _music;

  /// Null where nobody watches together with others.
  final SyncPlay? _syncPlay;
  final String _userId;
  final Duration Function() _steady;
  final Logger _logger;

  /// Null where nothing plays on Chromecasts from here.
  final Casts? _casts;
  RemoteAsker? _asker;
  late final _news = SessionNews(events: _events);

  /// How it goes with a Chromecast that was chosen, from the first moment on, and what went wrong with it. Null when none
  /// is under way or in use.
  late final Observable<CastNews?> casting = _casts?.news ?? Observable(null);

  /// The Chromecast that was chosen last, until what was to go there does or nothing came of it.
  final coming = Observable<ComingCast?>(null);
  late Future<DeviceChoice> _arrival;

  /// An FCast receiver relies on this app for the stream and queue. Other players carry on by themselves.
  bool get needsThisApp => coming.value?.device.fcast != null || current.value?.keepsQueueHere == true;

  /// What is on its way there.
  BaseItemDto? get comingItem => switch (coming.value) {
    null => null,
    ComingCast(:final instead?) => instead.item,
    _ => _player.state.value.item,
  };

  /// Asks the person before anything happens on another device that they may not want. Null while nobody is there.
  set asker(RemoteAsker? asker) {
    _asker = asker;
    _casts?.asker = asker;
  }

  /// The device chosen. Null while this one plays.
  final current = Observable<RemotePlayer?>(null);

  /// What this person has on somewhere without having chosen that device.
  late final elsewhere = PlayingElsewhere(
    client: _client,
    events: _events,
    news: _news,
    userId: _userId,
    control: (device) => _control(_linkTo(device), device, _onOtherProblem),
    isChosen: () => current.value != null,
    logger: _logger,
  );

  /// The same while it has something on.
  RemotePlayer? get playing => current.value?.item == null ? null : current.value;

  /// The device that can be controlled from here: the one chosen, or else one that plays anyway.
  RemotePlayer? get controlled => current.value ?? elsewhere.remote.value;

  /// Whether somebody sees the app, or [isPocketed].
  final _isSeen = Observable(true);

  /// Whether nobody sees the app while the controls of this device still show another one, as on a phone in a pocket.
  final isPocketed = Observable(false);

  /// Whether nothing here hears of any device for now, see [rest].
  bool _isResting = false;

  final _notices = StreamController<RemoteDeviceNotice>.broadcast(sync: true);
  final _started = StreamController<void>.broadcast(sync: true);
  List<void Function()> _stops = const [];
  int _choices = 0;

  Stream<RemoteDeviceNotice> get notices => _notices.stream;

  /// Something was sent to the device to be played.
  Stream<void> get started => _started.stream;

  void start() {
    // Whoever sends something here wants it to play here. Two devices could pass it back and forth for ever.
    final plays = _events.all.where(_isPlay).listen((_) => release());
    _stops = [
      () => unawaited(plays.cancel()),
      ?_syncPlay?.group.listen((group) => group == null ? null : release()),
      ?_casts?.isOn.listen((isOn) => isOn ? null : _quitCasts()),
    ];
  }

  /// Also one that is on its way.
  void _quitCasts() {
    if (casting.value?.device.fcast != null) {
      // A new receiver can still be connecting while the Chromecast is selected.
      if (_casts!.hasPage) _dropRemote();
    } else if (casting.value != null || current.value == null) {
      release();
    }
    _casts!.quit();
  }

  static bool _isPlay(ServerEvent event) =>
      event.type == SessionMessageType.play ||
      (event.type == SessionMessageType.generalCommand &&
          GeneralCommand(event.fields).name == GeneralCommandType.playTrailers);

  void stop() {
    for (final stop in _stops) {
      stop();
    }
    release();
    elsewhere.drop();
  }

  /// Nobody can see the app any longer. What is controlled from here stays so, and does what it does unheard, unless it
  /// [isShown] outside of the app. A Chromecast is still heard, over a line of its own.
  void hide({bool isShown = false}) => _look(isSeen: isShown, isPocketed: isShown);

  /// Someone sees the app again.
  void show() => _look(isSeen: true, isPocketed: false);

  void _look({required bool isSeen, required bool isPocketed}) {
    this.isPocketed.value = isPocketed;
    _isSeen.value = isSeen;
    current.value?.noteSight();
  }

  /// The program may stand still from now on, so a Chromecast goes on unheard as well. Completes when that has all that was
  /// asked of it.
  Future<void> rest() async {
    hide();
    _isResting = true;
    await _casts?.rest();
  }

  /// From here on the program goes on.
  void wake() {
    _isResting = false;
    _casts?.wake();
  }

  /// Tells of everything that changes with the device chosen, and of another one, until what this returns is called.
  void Function() followCurrent(void Function() onChange) {
    void Function()? stopFollowing;
    void follow(RemotePlayer? remote) {
      stopFollowing?.call();
      stopFollowing = remote?.session.listen((_) => onChange());
    }

    follow(current.value);
    final stop = current.listen((remote) {
      follow(remote);
      onChange();
    });
    return () {
      stop();
      stopFollowing?.call();
    };
  }

  /// Devices that can play something for this person right now, their own first.
  Future<List<SessionInfoDto>> getDevices() async {
    final sessions = await _client.session.getSessions(controllableByUserId: _userId);
    int rank(SessionInfoDto session) => session.userId == _userId ? 0 : 1;
    return [
      for (final session in sessions)
        if (session.deviceId != _client.identity.deviceId && (session.supportsRemoteControl ?? false)) session,
    ]..sort((a, b) {
      final byOwner = rank(a).compareTo(rank(b));
      return byOwner == 0 ? (a.deviceName ?? '').compareTo(b.deviceName ?? '') : byOwner;
    });
  }

  /// The last choice is over with this one. Returns its number.
  int _chooseAnew([ComingCast? cast]) {
    coming.value = cast;
    return ++_choices;
  }

  /// Plays there from now on, starting with what plays here. That only ends when something else is to begin there
  /// [instead].
  Future<DeviceChoice> choose(SessionInfoDto device, {Instead? instead}) async {
    if (!await _mayBegin(device, instead)) {
      return const DeviceChoice.missed();
    }

    final choice = _chooseAnew();
    await _syncPlay?.leave();
    if (choice != _choices) {
      return const DeviceChoice.missed();
    }

    _drop(isChosen: true);
    // They were asked just now about whatever begins with this.
    var hasRoom = true;
    final remote = _control(
      _linkTo(device),
      device,
      _onProblem,
      mayReplace: (session) async => hasRoom || session.userId == _userId || await _askInstead(session),
    );
    return _playOn(remote, choice, findInstead: () => instead).whenComplete(() => hasRoom = false);
  }

  /// Whether anything that would begin there may end what is on.
  Future<bool> _mayBegin(SessionInfoDto device, Instead? instead) async =>
      device.nowPlayingItem == null || instead == null && _player.isIdle || await _askInstead(device);

  Future<bool> _askInstead(SessionInfoDto session) async {
    final SessionInfoDto(:deviceName, :client, :nowPlayingItem, :userId, :userName) = session;
    final question = InsteadQuestion(
      deviceName ?? '',
      app: client,
      title: nowPlayingItem?.name,
      person: userId == _userId ? null : userName,
    );
    return await _asker?.call(question) ?? true;
  }

  ServerLink _linkTo(SessionInfoDto device) => ServerLink(
    client: _client,
    events: _events,
    news: _news,
    userId: _userId,
    session: device,
    isSeen: _isSeen,
    steady: _steady,
    logger: _logger,
  );

  /// The same for a Chromecast that was found at home. It takes some seconds, and [casting] tells about them and about
  /// whatever goes wrong with it, then and later. For one that is on its way already this only says what is to begin there.
  Future<DeviceChoice> cast(CastNeighbour device, {Instead? instead}) async {
    if (instead == null ? _findObstacle(device) : device.findObstacle(instead.item) case final CastTrouble trouble) {
      // Nothing changes for that, also not with a device that is in use.
      return DeviceChoice.missed(CastNews(device, trouble: trouble));
    }

    // During FCast consent the former remote is still current. A second choice is for the
    // pending receiver and must never start on the former one.
    final selecting = current.value == null || device.fcast != null && current.value!.session.value.id != device.id;
    if (coming.value case final ComingCast last when last.device.id == device.id && selecting) {
      coming.value = ComingCast(device, instead: instead ?? last.instead);
      return _arrival;
    }

    if (casting.value case CastNews(trouble: null, device: final other) when other.id == device.id) {
      await instead?.begin();
      return const DeviceChoice.made();
    }

    return _arrival = _bring(ComingCast(device, instead: instead));
  }

  Future<DeviceChoice> _bring(ComingCast cast) async {
    final choice = _chooseAnew(cast);
    try {
      await _syncPlay?.leave();
      if (choice != _choices) {
        return const DeviceChoice.missed();
      }

      final receiver = cast.device.fcast != null;
      if (!receiver) _drop(isChosen: true);
      final link = await _casts!.open(cast.device);
      final isReady = link != null && choice == _choices && await _makeReady(link);
      if (choice != _choices) {
        link?.close();
        return const DeviceChoice.missed();
      }

      if (receiver && link != null) {
        final trouble = _trouble;
        if (!_casts.chooseReceiver(link, accepted: isReady)) return DeviceChoice.missed(trouble);
        _dropRemote();
      }
      if (!isReady) {
        return DeviceChoice.missed(_trouble);
      }

      return await _playOn(
        _control(link, link.session, _onCastProblem),
        choice,
        receiver: link.receiver,
        findInstead: () => coming.value?.instead,
      ).whenComplete(link.giveUpRoom);
    } finally {
      if (choice == _choices) {
        coming.value = null;
      }
    }
  }

  /// Whether what is to begin there can. What plays here plays on until then.
  Future<bool> _makeReady(CastWay link) async {
    bool isAnother() => coming.value?.instead != null;
    final receiver = link.receiver != null;
    if (!isAnother() && _player.isIdle && !(receiver && current.value != null)) {
      return true;
    }

    if (!await link.makeRoom(isChoosing: true)) {
      if (!receiver) _casts!.leave();
      return false;
    }

    return !isAnother() && !receiver || await _casts!.prepare(link);
  }

  CastNews? get _trouble => casting.value?.trouble == null ? null : casting.value;

  /// Why what plays here cannot go on there.
  CastTrouble? _findObstacle(CastNeighbour device) {
    final PlaybackState(:item, :isGrowing) = _player.playback.state.value;
    return isGrowing && !(device.fcast != null && _player.playback.state.value.isLive)
        ? CastTrouble.live
        : item == null
        ? null
        : device.findObstacle(item);
  }

  /// Goes on with what this person left playing on a Chromecast, for when somebody comes back to the app. Starts nothing
  /// there, and leaves everything as it is when something plays here or elsewhere.
  Future<void> rejoinCast() async {
    bool isFree() => current.value == null && _player.isIdle;
    if (!isFree() || coming.value != null) {
      return;
    }

    final choice = _choices;
    final link = await _casts?.rejoin();
    if (link == null) {
      return;
    }

    if (choice != _choices || !isFree()) {
      link.close();
      return;
    }

    _follow(_control(link, link.session, _onCastProblem));
    _restAgain();
  }

  RemotePlayer _control(
    RemoteLink link,
    SessionInfoDto session,
    void Function(RemotePlayer remote, RemotePlayerProblem problem) onProblem, {
    Future<bool> Function(SessionInfoDto session)? mayReplace,
  }) {
    late final RemotePlayer remote;
    return remote = RemotePlayer(
      link: link,
      library: _library,
      session: session,
      steady: _steady,
      logger: _logger,
      onStarted: () => remote == current.value ? _started.add(null) : null,
      onProblem: (problem) => onProblem(remote, problem),
      isPocketed: () => isPocketed.value,
      queueControl: link is CastWay ? link.receiver : null,
      mayReplace: mayReplace,
    );
  }

  /// Hands over what plays here, or begins with what [findInstead] tells by then, as long as [choice] is still the last
  /// one, and has everything go there from then on.
  Future<DeviceChoice> _playOn(
    RemotePlayer remote,
    int choice, {
    required Instead? Function() findInstead,
    FCastLink? receiver,
  }) async {
    final isHandedOver = findInstead() == null && !_player.isIdle;
    final ready = isHandedOver ? await _handOver(remote, choice) : await _clear(choice);
    if (!ready ||
        receiver != null &&
            (receiver.isLeft || isHandedOver && !receiver.hasFilm || findInstead() != null && !receiver.isPrepared)) {
      remote.close();
      if (receiver != null && choice == _choices && _trouble == null) _casts!.leave();
      return DeviceChoice.missed(choice == _choices ? _trouble : null);
    }

    _follow(remote);
    if (isHandedOver) {
      _started.add(null);
    }
    try {
      await findInstead()?.begin();
    } finally {
      receiver?.finishPreparation();
    }
    if (receiver != null && choice != _choices) return const DeviceChoice.missed();
    _restAgain();
    return const DeviceChoice.made();
  }

  /// Returns whether what plays here goes on there now, and [choice] is still the last one.
  Future<bool> _handOver(RemotePlayer remote, int choice) async {
    final queue = _player.queue.state.value;
    final PlaybackState(:source, :audioIndex, :subtitleIndex, :isLive) = _player.playback.state.value;
    final isTaken = await remote.play(
      [for (final entry in queue.entries) entry.item],
      start: queue.index,
      // On a channel that is the time since it was turned on here.
      from: isLive ? Duration.zero : _player.playback.position.value,
      tracks: TrackChoice(
        sourceId: source?.id,
        audioIndex: audioIndex,
        subtitleIndex: source == null ? null : subtitleIndex ?? noSubtitles,
      ),
    );
    if (!isTaken || choice != _choices) {
      return false;
    }

    return _clear(choice);
  }

  /// Ends what plays here. Returns whether [choice] is still the last one.
  Future<bool> _clear(int choice) async {
    if (!_player.isIdle) {
      await _player.stop();
    }
    return choice == _choices;
  }

  void _follow(RemotePlayer remote) {
    current.value = remote;
    _player.director = remote;
    remote.follow();
    elsewhere.drop();
  }

  /// For a line that was made while the program may stand still.
  void _restAgain() => _isResting ? unawaited(_casts?.rest()) : null;

  /// Everything plays here again. What plays there goes on. When somebody has chosen that, [rejoinCast] leaves it alone.
  void release({bool isChosen = false}) {
    _leave(isChosen: isChosen);
    unawaited(elsewhere.look());
  }

  /// Whether [letGo] ends what is on there. It does for what this person has cast. An app plays on, and so does whatever
  /// somebody else has cast.
  bool get endsThere => current.value != null && casting.value != null && !current.value!.isTheirs;

  /// Leaves the device that was chosen, or the one on its way. It is one thing wherever somebody asks for it: in the list, on
  /// its remote, at the lower edge of a page and in the notice of the system.
  Future<void> letGo() async {
    final stopped = endsThere && current.value!.item != null ? current.value!.stop() : null;
    release(isChosen: true);
    await stopped;
  }

  void _leave({bool isChosen = false}) {
    _chooseAnew();
    _drop(isChosen: isChosen);
  }

  void _drop({bool isChosen = false}) {
    _casts?.leave(isChosen: isChosen);
    _dropRemote();
  }

  void _dropRemote() {
    final remote = current.value;
    if (remote == null) {
      return;
    }

    remote.close();
    current.value = null;
    if (_player.director == remote) {
      // An album or playlist still being fetched for this queue must not begin here instead.
      if (remote.keepsQueueHere) _player.ask();
      _player.director = null;
    }
  }

  /// What there is to go on with here: what plays there, or what a Chromecast did not manage. Nothing of anybody else.
  RemotePlace? get _placeThere {
    final remote = controlled;
    if (remote == null || remote.isTheirs) return null;
    if (remote.item != null) return remote.place;
    return (casting.value?.trouble?.isEnd ?? false) ? remote.queueControl?.failedPlace ?? remote.place : null;
  }

  bool get canTakeBack => _placeThere != null;

  /// Whether a Chromecast did not even begin with something, which may only be so for a moment.
  bool get canTryAgain =>
      casting.value?.trouble == CastTrouble.refused && (controlled?.queueControl?.canRetry ?? _placeThere != null);

  /// The same once more, there.
  Future<void> tryAgain() async {
    if (!canTryAgain) {
      return;
    }

    if (controlled!.keepsQueueHere) return controlled!.retry();
    final (:queue, :position, :tracks) = _placeThere!;
    await controlled!.play(queue.items, start: queue.index, from: position, tracks: tracks);
  }

  /// Goes on here with what plays there.
  Future<void> takeBack() async {
    final remote = controlled;
    if (remote == null) {
      return;
    }

    final place = _placeThere;
    final stopped = place == null ? null : remote.stop();
    _leave();
    elsewhere.drop();
    if (place == null) {
      return;
    }

    await stopped;
    final (queue: RemoteQueue(:items, :index, :isWhole), :position, :tracks) = place;
    if (items.length > 1) {
      await _player.playAll(items, start: index, from: position, tracks: tracks);
      return;
    }

    final started = _player.play(items.single, from: position, tracks: tracks);
    // A group has a queue of its own.
    if (!isWhole && items.single.isSong && _player.director == null) {
      await _goOnWithAlbum();
    }
    await started;
  }

  /// Nobody knows what was to come after the song that has just begun here. It had better not be silence.
  Future<void> _goOnWithAlbum() async {
    final song = _player.queue.state.value.current!;
    try {
      final songs = await _music.getFollowing(song.item);
      if (_player.queue.state.value.entries.contains(song)) {
        _player.queue.add(songs);
      }
    } on Exception catch (error, stack) {
      _logger.error('Could not find out what comes next', error, stack);
    }
  }

  void _onProblem(RemotePlayer remote, RemotePlayerProblem problem) =>
      problem == RemotePlayerProblem.gone ? _lose(remote) : _tell(remote, problem);

  /// Nobody chose that one, so nobody has to hear that it is away, unless they have their thumb on its buttons.
  void _onOtherProblem(RemotePlayer remote, RemotePlayerProblem problem) {
    final isInUse = elsewhere.isKept;
    if (problem == RemotePlayerProblem.gone) {
      elsewhere.drop();
    }
    if (isInUse || problem != RemotePlayerProblem.gone) {
      _tell(remote, problem);
    }
  }

  /// [casting] tells about it, and goes on to do that.
  void _onCastProblem(RemotePlayer remote, RemotePlayerProblem problem) {
    if (problem != RemotePlayerProblem.gone || remote != current.value) {
      return;
    }

    final trouble = _trouble;
    release();
    trouble == null ? null : casting.value = trouble;
  }

  void _lose(RemotePlayer remote) {
    if (remote == current.value) {
      release();
    }
    _tell(remote, RemotePlayerProblem.gone);
  }

  void _tell(RemotePlayer remote, RemotePlayerProblem problem) =>
      _notices.add(RemoteDeviceNotice(problem, name: remote.name));
}
