import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

typedef NewPlanner =
    PlaybackPlanner Function({
      required JellyfinClient client,
      required PlaybackCapabilities Function() findCapabilities,
      DevicePreferences? device,
      UserPolicy? Function()? findPolicy,
      DateTime Function()? now,
    });

/// Everything about playing that one kind of device has of its own.
class PlayerParts {
  const PlayerParts({
    required this.player,
    required this.capabilities,
    this.newPlanner = PlaybackPlanner.new,
    this.lists,
    this.presses = const Stream.empty(),
    this.digits = const Stream.empty(),
  });

  final VideoPlayer player;
  final PlaybackCapabilities capabilities;
  final NewPlanner newPlanner;
  final PlaylistRelay? lists;

  /// The buttons of a remote for pausing and winding.
  final Stream<ControlRequest> presses;
  final Stream<String> digits;
}
