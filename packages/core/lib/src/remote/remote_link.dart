import 'package:jellyfin_api/jellyfin_api.dart';

import '../playback/playback.dart';

enum RemotePlayerProblem {
  /// The person signed in there may not play it, or may not be controlled from here.
  notAllowed,

  /// The device is no longer connected to the server.
  gone,
  failed,
}

/// A device was not told what it was meant to do.
class RemoteLinkFailed implements Exception {
  const RemoteLinkFailed(this.problem, this.reason);

  final RemotePlayerProblem problem;

  /// For the log.
  final String reason;

  @override
  String toString() => reason;
}

/// Hears how a device is. It [isHeld] while what it has on does not move yet, such as when the server still converts it.
/// The [offer] is what can be passed over there right now, from a device that says so. What is on [isTheirs] when another
/// person has cast it, and the device [isShared] while more than one phone is connected to it.
/// [isStopped] confirms that the player stopped, ruling out a gap between two updates.
typedef RemoteListener =
    void Function(
      SessionInfoDto session, {
      bool isHeld,
      MediaSegmentType? offer,
      bool isTheirs,
      bool isShared,
      bool isStopped,
    });

/// The way to the player of another device.
///
/// Whatever is asked for here is done as soon as the device was told, which is not to say that it does it. Throws a
/// [RemoteLinkFailed] when it was not told.
abstract interface class RemoteLink {
  /// From now on [onTold] hears how the device is, each time that something is said about it, and [onProblem] what goes
  /// wrong there by itself.
  void follow({required RemoteListener onTold, required void Function(RemotePlayerProblem problem) onProblem});

  /// Lets go of the device, whether or not it was followed.
  void close();

  /// In place of everything that is there, beginning with the one at [start].
  Future<void> play(List<BaseItemDto> items, {required int start, required Duration from, required TrackChoice tracks});

  /// Puts more into the queue there, after the current one or at its end.
  Future<void> add(List<BaseItemDto> items, {required bool isNext});

  Future<void> control(PlaystateCommand command);

  Future<void> seekTo(Duration position);

  Future<void> obey(GeneralCommandType command, Map<String, Object> arguments);
}

/// The way to a page of our own, which can do more than the players of others.
abstract interface class OwnLink implements RemoteLink {
  /// Shows [position] there with its picture, while somebody looks for a place. Null when they no longer do.
  void aim(Duration? position);

  /// Passes over what there is an offer for.
  Future<void> skip();
}
