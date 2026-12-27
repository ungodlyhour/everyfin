import 'dart:async';
import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import '../playback/play_queue.dart';
import '../playback/playback.dart';
import '../playback/player.dart';
import '../ports.dart';
import '../wide_numbers.dart';
import 'cast_carrier.dart';
import 'cast_link.dart';
import 'cast_news.dart';
import 'cast_page.dart';
import 'everyfin_page.dart';
import 'remote_link.dart';

/// What should be on there, until the page says that it has it.
class _Wish {
  const _Wish(this.index, {required this.since, this.from = Duration.zero, this.tracks = const TrackChoice()});

  /// In the queue.
  final int index;
  final Duration since;
  final Duration from;
  final TrackChoice tracks;
}

/// Presses for another title, one after the other. The page hears only where they lead.
class _Steps {
  _Steps(this.goal);

  /// In the queue.
  int goal;

  /// Takes the next press as well, until the page is told or something else is asked for.
  bool isOpen = true;
}

typedef _Title = ({TrackChoice tracks, Duration end, List<Json> streams});

const _Title _untitled = (tracks: TrackChoice(), end: Duration.zero, streams: []);

/// To our own page on a Chromecast. It says how it is whenever that changes, so nothing has to be guessed here. Orders
/// about what plays go to Google's player in it, as from every app that casts.
class EveryfinCastLink implements CastLink, OwnLink {
  /// [version] is that of this app, for the server, and [findWishes] is asked for each queue. [letIn] has the server let
  /// the device in, and sets the [sender] for that. [onLeft] hears that the device is let go of, and whether it is done
  /// with: nothing plays there that was sent from here.
  EveryfinCastLink({
    required this.device,
    required this.carrier,
    required String version,
    required CastWishes Function() findWishes,
    required Future<void> Function() letIn,
    required void Function(CastStep step) onStep,
    required void Function(CastTrouble trouble) onTrouble,
    required void Function(CastSent sent) onSent,
    required Future<void> Function({required bool isDone}) onLeft,
    required Duration Function() steady,
    required Logger logger,
  }) : _version = version,
       _findWishes = findWishes,
       _letIn = letIn,
       _onStep = onStep,
       _onTrouble = onTrouble,
       _onSent = onSent,
       _onLeft = onLeft,
       _steady = steady,
       _logger = logger {
    carrier.follow(onSaid: _hear, onChanged: _onChanged);
  }

  static const _commands = [
    GeneralCommandType.setVolume,
    GeneralCommandType.mute,
    GeneralCommandType.unmute,
    GeneralCommandType.setAudioStreamIndex,
    GeneralCommandType.setSubtitleStreamIndex,
  ];
  static final _random = Random.secure();

  @override
  final CastNeighbour device;
  final String _version;
  final CastWishes Function() _findWishes;
  final Future<void> Function() _letIn;
  final void Function(CastStep step) _onStep;
  final void Function(CastTrouble trouble) _onTrouble;
  final void Function(CastSent sent) _onSent;
  final Future<void> Function({required bool isDone}) _onLeft;
  final Duration Function() _steady;
  final Logger _logger;
  @override
  final CastCarrier carrier;
  @override
  late CastSender sender;
  @override
  bool isPageKept = false;
  @override
  Duration? askedAt;

  RemoteListener? _onTold;
  void Function(RemotePlayerProblem problem)? _onProblem;

  /// What was sent there last, by the name that the page repeats. Null when that was stopped from here.
  String? _run;
  List<BaseItemDto> _items = const [];
  Duration _since = Duration.zero;
  _Wish? _wish;

  /// The last ones, which alone are asked for again.
  _Steps? _steps;

  /// Where in the queue the page is, or is told to begin.
  int _at = 0;

  /// How the page is with what was sent from here, and when it said so. Null while it has not, and when nothing of it is
  /// on any more.
  EveryfinState? _state;
  Duration _saidAt = Duration.zero;
  String? _trouble;

  /// What the page has said of the title that is on. It leaves that out while the title opens anew.
  _Title _title = _untitled;
  final _heard = StreamController<void>.broadcast();

  /// The tracks that were chosen here last, until the page has them.
  TrackChoice? _choice;

