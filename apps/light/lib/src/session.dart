import 'dart:async';

import 'package:core/core.dart';
import 'package:core/web.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart';

import 'library_session.dart';
import 'platform.dart';

class Session {
  Session(this.platform, this.account, void Function() onExpired)
    : _signIn = SignInCheck(
        platform.client(platform.accounts.addressesOf(account.serverId)!, token: account.token),
        account,
        platform.accounts,
        onExpired,
      );

  final LightPlatform platform;
  final Account account;
  final SignInCheck _signIn;
  JellyfinClient get client => _signIn.client;
  List<BaseItemDto> views = [];
  LastPlayed? played;
  Future<void>? refreshingHome;
  bool hidden = false;

  void watched() {
    played = player.lastPlayed.value;
    final refresh = refreshingHome = home.shelves.renew();
    refresh.whenComplete(() {
      if (refreshingHome == refresh) refreshingHome = null;
    });
  }

  late final names = TitleNames(
    client: client,
    files: NoFiles(),
    background: const PageBackground(),
    accountId: account.id,
    profile: profile,
    isKnown: _known,
    now: platform.clock.now,
    logger: platform.log,
  );
  late final music = Music(
    client: client,
    library: library,
    logger: platform.log,
    store: platform.store,
    accountId: account.id,
  );
  late final listening = MusicPlayer(
    player: player,
    music: music,
    library: library,
    events: const Stream.empty(),
    logger: platform.log,
  );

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

  bool _known() => _ending == null && platform.accounts.find(account.id)?.token == account.token;

  late final events = ServerEvents(client: client, connector: const WebSocketConnector(), logger: platform.log);
  late final liveTv = LiveTv(
    client: client,
    userId: account.userId,
    profile: profile,
    events: events,
    logger: platform.log,
    now: platform.clock.now,
  );
  late final guide = Guide(liveTv: liveTv, logger: platform.log);
  late final dial = ChannelDial(liveTv: liveTv, logger: platform.log);
  late final watching = LiveWatch(guide: guide, player: player, now: liveTv.now);

  late final home = Home(
    client: client,
    library: library,
    profile: profile,
    logger: platform.log,
    preferences: preferences,
    include: platform.canShow,
    liveTv: liveTv,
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

  // Mixed libraries and recording folders have the same place in the bar.
  // Only opening one needs to tell them apart.
  Set<String?>? _recordingFolders;
  Future<bool> isRecordingFolder(String id) async {
    try {
      _recordingFolders ??= (await liveTv.getRecordingFolders()).map((folder) => folder.id).toSet();
      return _recordingFolders!.contains(id);
    } on ApiException {
      return false;
    }
  }

  Future<List<Shelf>> loadHome() async {
    if (_kept?.readLeft() != null) playback.returnLeft();
    if (home.shelves.failure != null) {
      await home.shelves.load();
    } else {
      // Home needs both answers to arrange the shelves. Let them travel together.
      unawaited(profile.load());
      views = await home.loadViews();
      await home.shelves.answer;
      if (home.shelves.visible.value?.any((shelf) => shelf.items.value?.isNotEmpty == true) != true) {
        await home.shelves.ensure();
      }
    }
    if (home.shelves.failure case final Exception error) throw error;
    return home.shelves.visible.value ?? [];
  }

  late final preferences = PersonPreferences(platform.store, account.id);
  static final _byServer = <String, OpenStreams>{};
  late final _streams = _byServer.putIfAbsent(account.serverId, OpenStreams.new);
  late final _kept = platform.canExit
      ? KeptChannel(
          store: platform.store,
          accountId: account.id,
          userId: account.userId,
          streams: _streams,
          isKnown: _known,
          logger: platform.log,
        )
      : null;
  late final _queue = PlayQueue();
  QueuePlayer? _player;
  bool get hasVideo => _player?.hasVideo ?? false;
  bool get isMoving => _player?.isMoving ?? false;
  QueuePlayer get player => _player ??= QueuePlayer(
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
    subtitleLook: Observable(SubtitleLook.own),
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
      kept: _kept,
      now: platform.clock.steadyNow,
    ),
  );

  Future<void>? _suspending;

  Duration step(Duration by) => by.isNegative ? -profile.skipBackLength : profile.skipForwardLength;

  Future<void> stop() => endPlayer(player, close: false);

  void suspend() {
    _suspending ??= player.suspend().whenComplete(() => _suspending = null);
  }

  Future<void> resume() async {
    await _suspending;
    if (!hidden && _ending == null) player.resume();
  }

  Future<void>? _ending;
  Future<void> close() => _ending ??= _close();

  Future<void> _close() async {
    _signIn.close();
    names.stop();
    home.shelves.dispose();
    if (_player case final player?) {
      await Future.wait([endPlayer(player), ?_suspending]);
    }
    await events.close();
  }

  Future<void> signOut() async {
    await close();
    unawaited(
      _streams
          .whenReturned(account.token)
          .then((_) => client.session.reportSessionEnded())
          .onError<Exception>((_, _) {}),
    );
    await platform.accounts.remove(account);
  }
}
