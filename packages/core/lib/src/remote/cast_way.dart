import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../playback/playback.dart';
import 'cast_link.dart';
import 'fcast_link.dart';
import 'remote_link.dart';
import 'remote_question.dart';

/// To a device for as long as it is chosen, whichever page it has on. That comes with the first title.
class CastWay implements OwnLink {
  /// [findDoubt] looks what would end if something began there, and [ask] asks the person about that. When our own page
  /// does not come, [goWithout] finds the link that takes its place, or none. [onFailed] hears why something cannot play
  /// there where the link itself has not said so.
  CastWay(
    this._link, {
    required Future<InsteadQuestion?> Function(CastLink link, {required bool isChoosing}) findDoubt,
    required Future<bool> Function(InsteadQuestion question) ask,
    required Future<CastLink?> Function(CastLink link) goWithout,
    required void Function(Exception error) onFailed,
  }) : _findDoubt = findDoubt,
       _ask = ask,
       _goWithout = goWithout,
       _onFailed = onFailed;

  CastLink _link;
  final Future<InsteadQuestion?> Function(CastLink link, {required bool isChoosing}) _findDoubt;
  final Future<bool> Function(InsteadQuestion question) _ask;
  final Future<CastLink?> Function(CastLink link) _goWithout;
  final void Function(Exception error) _onFailed;
  RemoteListener? _onTold;
  void Function(RemotePlayerProblem problem)? _onProblem;
  Future<bool>? _changing;
  Future<bool>? _clearing;

  /// Completes when the device has what somebody wants there, or never will.
  Future<void> _work = Future.value();
  bool _isResting = false;

  /// Completes when the person is asked something, as nobody waits for their answer.
  var _asking = Completer<void>();

  /// Whether they were asked already about what is to begin next. See [giveUpRoom].
  bool _hasRoom = false;
  bool _isClosed = false;

  /// Counts what it was asked to play or to stop. Only the last of that is worth another page.
  int _requests = 0;

  CastLink get link => _link;

  FCastLink? get receiver => switch (_link) {
    final FCastLink link => link,
    _ => null,
  };

  SessionInfoDto get session => _link.session;

  /// Has the page there before anything is to play. Fails with whatever is in the way of that.
  Future<void> prepare() => _track(_do((link) => link.launch(), _requests));

  /// Whether something may begin there now: nothing is on, or the person wants it to end. Whoever [isChoosing] a device may
  /// not know what they have on there themselves, so they are asked about that too.
  Future<bool> makeRoom({bool isChoosing = false}) =>
      _clearing ??= _makeRoom(isChoosing: isChoosing).whenComplete(() => _clearing = null);

  Future<bool> _makeRoom({required bool isChoosing}) async {
    final turn = receiver?.turn;
    InsteadQuestion? last;
    while (true) {
      final doubt = await _track(_findDoubt(_link, isChoosing: isChoosing));
      if (_isClosed || receiver?.turn != turn) {
        return false;
      }

      if (doubt == null || last != null && doubt.isLike(last)) {
        return _hasRoom = true;
      }

      _asking.complete();
      try {
        if (!await _ask(doubt)) {
          return _hasRoom = false;
        }
      } finally {
        _asking = Completer();
      }
      // Something else may have begun there since they were asked.
      last = doubt;
    }
  }

  /// What there was room for has begun, or never will. Whatever comes after that is asked about anew.
  void giveUpRoom() => _hasRoom = false;

  /// The program may stand still after this, until [wake].
  Future<void> rest() async {
    _isResting = true;
    await Future.any([_work, _asking.future]);
    if (_isResting) {
      await _link.rest();
    }
  }

  void wake() {
    _isResting = false;
    _link.wake();
  }

  @override
  void follow({required RemoteListener onTold, required void Function(RemotePlayerProblem problem) onProblem}) {
    _onTold = onTold;
    _onProblem = onProblem;
    _link.follow(onTold: onTold, onProblem: onProblem);
  }

  @override
  void close() {
    _isClosed = true;
    _requests++;
    _onTold = _onProblem = null;
    _link.close();
  }

  @override
  Future<void> play(
    List<BaseItemDto> items, {
    required int start,
    required Duration from,
    required TrackChoice tracks,
  }) {
    final request = ++_requests;
    return _try(request, (link) => link.play(items, start: start, from: from, tracks: tracks));
  }

  @override
  Future<void> add(List<BaseItemDto> items, {required bool isNext}) {
    if (receiver case final link? when link.isPreparingQueue) {
      // This is an addition to the request that already has consent.
      return link.add(items, isNext: isNext);
    }
    return _try(_requests, (link) => link.add(items, isNext: isNext));
  }

  Future<void> _try(int request, Future<void> Function(CastLink link) work) async {
    // Our own page is there and has nothing on, or something of this person.
    final isOurs =
        !_link.isTheirs &&
        switch (_link) {
          PageLink(:final carrier) => carrier.hasPage,
          _ => true,
        };
    final hasRoom = _hasRoom || isOurs || await makeRoom();
    _hasRoom = false;
    if (!hasRoom) {
      throw const RemoteLinkFailed(RemotePlayerProblem.failed, 'What is on there is to stay');
    }

    if (request != _requests) {
      return;
    }

    try {
      await _track(_do(work, request));
    } on RemoteLinkFailed {
      rethrow;
    } on Exception catch (error) {
      _onFailed(error);
      throw RemoteLinkFailed(RemotePlayerProblem.failed, '$error');
    }
  }

  Future<T> _track<T>(Future<T> work) {
    _work = work.then((_) {}, onError: (_, _) {});
    return work;
  }

  /// Does it once more on another page, if somebody still wants that then.
  Future<void> _do(Future<void> Function(CastLink link) work, int request) async {
    // What is asked one after the other gets there in that order.
    if (_changing case final Future<bool> changing) {
      await changing;
    }

    try {
      await work(_link);
    } on CastPageAbsent catch (error) {
      if (!await (_changing ??= _change().whenComplete(() => _changing = null))) {
        throw RemoteLinkFailed(RemotePlayerProblem.failed, '$error');
      }

      final again = request == _requests ? work(_link) : null;
      // It says how it is as soon as somebody hears that, and by now something is to begin there.
      if ((_onTold, _onProblem) case (final RemoteListener onTold, final onProblem?)) {
        _link.follow(onTold: onTold, onProblem: onProblem);
      }
      await again;
    }
  }

  Future<bool> _change() async {
    final other = await _goWithout(_link);
    if (other == null) {
      _onProblem?.call(RemotePlayerProblem.gone);
      return false;
    }

    _link = other;
    return true;
  }

  @override
  Future<void> control(PlaystateCommand command) {
    command == PlaystateCommand.stop ? _requests++ : null;
    return _link.control(command);
  }

  @override
  Future<void> seekTo(Duration position) => _link.seekTo(position);

  @override
  Future<void> obey(GeneralCommandType command, Map<String, Object> arguments) => _link.obey(command, arguments);

  @override
  void aim(Duration? position) => switch (_link) {
    final OwnLink link => link.aim(position),
    _ => null,
  };

  @override
  Future<void> skip() async => switch (_link) {
    final OwnLink link => await link.skip(),
    _ => null,
  };
}
