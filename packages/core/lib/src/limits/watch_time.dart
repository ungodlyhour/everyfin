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
class WatchTime {
  WatchTime({
    required JellyfinClient client,
    required ServerPlugin plugin,
    required ServerEvents events,
    required QueuePlayer player,
    required bool Function() isOver,
    required DateTime Function() now,
    required Logger logger,
  }) : _client = client,
       _plugin = plugin,
       _player = player,
       _isOver = isOver,
       _now = now,
       _logger = logger {
    _player.isTimeOver = () => today.value?.isOver ?? false;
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
  late final Observable<FeatureOffer?> _offer = _plugin.offer(PluginFeature.limits);

  /// Null for whoever has no limit, and until the server has said how it stands.
  final today = Observable<TimeToday?>(null);
  int _attempt = 0;
  bool _hasStarted = false;

  /// Since when what plays is not taken off yet. Null while nothing does.
  DateTime? _since;
  Timer? _count;
  bool _wasOn = false;
  bool _isRefused = false;

  /// Whether the server has said that there is news, and not yet what.
  bool _isHearing = false;

  /// Whether somebody has set how long this person may watch.
  bool get isLimited => _isLimited(_offer.value);

  static bool _isLimited(FeatureOffer? offer) => offer?.values['minutes'] is int;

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
      final said = await _client.send('GET', _address);
      final next = TimeToday.read(said);
      if (attempt == _attempt) {
        _set(next);
        if ((next != null) != isLimited) {
          // Somebody has set or lifted it since. What else depends on that goes by what the plugin says of itself.
          unawaited(_plugin.ask());
        }
      }
      return (isKnown: true, today: next);
    } on Exception catch (error) {
      _logger.debug('Nobody knows how much time is left: $error');
      if (error is RequestRejected && error.statusCode == 404) {
        unawaited(_plugin.ask());
      }
      return (isKnown: false, today: null);
    }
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
    }
    _wasOn = isOn;
    if (!isOn || _player.playback.state.value.phase != PlaybackPhase.playing) {
      return _stop();
    }

    _since ??= _now();
    _count ??= Timer.periodic(watchTimeTick, (_) => _pass());
  }

  void _stop() {
    _pass();
    _count?.cancel();
    _count = _since = null;
  }

  void _pass() {
    if ((_since, today.value) case (final DateTime since, final TimeToday known)) {
      final now = _now();
      _since = now;
      today.value = known.after(now.difference(since));
    }
  }
}