  /// Whether the page that is there now has said anything.
  bool _hasSpoken = false;
  Future<void>? _launching;

  /// What Google's player calls that which it has now. It counts up with each title.
  int? _session;

  /// What was stopped from here last. The page tells the server where that was.
  String? _stopping;
  bool _isTold = true;

  /// Whether what is on was found there, sent from somewhere else, and by whom.
  bool _isFound = false;
  String? _owner;

  /// What Google's player calls it.
  String? _name;

  /// Something is on that was not sent from here, or may be, on a page that was there before us and has yet to say so.
  bool _isInUse = false;

  /// Other phones are connected to the page as well.
  bool _isShared = false;
  bool _isJoining = false;

  /// Whether anything of the queue got anywhere, and whether that takes too long.
  bool _hasMoved = false;
  bool _isLate = false;
  Timer? _patience;

  /// Where a finger is that looks for a place, what the page has heard of it, and what tells the rest.
  Duration? _aim;
  Duration? _aimed;
  Timer? _aiming;

  /// Completes when the page was told to play what somebody wants, or never will be.
  Future<void> _beginning = Future.value();

  /// The line is cut for now. With [_isAsleep] that is so because nobody is here to see what the device does.
  bool _isAway = false;
  bool _isResting = false;
  bool _isAsleep = false;
  bool _isLost = false;
  Future<void>? _left;

  bool get _isOn => _wish != null || _state != null;

  bool get _isMoving =>
      _wish == null && (_state?.phase == EveryfinPhase.playing || _state?.phase == EveryfinPhase.paused);

  int get _index => _wish?.index ?? _at;

  Duration get _place => switch ((_wish, _state)) {
    (final _Wish wish, _) => wish.from,
    (_, EveryfinState(phase: EveryfinPhase.playing, :final place)) => place + _steady() - _saidAt,
    (_, final state) => state?.place ?? Duration.zero,
  };

  TrackChoice get _tracks => _wish?.tracks ?? _title.tracks;

  Duration get _end => _wish == null ? _title.end : Duration.zero;

  // What the device is

  @override
  void follow({required RemoteListener onTold, required void Function(RemotePlayerProblem problem) onProblem}) {
    _onTold = onTold;
    _onProblem = onProblem;
    askedAt = null;
    _sayHow();
    _tell();
  }

  /// The page tries a server that is away again and again, so that trouble lasts until it is back.
  void _sayHow() => _state?.phase == EveryfinPhase.trouble
      ? _onTrouble(CastTrouble.outOfReach)
      : _onStep(
          !_isOn || _hasMoved
              ? CastStep.ready
              : _isLate
              ? CastStep.waiting
              : CastStep.starting,
        );

  void _tell() => _onTold?.call(
    session,
    isHeld: _isOn && !_isMoving,
    offer: _isMoving ? _state?.offer : null,
    isTheirs: isTheirs,
    isShared: _isShared,
  );

  @override
  bool get isTheirs => _isOn ? _isFound && _owner != sender.userId : _isInUse;

  @override
  String? get title => _isOn ? _items[_index].name ?? _name : null;

  @override
  SessionInfoDto get session {
    final volume = carrier.volume;
    return SessionInfoDto({
      'Id': device.id,
      'DeviceId': device.id,
      'DeviceName': device.name,
      'SupportsRemoteControl': true,
      'SupportedCommands': [for (final command in _commands) command.value],
      if (_isOn) ...{
        'NowPlayingItem': _describe(_items[_index]),
        'NowPlayingQueue': [
          for (final (index, item) in _items.indexed)
            // Only whoever sent a queue goes from one of its titles to another.
            if (!isTheirs || index == _index) {'Id': item.id, 'PlaylistItemId': '$index'},
        ],
        'PlaylistItemId': '$_index',
      },
      'PlayState': {
        if (volume != null) ...{
          'VolumeLevel': (volume.level * PlaybackVolume.highest).round(),
          'IsMuted': volume.isMuted,
        },
        if (_isOn) ..._describePlace(),
      },
    });
  }

