import 'dart:async';
import 'dart:typed_data';

import 'package:cast/cast.dart';
import 'package:cast/fcast.dart' show FCastLine;
import 'package:core/core.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'components/toasts.dart';
import 'constants.dart';
import 'here_pictures.dart';
import 'i18n.dart';
import 'icons.dart';
import 'input/hands.dart';
import 'media_words.dart';
import 'page_keeper.dart';
import 'platform/browser_page.dart';
import 'platform/platform.dart';
import 'platform/screen_keeper.dart';

/// A title that another app wants open, and when it said so.
typedef TitleWish = ({TitleAddress address, DateTime at});

/// The way from this device to receivers at home. Whoever opens a line gets one of its own.
typedef CastReach = ({
  Ways ways,
  Future<CastLine> Function(CastNeighbour device) open,
  Future<FCastLine> Function(CastNeighbour device)? openFCast,
  GoogleCast? google,
});

/// What the whole app shares, whoever is signed in.
class Services {
  Services({
    required this.platform,
    required this.logger,
    required this.journal,
    required this.transport,
    required this.createClient,
    required this.socketConnector,
    required this.files,
    required this.background,
    required this.inflater,
    this.releases,
    this.castReach,
    this.letterBoxes,
    ApiTransport? requestsTransport,
  }) : requestsTransport = requestsTransport ?? transport {
    _lastPress = clock.steady;
    preferences = DevicePreferences(platform.store, use: platform.use)..timeZone.listen(_setTimeZone);
    if (preferences.timeZone.value.isNotEmpty) {
      _setTimeZone(preferences.timeZone.value);
    }
    final software = '${platform.software} $appVersion';
    shownRanges = ShownRanges(platform.store, software: software);
    refusedFiles = RefusedFiles(platform.store, software: software);
    idle = IdleWatch(
      limit: () => preferences.screensaverDelay,
      steady: () => clock.steady,
      // A window is one of many, and the screen belongs to the desktop, which has a screensaver of its own.
      canRest: () => platform.needsScreensaver,
      onFree: () => accounts.notePlayed(),
    );
    accounts = AccountStore(
      platform.store,
      away: platform.page?.away,
      use: platform.use,
      network: platform.network,
      isAskingWho: () => preferences.isAskingWho.value,
      now: clock.steadyNow,
      check: connector.check,
    )..lookAround();
    _servers = _findServers();
    _noteSecrets();
    accounts.all.listen((_) {
      _noteSecrets();
      _forgetServers();
      unawaited(_forgetFiles());
    });
    platform.links.begin(_onLink);
    if (platform.sibling case final Sibling sibling) {
      sibling.begin((word) => entryWord.value = EntryWord.tryParse(word));
      if (!isCarApp && !preferences.isCarAppExplained.value && !preferences.needsCarAppNote.value) {
        unawaited(sibling.isMissed().then((missed) => preferences.needsCarAppNote.value = missed));
      }
    }
    pages?.begin();
    platform.page?.changesInStore.listen(
      (key) => key == null || key == AccountStore.accountsKey ? accounts.reread() : null,
    );
    journal
      ..now = now
      ..hidden = _findSecrets;
  }

  // A choice can lead to another question, for instance the PIN of the person just chosen.
  int _questions = 0;
  int _choice = 0;

  /// Null while the person is in question. Starting a new question invalidates any outstanding answer.
  int? get viewerRevision => _questions == 0 && accounts.question.value == null ? _choice : null;

  Future<T> askingWho<T>(Future<T> answer) {
    _questions++;
    _choice++;
    return answer.whenComplete(() => _questions--);
  }

  bool _awaitsPage = true;

