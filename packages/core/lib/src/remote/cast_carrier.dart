import 'package:cast/cast.dart' show Json, answerLimit;

/// All that whatever leads to a device has in common, whoever made it.
export 'package:cast/cast.dart' show Json, answerLimit, mediaNamespace;

enum CastChange {
  /// It is louder or quieter.
  volume,

  /// Nothing gets there for now. It is tried again by itself, and until that ends everything asked of the device waits.
  away,

  /// It is there again, and our page is where it was.
  back,

  /// Our page is gone without us, so somebody uses the device for something else.
  cleared,

  /// It did not come back.
  lost,
}

/// What our page has said, or the player in it. The words are null when nobody can read them.
typedef CastSaying = ({String namespace, Json? words});

/// The level is from 0 to 1.
typedef CastLoudness = ({double level, bool isMuted});

/// A page on a device, with the name that somebody knows it by.
typedef CastShown = ({String id, String name});

/// What a device has on. That is null when nothing is, and when the device does not say. It [isFree] only when it says
/// itself that it shows a room its own idle screen.
typedef CastLook = ({CastShown? shown, bool isFree});

enum CastFailureKind {
  /// The device or its page says no.
  refused,

  /// It is there, and says nothing to this.
  unanswered,

  /// It could not show that it is real, and the person does not want it then.
  declined,

  /// Nothing gets there.
  unreachable,
}

/// Why something did not work out with a device.
class CastFailure implements Exception {
  const CastFailure(this.kind, this.reason);

  final CastFailureKind kind;
  final String reason;

  @override
  String toString() => reason;
}

/// What leads to one device, for as long as that is used from here. Our own line does (`CastStage`), and Google's code can
/// stand beside it. Neither knows of the other, and nobody above this asks which one it is.
///
/// Whatever fails here fails with a [CastFailure].
abstract interface class CastCarrier {
  /// From now on [onSaid] hears our page, and [onChanged] how the device is.
  void follow({required void Function(CastSaying said) onSaid, required void Function(CastChange change) onChanged});

  /// Looks at what the device has on. This and the next change nothing there.
  Future<CastLook> look();

  /// Whether it would begin with [page].
  Future<bool> knows(String page);

  /// Gets to the device, for [page]. That is ours from now on. Changes nothing there.
  Future<void> open(String page);

  /// Completes when the device may be told anything: it is known to be real, or the person wants it all the same. From now
  /// on it is gone back to when nothing gets there for a while.
  Future<void> vouch();

  /// Goes back to our page and starts nothing. Returns whether it is there.
  Future<bool> join();

  /// Puts our page there if it is not. Returns whether it was there before us, with whatever is on it. A device that
  /// refuses it is asked again for as long as the [patience] lasts.
  Future<bool> launch({required Duration patience});

  /// Nobody needs our page any more, so a device that refuses it is not asked again.
  void callOff();

  bool get hasPage;

  /// Says something to our page, which may not answer.
  Future<void> tell(String namespace, Json words);

  /// What the player of our page says to this first.
  Future<Json> askPlayer(Json question, {Duration limit = answerLimit});

  /// Null until the device has said it.
  CastLoudness? get volume;

  /// From 0 to 1. Some devices are silent at 0 and stay so.
  Future<void> setVolume(double level);

  Future<void> setMuted({required bool isMuted});

  /// Ends our page with whatever it has on, and stays with the device.
  Future<void> end();

  /// Ends our page, so that the device is free, and lets go of it. Nobody waits long for that.
  Future<void> clear();

  /// Lets go of it. What plays there plays on.
  void leave();

  /// Whether anybody here sees or hears anything of the device. Without that the program may stand still, and nothing has
  /// to lead there until somebody is back.
  set isWatched(bool isWatched);
}
