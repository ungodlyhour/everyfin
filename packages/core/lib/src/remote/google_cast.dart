import '../ports.dart';
import 'cast_carrier.dart';

/// Google's own code for casting, in an app that has it. It leads to our own page and to nothing else. It sleeps until
/// any of this is asked for.
///
/// Whatever fails here fails as [CastFailureKind.refused], because another way may still lead there.
abstract interface class GoogleCast {
  /// Our own page as Google calls it.
  String get page;

  /// All devices on which Google has found our page to be known, once more with each change, for as long as somebody
  /// listens.
  Stream<List<CastNeighbour>> search();

  /// Completes once Google has found [device] among those, which takes no longer than the [limit].
  Future<void> find(CastNeighbour device, {required Duration limit});

  /// Gets to our page on [device], and puts it there if it is not, which takes no longer than the [limit]. From then on
  /// [onSaid] hears it, and [onChanged] how the device is, until that is over.
  Future<GoogleSession> start(
    CastNeighbour device, {
    required Duration limit,
    required void Function(CastSaying said) onSaid,
    required void Function(CastChange change) onChanged,
  });

  /// Nobody wants any of it any more, so what it does by itself ends as well.
  Future<void> quit();
}

/// Our page on a device, at the end of Google's line. There is one at a time, and the next one lets go of the last.
abstract interface class GoogleSession {
  /// Whether the page was there before us.
  bool get wasThere;

  /// Null until the device has said it.
  CastLoudness? get volume;

  Future<void> say(String namespace, Json words);

  /// From 0 to 1.
  Future<void> setVolume(double level);

  Future<void> setMuted({required bool isMuted});

  /// Ends the page with whatever it has on.
  Future<void> end();

  /// Lets go of the device with a goodbye, after which a film plays on and an idle page makes way.
  void leave();
}