  /// The page knows which tracks there are and how long it is, and the title only what it had where it was chosen.
  Json _describe(BaseItemDto item) => {
    if (_end > Duration.zero) 'RunTimeTicks': _end.inTicks,
    if (_isFound) 'Name': ?_name,
    ...item.json,
    if (_wish == null && _title.streams.isNotEmpty) 'MediaStreams': _title.streams,
  };

  Json _describePlace() {
    final TrackChoice(:sourceId, :audioIndex, :subtitleIndex) = _tracks;
    return {
      'PositionTicks': _place.inTicks,
      'IsPaused': _isMoving && _state?.phase == EveryfinPhase.paused,
      'CanSeek': _end > Duration.zero || _items[_index].runtime != null,
      'MediaSourceId': ?sourceId,
      'AudioStreamIndex': ?audioIndex,
      'SubtitleStreamIndex': ?subtitleIndex,
    };
  }

  // What the page says

  void _hear(CastSaying said) {
    if (said case (
      namespace: mediaNamespace,
      words: {'type': 'MEDIA_STATUS', 'status': [{'mediaSessionId': final int session}]},
    )) {
      _session = session;
    }
    if (said case (
      namespace: mediaNamespace,
      words: {'status': [{'media': {'metadata': {'title': final String name}}}]},
    ) when name != _name) {
      _name = name;
      _isFound ? _tell() : null;
    }
    final state = EveryfinState.read(said);
    if (state == null) {
      return;
    }

    _hasSpoken = true;
    _isShared = state.phones > 1;
    if (state.run != null && state.run == _run) {
      _take(state);
    } else {
      _passOver(state);
    }
    _heard.add(null);
  }

  /// It is about something that was not sent from here, or was before the last.
  void _passOver(EveryfinState state) {
    final isStopping = state.run != null && state.run == _stopping;
    if (isStopping) {
      _isTold = state.isTold && state.phase == EveryfinPhase.ready;
    }
    _isInUse = !isStopping && state.phase != EveryfinPhase.ready;
    if (_left != null) {
      return;
    }

    if (_state != null && !_isFound) {
      _run = null;
      _forget();
      return _lose();
    }

    // What was sent from here is about to begin, or was asked for by name.
    if (_isJoining || _wish != null && _state == null) {
      return;
    }

    if (_isInUse) {
      return _adopt(state);
    }

    if (_state != null) {
      _forget();
      _sayHow();
      _tell();
    }
  }

  /// Goes on with what was sent from somewhere else.
  void _adopt(EveryfinState state) {
    if (state.items == null) {
      // It says that only once, except to whoever asks.
      return greet().onError<CastFailure>((error, _) => _logger.debug('Could not greet the page: $error')).ignore();
    }

    _forget();
    _isFound = true;
    _owner = state.owner;
    _run = state.run;
    _items = const [];
    _title = _untitled;
    _take(state);
  }

  void _take(EveryfinState state) {
    final last = _state;
    _isInUse = false;
    _isTold = state.isTold;
    if (state.items case final List<String> ids) {
      final known = {for (final item in _items) item.id: item};
      _items = [for (final id in ids) known[id] ?? BaseItemDto.of(id: id)];
    }
    _takeTitle(state, isSame: last?.index == state.index);
    _state = state.phase == EveryfinPhase.ready || state.index >= _items.length ? null : state;
    _at = state.index;
    _saidAt = _steady();
    // It may have said that before it heard the wish.
    if (_wish case final _Wish wish) {
      final isTooLate = _steady() - wish.since >= remoteAnswerLimit;
      _wish = _state == null || state.index == wish.index || isTooLate ? null : wish;
    }
    _hasMoved = _state != null && (_hasMoved || _isMoving);
    _isLate = _isLate && _isOn && !_hasMoved;
    _isOn && last?.index != state.index ? _keep() : null;
    if (_left != null) {
      return;
    }

    final isNew = state.trouble != _trouble;
    _trouble = state.trouble;
    state.phase == EveryfinPhase.trouble ? _onFailed(state, isNew: isNew) : _sayHow();
    _watch();
    _tell();
  }

