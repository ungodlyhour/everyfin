import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../observable.dart';
import '../playback/playback.dart';
import '../playback/queue_player.dart';
import '../plugin/plugin_answer.dart';
import '../plugin/server_plugin.dart';
import '../ports.dart';
import '../realtime/server_events.dart';
import 'away_time.dart';
import 'time_today.dart';

/// What the server means when it says that there is news about the time.
enum TimeNews {
  /// Nothing that anybody has to hear.
  none,

  /// Somebody gave them more.
  more,

  /// It is nearly over.
  little,

  /// It is over once this episode is.
  finishing,
  over,
}

/// How long this person may watch today, where an administrator has set that. It is the server that counts, that says when
/// little is left, and that ends what plays. While something plays this counts along, so that a screen can say how much
/// is left. Nothing here happens for anybody without a limit.
///
/// On the one device on which they may take films along ([AwayTime]), this does all of that by itself for as long as the
/// server is out of reach.
class WatchTime {
  WatchTime({
    required JellyfinClient client,
    required ServerPlugin plugin,
    required ServerEvents events,
    required QueuePlayer player,
    required bool Function() isOver,
    required DateTime Function() now,
    required Logger logger,
    AwayTime? away,
  }) : _client = client,
       _plugin = plugin,
       _player = player,
       _isOver = isOver,
       _now = now,
       _logger = logger,
       _awayTime = away {
    _player
      ..isTimeOver = (() => today.value?.isOver ?? false)
      ..renewTime = (() => ask().timeout(_patience, onTimeout: () => null));
    _offer.listen((_) => _onOffer());
    events.isConnected.listen((isConnected) => isConnected ? unawaited(_renew()) : null);
    _player.state.listen((_) => _follow());
    _player.playback.state.listen(_onPlayback);
  }

  static const _address = '/everyfin/api/limits/1/me';

  final JellyfinClient _client;
  final ServerPlugin _plugin;
  final QueuePlayer _player;

  /// Whether somebody else is watching by now, or nobody.
  final bool Function() _isOver;

  /// By a clock that only runs.
  final DateTime Function() _now;
  final Logger _logger;

  /// Null where nobody takes anything along.
  final AwayTime? _awayTime;
  late final Observable<FeatureOffer?> _offer = _plugin.offer(PluginFeature.limits);

  /// Null for whoever has no limit, and until the server has said how it stands.
  late final today = Observable<TimeToday?>(_away?.today);

  /// What nobody else says while the server is out of reach.
  Stream<TimeNews> get news => _news.stream;
  final _news = StreamController<TimeNews>.broadcast(sync: true);
  int _attempt = 0;
  bool _hasStarted = false;

  /// Since when what plays is not taken off yet. Null while nothing does.
  DateTime? _since;
  Timer? _count;
  Timer? _end;

  /// For how long the last episode may still go on where this device counts by itself, once the time is over. It gets that
  /// once.
  Duration? _rest;
  bool _hadRest = false;

  /// When something was ended here without an order.
  DateTime? _endedAt;
  bool _wasOn = false;
  bool _isRefused = false;

  /// Whether the server has said that there is news, and not yet what.
  bool _isHearing = false;

  /// Whether somebody has set how long this person may watch.
  bool get isLimited => _isLimited(_offer.value);

  /// The same of somebody who is not there now, by what the plugin has said to them last.
  static bool wasLimited(PluginAnswer? answer) => _isLimited(answer?.offer(PluginFeature.limits));

  static bool _isLimited(FeatureOffer? offer) => offer?.values['minutes'] is int;

  /// Null where this device does not count by itself.
  AwayTime? get _away => switch (_awayTime) {
    final AwayTime away when isLimited && away.isAllowed => away,
    _ => null,
  };

  /// Whether the plugin knows of devices that could do so. A device says that it is one by asking in that way.
  bool get _couldBeAway => _awayTime != null && _offer.value?.values['away'] is bool;

  /// Everything that is on the screen has been asked for and is there, so that this is in nobody's way.
  void start() {
    _hasStarted = true;
    unawaited(_renew());
  }

