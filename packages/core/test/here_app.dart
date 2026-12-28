import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'adapters.dart';
import 'fake_home.dart';
import 'fakes.dart';
import 'playback_test.dart' show FakePlayer;

/// The app with a player, for someone with a film here.
class HereApp {
  HereApp(this.ctx);

  final DownloadsContext ctx;
  final device = FakePlayer();
  final preferences = DevicePreferences(MemoryStore());
  late final here = ctx.of();
  late final HereClient client = ctx.clientOf();
  late final library = Library(client: client, logger: ctx.logger);
  late final queue = PlayQueue();
  final person = PersonPreferences(MemoryStore(), 'p');
  final refused = RefusedFiles(MemoryStore());
  late final player = QueuePlayer(
    queue: queue,
    library: library,
    extras: VideoExtras(client: client, logger: ctx.logger),
    profile: Profile(client: client, logger: ctx.logger),
    connection: Connection(client: client, device: preferences, logger: ctx.logger, now: ctx.now),
    device: preferences,
    person: person,
    logger: ctx.logger,
    now: ctx.now,
    playback: Playback(
      background: testBackground,
      client: client,
      player: device,
      planner: PlaybackPlanner(client: client, findCapabilities: () => ctx.capabilities, here: here, now: ctx.now),
      reporter: PlaybackReporter(client: client, logger: ctx.logger, queue: queue),
      files: HereFiles(files: FakeFiles(const {}), here: here, downloads: ctx.downloads),
      refused: refused,
      logger: ctx.logger,
      now: ctx.now,
    ),
  );

  Future<void> play(String id, {TrackChoice tracks = const TrackChoice()}) => ctx.run(() async {
    await player.playAll([BaseItemDto(ctx.home.items[id]!)], tracks: tracks);
  });

  Future<void> goTo(Duration position) async {
    device.current.position = position;
    await ctx.run(player.tick);
  }

  Uri get uri => device.current.uri;
}