  /// The home screen may still be waiting for its libraries. Only a page that made it through a frame counts.
  void showFirstPage(BuildContext context) {
    if (platform case final WithRestart device when _awaitsPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_awaitsPage || !context.mounted) return;
        _awaitsPage = false;
        unawaited(device.opened());
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  void pageFailed() => _awaitsPage = false;

  final ClientPlatform platform;
  final Logger logger;

  /// Whether the device list has its own button. TVs can send to FCast receivers.
  bool get hasCastButton => platform.castSearch != null && (!platform.isNear || preferences.usesCasts.value);

  /// What a report to the server is made of.
  final Journal journal;
  final ApiTransport transport;

  /// What another app has opened in this one, until somebody is asked about it. See [LinkHost].
  final guestRequest = Observable<DeviceRequest?>(null);

  /// The same for the code of a device that is on no server yet.
  final entryCode = Observable<EntryCode?>(null);

  /// The same for what the other one of our two apps on this phone says.
  final entryWord = Observable<EntryWord?>(null);

  /// The same for a title, until it opens.
  final titleWish = Observable<TitleWish?>(null);

  /// Who wants to choose something with others as soon as they are in, by their [Account.id]. See [LinkHost].
  final picksWish = Observable<String?>(null);

  /// Null where the app is no page of a browser.
  late final PageKeeper? pages = switch (platform.page) {
    final BrowserPage page => PageKeeper(
      page,
      wayOut: platform.wayOut!,
      findServer: () => findSession()?.account.serverId,
      isStillThere: () => accounts.isStillThere(isPlaying: _isPlaying(findSession())),
      onTitle: _wish,
    ),
    null => null,
  };

  /// Who this copy is for a server.
  ClientIdentity get identity => createClient(OneAddress(Uri())).identity;

  /// For the service that gets what is missing, whose clock may be another one than the server's.
  final ApiTransport requestsTransport;
  final ClientFactory createClient;
  final ApiSocketConnector socketConnector;
  final FileReader files;
  final Background background;
  final Inflater inflater;

  /// Null in a copy for development, which nobody replaces with a release, and in one for a shop, which does that itself.
  final ReleasePage? releases;

  /// Null where this app cannot reach receivers directly.
  final CastReach? castReach;

  /// Null where this app is a page of a browser, which no other device can hand anything.
  final LetterBoxes? letterBoxes;

  /// Null where nothing is ever asked about new versions.
  late final NewVersions? versions = switch (releases) {
    final ReleasePage page => NewVersions(
      running: appVersion,
      store: platform.store,
      page: page,
      findWay: platform.findVersionWay,
      now: now,
      logger: logger,
    ),
    null => null,
  };
  late final clock = AppClock(platform.clock);
  late final connector = ServerConnector(transport, logger);
  late final PictureStore pictures = _openPictures();
  final playerTurns = PlayerTurns();
  late final screen = ScreenKeeper(platform);
  late final Hands? hands = platform.isNear || platform.isPointedAt ? Hands(platform.atHand.value) : null;
  final _openStreams = <String, OpenStreams>{};
  final _checking = <String, Future<void>>{};

  /// Whoever has opened the app has pressed something for that.
  late Duration _lastPress;

  /// Those that someone here is signed in on.
  late Set<String> _servers;

  /// Of everyone since the start, because what someone asked for may still fail after they have left.
  final _hosts = <String>{};
  final _tokens = <String?>{};
  late final AccountStore accounts;
  late final DevicePreferences preferences;
  late final ShownRanges shownRanges;
  late final RefusedFiles refusedFiles;
  late final subtitleShifts = SubtitleShifts(platform.store);
  late final requestsStore = RequestsStore(platform.store);

  /// A screen that was to be black does not light up for a message.
  late final toasts = Toasts(
    isQuiet: () => idle.isIdle.value && preferences.screensaver.value == ScreensaverKind.black,
  );

  /// Whether the TV stands there with nobody using it.
  late final IdleWatch idle;

  DateTime now() => clock.now();

  Duration get sinceLastPress => clock.steady - _lastPress;

  void _onLink(String address) {
    if (DeviceRequest.tryParse(address) case final DeviceRequest request) {
      guestRequest.value = request;
    } else if (EntryCode.tryParse(address) case final EntryCode code) {
      entryCode.value = code;
    } else if (TitleAddress.tryParse(address) case final TitleAddress title) {
      _wish(title);
    } else {
      logger.debug('Another app wants something that nothing here opens');
    }
  }

  void _wish(TitleAddress title) => titleWish.value = (address: title, at: clock.steadyNow());

  /// The last press counts from now on, because it has just brought the app back or goes on still.
  void renewPress() => _lastPress = clock.steady;

  void _noteSecrets() {
    for (final account in accounts.all.value) {
      _tokens.add(account.token);
      if (requestsStore.addressOf(account.serverId) case final url?) {
        _hosts.add(url.host);
        _tokens.add(requestsStore.cookieOf(account.id, url: url));
      }
    }
  }

  /// Reports are passed on, and where someone lives on the network is their business too.
  Map<Pattern, String> _findSecrets() => {
    for (final token in _tokens)
      if (token != null && token.isNotEmpty) token: '…',
    for (final host in {..._hosts, ...accounts.hosts}) serverNamed(host): 'server',
  };

  /// Nobody searches in what somebody else had, or finds it on their home screen.
  Future<void> _forgetFiles() => platform.spare.keepOnly({
    for (final account in accounts.all.value)
      if (!account.isSignedOut) ...[TitleNames.fileOf(account.id), KeptRows.fileOf(account.id)],
  });

  Set<String> _findServers() => {for (final account in accounts.all.value) account.serverId};

  /// Without anyone on a server its pictures are of no more use here, and nobody's business.
  void _forgetServers() {
    final servers = _findServers();
    for (final gone in _servers.difference(servers)) {
      unawaited(pictures.removeServer(gone));
      unawaited(requestsStore.forgetServer(gone));
    }
    _servers = servers;
  }

  void _setTimeZone(String name) => clock.setTimeZone(timeZones[name]);

  /// Someone at the TV pressed something, while [session] was on screen. Returns whether that only told that they are
  /// there: it took the screensaver away, or they have to say who they are first.
  bool noticePress(Session? session) {
    _lastPress = clock.steady;
    final isAsking = accounts.comeBack(Absence.idle, isPlaying: _isPlaying(session));
    // Until the next press nobody knows.
    accounts.leave(Absence.idle);
    return idle.touch() || isAsking;
  }

  bool _isPlaying(Session? session) => idle.isHeldBack || (session?.player.isMoving ?? false);

  PictureStore _openPictures() {
    final pictures = platform.openPictures(now, addressesOf: (serverId) => accounts.addressesOf(serverId));
    return downloads == null
        ? pictures
        : HerePictures(pictures, read: _readPicture, isAway: () => findSession()?.isWithoutServer.value ?? false);
  }

  Future<Uint8List?> _readPicture(Uri uri) async {
    final name = findSession()?.here?.findCopy(uri);
    return name == null ? null : (await downloads!.read(name, start: 0, end: wholeFileLimit)).bytes;
  }

  /// What is on this device for its people. Null where nobody takes anything along.
  late final Downloads? downloads = switch (platform.titles) {
    final TitleKeeping keeping => _openDownloads(keeping),
    null => null,
  };

  Downloads _openDownloads(TitleKeeping keeping) {
    final folder = keeping.openFolder(findChosen: () => preferences.downloadPlace.value);
    return Downloads(
      accounts: accounts,
      newClient: createClient,
      folder: folder,
      fetcher: keeping.openFetcher(folder, now: now),
      files: files,
      background: background,
      store: platform.store,
      findCapabilities: () => platform.capabilities,
      device: preferences,
      logger: logger,
      now: now,
      clock: platform.clock,
      findSound: (account, item, file) => switch (findSession()) {
        Session(account: Account(:final id), :final player) when id == account.id =>
          player.recallTracks(item, file).audioIndex ?? player.findSound(item, file),
        _ => null,
      },
      // Films come and go for everybody on the device, whoever is using it.
      isTimeLimited: (account) => switch (findSession()) {
        Session(account: Account(:final id), :final time) when id == account.id => time.isLimited,
        _ => WatchTime.wasLimited(ServerPlugin.recall(platform.store, account.id)),
      },
    );
  }

  /// Of whoever is watching. [Running] says who that is.
  Session? Function() findSession = () => null;

  /// Everything of [account], who is watching from now on.
  Session openSession(Account account) => Session(account: account, client: _openClient(account), services: this);

  JellyfinClient _openClient(Account account) {
    final client = clientOf(account);
    return switch (downloads) {
      final Downloads downloads => HereClient(
        client: client,
        here: downloads.of(account),
        downloads: downloads,
        logger: logger,
        now: now,
      ),
      null => client,
    };
  }

  /// Asks the server of [account], wherever it is, in their name.
  JellyfinClient clientOf(Account account) =>
      createClient(accounts.addressesOf(account.serverId)!, token: account.token);

  /// Those whose time [account] sets, on their server.
  Children childrenOf(Account account) =>
      Children(client: clientOf(account), now: now, knowsPlace: () => !clock.isDeviceLost);

  /// How large everything is drawn while [session] is on screen, in percent. Where people are near that goes with the
  /// device.
  Observable<int> zoomOf(Session? session) =>
      platform.isNear ? preferences.zoom : session?.preferences.zoom ?? Observable(DisplayZoom.usual);

  /// How [account] wants to read. Null when nobody is signed in, which leaves it to the TV.
  ReadingPreferences? readingOf(Account? account) =>
      account == null ? null : ReadingPreferences(platform.store, account.id);

  /// What has to be done before the app ends, while [session] is on screen. A server or a disk that does not answer
  /// holds nobody for longer than [lastReportLimit].
  Future<void> leave(Session? session) => _finish(session).timeout(lastReportLimit, onTimeout: () {});

  Future<void> _finish(Session? session) async {
    await session?.leave();
    // Stopping writes something down as well, such as how far subtitles were moved.
    await platform.store.flush();
  }

  /// What the server of [account] keeps open for whoever is on this device.
  OpenStreams openStreamsOf(Account account) => _openStreams.putIfAbsent(account.serverId, OpenStreams.new);

  /// Ends a sign-in on the server too, but signs out here even when that fails. The server hears of it once it has
  /// back what it opened, which can take minutes for a channel that nobody waited for. [casts] are those of [account],
  /// when they are there already.
  Future<void> signOut(Account account, {Casts? casts}) async {
    final client = clientOf(account);
    final theirs = casts ?? Session(account: account, client: client, services: this).casts;
    // A page that nobody ends plays on and on.
    await theirs?.signOut().timeout(lastReportLimit, onTimeout: () {});
    // Nobody would ever fetch what the server makes for them.
    await downloads?.of(account).takeBackNights().timeout(lastReportLimit, onTimeout: () {});
    await FollowingSettings.finish(platform.store, account.id);
    if (!account.isSignedOut) {
      unawaited(
        openStreamsOf(account)
            .whenReturned(account.token)
            .then((_) => client.session.reportSessionEnded())
            .onError<Exception>((error, _) => logger.debug('Server did not end the session: $error')),
      );
    }
    endSeerrSession(account, transport: requestsTransport, store: requestsStore, logger: logger);
    await accounts.remove(account);
  }

  /// Notices when the server has ended a sign-in. The server also answers 401 to things someone may
  /// not do, so this asks about the sign-in itself.
  Future<void> checkSignIn(String token) => _checking[token] ??= _checkSignIn(token).whenComplete(() {
    _checking.remove(token);
  });

  Future<void> _checkSignIn(String token) async {
    final account = accounts.all.value.where((account) => account.token == token).firstOrNull;
    if (account == null) {
      return;
    }

    try {
      if (await _isRefused(account)) {
        toasts.show(
          Toast(t('signed_out_by_server', {'name': account.userName}), icon: AppIcons.signOut, isAboutPeople: true),
        );
        await accounts.expire(token);
      }
    } on Exception catch (error) {
      logger.debug('Could not check the sign-in: $error');
    }
  }

  /// Something else may have taken over the address, and nobody has signed in there. So this also asks who answers.
  Future<bool> _isRefused(Account account) async {
    final client = clientOf(account);
    try {
      await client.user.getCurrentUser();
      return false;
    } on RequestRejected catch (error) {
      return error.isUnauthorized && (await client.system.getPublicSystemInfo()).id == account.serverId;
    }
  }
}

/// What belongs to the person signed in.
class Session {
  Session({required this.account, required this.client, required Services services}) : _services = services;

