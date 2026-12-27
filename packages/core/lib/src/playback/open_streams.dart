import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import 'planner.dart';

typedef _OpenStream = ({JellyfinClient client, Future<void> isBack});

/// What a server keeps open for this app, such as the tuner of a channel, or is still busy opening. Everyone who uses the
/// app with that server shares it, because the tuner that the last person left may be the only one the server has. Another
/// server has one of its own: it may give its channels the same numbers.
class OpenStreams {
  final _open = <_OpenStream>{};

  /// Without those that take so long that nobody should wait for them any more.
  final _awaited = <_OpenStream>{};

  /// The channels that this run of the app has opened. What an earlier one has left open is not among them.
  final channels = <OpenChannel>{};

  /// The live streams that the server is still to take back by itself, each with the time it has for that.
  final _leftToServer = <String, ({OpenChannel channel, Timer timer, DateTime until})>{};

  /// Completes when it is clear whether a conversion of an earlier run was still running, or cannot be found out in time.
  /// One that begins meanwhile would look the same.
  Future<void> isLeftClear = Future.value();

  /// Whether no player has asked the server to convert anything since the app began.
  bool isUntouched = true;

  /// The server takes a live stream back by itself, but only for as long as this device does not say that it has the same one
  /// again. [onOver] hears when that time is over.
  void leaveToServer(OpenChannel channel, {required DateTime now, void Function()? onOver}) {
    final liveStreamId = channel.liveStreamId;
    settle(liveStreamId);
    final timer = Timer(leftConversionLimit, () {
      settle(liveStreamId);
      onOver?.call();
    });
    _leftToServer[liveStreamId] = (channel: channel, timer: timer, until: now.add(leftConversionLimit));
  }

  /// The server has a live stream back sooner.
  void settle(String liveStreamId) => _leftToServer.remove(liveStreamId)?.timer.cancel();

  /// Whose stream that is, if the server is still to take it back. The timers of the app rest while the device sleeps, [now]
  /// does not.
  OpenChannel? findLeft(String liveStreamId, {required DateTime now}) => switch (_leftToServer[liveStreamId]) {
    (:final channel, timer: _, :final until) when until.isAfter(now) => channel,
    _ => null,
  };

  /// Has every player wait until [isClear] completes before it asks for a conversion.
  void waitFor(Future<void> isClear) =>
      isLeftClear = Future.wait([isLeftClear, isClear]).then<void>((_) {}, onError: (_) {});

  /// [end] completes when the server has it back, or has failed to open it. Nobody waits for it any longer than for
  /// [awaited].
  void add(JellyfinClient client, Future<void> end, {Future<void>? awaited}) {
    _keep(_open, client, end);
    _keep(_awaited, client, awaited ?? end);
  }

  void _keep(Set<_OpenStream> streams, JellyfinClient client, Future<void> end) {
    final stream = (client: client, isBack: end.then<void>((_) {}, onError: (_) {}));
    streams.add(stream);
    unawaited(stream.isBack.whenComplete(() => streams.remove(stream)));
  }

  /// What may come back soon, for whoever wants something opened.
  Set<Future<void>> get awaited => {for (final stream in _awaited) stream.isBack};

  /// Completes when a sign-in has nothing left to give back. Without it the server would not take anything back.
  Future<void> whenReturned(String? token) => Future.wait([
    for (final (:client, :isBack) in _open)
      if (client.token == token) isBack,
  ]);
}