  /// Asks how it stands now. Returns null for whoever has no limit, and when nobody answers.
  Future<TimeToday?> ask() async => (await _ask()).today;

  Future<({bool isKnown, TimeToday? today})> _ask() async {
    final attempt = ++_attempt;
    try {
      final said = await (_couldBeAway ? _awayTime!.tell(_client) : _client.send('GET', _address));
      final next = TimeToday.read(said);
      if (attempt == _attempt) {
        _rest = next?.state == TimeState.finishing ? (_findRest() ?? Duration.zero) + _slack : null;
        _set(next);
        final isOther = _couldBeAway && _offer.value!.values['away'] != _awayTime!.isAllowed;
        if ((next != null) != isLimited || isOther) {
          // Somebody has changed it since. What else depends on that goes by what the plugin says of itself.
          unawaited(_plugin.ask());
        }
      }
      return (isKnown: true, today: next);
    } on Exception catch (error) {
      _logger.debug('Nobody knows how much time is left: $error');
      if (error is RequestRejected && error.statusCode == 404) {
        unawaited(_plugin.ask());
      }
      if (_away case final AwayTime away when attempt == _attempt) {
        _set(_readAway(away));
      }
      return (isKnown: false, today: null);
    }
  }

  /// How it stands as far as this device knows. An episode that may finish still does.
  TimeToday? _readAway(AwayTime away) => switch (away.today) {
    final TimeToday today when today.isOver && _rest != null => TimeToday(
      state: TimeState.finishing,
      whole: today.whole,
      left: today.left,
      next: today.next,
    ),
    final today => today,
  };

  /// An administrator has let somebody take films along on this device, or on another one now. Returns whether they may do
  /// that here, or null when nobody knows.
  Future<bool?> hearOfDevice() async {
    final (:isKnown, today: _) = await _ask();
    unawaited(_plugin.ask());
    return isKnown ? _away != null : null;
  }

  /// The server says that there is news. Returns what it is, or null when nobody knows.
  Future<TimeNews?> hear() async {
    _pass();
    final before = today.value;
    _isHearing = true;
    final (:isKnown, today: now) = await _ask();
    _isHearing = false;
    return isKnown ? _compare(before, now) : null;
  }

  static TimeNews _compare(TimeToday? before, TimeToday? now) => switch (now?.state) {
    null => TimeNews.none,
    // Whoever only looks at a title hears it again and again.
    TimeState.finishing => before?.state == TimeState.finishing ? TimeNews.none : TimeNews.finishing,
    TimeState.over => TimeNews.over,
    TimeState.on when before != null && (before.isOver || now!.left - before.left > _slack) => TimeNews.more,
    TimeState.on => TimeNews.little,
  };

  /// What this counts can be some seconds away from what the server does.
  static const _slack = Duration(minutes: 1);

  /// Whether what plays is told to stop because the time is over, rather than by somebody. Asked of the server each time,
  /// as the order to stop comes right after the news.
  Future<bool> isWhyToStop() async {
    // The first limit that somebody gets may leave nothing. Then the order comes before the plugin has said that they have one.
    final mayBe = isLimited || _isHearing || today.value != null;
    if (!mayBe || !_player.hasVideo) {
      return false;
    }

    await ask().timeout(_patience, onTimeout: () => null);
    return today.value?.isOver ?? false;
  }

  /// Holds back what plays, as the server has ordered. What was held back here already stays as it is: that order was on its
  /// way by then.
  Future<void> obey() async {
    final endedAt = _endedAt;
    _endedAt = null;
    if (endedAt == null || _now().difference(endedAt) > _onItsWay) {
      await _player.holdBack();
    }
  }

  /// The server says it again after so long, unless it has heard that nothing plays any more.
  static const _onItsWay = Duration(seconds: 10);

  /// Nobody waits longer for a stop, whyever it was asked for.
  static const _patience = Duration(seconds: 2);

  Future<void> _renew() async => _hasStarted && isLimited && !_isOver() ? await ask() : null;