  void _takeTitle(EveryfinState state, {required bool isSame}) {
    final last = isSame ? _title : _untitled;
    final TrackChoice(:audioIndex, :subtitleIndex) = state.tracks;
    final isTaken = _choice?.audioIndex == audioIndex && _choice?.subtitleIndex == subtitleIndex;
    _choice = isSame && !isTaken ? _choice : null;
    _title = state.itemId == null
        ? last
        : (tracks: state.tracks, end: state.end, streams: state.streams ?? last.streams);
  }

  /// When the server is back the page goes on by itself. After any other trouble it does nothing more. What is wrong for
  /// somebody else is on the television, and no news here.
  void _onFailed(EveryfinState state, {required bool isNew}) {
    final trouble = switch (state.trouble) {
      'serverAway' => CastTrouble.outOfReach,
      'signedOut' => CastTrouble.signedOut,
      _ => _hasMoved ? CastTrouble.stopped : CastTrouble.gaveUp,
    };
    final isOurs = !isTheirs;
    if (trouble != CastTrouble.outOfReach) {
      _forget();
    }
    if (isNew && isOurs && !_isJoining) {
      _logger.debug('The page on the Chromecast says ${state.trouble}');
      _onTrouble(trouble);
    }
  }

  void _forget() {
    _patience?.cancel();
    _state = null;
    _wish = null;
    _steps = null;
    _choice = null;
    _hasMoved = _isLate = false;
  }

  /// What was sent and what of it is on, for whoever comes back.
  void _keep() => _isFound ? null : _onSent(CastSent(_items, index: _index, from: _place, run: _run));

  /// Looks after what was sent until it moves. While the line is cut nobody knows whether it does.
  void _watch() {
    _patience?.cancel();
    if (!_isOn || _isFound || _hasMoved || _isLate || _isAway || _state?.phase == EveryfinPhase.trouble) {
      return;
    }

    final left = _state == null ? castTakeLimit : _since + castPatience - _steady();
    _patience = Timer(left.isNegative ? Duration.zero : left, _onLate);
  }

  void _onLate() {
    if (_state != null) {
      _isLate = true;
      return _sayHow();
    }

    // The page has said nothing of what it was told.
    _run = null;
    _forget();
    _tell();
    _onTrouble(CastTrouble.gaveUp);
  }

  // What the device does

  void _onChanged(CastChange change) {
    _isLost |= change == CastChange.lost;
    if (_left != null) {
      return;
    }

    switch (change) {
      case CastChange.volume:
        _tell();
      case CastChange.away:
        _isAway = true;
        _isAsleep = _isResting;
        _patience?.cancel();
        _isAsleep ? null : _onStep(CastStep.connecting);
      case CastChange.back:
        _isAway = _isAsleep = false;
        _sayHow();
        _watch();
        greet().onError<CastFailure>((error, _) => _logger.debug('Could not greet the page: $error')).ignore();
      case CastChange.cleared:
        _onCleared();
      case CastChange.lost:
        _lose();
    }
  }

  void _onCleared() {
    final (wasOn, wasFound) = (_isOn, _isFound);
    _forgetPage();
    // With nothing on, the page is only put there again for the next film. What was over while nobody looked is no news.
    if (wasOn && wasFound) {
      _sayHow();
      _tell();
    } else if (wasOn) {
      _isAsleep ? _onProblem?.call(RemotePlayerProblem.gone) : _lose();
    }
  }

  void _forgetPage() {
    _hasSpoken = _isInUse = false;
    _isTold = true;
    _session = null;
    _run = null;
    _forget();
  }

  void _lose() {
    _onProblem?.call(RemotePlayerProblem.gone);
    _onTrouble(CastTrouble.gone);
  }

  @override
  Future<void> rest() async {
    if (_onTold == null) {
      // Nobody has it yet, so it is still made ready.
      return;
    }

    _isResting = true;
    await _beginning;
    _isOn ? null : await _awaitReport(limit: castStopLimit);
    if (_isResting && !isLeft) {
      carrier.isWatched = false;
    }
  }

  @override
  void wake() {
    _isResting = false;
    carrier.isWatched = true;
  }

  @override
  Future<void> greet() async {
    await _say(const {'type': 'hello'});
    carrier.askPlayer(const {'type': 'GET_STATUS'}).ignore();
  }

  @override
  Future<void> launch() => _launching ??= _launch().whenComplete(() => _launching = null);