  final Account account;
  final JellyfinClient client;
  late final Library library = Library(client: client, logger: _journal);
  late final _journal = Journal(also: _services.logger)
    ..now = _services.now
    ..hidden = _services.journal.hidden;
  final Services _services;

  /// What this person has on this device. Null where nobody takes anything along.
  late final PersonDownloads? here = _services.downloads?.of(account);

  /// Whether they can only have that, because the server is out of reach. [DownloadKeeper] says so.
  final isWithoutServer = Observable(false);

  /// Files from here where there are any, and else from the server.
  late final FileReader files = switch (here) {
    final PersonDownloads here => HereFiles(files: _services.files, here: here, downloads: _services.downloads!),
    null => _services.files,
  };

  /// Whether someone else is watching by now, or nobody. The screens follow a moment later.
  bool get isOver => _services.accounts.active.value?.id != account.id;

  /// Whether this person is still on this device. If not, nothing of theirs may come back to it.
  bool _isKnown() => _services.accounts.find(account.id) != null;

  /// Whether they are signed in here as well.
  bool _isSignedIn() => !(_services.accounts.find(account.id)?.isSignedOut ?? true);

  /// The server has to hear where they stopped while it still knows them.
  Future<void> signOut() async {
    debugInformation.close();
    await untilReported(player.close());
    await _services.signOut(account, casts: casts);
  }

