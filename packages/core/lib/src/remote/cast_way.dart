import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../playback/playback.dart';
import 'cast_link.dart';
import 'remote_link.dart';

/// To a device for as long as it is chosen, whichever page it has on. That comes with the first title.
class CastWay implements OwnLink {
  /// When our own page does not come, [goWithout] finds the link that takes its place, or none. [onFailed] hears why
  /// something cannot play there where the link itself has not said so.
  CastWay(
    this._link, {
    required Future<CastLink?> Function(CastLink link) goWithout,
    required void Function(Exception error) onFailed,
  }) : _goWithout = goWithout,
       _onFailed = onFailed;

  CastLink _link;
  final Future<CastLink?> Function(CastLink link) _goWithout;
  final void Function(Exception error) _onFailed;
  RemoteListener? _onTold;
  void Function(RemotePlayerProblem problem)? _onProblem;
  Future<bool>? _changing;

  /// Completes when the device has what somebody wants there, or never will.
  Future<void> _work = Future.value();
  bool _isResting = false;

  /// Counts what it was asked to play or to stop. Only the last of that is worth another page.
  int _requests = 0;

  CastLink get link => _link;

  SessionInfoDto get session => _link.session;

  /// Has the page there before anything is to play. Fails with whatever is in the way of that.
  Future<void> prepare() => _do((link) => link.launch());

  /// The program may stand still after this, until [wake].
  Future<void> rest() async {
    _isResting = true;
    await _work;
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
    _requests++;
    return _try((link) => link.play(items, start: start, from: from, tracks: tracks));
  }

  @override
  Future<void> add(List<BaseItemDto> items, {required bool isNext}) => _try((link) => link.add(items, isNext: isNext));

  Future<void> _try(Future<void> Function(CastLink link) work) async {
    try {
      await _do(work);
    } on RemoteLinkFailed {
      rethrow;
    } on Exception catch (error) {
      _onFailed(error);
      throw RemoteLinkFailed(RemotePlayerProblem.failed, '$error');
    }
  }

  Future<void> _do(Future<void> Function(CastLink link) work) {
    final done = _begin(work, _requests);
    _work = done.onError((_, _) {});
    return done;
  }

  /// Does it once more on another page, if somebody still wants that then.
  Future<void> _begin(Future<void> Function(CastLink link) work, int request) async {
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
