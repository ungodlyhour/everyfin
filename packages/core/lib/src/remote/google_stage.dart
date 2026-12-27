import 'dart:async';

import '../constants.dart';
import '../ports.dart';
import 'cast_carrier.dart';
import 'google_cast.dart';

/// A Chromecast at the end of Google's line, for as long as it is used from here. Google's code always brings a page along
/// when it gets to a device. So whatever only looks at the device goes over a line of our own, which is told nothing.
class GoogleStage implements CastCarrier {
  GoogleStage(
    this._device, {
    required GoogleCast google,
    required CastCarrier Function() newLine,
    required Duration Function() steady,
    required Logger logger,
  }) : _google = google,
       _newLine = newLine,
       _steady = steady,
       _logger = logger;

  static const _gone = CastFailure(CastFailureKind.refused, 'The page is gone');
  static const _left = CastFailure(CastFailureKind.unreachable, 'The device is left');

  final CastNeighbour _device;
  final GoogleCast _google;
  final CastCarrier Function() _newLine;
  final Duration Function() _steady;
  final Logger _logger;
  void Function(CastSaying said)? _onSaid;
  void Function(CastChange change)? _onChanged;

  /// Of our page.
  late String _page;

  /// The line that looks, and how many wait for what it sees.
  CastCarrier? _line;
  int _looking = 0;

  /// Whether the device was chosen by now. Until then one look follows the other.
  bool _isChosen = false;

  GoogleSession? _session;
  Future<void>? _launching;

  /// Whether to ask for our page again when the device refuses it.
  bool _isWanted = false;

  /// Whether our page was there before us.
  bool _isFound = false;
  bool _isLeft = false;

  /// Our page goes because we want it to.
  bool _isEnding = false;

  /// Google has lost the device, and tries by itself to get back to it.
  bool _isCut = false;
  bool _isWatched = true;

  /// Completes when something gets there again, and somebody is here for that. Null while it is so.
  Completer<void>? _absence;

  /// What nobody was here to see.
  CastChange? _unseen;

  /// Google's code asks the player as well, and counts from a low number.
  int _asked = 1 << 29;
  final _questions = <Object, Completer<Json>>{};

  @override
  void follow({required void Function(CastSaying said) onSaid, required void Function(CastChange change) onChanged}) {
    _onSaid = onSaid;
    _onChanged = onChanged;
  }

  @override
  Future<CastLook> look() => _see((line) => line.look());

  Future<T> _see<T>(Future<T> Function(CastCarrier line) work) async {
    final line = _line ??= _newLine();
    _looking++;
    try {
      return await work(line);
    } finally {
      _looking--;
      _closeLine();
    }
  }

  void _closeLine() {
    if (_looking == 0 && (_isChosen || _isLeft)) {
      _line?.leave();
      _line = null;
    }
  }

  /// The device says at once when it does not. Google may take a moment to find one that does.
  @override
  Future<bool> knows(String page) async {
    final finding = _google.find(_device, limit: castFindLimit)..ignore();
    if (!await _see((line) => line.knows(page))) {
      return false;
    }

    await finding;
    return true;
  }

  @override
  Future<void> open(String page) {
    _page = page;
    return _google.find(_device, limit: castReturnLimit);
  }

  /// Google's code looks by itself whether a device is real, each time before it says anything there.
  @override
  Future<void> vouch() async {
    _isChosen = true;
    _closeLine();
  }

  @override
  Future<bool> join() async {
    if (!hasPage) {
      if ((await look()).shown?.id != _page) {
        return false;
      }

      await _start();
      if (!_isFound) {
        // That one has ended just now, and this is another.
        await end();
        return false;
      }
    }
    return _isFound = true;
  }

  @override
  Future<bool> launch({required Duration patience}) async {
    if (!hasPage) {
      _isWanted = true;
      await (_launching ??= _launch(patience).whenComplete(() => _launching = null));
    }
    return _isFound;
  }

  Future<void> _launch(Duration patience) async {
    final since = _steady();
    while (true) {
      try {
        return await _start();
      } on CastFailure catch (error) {
        // A device does that for a moment after the end of the last page.
        _logger.debug('Google does not get to our page: $error');
        if (_isLeft || _steady() - since >= patience) {
          rethrow;
        }
        await Future<void>.delayed(castLaunchInterval);
        if (!_isWanted) {
          rethrow;
        }
      }
    }
  }