  /// Stops what plays before the app ends, and the line to the server with it. A book that is open ends there, too.
  Future<void> leave() => Future.wait([untilReported(player.stop()), books.leave(), ?casts?.leaveReceiver()]);

  /// Completes when the server knows that the player has stopped, or takes too long to hear it. A player that does not
  /// let go keeps nobody from leaving.
  Future<void> untilReported(Future<void> stop) async {
    await stop
        .onError<Exception>((error, stack) => _journal.error('Could not stop playing', error, stack))
        .then((_) => player.playback.reported)
        .timeout(lastReportLimit, onTimeout: () {});
  }

  /// What this person may do, and their settings on the server.
  late final profile = Profile(client: client, logger: _journal);

  /// Where the settings of this person are kept.
  late final settings = FollowingSettings(
    store: _services.platform.store,
    client: client,
    accountId: account.id,
    now: _services.now,
    isKnown: _isKnown,
    logger: _journal,
  );
  late final preferences = PersonPreferences(settings, account.id);

  late final own = OwnAccount(client: client, userId: account.userId);

  /// Where this person asks for what the library does not have.
  late final seerr = SeerrConnection(
    plugin: plugin,
    transport: _services.requestsTransport,
    store: _services.requestsStore,
    account: account,
    client: client,
    own: own,
    profile: profile,
    isKnown: _isKnown,
    logger: _journal,
  )..state.listen((_) => _services._noteSecrets());
  late final requests = Requests(
    preferences: preferences,
    connection: seerr,
    client: client,
    profile: profile,
    language: () => reading.value.local,
    now: _services.now,
    logger: _journal,
  );

