import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'player/av_keys.dart';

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
    required this.keys,
  });

  final VideoPlayer player;
  final PlaybackCapabilities capabilities;
  final NewPlanner newPlanner;
  final PlaylistRelay? lists;

  final AvKeys keys;
}