  Future<void> _launch() async {
    // The page takes seconds until it is there, and nobody has told it anything until then.
    final entry = _letIn()..ignore();
    try {
      await carrier.launch(patience: castOwnLaunchLimit);
      await _awaitWord();
    } on CastFailure catch (error) {
      final isAboutPage = error.kind == CastFailureKind.refused || error.kind == CastFailureKind.unanswered;
      throw isAboutPage ? CastPageAbsent('$error') : error;
    }
    await entry;
  }

  /// The page hears nothing before it is up, and what it says then may come before anybody listens.
  Future<void> _awaitWord() async {
    final until = _steady() + castTakeLimit;
    while (!_hasSpoken) {
      if (_steady() >= until) {
        throw const CastPageAbsent('The page says nothing');
      }

      final word = _heard.stream.first;
      await greet();
      await word.timeout(castHelloInterval, onTimeout: () {});
    }
  }

  @override
  Future<bool> join(CastSent sent, {required Duration patience}) async {
    if (!await carrier.join()) {
      return false;
    }

    _items = sent.items;
    _run = sent.run;
    _since = _steady();
    _isJoining = _isInUse = true;
    try {
      await _awaitWord();
    } finally {
      _isJoining = false;
    }
    return _isOn;
  }

  @override
  Future<void> meet() async {
    if (await carrier.join()) {
      // It may have said something before anybody asked for that.
      _hasSpoken = false;
      _isInUse = true;
      await _awaitWord();
    }
  }

  // What is asked of the page

  @override
  Future<void> play(
    List<BaseItemDto> items, {
    required int start,
    required Duration from,
    required TrackChoice tracks,
  }) => _try(() {
    _checkFit([items[start]]);
    return _begin(items, start, from: from, tracks: tracks);
  });

  void _checkFit(List<BaseItemDto> items) {
    if (items.map(device.findObstacle).nonNulls.firstOrNull case final CastTrouble trouble) {
      _refuse(trouble, 'This does not go there');
    }
  }

  /// A queue that is too long goes there in part.
  Future<void> _begin(
    List<BaseItemDto> items,
    int index, {
    Duration from = Duration.zero,
    TrackChoice tracks = const TrackChoice(),
  }) {
    final (part, start) = takeAround(items, index, limit: castQueueLimit);
    final run = _random.nextInt(wordSpan).toRadixString(16);
    _forget();
    _since = askedAt ?? _steady();
    askedAt = null;
    _stopping = _trouble = null;
    _isFound = false;
    _run = run;
    _items = part;
    _at = start;
    _wish = _Wish(start, since: _since, from: from, tracks: tracks);
    _onStep(CastStep.starting);
    _tell();
    final work = _send(run, start, from: from, tracks: tracks);
    _beginning = work.onError((_, _) {});
    return work;
  }

  Future<void> _send(String run, int index, {required Duration from, required TrackChoice tracks}) async {
    try {
      await launch();
      // Something else may have been asked for meanwhile.
      if (run != _run) {
        return;
      }

      _keep();
      _watch();
      await carrier.askPlayer(
        writeLoad(
          run: run,
          sender: sender,
          version: _version,
          items: [for (final item in _items) item.id!],
          index: index,
          from: from,
          tracks: tracks,
          wishes: _findWishes(),
        ),
      );
    } on Exception catch (error) {
      // One that says nothing is watched already.
      if (run == _run && !(error is CastFailure && error.kind == CastFailureKind.unanswered)) {
        _run = null;
        _forget();
        // It begins on another page then.
        error is CastPageAbsent ? null : _tell();
        rethrow;
      }
    }
  }

  @override
  Future<void> control(PlaystateCommand command) => _try(
    () => switch (command) {
      PlaystateCommand.stop => _stop(),
      PlaystateCommand.pause => _order(() => const {'type': 'PAUSE'}),
      PlaystateCommand.unpause => _order(() => const {'type': 'PLAY'}),
      PlaystateCommand.nextTrack => _step(1),
      PlaystateCommand.previousTrack => _step(-1),
      _ => _refuse(CastTrouble.impossible, 'The page has no word for ${command.value}'),
    },
  );