  /// The rows of the page for looking around there. Kept so that they are still there when someone comes back to them.
  late final discover = Discover(connection: seerr, requests: requests, logger: _journal, mixed: mixed);

  late final mixed = MixedSuggestions(
    library: library,
    client: client,
    home: home,
    profile: profile,
    preferences: preferences,
    connection: seerr,
    requests: requests,
    logger: _journal,
  );

  late final requestNews = RequestNews(
    discover: discover,
    requests: requests,
    connection: seerr,
    home: home,
    preferences: preferences,
    library: library,
    logger: _journal,
  );

  /// What the server says without being asked. Open while the app is in view.
  late final events = ServerEvents(client: client, connector: _services.socketConnector, logger: _journal);

  /// What our plugin on the server does for this person.
  late final plugin = ServerPlugin(
    steadyNow: _services.clock.steadyNow,
    client: client,
    events: events,
    store: _services.platform.store,
    accountId: account.id,
    isKnown: _isKnown,
    logger: _journal,
  );

  late final debugInformation = DebugInformation(
    plugin: plugin,
    client: _services.clientOf(account),
    journal: _journal,
    store: _services.platform.store,
    accountId: account.id,
    isHere: () => !isOver && _services.accounts.active.value?.token == account.token && _isSignedIn(),
    player: () => player,
    app: '$appTitle $appVersion',
    device: '${_services.platform.deviceName}, software ${_services.platform.software}',
    capabilities: () => _services.platform.capabilities,
    isClockWrong: () => _services.clock.isDeviceLost,
  );

  late final simple = SimpleHome(
    client: _services.clientOf(account),
    plugin: plugin,
    account: account,
    profile: profile,
    store: _services.platform.store,
    isKnown: _isSignedIn,
    now: _services.now,
  );

  late final follower = SimpleFollower(
    home: simple,
    plugin: plugin,
    events: events,
    findPlayer: () => player,
    profile: profile,
    pause: reactionTime,
  );
  bool get usesSimpleHome => follower.isSimple.value;
  late final board = SimpleBoard(
    home: simple,
    plugin: plugin,
    profile: profile,
    isWanted: () => usesSimpleHome && !isOver,
    isPressing: () => isPressing,
    pause: reactionTime,
  );
  late final simplePointers = <int>{};
  bool get isPressing =>
      simplePointers.isNotEmpty ||
      HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty ||
      _services.sinceLastPress < reactionTime;

  int simpleTrack(MediaSourceInfo source, SimpleSubtitles choice) =>
      choice.track(source, chosen: profile.subtitleLanguage.value, local: reading.value.local.language);

  /// How long this person may watch today. Nothing is asked where nobody has set that.
  late final time = WatchTime(
    client: client,
    plugin: plugin,
    events: events,
    player: player,
    isOver: () => isOver,
    now: _services.clock.steadyNow,
    logger: _journal,
    away: here?.away,
  );

  /// Something to watch for them and others here together.
  late final picks = Picks(
    host: account,
    accounts: _services.accounts,
    clientOf: _services.clientOf,
    plugin: plugin,
    library: library,
    player: player,
    store: _services.platform.store,
    onRefused: (account) => unawaited(_services.checkSignIn(account.token!)),
    onNews: (news) => _services.toasts.show(
      Toast(
        switch (news) {
          PickNews.together => t('picks_counts'),
          PickNews.alone => t('picks_alone', {'name': account.userName}),
          PickNews.notCounted => t('picks_not_counted', {'name': account.userName}),
        },
        icon: AppIcons.sofa,
        subject: 'picks',
      ),
    ),
    logger: _journal,
  );

  /// How long others on this server may watch, for whoever may set that.
  late final children = _services.childrenOf(account);

  late final languages = Languages(client);

  late final connection = Connection(
    client: client,
    device: _services.preferences,
    logger: _journal,
    network: _services.platform.network,
    now: _services.clock.steadyNow,
  );

  late final details = DetailsLoader(
    client: client,
    library: library,
    collections: collections,
    logger: _journal,
    findVersion: (item) => player.playback.findVersion(item),
    isOver: (itemId) => player.playback.isOver(itemId),
  );
  late final people = People(client: client);
  late final lineups = Lineups(client: client, library: library);
  late final playlists = Playlists(client: client, library: library, userId: account.userId);
  late final collections = Collections(client: client, library: library);
  late final editor = ItemEditor(client: client, library: library);
  late final watching = Watching(client: client, plugin: plugin, home: home.shelves, keptRows: keptRows);
  late final batches = BatchEditor(
    client: client,
    library: library,
    editor: editor,
    playlists: playlists,
    collections: collections,
  );

