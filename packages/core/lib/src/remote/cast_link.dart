import 'package:jellyfin_api/jellyfin_api.dart';

import '../playback/playback.dart';
import '../ports.dart';
import 'cast_carrier.dart';
import 'cast_page.dart';
import 'remote_link.dart';

/// What was sent to a device, and what of that was on last. There is nothing else to go by while the page says nothing.
class CastSent {
  const CastSent(
    this.items, {
    this.index = 0,
    this.from = Duration.zero,
    this.tracks = const TrackChoice(),
    this.conversion,
    this.run,
  });

  final List<BaseItemDto> items;
  final int index;
  final Duration from;
  final TrackChoice tracks;

  /// What the server converts for it.
  final String? conversion;

  /// What our own page calls it. Null on the page of Jellyfin.
  final String? run;
}

/// The device does not begin with our own page, or that says nothing. It may do better with Jellyfin's.
class CastPageAbsent implements Exception {
  const CastPageAbsent(this.reason);

  final String reason;

  @override
  String toString() => reason;
}

/// To a page on a Chromecast, with no server in between. The page is told what to play and does the rest with the server
/// itself, so it plays on without us.
abstract interface class CastLink implements RemoteLink {
  CastNeighbour get device;
  CastCarrier get carrier;

  /// Set before anything is asked of the page.
  set sender(CastSender sender);

  /// Whether an idle page stays when this lets go of it, as long as nobody has asked for anything: the next title of the
  /// queue may be about to begin.
  set isPageKept(bool isKept);

  /// When the device was chosen, for the first film, as whoever waits for that waits since then.
  set askedAt(Duration? time);

  /// The device as an app that is signed in to the server, with what it has on.
  SessionInfoDto get session;

  /// Goes on with what was [sent] before, when it is on. Returns whether it is, as far as anybody can tell. Between two
  /// titles nothing may be on for a moment, so [patience] is how long to wait for the next one.
  Future<bool> join(CastSent sent, {required Duration patience});

  /// Looks what is on the page, whoever has put that there, and starts nothing.
  Future<void> meet();

  /// Whether what is on there is not from this person.
  bool get isTheirs;

  /// What is on there, as far as the page tells everybody.
  String? get title;

  /// From now on the page tells us how it is.
  Future<void> greet();

  /// Puts the page there if it is not, and has the server let the device in. Throws a [CastPageAbsent] where another page
  /// may do better.
  Future<void> launch();

  /// Nobody here sees or hears anything of the device from now on until [wake], and the program may stand still. What was
  /// chosen or stopped before gets there first.
  Future<void> rest();

  void wake();

  /// Lets go of the device. What plays there plays on, and with nothing on it is free again, unless [isPageKept].
  /// Completes when nobody speaks with it any more.
  Future<void> leave();

  bool get isLeft;
}
