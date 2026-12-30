import 'dart:async';

import 'package:core/core.dart';
import 'package:core/web.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart';

import 'platform.dart';

class Session {
  Session(this.platform, this.account);

  final LightPlatform platform;
  final Account account;
  late final client = platform.client(platform.accounts.addressesOf(account.serverId)!, token: account.token);
  late final library = Library(client: client, logger: platform.log);
  late final profile = Profile(client: client, logger: platform.log);
  late final details = DetailsLoader(
    client: client,
    library: library,
    logger: platform.log,
    collections: Collections(client: client, library: library),
    findVersion: (item) => playback.findVersion(item),
    isOver: (id) => playback.isOver(id),
  );

  bool _known() => platform.accounts.find(account.id)?.token == account.token;

  late final home = Home(
    client: client,
    library: library,
    profile: profile,
    logger: platform.log,
    preferences: preferences,
    include: platform.canShow,
    liveTv: LiveTv(
      client: client,
      userId: account.userId,
      profile: profile,
      events: ServerEvents(client: client, connector: const WebSocketConnector(), logger: platform.log),
      logger: platform.log,
      now: platform.clock.now,
    ),
    kept: KeptViews(store: platform.store, accountId: account.id, isKnown: _known),
    keptRows: KeptRows(
      client: client,
      files: NoFiles(),
      accountId: account.id,
      profile: profile,
      background: const PageBackground(),
      isKnown: _known,
      logger: platform.log,
    ),
  );

  Future<List<Shelf>> loadHome() async {
    await home.loadViews();
    await home.shelves.answer;
    await home.shelves.ensure();
    if (home.shelves.failure case final Exception error) throw error;
    return home.shelves.visible.value ?? [];
  }

  late final preferences = PersonPreferences(platform.store, account.id);
  late final _streams = OpenStreams();
  late final _queue = PlayQueue();
  late final player = QueuePlayer(
    playback: playback,
    queue: _queue,
    library: library,
    extras: VideoExtras(client: client, logger: platform.log),
    profile: profile,
    connection: Connection(
      client: client,
      device: platform.device,
      logger: platform.log,
      now: platform.clock.steadyNow,
    ),
    device: platform.device,
    person: preferences,
    logger: platform.log,
    now: platform.clock.steadyNow,
  );

  late final playback = Playback(
    client: client,
    player: platform.playing.player,
    relay: platform.playing.lists,
    logger: platform.log,
    files: platform.network,
    background: const PageBackground(),
    now: platform.clock.steadyNow,
    streams: _streams,
    planner: platform.playing.newPlanner(
      client: client,
      findCapabilities: () => platform.playing.capabilities,
      device: platform.device,
      findPolicy: () => profile.policy,
      now: platform.clock.steadyNow,
    ),
    reporter: PlaybackReporter(
      client: client,
      logger: platform.log,
      queue: _queue,
      streams: _streams,
      now: platform.clock.steadyNow,
    ),
  );

  Future<void> signOut() async {
    unawaited(client.session.reportSessionEnded().onError<Exception>((_, _) {}));
    await platform.accounts.remove(account);
  }
}