  /// The rows of the home screen. Kept here so that they are still there when someone comes back to them.
  late final home = Home(
    client: client,
    library: library,
    profile: profile,
    preferences: preferences,
    logger: _journal,
    liveTv: liveTv,
    kept: KeptViews(store: _services.platform.store, accountId: account.id, isKnown: _isKnown),
    keptRows: keptRows,
  )..isUp.listen((_) => _startAsking());

  void _startAsking() {
    unawaited(plugin.start());
    time.start();
  }

  /// What stood there last time. From the server itself, because only that knows what they may see.
  late final keptRows = KeptRows(
    client: _services.clientOf(account),
    files: _services.platform.spare,
    accountId: account.id,
    profile: profile,
    background: _services.background,
    isKnown: _isSignedIn,
    logger: _journal,
  );

  /// What they can find while they type. From the server itself, because what is on this device has a search of its own.
  late final names = TitleNames(
    client: _services.clientOf(account),
    files: _services.platform.spare,
    background: _services.background,
    accountId: account.id,
    profile: profile,
    isKnown: _isSignedIn,
    now: _services.now,
    logger: _journal,
  );

  final keptLists = KeptLists();
  late final arrangement = LibraryArrangement(client: client, profile: profile);

  Search newSearch([BaseItemDto? library]) => Search(
    client: client,
    background: _services.background,
    logger: _journal,
    now: _services.now,
    library: library,
    here: library?.id == hereLibraryId ? here : null,
    names: names,
    begun: home.begun,
    beyond: (term, above) => requests.newSearchShelf(term, above: above, library: library),
  );

  /// Everything this app plays goes through this one player.
  late final QueuePlayer player = _newPlayer();

  /// Whether something is on that the keys for playing are for, here or on the device chosen.
  bool get isAnythingOn => !player.isIdle || devices.playing != null;

  /// Where others ask for something to be played, whether or not anybody sees the app.
  late final entrance = Entrance(player: player, music: music, library: library);

  /// What they listened to last here. Only followed where someone may go on with it without a page.
  late final memory = MediaMemory(
    store: _services.platform.store,
    accountId: account.id,
    isKnown: _isKnown,
    isUnnoted: () => player.isUnnoted.value,
    now: _services.now,
  );

  /// Their music and audiobooks, for whatever draws them itself.
  late final tree = MediaTree(
    client: client,
    library: library,
    music: musicLibrary,
    videos: MediaVideos(client: client, library: library, liveTv: liveTv, findHome: () => home),
    memory: memory,
    say: nameMediaWord,
    logger: _journal,
    now: _services.now,
    onDevice: here,
  );

  /// Plays on where they stopped, as whoever presses play means it who sees no page. Returns false when there is nothing,
  /// or throws a [MediaException] that says why. A video that is still open waits for somebody who looks.
  Future<bool> goOn() async {
    if (player.isIdle || player.isWatching) {
      return await entrance.play(() => tree.play(MediaTree.goOn));
    }

    await entrance.press(const ControlPress(ControlButton.play));
    return true;
  }

  Car? get _car => _services.platform.car;

  /// Whether what is only heard has a picture that somebody may ask for.
  bool get canAskForPicture =>
      player.canWatch || _car?.state.value == CarState.still && (player.state.value.item?.isSoundAlone ?? false);

  /// Goes on with that picture, and so does all that follows.
  void askForPicture() {
    _car?.ask();
    player.watch();
  }

  /// What was left halfway when the device ended the app. Null where it does not say that it did.
  late final Comeback? comeback = _services.platform.isComingBack == null
      ? null
      : Comeback(store: _services.platform.store, accountId: account.id, player: player, logger: _journal);

  /// A picture in the size that is shown outside of this app.
  Future<Uint8List> loadControlsPicture(Artwork artwork) =>
      _services.pictures.load(artwork.uri(client, width: controlsPictureWidth), serverId: account.serverId);

  /// What plays, shown and controlled outside of this app. Null where the device has nothing for it.
  late final ControlsLink? controls = switch (_services.platform.mediaControls) {
    final MediaControls controls => ControlsLink(
      controls: controls,
      player: player,
      entrance: entrance,
      devices: devices,
      profile: profile,
      findSpeeds: () => _services.platform.capabilities.speeds,
      loadPicture: loadControlsPicture,
      now: _services.clock.steadyNow,
      logger: _journal,
    ),
    null => null,
  };

  late final subtitleAdvice = SubtitleAdvice(
    client: client,
    playback: player.playback,
    profile: profile,
    logger: _journal,
  );

  late final subtitles = SubtitleSearch(
    client: client,
    library: library,
    player: player,
    logger: _journal,
    onAdded: () => changes.add(const LibraryChange.anything()),
  );

