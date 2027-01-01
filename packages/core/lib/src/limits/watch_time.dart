import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../downloads/here_client.dart';
import '../library/item_abilities.dart';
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

typedef _Answer = ({bool isKnown, TimeToday? today});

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
      ..isTimeOver = _isTimeOver
      ..renewTime = (() => ask().timeout(_patience, onTimeout: () => null));
    _awayTime?.onAnswer = _onAnswer;
    _awayTime?.onRevoke = _update;
    _offer.listen((offer) {
      _limited = _isLimited(offer);
      _onOffer();
    });
    events.isConnected.listen((isConnected) => isConnected ? unawaited(_renew()) : null);
    if (client is HereClient) {
      client.isAway.listen((away) => !away && _disagree ? unawaited(_renew()) : null);
    }
    _player.state.listen((state) {
      if (state.phase == QueuePhase.loading && _disagree) {
        unawaited(_renew());
      }
      _follow();
    });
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

  /// The latest question, and which attempt that was.
  ({int attempt, Future<_Answer> answer})? _asked;
  bool _hasStarted = false;

  /// Since when what plays is not taken off yet. Null while nothing does.
  DateTime? _since;
  Timer? _count;
  DateTime? _due;
  bool _ending = false;

  /// For how long the last episode may still go on where this device counts by itself, once the time is over. It gets that
  /// once.
  Duration? _rest;
  bool _canFinish = false;

  /// When something was ended here without an order.
  DateTime? _endedAt;
  bool _wasOn = false;
  bool _isRefused = false;

  /// Whether the server has said that there is news, and not yet what.
  bool _isHearing = false;

  /// Whether somebody has set how long this person may watch.
  bool get isLimited => _limited;
  late bool _limited = _isLimited(_offer.value);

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
    _onOffer();
  }

  /// Asks how it stands now. Returns null for whoever has no limit, and when nobody answers.
  Future<TimeToday?> ask() async => (await _ask()).today;

  Future<_Answer> _ask() {
    final attempt = ++_attempt;
    final answer = _askAs(attempt);
    _asked = (attempt: attempt, answer: answer);
    return answer;
  }

  Future<_Answer> _askAs(int attempt) async {
    try {
      final away = _couldBeAway;
      final said = await (away ? _awayTime!.tell(_client) : _client.send('GET', _address));
      if (attempt != _attempt) {
        return await _askedSince(attempt);
      }
      if (away && said == null) {
        return (isKnown: false, today: null);
      }
      if (!away) {
        _onAnswer(TimeToday.answer(said));
      }
      return (isKnown: true, today: today.value);
    } on Exception catch (error) {
      _logger.debug('Nobody knows how much time is left: $error');
      if (error is RequestRejected && error.statusCode == 404) {
        unawaited(_plugin.ask());
      }
      if (_away != null && attempt == _attempt) {
        _update();
      }
      return (isKnown: false, today: null);
    }
  }

  /// A newer question answers this one as well: the order to stop comes right after the news, and asks again.
  Future<_Answer> _askedSince(int attempt) async => switch (_asked) {
    (attempt: final latest, :final answer) when latest > attempt => answer,
    _ => (isKnown: false, today: null),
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
    _update();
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
    if (!mayBe || !_player.isWatching) {
      return false;
    }

    await ask().timeout(_patience, onTimeout: () => null);
    return _isTimeOver();
  }

  /// Holds back what plays, as the server has ordered. What was held back here already stays as it is: that order was on its
  /// way by then.
  Future<void> obey() async {
    final endedAt = _endedAt;
    _endedAt = null;
    if (endedAt == null || _now().difference(endedAt) > _onItsWay) {
      await _hold(ordered: true);
    }
  }

  /// The server says it again after so long, unless it has heard that nothing plays any more.
  static const _onItsWay = Duration(seconds: 10);

  /// Nobody waits longer for a stop, whyever it was asked for.
  static const _patience = Duration(seconds: 2);

  // A lifted limit may return while the app is away, with exactly the same offer as before.
  bool get _disagree => _limited != _isLimited(_offer.value);

  Future<void> _renew() async => _hasStarted && (isLimited || _disagree) && !_isOver() ? await ask() : null;

  void _onOffer() {
    _attempt++;
    if (_awayTime case final AwayTime away) {
      away.canTell = _couldBeAway;
      if (_offer.value?.values['away'] != true) {
        away.revoke();
      }
    }
    isLimited || _disagree ? unawaited(_renew()) : _update();
  }

  void _onAnswer(TimeToday? answer) {
    _limited = answer != null;
    _update(answer: answer);
    if (_disagree || _couldBeAway && _offer.value!.values['away'] != _awayTime!.isAllowed) {
      unawaited(_plugin.ask());
    }
  }

  void _onPlayback(PlaybackState playing) {
    final wasRefused = _isRefused;
    _isRefused = playing.phase == PlaybackPhase.failed && playing.problem == PlaybackProblem.notAllowed;
    if (_isRefused && !wasRefused && isLimited && _player.isWatching) {
      unawaited(_explain());
    }
    _follow();
  }

  /// The server refuses something. That is nearly always why, and nobody has to read of another reason first.
  Future<void> _explain() async {
    _update(answer: TimeToday.over);
    await ask();
    if (_isTimeOver()) {
      _player.noteTimeIsOver();
    }
  }

  bool _isTimeOver() => (_away?.today ?? today.value)?.isOver ?? false;

  bool get _open {
    final QueuePlayerState(:phase, :item) = _player.state.value;
    final playback = _player.playback.state.value.phase;
    return phase == QueuePhase.open &&
        (playback == PlaybackPhase.playing || playback == PlaybackPhase.paused) &&
        _player.isWatching &&
        item != null &&
        (item.takesTime || item.isTvChannel || item.isProgramme);
  }

  bool get _playing => _open && _player.playback.state.value.phase == PlaybackPhase.playing;

  void _follow() {
    if (isLimited && (_wasOn != _open || (_since != null) != _playing)) {
      _update();
    }
  }

  /// One reading for the display, the end of playback and the next tick. A server answer can belong to
  /// yesterday by the time it arrives. Where there is a plan only its balance for this instant applies.
  void _update({TimeToday? answer, bool waited = false}) {
    final open = isLimited && _open;
    final local = open && _player.playback.isFromHere;
    final playing = open && _playing;
    final now = _now();
    final elapsed = _since == null ? Duration.zero : now.difference(_since!);
    _since = playing ? now : null;
    _awayTime?.playing = playing;
    if (_wasOn && !open) {
      if (isLimited && !_player.hasFailed) {
        unawaited(_player.playback.reported.then((_) => _renew()));
      }
      _rest = null;
      _canFinish = false;
    }
    _wasOn = open;

    final before = today.value;
    final away = _away;
    var next = !isLimited ? null : away?.today ?? answer ?? before?.after(elapsed);
    if (away != null && next != null) {
      if (!next.isOver) {
        _rest = null;
        if (playing) {
          _canFinish = true;
        }
      } else {
        if (_rest case final Duration rest) {
          _rest = rest > elapsed ? rest - elapsed : null;
        }
        if (_findRest() case final Duration rest when _canFinish && (waited || answer?.state == TimeState.finishing)) {
          _canFinish = false;
          _rest = rest + _slack;
          if (waited) {
            _news.add(TimeNews.finishing);
          }
        }
        if (_rest != null) {
          next = TimeToday(state: TimeState.finishing, whole: next.whole, left: next.left, next: next.next);
        }
      }
      final left = next.left;
      if (_client is HereClient &&
          _client.isAway.value &&
          before != null &&
          timeWarnings.any((at) => before.left > at && left <= at)) {
        _news.add(TimeNews.little);
      }
    }
    today.value = next;

    final over = open && away != null && next?.state == TimeState.over;
    if (local && away == null || over && (answer != null || waited)) {
      unawaited(_hold());
      return;
    }
    if (over && !_ending) {
      unawaited(_endAway());
    }
    _schedule(now, local, away);
  }

  /// An earlier tick stays where it is, even when a question takes time or gets no answer.
  void _schedule(DateTime now, bool local, AwayTime? away) {
    Duration? wait = local ? away?.remaining : null;
    if (_since != null && !_ending) {
      var tick = watchTimeTick;
      if (away != null) {
        for (final end in [_rest ?? today.value?.left, away.untilTomorrow]) {
          if (end != null && end < tick) {
            tick = end;
          }
        }
      }
      wait = tick;
    }
    if (wait != null && _due != null && !_due!.isAfter(now.add(wait))) {
      return;
    }
    _count?.cancel();
    _due = wait == null ? null : now.add(wait);
    _count = wait == null
        ? null
        : Timer(wait, () {
            _due = null;
            _awayTime?.keep();
            _update();
          });
  }

  Future<void> _endAway() async {
    _ending = true;
    final playing = _player.queue.state.value.current;
    final reply = await _ask().timeout(_patience, onTimeout: () => (isKnown: false, today: null));
    _ending = false;
    _update(waited: !reply.isKnown && playing == _player.queue.state.value.current && _open);
  }

  Future<void> _hold({bool ordered = false}) {
    if (!ordered) {
      _endedAt = _now();
    }
    return _player.holdBack();
  }

  /// How long the episode that plays still takes when that is little enough for it to finish.
  Duration? _findRest() {
    final PlaybackState(:item, :duration) = _player.playback.state.value;
    final rest = duration - _player.playback.position.value;
    return item?.type == BaseItemKind.episode && duration > Duration.zero && rest <= finishLimit ? rest : null;
  }
}
