import '../player_parts.dart';
import 'av_lists.dart';
import 'av_player.dart';
import 'samsung.dart';
import 'samsung_keys.dart';

export 'samsung.dart' show hasSamsungPlayer;

PlayerParts samsungParts() => PlayerParts(
  player: samsungPlayer,
  capabilities: askSamsung().playback,
  newPlanner: ({required client, required findCapabilities, device, findPolicy, now}) => AvPlanner(
    player: samsungPlayer,
    client: client,
    findCapabilities: findCapabilities,
    device: device,
    findPolicy: findPolicy,
    now: now,
  ),
  lists: AvLists(),
  presses: samsungKeys.presses,
  digits: samsungKeys.digits,
);