  /// Whether this person may have it that nothing they watch is noted. Whoever set a limit, for their age or their time,
  /// may want to look. The server counts all the same.
  bool get canGoUnnoted => profile.hasAgeLimit == false && !time.isLimited;

  /// Songs and videos behind the pages of titles, which make way for [player].
  late final theme = ThemePlayer(
    client: client,
    player: _services.platform.player,
    turns: _services.playerTurns,
    findCapabilities: () => _services.platform.capabilities,
    person: preferences,
    queue: player,
    logger: _journal,
  );

  late final photos = Photos(
    client: client,
    library: library,
    // A hand gets at the last ones by themselves, as in every other app with photos on the same device.
    preferences: PhotoPreferences(
      settings,
      account.id,
      initialOrder: _services.platform.atHand.value.touch ? PhotoOrder.newest : PhotoOrder.name,
    ),
  );

  late final books = Books(
    client: client,
    library: library,
    files: files,
    background: _services.background,
    inflater: _services.inflater,
    logger: _journal,
    isPlayerBusy: () => !player.isIdle,
    isUnnoted: () => player.isUnnoted.value,
    now: _services.now,
    preferences: BookPreferences(settings, account.id),
  );

  /// What others do here from their phones.
  late final commands = RemoteCommands(
    client: client,
    events: events,
    player: player,
    entrance: entrance,
    library: library,
    profile: profile,
    time: time,
    logger: _journal,
  );

  /// Watching together with others.
  late final syncPlay = SyncPlay(
    client: client,
    events: events,
    player: player,
    library: library,
    profile: profile,
    settings: GroupSettings(_services.platform.store),
    steady: () => _services.clock.steady,
    logger: _journal,
  );

  /// Playing on Chromecasts and FCast receivers from here. Null where nobody does.
  late final Casts? casts = switch (_services.castReach) {
    null => null,
    (:final ways, :final open, :final openFCast, :final google) => Casts(
      streams: _services.openStreamsOf(account),
      openFCast: openFCast == null
          ? null
          : (device) {
              _services._hosts.add(device.address);
              return openFCast(device);
            },
      isOn: _services.preferences.usesCasts,
      client: client,
      account: account,
      signIn: CastSignIn(
        client: client,
        account: account,
        store: _services.platform.store,
        logger: _journal,
        onToken: _services._tokens.add,
      ),
      address: CastAddress(
        ways: ways,
        check: (address, {required id}) {
          _services._hosts.add(address.host);
          return _services.connector.check(address, id: id);
        },
      ),
      store: _services.platform.store,
      carry: (device, {required mayTrust}) => CastStage(
        open: () {
          _services._hosts.add(device.address);
          return open(device);
        },
        check: (proof) => checkProof(proof, now: _services.now()),
        mayTrust: mayTrust,
        steady: () => _services.clock.steady,
        logger: _journal,
      ),
      google: google,
      findBitrate: () async => switch (await connection.getLimit()) {
        (:final chosen, :final measured, automatic: _, custom: _) => chosen ?? measured,
      },
      findPage: () => profile.user.value?.configuration?.castReceiverId,
      findWishes: () => CastWishes(
        skip: {for (final type in PersonPreferences.segmentTypes) type: preferences.segmentAction(type).value},
        is24Hour: reading.value.is24Hour,
        language: reading.value.language.language,
      ),
      steady: () => _services.clock.steady,
      logger: _journal,
    ),
  };

  /// Playing on other devices from here.
  late final devices = RemoteDevices(
    client: client,
    events: events,
    player: player,
    library: library,
    music: musicLibrary,
    syncPlay: syncPlay,
    userId: account.userId,
    steady: () => _services.clock.steady,
    logger: _journal,
    casts: casts,
  );

  late final notices = ServerNotices(
    events: events,
    profile: profile,
    onDeleted: () => unawaited(_services.checkSignIn(account.token!)),
  );

  /// What playing changed, for the library to hear of once no video hides the pages.
  final changes = StreamController<LibraryChange>.broadcast();

  /// Parts of the first screen that someone asked for from elsewhere, see [goTo].
  final places = StreamController<Place>.broadcast();

  /// Goes to a part of the first screen, wherever in [navigator] someone is.
  void goTo(Place place, NavigatorState navigator) {
    navigator.popUntil((route) => route.isFirst);
    places.add(place);
  }

  late final liveTv = LiveTv(
    client: client,
    userId: account.userId,
    profile: profile,
    events: events,
    logger: _journal,
    now: _services.now,
  );

  /// With six places there are no library tabs to get the name of the guide from.
  String? get guideTitle {
    if (usesSimpleHome) return profile.policy?.enableLiveTvAccess == true ? t('guide') : null;
    final tv = home.keptViews?.where((view) => view.collectionType == CollectionType.livetv).firstOrNull;
    return tv == null ? null : tv.name ?? t('guide');
  }

