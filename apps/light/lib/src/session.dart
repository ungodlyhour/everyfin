import 'dart:async';

import 'package:core/core.dart';
import 'package:core/web.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart';
import 'package:web/web.dart' as web;

import 'library_session.dart';
import 'look.dart' show delay;
import 'outside.dart';
import 'platform.dart';
import 'screen_time.dart';
import 'words.dart';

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

  /// The same with the name and the picture that they have by now.
  Account get person => platform.accounts.find(account.id) ?? account;
  final SignInCheck _signIn;
  JellyfinClient get client => _signIn.client;
  List<BaseItemDto> views = [];
  String? liveLibraryId;

  void _setViews(List<BaseItemDto> latest) {
    views = latest;
    liveLibraryId = views.where((v) => v.collectionType == CollectionType.livetv).firstOrNull?.id ?? liveLibraryId;
  }

  LastPlayed? played;
  final isHidden = Observable(false);
  bool get hidden => isHidden.value;

  void watched() {
    played = player.lastPlayed.value;
    // The server says so by itself as long as it can. Nobody sees these rows where the six places are the first page.
    if (events.isConnected.value || usesSimpleHome) return;
    unawaited(home.shelves.renew());
  }

  late final _journal = Journal(also: platform.log)
    ..now = platform.clock.now
    ..hidden = platform.log.hidden;

  late final names = TitleNames(
    client: client,
    files: NoFiles(),
    background: const PageBackground(),
    accountId: account.id,
    profile: profile,
    isKnown: _known,
    now: platform.clock.now,
    logger: _journal,
  );
  late final music = Music(
    client: client,
    library: library,
    logger: _journal,
    store: platform.store,
    accountId: account.id,
  );
  late final listening = MusicPlayer(
    player: player,
    music: music,
    library: library,
    events: events.all,
    logger: _journal,
  );

  late final library = Library(client: client, logger: _journal);
  late final photos = Photos(client: client, library: library, preferences: PhotoPreferences(settings, account.id));
  Books? _books;
  Books get books => _books ??= Books(
    client: client,
    library: library,
    files: platform.network,
    background: const PageBackground(),
    inflater: OwnInflater(),
    logger: _journal,
    isPlayerBusy: () => isAnythingOn,
    isUnnoted: () => isUnnoted.value,
    now: platform.clock.now,
    preferences: BookPreferences(settings, account.id),
  );
  late final people = People(client: client);
  late final outside = Outside(this, isKnown: _known, logger: _journal);
  late final own = OwnAccount(client: client, userId: account.userId);
  late final languages = Languages(client);
  late final plugin = ServerPlugin(
    steadyNow: platform.clock.steadyNow,
    client: client,
    events: events,
    store: platform.store,
    accountId: account.id,
    isKnown: _known,
    logger: _journal,
  );

  /// Hands what the app did lately to the server. Returns the name it has there, or null when the server takes none.
  Future<String?> report() async {
    final info = await client.system.getPublicSystemInfo();
    final text = writeReport(
      app: '$appName $version',
      device: '${client.identity.device}, software ${web.window.navigator.userAgent}',
      server: info.version,
      capabilities: platform.playing.capabilities,
      journal: platform.log,
      isClockWrong: platform.clock.isDeviceLost,
    );
    return sendReport(client, text);
  }

  late final simple = SimpleHome(
    client: client,
    plugin: plugin,
    account: account,
    profile: profile,
    store: platform.store,
    isKnown: _known,
    now: platform.clock.now,
  );
  late final care = Care(client: client, plugin: plugin, home: simple, me: account.userId);
  late final follower = SimpleFollower(
    home: simple,
    plugin: plugin,
    events: events,
    findPlayer: () => player,
    profile: profile,
    pause: delay('reactionTime'),
  );
  bool get usesSimpleHome => follower.isSimple.value;
  late final board = SimpleBoard(
    home: simple,
    plugin: plugin,
    profile: profile,
    isWanted: () => usesSimpleHome && _known(),
    isPressing: () => platform.presses.isOn,
    pause: delay('reactionTime'),
  );

  int simpleTrack(MediaSourceInfo source, SimpleSubtitles choice) =>
      choice.track(source, chosen: profile.subtitleLanguage.value, local: reading.value.local.language);

  late final debugInformation = DebugInformation(
    plugin: plugin,
    client: client,
    journal: _journal,
    store: platform.store,
    accountId: account.id,
    isHere: () => _known() && platform.accounts.active.value?.id == account.id,
    player: () => _player,
    app: '$appName $version',
    device: client.identity.device,
    capabilities: () => platform.playing.capabilities,
    isClockWrong: () => platform.clock.isDeviceLost,
  );

  bool get canGoUnnoted => profile.hasAgeLimit == false && !WatchTime.wasLimited(plugin.answer.value);
  late final time = ScreenTime(this);
  late final children = platform.childrenWith(client);

  /// Something to watch for them and others here together.
  late final picks = Picks(
    host: account,
    accounts: platform.accounts,
    clientOf: platform.clientOf,
    plugin: plugin,
    library: library,
    player: player,
    store: platform.store,
    onRefused: (account) => onRefused?.call(account),
    onNews: (news) => onPickNews?.call(news),
    logger: _journal,
  );
  void Function(Account account)? onRefused;
  void Function(PickNews news)? onPickNews;
  late final profile = Profile(client: client, logger: _journal);
  late final details = DetailsLoader(
    client: client,
    library: library,
    logger: _journal,
    collections: Collections(client: client, library: library),
    findVersion: (item) => playback.findVersion(item),
    isOver: (id) => playback.isOver(id),
  );

  bool _known() => _ending == null && platform.accounts.find(account.id)?.token == account.token;

  late final events = ServerEvents(client: client, connector: const WebSocketConnector(), logger: _journal);

  /// Behind a video nobody sees what is new, so it waits until the video is over.
  late final _news = LibraryNews(
    events: events,
    library: library,
    isBusy: () => hasVideo,
    isOwnEcho: (event) => hasPlayer && listening.isOwnEcho(event),
    onContent: names.noteChange,
  );

  bool _hadVideo = false;

  /// The files of audiobooks that were on, by their ID.
  final _audiobooks = <String, BaseItemDto>{};

  void _onPlayer(QueuePlayerState state) {
    if (state.item case final item? when item.isBook) _audiobooks[item.id!] = item;
    _noteVideo();
  }

  /// Whoever comes back from a video asks how things stand by themselves. The page of an audiobook is there all the time,
  /// and a server behind a proxy may have no line to say it over.
  void _onStopped(LibraryChange change) {
    if (_known() && change.isAbout(_audiobooks.values)) _news.tell(change);
  }

  void _noteVideo() {
    if (_hadVideo && !hasVideo) _news.tellSoon();
    _hadVideo = hasVideo;
  }

  /// Whoever is no longer known there cannot ask for anything either, so a question is enough to find that out.
  late final notices = ServerNotices(events: events, profile: profile, onDeleted: () => unawaited(profile.reload()));
  void Function()? _stopHearing;

  /// Keeps a line open to the server while somebody sees the app, and with it what other devices change.
  void hear() {
    if (_ending != null || _stopHearing != null) return;
    _news.start();
    notices.start();
    final stop = isHidden.listen((isHidden) => isHidden ? unawaited(events.close()) : events.open());
    _stopHearing = () {
      stop();
      _news.stop();
      notices.stop();
    };
    if (!hidden) events.open();
  }

  /// Keeps the name and the picture as they are on the server.
  void followPerson() => profile.user.listen((user) {
    final known = person;
    if (user == null || known.userName == user.name && known.imageTag == user.primaryImageTag) return;
    unawaited(
      platform.accounts.update(
        account,
        (known) => known.copyWith(userName: user.name, imageTag: () => user.primaryImageTag),
      ),
    );
  });

  late final liveTv = LiveTv(
    client: client,
    userId: account.userId,
    profile: profile,
    events: events,
    logger: _journal,
    now: platform.clock.now,
  );
  bool hasChannels = false;
  late final guide = Guide(liveTv: liveTv, logger: _journal);
  late final dial = ChannelDial(liveTv: liveTv, logger: _journal);
  late final watching = LiveWatch(guide: guide, player: player, now: liveTv.now);

  late final home = Home(
    client: client,
    library: library,
    profile: profile,
    logger: _journal,
    preferences: preferences,
    liveTv: liveTv,
    kept: KeptViews(store: platform.store, accountId: account.id, isKnown: _known),
    keptRows: _keptRows,
  );
  late final _keptRows = KeptRows(
    client: client,
    files: platform.spare,
    // The browser asks a server for six things at a time, and the rows are more. Whatever comes after them waits for them.
    askAfter: Duration.zero,
    accountId: account.id,
    profile: profile,
    background: const PageBackground(),
    isKnown: _known,
    logger: _journal,
  );
  late final continuing = Watching(client: client, plugin: plugin, home: home.shelves, keptRows: _keptRows);
  late final playlists = Playlists(client: client, library: library, userId: account.userId);
  late final collections = Collections(client: client, library: library);
  late final editor = ItemEditor(client: client, library: library);
  late final subtitles = SubtitleSearch(
    client: client,
    library: library,
    player: player,
    logger: _journal,
    onAdded: library.markChanged,
  );

  void Function()? _stopViews;

  void followLibraries(void Function() update) {
    _stopViews = home.viewsRevision.listen((revision) async {
      try {
        final latest = await home.loadViews();
        if (!_known() || revision != home.viewsRevision.value) return;
        _setViews(latest);
        update();
      } on ApiException catch (error) {
        _journal.debug('Could not refresh the libraries: $error');
      }
    });
  }

  /// Gives back a channel that was on when the TV ended the app.
  void returnLeft() {
    if (_kept?.readLeft() != null) playback.returnLeft();
  }

  /// Takes the libraries of last time. Returns whether there were any.
  bool recallViews() {
    final kept = home.keptViews;
    if (kept != null) _setViews(kept);
    return kept != null;
  }

  /// Writes down what is there the next time at once, unless the TV [isBusy].
  void keep({required bool Function() isBusy}) {
    names.start(isBusy: isBusy);
    _keptRows.start(isBusy: isBusy);
  }

  /// [onViews] hears once it is known which libraries there are.
  Future<void> loadHome({required void Function() onViews}) async {
    returnLeft();
    if (home.shelves.failure != null) {
      onViews();
      await home.shelves.load();
    } else {
      // Home needs both answers to arrange the shelves. Let them travel together.
      unawaited(profile.load());
      _setViews(await home.loadViews());
      onViews();
      await home.shelves.answer;
      // The first rows are in order already. Wait for the rest only if
      // nothing here can be opened on this TV.
      if (!home.shelves.all.any((row) => row.items.value?.any((item) => canReach(item)) ?? false)) {
        await home.shelves.ensure();
      }
    }
    if (home.shelves.failure case final Exception error) throw error;
  }

  /// Whether [item] leads somewhere here. Not everybody may watch television.
  bool canReach(BaseItemDto item) {
    if (item.isOutside) return true;
    if (isLibrary(item)) return canBrowse(item);
    final canWatchLive = profile.policy?.enableLiveTvAccess == true && profile.canPlayMedia;
    if (item.isProgramme) return item.channelId != null && canWatchLive;
    if (item.isTvChannel) return canWatchLive;
    return platform.canOpen(item) || canListen(item);
  }

  late final settings = FollowingSettings(
    store: platform.store,
    client: client,
    accountId: account.id,
    now: platform.clock.now,
    isKnown: () => platform.accounts.find(account.id)?.token == account.token,
    logger: _journal,
  );
  late final preferences = PersonPreferences(settings, account.id);

  Future<void> syncSettings() async {
    await settings.sync();
    if (!_known()) return;
    updateReading();
    await plugin.start();
    if (_known()) time.start();
    if (_known() && _player != null && !canGoUnnoted) _player!.isUnnoted.value = false;
  }

  void updateReading() {
    final format = preferences.reading;
    final before = reading.value;
    reading.value = (
      language: before.language,
      local: before.local,
      texts: before.texts,
      is24Hour: format.clock.value != ClockFormat.hours12,
      dates: format.dates.value == DateOrder.automatic ? DateOrder.dayFirst : format.dates.value,
    );
  }

  static final _byServer = <String, OpenStreams>{};
  late final _streams = _byServer.putIfAbsent(account.serverId, OpenStreams.new);
  late final _kept = platform.canExit
      ? KeptChannel(
          store: platform.store,
          accountId: account.id,
          userId: account.userId,
          streams: _streams,
          isKnown: _known,
          logger: _journal,
        )
      : null;
  late final connection = Connection(
    client: client,
    device: platform.device,
    logger: _journal,
    now: platform.clock.steadyNow,
  );
  late final _queue = PlayQueue();
  QueuePlayer? _player;
  ElsewhereWatch? _elsewhere;
  bool get hasPlayer => _player != null;
  bool get hasVideo => _player?.hasVideo ?? false;
  bool get isMoving => _player?.isMoving ?? false;
  bool get isAnythingOn => _player?.isIdle == false;
  QueuePlayer get player => _player ??= _newPlayer()..state.listen(_onPlayer);
  QueuePlayer _newPlayer() {
    final player = QueuePlayer(
      playback: playback,
      queue: _queue,
      library: library,
      extras: VideoExtras(client: client, logger: _journal),
      profile: profile,
      connection: connection,
      device: platform.device,
      person: preferences,
      logger: _journal,
      now: platform.clock.steadyNow,
    )..isUnnoted.listen((value) => isUnnoted.value = value);
    _elsewhere = ElsewhereWatch(events: events, player: player)..start();
    return player;
  }

  /// Whether nothing is noted of what somebody watches. Nobody needs a player to know.
  final isUnnoted = Observable(false);

  /// Whether everything plays on another device. A group decides as well what plays, but here.
  bool get isDirected => _devices?.current.value != null;

  /// The group that this TV is in. Nobody is asked about any before somebody wants to watch with others.
  final group = Observable<Group?>(null);
  SyncPlay get together => _together ??= _beginTogether();
  SyncPlay? _together;
  SyncPlay _beginTogether() {
    events.open();
    final together = SyncPlay(
      client: client,
      events: events,
      player: player,
      library: library,
      profile: profile,
      settings: GroupSettings(platform.store),
      steady: () => platform.clock.steady,
      logger: _journal,
    )..start();
    together.group.listen((now) => group.value = now);
    return together;
  }

  /// Whether what somebody asked for is on its way through the group.
  bool get isComingAlong => _together?.isComingAlong ?? false;

  /// Nothing is asked about other devices before somebody wants to play on one.
  RemoteDevices get devices => _devices ??= _findDevices();
  RemoteDevices? _devices;
  RemoteDevices _findDevices() {
    events.open();
    final devices = RemoteDevices(
      client: client,
      events: events,
      player: player,
      library: library,
      music: music,
      userId: account.userId,
      steady: () => platform.clock.steady,
      logger: _journal,
    )..start();
    isHidden.listen((isHidden) => isHidden ? devices.hide() : devices.show());
    return devices;
  }

  late final playback = Playback(
    initialSubtitle: (source) =>
        !usesSimpleHome || board.page == null ? null : simpleTrack(source, board.page!.subtitles),
    client: client,
    player: platform.playing.player,
    relay: platform.playing.lists,
    logger: _journal,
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
      logger: _journal,
      queue: _queue,
      streams: _streams,
      kept: _kept,
      now: platform.clock.steadyNow,
      onStopped: _onStopped,
    ),
  );

  Future<void>? _suspending;

  Duration step(Duration by) => by.isNegative ? -profile.skipBackLength : profile.skipForwardLength;

  Future<void> stop() => endPlayer(player, close: false);

  /// While nothing plays, Stop is about what somebody has only asked for so far, also from afar. Returns whether there was
  /// any of that.
  bool callOff(ControlRequest request) {
    if (_player?.isIdle != true || request is! ControlPress || request.button != ControlButton.stop) return false;
    final isComing = listening.isFetching.value || follower.isAsked || isComingAlong;
    unawaited(stop());
    return isComing;
  }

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
    _stopViews?.call();
    _stopHearing?.call();
    _elsewhere?.stop();
    time.stop();
    // Before the line goes, or the next person reads that the group was lost.
    _together?.stop();
    follower.stop();
    board.close();
    debugInformation.close();
    _signIn.close();
    names.stop();
    _keptRows.stop();
    home.shelves.dispose();
    _devices?.stop();
    await Future.wait([
      if (_player case final player?) endPlayer(player),
      ?_suspending,
      if (_books case final books?) books.leave(),
    ]);
    await events.close();
  }

  Future<void> signOut() async {
    final known = platform.accounts.find(account.id);
    await close();
    if (known != null && known.token == account.token) await forget(platform, known);
  }

  static Future<void> forget(LightPlatform platform, Account account) async {
    await FollowingSettings.finish(platform.store, account.id);
    final accounts = platform.accounts;
    accounts.reread();
    final current = accounts.find(account.id);
    if (current == null || current.token != account.token || current.pin != account.pin) return;
    final route = accounts.addressesOf(account.serverId);
    if (route != null && !account.isSignedOut) {
      final client = platform.client(route, token: account.token);
      final streams = _byServer[account.serverId];
      unawaited(
        (streams?.whenReturned(account.token) ?? Future<void>.value())
            .then((_) => client.session.reportSessionEnded())
            .onError<Exception>((_, _) {}),
      );
    }
    await accounts.remove(account);
  }
}