  Future<void> _stop() async {
    // One that comes up for it has heard nothing yet.
    final (isThere, isMoving) = (_isOn && carrier.hasPage, _isMoving);
    if (isThere && isMoving) {
      _stopping = _run;
      _isTold = false;
    }
    _run = null;
    _forget();
    isPageKept = false;
    carrier.callOff();
    _onStep(CastStep.ready);
    _tell();
    if (isThere) {
      // Whoever wants to go on elsewhere does not wait for a line that is cut.
      await _finish(isMoving: isMoving).timeout(castStopLimit, onTimeout: () {});
    }
  }

  /// Google's player stops nothing that has not come yet, and nothing that has just given way to the next title. Those end
  /// with the page.
  Future<void> _finish({required bool isMoving}) async {
    if (isMoving) {
      final answer = await carrier.askPlayer({'type': 'STOP', 'mediaSessionId': ?_session});
      if (answer['type'] == 'MEDIA_STATUS') {
        return;
      }
    }

    await _awaitReport(limit: castStopLimit);
    await carrier.end();
    _forgetPage();
  }

  /// Shows the wish at once.
  Future<void> _step(int by) async {
    final from = _index;
    final index = from + by;
    if (!_isOn || isTheirs || index < 0 || index >= _items.length) {
      return;
    }

    _wish = _Wish(index, since: _steady());
    _tell();
    if (_steps case final _Steps steps when steps.isOpen) {
      steps.goal = index;
      return;
    }

    final steps = _Steps(index);
    int? last = _at;
    Json? write() {
      // What was asked before may still be on its way, and leads to where these begin. When the page has moved since, or
      // has refused this, it has said where it is.
      final jump = steps.goal - (_at == last ? from : _at);
      last = null;
      return jump == 0
          ? null
          : {
              'type': 'QUEUE_UPDATE',
              'jump': jump,
              'customData': {'owner': sender.userId},
            };
    }

    await _order(write, steps: steps, isWanted: () => _steps == steps);
  }

  @override
  Future<void> seekTo(Duration position) => _try(() {
    _dropAim();
    return _order(() => {'type': 'SEEK', 'currentTime': toSeconds(position)});
  });

  /// A finger moves faster than a television shows, so the page hears of it now and then, and at once when it is gone.
  @override
  void aim(Duration? position) {
    if (_left != null) {
      return;
    }

    _aim = position;
    if (position == null || _aiming == null) {
      _aiming?.cancel();
      _aiming = position == null ? null : Timer.periodic(castAimInterval, (_) => _sayAim());
      _sayAim();
    }
  }

  void _sayAim() {
    final aim = _aim;
    if (aim != _aimed) {
      _aimed = aim;
      _say({
        'type': 'aim',
        'at': aim == null ? null : toSeconds(aim),
      }).onError<CastFailure>((error, _) => _logger.debug('Could not show a place on the Chromecast: $error')).ignore();
    }
  }

  /// A jump and the end of the film end that on the page as well.
  void _dropAim() {
    _aiming?.cancel();
    _aiming = _aim = _aimed = null;
  }

  @override
  Future<void> skip() => _try(() => _say(const {'type': 'skip'}));

  @override
  Future<void> add(List<BaseItemDto> items, {required bool isNext}) => _try(() async {
    _checkFit(items);
    if (!_isOn) {
      return _begin(items, 0);
    }

    final at = isNext ? _index + 1 : _items.length;
    _items = [..._items.take(at), ...items, ..._items.skip(at)];
    _keep();
    _tell();
    await _order(
      () => {
        'type': 'QUEUE_INSERT',
        'items': [
          for (final item in items) {'media': writeCastMedia(item.id!)},
        ],
        'customData': {'owner': sender.userId, 'isNext': isNext},
      },
      isWanted: () => true,
    );
  });

  @override
  Future<void> obey(GeneralCommandType command, Map<String, Object> arguments) => _try(
    () => switch ((command, arguments)) {
      (GeneralCommandType.setVolume, {'Volume': final int level}) => carrier.setVolume(level / PlaybackVolume.highest),
      (GeneralCommandType.mute, _) => carrier.setMuted(isMuted: true),
      (GeneralCommandType.unmute, _) => carrier.setMuted(isMuted: false),
      (GeneralCommandType.setAudioStreamIndex, {'Index': final int index}) => _choose(audio: index),
      (GeneralCommandType.setSubtitleStreamIndex, {'Index': final int index}) => _choose(subtitle: index),
      _ => _refuse(CastTrouble.impossible, 'The page has no word for ${command.value}'),
    },
  );