  late final guide = _newGuide();
  late final watch = LiveWatch(guide: guide, player: player, now: liveTv.now);
  late final dial = ChannelDial(liveTv: liveTv, logger: _journal);

  late final musicLibrary = Music(
    client: client,
    library: library,
    logger: _journal,
    store: _services.platform.store,
    accountId: account.id,
  );
  late final music = MusicPlayer(
    player: player,
    music: musicLibrary,
    library: library,
    events: events.all,
    logger: _journal,
  );

  /// Loads the profile, again if the server could not be reached at first, and keeps the name and
  /// picture shown for this person up to date. Their settings may have changed on another TV meanwhile.
  Future<void> loadProfile() async {
    profile.user.listen((user) {
      final known = _services.accounts.find(account.id);
      if (user != null && known != null && (known.userName != user.name || known.imageTag != user.primaryImageTag)) {
        unawaited(
          _services.accounts.update(
            account,
            (known) => known.copyWith(userName: user.name, imageTag: () => user.primaryImageTag),
          ),
        );
      }
      _noteAgain();
    });
    plugin.offer(PluginFeature.limits).listen((_) => _noteAgain());
    events.isConnected.listen((isConnected) {
      if (isConnected && profile.user.value == null) {
        unawaited(profile.reload());
      }
      if (isConnected) {
        unawaited(settings.sync());
      }
    });
    seerr.start();
    await Future.wait([profile.load(), settings.sync()]);
  }

  void _noteAgain() {
    if (!canGoUnnoted) {
      player.isUnnoted.value = false;
    }
  }

  /// Favourite channels can come first, so another favourite moves them. So does having watched one, which only
  /// gets here after the video, because the channel keys need the list to stay as it is.
  Guide _newGuide() {
    final guide = Guide(
      liveTv: liveTv,
      logger: _journal,
      // Such a device ends the app out of sight without a word, and whoever comes back knows of no new start.
      filter: _services.platform.use == DeviceUse.carried ? preferences.channelFilter : null,
    );
    library.revision.listen((_) => guide.channels.value.refresh());
    return guide;
  }

  QueuePlayer _newPlayer() {
    final queue = PlayQueue();
    return QueuePlayer(
      queue: queue,
      library: library,
      extras: VideoExtras(client: client, logger: _journal),
      profile: profile,
      connection: connection,
      device: _services.preferences,
      person: preferences,
      logger: _journal,
      now: _services.clock.steadyNow,
      playback: Playback(
        initialSubtitle: (source) =>
            !usesSimpleHome || board.page == null ? null : simpleTrack(source, board.page!.subtitles),
        client: client,
        player: _services.platform.player,
        planner: PlaybackPlanner(
          client: client,
          findCapabilities: () => _services.platform.capabilities,
          device: _services.preferences,
          findPolicy: () => profile.policy,
          here: here,
          now: _services.clock.steadyNow,
        ),
        reporter: PlaybackReporter(
          client: client,
          logger: _journal,
          queue: queue,
          now: _services.clock.steadyNow,
          streams: _services.openStreamsOf(account),
          kept: _services.platform.sharedNote == null
              ? KeptChannel(
                  store: _services.platform.store,
                  accountId: account.id,
                  userId: account.userId,
                  streams: _services.openStreamsOf(account),
                  isKnown: _isSignedIn,
                  logger: _journal,
                )
              : null,
          seats: switch (_services.platform.sharedNote) {
            final SharedNote note => ChannelSeats(note: note),
            null => null,
          },
          // Songs change nothing worth loading every list again for, and there are many of them.
          onStopped: (change) => music.song.value?.isSong ?? false ? null : changes.add(change),
        ),
        files: files,
        background: _services.background,
        logger: _journal,
        turns: _services.playerTurns,
        streams: _services.openStreamsOf(account),
        relay: _services.platform.relay,
        ranges: _services.shownRanges,
        refused: _services.refusedFiles,
        shifts: _services.subtitleShifts,
        subtitleLook: preferences.subtitleLook,
        isScreenFollowing: _services.preferences.isScreenFollowing,
        now: _services.clock.steadyNow,
      ),
    );
  }
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});

  final Services services;

  static Services of(BuildContext context) => maybeOf(context)!;

  /// Null before the app has found out what it runs on.
  static Services? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<ServicesScope>()?.services;

  @override
  bool updateShouldNotify(ServicesScope old) => false;
}

class SessionScope extends InheritedWidget {
  const SessionScope({super.key, required this.session, required super.child});

  final Session session;

  static Session of(BuildContext context) => maybeOf(context)!;

  /// Null before someone has signed in.
  static Session? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<SessionScope>()?.session;

  @override
  bool updateShouldNotify(SessionScope old) => false;
}