  Future<void> _start() async {
    if (_isLeft) {
      // Google's code has one session for everybody, and by now that may be the one of somebody else.
      throw _left;
    }

    final session = await _google.start(_device, limit: castReachLimit, onSaid: _hear, onChanged: _change);
    _isFound = session.wasThere;
    if (_isLeft) {
      // Nobody is left who could end it later.
      _isFound ? session.leave() : session.end().ignore();
      throw _left;
    }
    _session = session;
  }

  @override
  void callOff() => _isWanted = false;

  @override
  bool get hasPage => _session != null;

  /// Does [work] with our page as soon as something gets there.
  Future<T> _with<T>(Future<T> Function(GoogleSession session) work) async {
    await _absence?.future;
    return work(_session ?? (throw _gone));
  }

  @override
  Future<void> tell(String namespace, Json words) => _with((session) => session.say(namespace, words));

  @override
  Future<Json> askPlayer(Json question, {Duration limit = answerLimit}) async {
    final number = ++_asked;
    final answer = _questions[number] = Completer()..future.ignore();
    try {
      await tell(mediaNamespace, {...question, 'requestId': number});
      return await answer.future.timeout(
        limit,
        onTimeout: () => throw CastFailure(CastFailureKind.unanswered, 'No answer to ${question['type']}'),
      );
    } finally {
      _questions.remove(number);
    }
  }

  @override
  CastLoudness? get volume => _session?.volume;

  @override
  Future<void> setVolume(double level) => _with((session) async {
    await session.setVolume(level);
    if (level > 0 && (session.volume?.isMuted ?? false)) {
      await session.setMuted(isMuted: false);
    }
  });

  @override
  Future<void> setMuted({required bool isMuted}) => _with((session) => session.setMuted(isMuted: isMuted));

  @override
  Future<void> end() => _with((session) async {
    _isEnding = true;
    try {
      await session.end().timeout(
        castStopLimit,
        onTimeout: () => throw const CastFailure(CastFailureKind.unanswered, 'The page does not end'),
      );
    } finally {
      _isEnding = false;
    }
    _session == session ? _forget() : null;
  });

  @override
  Future<void> clear() async {
    callOff();
    await _empty().timeout(castStopLimit, onTimeout: () {});
    leave();
  }

  Future<void> _empty() async {
    try {
      // One that is on its way would come when nobody is there to end it.
      await _launching;
      hasPage ? await end() : null;
    } on CastFailure catch (error) {
      _logger.debug('Could not end our page on the Chromecast: $error');
    }
  }

  @override
  void leave() {
    _isLeft = true;
    _session?.leave();
    _forget();
    _closeLine();
    _absence?.complete();
    _absence = null;
  }

  /// Google's code stays there, with a service of its own. What it hears meanwhile is old by the time that somebody is back.
  @override
  set isWatched(bool isWatched) {
    _isWatched = isWatched;
    _settle();
  }

  void _hear(CastSaying said) {
    if (_isLeft || _absence != null) {
      return;
    }

    _onSaid?.call(said);
    if (said case (namespace: mediaNamespace, words: {'requestId': final Object number})) {
      _questions.remove(number)?.complete(said.words);
    }
  }

  void _change(CastChange change) {
    if (_isLeft) {
      return;
    }

    switch (change) {
      case CastChange.volume:
        _absence == null ? _onChanged?.call(change) : null;
      case CastChange.away || CastChange.back:
        _isCut = change == CastChange.away;
        _settle();
      case CastChange.cleared || CastChange.lost:
        _isCut = false;
        _forget();
        _unseen = _isEnding ? null : change;
        _settle();
    }
  }

  /// Says how it is by now, to whoever is here to hear it.
  void _settle() {
    final isAway = hasPage && _isCut || !_isWatched;
    final absence = _absence;
    if (isAway) {
      if (absence == null && hasPage) {
        _absence = Completer();
        _onChanged?.call(CastChange.away);
      }
      return;
    }

    _absence = null;
    absence?.complete();
    final unseen = _unseen;
    _unseen = null;
    unseen == null ? null : _onChanged?.call(unseen);
    absence == null || unseen == CastChange.lost ? null : _onChanged?.call(CastChange.back);
  }

  void _forget() {
    _session = null;
    for (final question in _questions.values) {
      question.completeError(_gone);
    }
    _questions.clear();
  }
}