  /// Names all that are to be on. The page may still be busy with the last choice.
  Future<void> _choose({int? audio, int? subtitle}) {
    final last = _choice ?? _tracks;
    final choice = _choice = TrackChoice(
      sourceId: last.sourceId,
      audioIndex: audio ?? last.audioIndex,
      subtitleIndex: subtitle ?? last.subtitleIndex,
    );
    final ids = [?choice.audioIndex, if (choice.subtitleIndex case final int index when index >= 0) index];
    return _order(() => {'type': 'EDIT_TRACKS_INFO', 'activeTrackIds': ids});
  }

  /// It is about what is on, so it comes after whatever the page is still to be told of that. With nothing on, nobody
  /// has to hear it. While something loads the player keeps every order for later, and nobody here waits for that.
  /// [write] is asked for the words each time, and has none when it has come about by itself. [isWanted] says whether to
  /// ask again when another title has come in between. Without it that is so for the same one.
  Future<void> _order(Json? Function() write, {_Steps? steps, bool Function()? isWanted}) async {
    _steps?.isOpen = false;
    _steps = steps ?? _steps;
    final run = _run;
    await _beginning;
    steps?.isOpen = false;
    if (!_isOn || run != _run) {
      return;
    }

    final (index, isHeld) = (_index, !_isMoving);
    final work = _give(
      write,
      isWanted: () => _isOn && run == _run && (isWanted?.call() ?? _index == index),
      limit: isHeld ? castHoldLimit : answerLimit,
    );
    isHeld ? work.onError<CastFailure>(_onIgnored).ignore() : await work;
  }

  Future<void> _give(Json? Function() write, {required bool Function() isWanted, required Duration limit}) async {
    final words = write();
    if (words == null) {
      return;
    }

    final session = _session;
    final answer = await carrier.askPlayer({...words, 'mediaSessionId': ?session}, limit: limit);
    if (answer case {'type': final String type && != 'MEDIA_STATUS'}) {
      _logger.debug('The player on the Chromecast says $type ${answer['reason']} to ${words['type']}');
      if (_session != session && isWanted()) {
        return _give(write, isWanted: isWanted, limit: limit);
      }
    }
  }

  void _onIgnored(CastFailure error, StackTrace _) => _logger.debug('The Chromecast has not taken it: $error');

  Future<void> _say(Json words) => carrier.tell(everyfinNamespace, words);

  Never _refuse(CastTrouble trouble, String reason) {
    _onTrouble(trouble);
    throw RemoteLinkFailed(RemotePlayerProblem.failed, reason);
  }

  Future<void> _try(Future<void> Function() work) async {
    try {
      await work();
    } on CastFailure catch (error) {
      if (_left == null && !_isLost) {
        _onTrouble(CastTrouble.unanswered);
      }
      throw RemoteLinkFailed(RemotePlayerProblem.failed, '$error');
    }
  }

  // The end

  @override
  void close() => unawaited(leave());

  @override
  Future<void> leave() => _left ??= _leave();

  @override
  bool get isLeft => _left != null;

  Future<void> _leave() async {
    final isFollowed = _onTold != null;
    _onTold = null;
    _onProblem = null;
    _dropAim();
    if (isFollowed) {
      await _beginning;
    }
    _patience?.cancel();
    if (_isLost || _isOn) {
      carrier.leave();
      return _onLeft(isDone: false);
    }

    // The page has to be let in for that.
    await _awaitReport(limit: castReportLimit);
    // A device that hangs does not keep its sign-in.
    await [_onLeft(isDone: true), isPageKept || _isInUse ? Future.sync(carrier.leave) : carrier.clear()].wait;
  }

  /// Until the page has told the server where the last title stopped.
  Future<void> _awaitReport({required Duration limit}) async =>
      _isTold ? null : await _heard.stream.firstWhere((_) => _isTold).timeout(limit, onTimeout: () {});
}