  void _onOffer() => isLimited ? unawaited(_renew()) : _set(null);

  void _set(TimeToday? next) {
    _since = _since == null ? null : _now();
    today.value = next;
    _follow();
  }

  void _onPlayback(PlaybackState playing) {
    final wasRefused = _isRefused;
    _isRefused = playing.phase == PlaybackPhase.failed && playing.problem == PlaybackProblem.notAllowed;
    if (_isRefused && !wasRefused && isLimited && _player.hasVideo) {
      unawaited(_explain());
    }
    _follow();
  }

  /// The server refuses something. That is nearly always why, and nobody has to read of another reason first.
  Future<void> _explain() async {
    _set(TimeToday.over);
    await ask();
    if (today.value?.isOver ?? false) {
      _player.noteTimeIsOver();
    }
  }

  /// Counts for as long as a video plays, and asks again once it is over.
  void _follow() {
    if (!isLimited) {
      return _stop();
    }

    final isOn = _player.hasVideo;
    if (_wasOn && !isOn) {
      // The server first has to hear how far it was watched.
      unawaited(_player.playback.reported.then((_) => _renew()));
      _rest = null;
      _hadRest = false;
    }
    _wasOn = isOn;
    if (!isOn || _player.playback.state.value.phase != PlaybackPhase.playing) {
      return _stop();
    }

    _since ??= _now();
    _count ??= Timer.periodic(watchTimeTick, (_) => _pass());
    _awaitEnd();
  }

  /// Nobody else ends a film while the server is out of reach, so that is not left until the next time that this counts.
  void _awaitEnd() {
    final left = _rest ?? today.value?.left;
    if (_away != null && left != null && left < watchTimeTick) {
      _end ??= Timer(left, () {
        _end = null;
        _pass();
      });
    }
  }

  void _stop() {
    _pass();
    _count?.cancel();
    _end?.cancel();
    _count = _end = _since = null;
  }

  void _pass() {
    if ((_since, today.value) case (final DateTime since, final TimeToday known)) {
      final now = _now();
      final watched = now.difference(since);
      _since = now;
      switch (_away) {
        case null:
          today.value = known.after(watched);
        case final AwayTime away:
          away.pass(watched, isFromHere: _player.playback.isFromHere);
          _passAway(away, watched, before: known);
      }
    }
  }

  /// Does what the server would, as long as that hears nothing.
  void _passAway(AwayTime away, Duration watched, {required TimeToday before}) {
    if (_rest case final Duration rest) {
      _rest = rest > watched ? rest - watched : null;
    }
    final now = _readAway(away) ?? before;
    today.value = now;
    if (now.state == TimeState.over) {
      unawaited(_endAway());
    } else {
      if (!away.isHeard && timeWarnings.any((left) => before.left > left && now.left <= left)) {
        _news.add(TimeNews.little);
      }
      _awaitEnd();
    }
  }

  /// The time is over, unless the server knows better. It ends what plays by itself, and so does this, as an order of its may
  /// not arrive.
  Future<void> _endAway() async {
    final playing = _player.queue.state.value.current;
    final (:isKnown, today: _) = await _ask();
    final isMeant = playing == _player.queue.state.value.current && _player.hasVideo;
    // What was held back meanwhile waits already.
    if (!isMeant || _player.state.value.phase != QueuePhase.open || today.value?.state != TimeState.over) {
      return;
    }

    if ((_away, _findRest()) case (final AwayTime away, final Duration rest) when !isKnown && !_hadRest) {
      _rest = rest + _slack;
      _hadRest = true;
      today.value = _readAway(away);
      _news.add(TimeNews.finishing);
      _awaitEnd();
    } else {
      _endedAt = _now();
      await _player.holdBack();
    }
  }

  /// How long the episode that plays still takes when that is little enough for it to finish.
  Duration? _findRest() {
    final PlaybackState(:item, :duration) = _player.playback.state.value;
    final rest = duration - _player.playback.position.value;
    return item?.type == BaseItemKind.episode && duration > Duration.zero && rest <= finishLimit ? rest : null;
  }
}
