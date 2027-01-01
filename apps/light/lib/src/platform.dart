import 'dart:async';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:core/browser_clock.dart';
import 'package:core/core.dart';
import 'package:core/web.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:web/web.dart' as web;

import 'missed_pictures.dart';
import 'network.dart';
import 'player_parts.dart';
import 'presses.dart';
import 'words.dart';

extension type _Application(JSObject _) implements JSObject {
  external void exit();
}

@JS('tizen.application.getCurrentApplication')
external _Application _application();
@JS('tizen')
external JSObject? get _tizen;

bool canBrowse(BaseItemDto view) =>
    view.id != null &&
    switch (view.collectionType) {
      CollectionType.movies ||
      CollectionType.tvshows ||
      CollectionType.boxsets ||
      CollectionType.playlists ||
      CollectionType.music ||
      CollectionType.homevideos ||
      CollectionType.musicvideos ||
      CollectionType.unknown ||
      null => true,
      _ => false,
    };

bool isLibrary(BaseItemDto item) => const {BaseItemKind.collectionFolder, BaseItemKind.userView}.contains(item.type);

bool canListen(BaseItemDto item) => item.id != null && item.isMusic && !item.isMissing;

class LightPlatform {
  LightPlatform(this.playing);

  final PlayerParts playing;

  static const titles = {
    BaseItemKind.movie,
    BaseItemKind.series,
    BaseItemKind.season,
    BaseItemKind.episode,
    BaseItemKind.video,
    BaseItemKind.recording,
    BaseItemKind.boxSet,
    BaseItemKind.playlist,
    BaseItemKind.studio,
    BaseItemKind.folder,
    BaseItemKind.photo,
    BaseItemKind.photoAlbum,
    BaseItemKind.musicVideo,
    BaseItemKind.person,
  };
  bool canOpen(BaseItemDto item) => titles.contains(item.type) && item.id != null && !item.isMissing;

  /// Nobody reads a book on such a TV.
  bool canShow(Shelf row) => row.kind != ShelfKind.continueReading && row.view?.collectionType != CollectionType.books;

  bool get canExit => _tizen != null;
  void exit() => _application().exit();

  final clock = AppClock(BrowserClock());
  late final presses = Presses(clock);

  /// Since the app has started, whoever was here.
  late final log = Journal(also: _Console())
    ..now = clock.now
    ..hidden = () => _secrets;
  final _secrets = <Pattern, String>{};

  /// Reports are passed on. What opens a door is nobody's business there, or where somebody lives on the network.
  void _hideSecrets() {
    for (final host in accounts.hosts) {
      _secrets[serverNamed(host)] = 'server';
    }
    for (final account in accounts.all.value) {
      if (account.token case final String token when token.isNotEmpty) _secrets[token] = '…';
    }
  }

  /// Nobody finds what somebody else had on their home screen.
  Future<void> _forgetFiles() => spare.keepOnly({
    for (final account in accounts.all.value)
      if (!account.isSignedOut) KeptRows.fileOf(account.id),
  });

  late final network = NetworkRequests(clock);
  late final missedPictures = MissedPictures(network);
  late final store = BrowserStore(log, name: 'everyfin-light');
  late final spare = BrowserFiles(log, name: 'everyfin-light');
  late final connector = ServerConnector(network, log);
  late final device = DevicePreferences(store);
  late final accounts = AccountStore(
    store,
    check: connector.check,
    now: clock.steadyNow,
    isAskingWho: () => device.isAskingWho.value,
  );

  /// Before anything else, so that nothing is missing in a report.
  void start() {
    accounts.all.listen((_) {
      _hideSecrets();
      unawaited(_forgetFiles());
    });
    _hideSecrets();
    web.window.addEventListener(
      'error',
      ((web.ErrorEvent event) => log.error('Unhandled error', event.message, _stackOf(event.error))).toJS,
    );
    web.window.addEventListener(
      'unhandledrejection',
      ((web.PromiseRejectionEvent event) => log.error('Unhandled error', event.reason, _stackOf(event.reason))).toJS,
    );
  }

  late final _identity = ClientIdentity(
    client: appName,
    version: version,
    device: t('device_on_tv'),
    deviceId: deviceId,
  );

  late final deviceId = _readDeviceId();

  String _readDeviceId() {
    const key = 'device_id';
    if (store.read(key) case final String id) return id;
    final random = Random.secure();
    final id = List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    unawaited(store.write(key, id));
    return id;
  }

  JellyfinClient client(ServerRoute route, {String? token}) =>
      JellyfinClient(route: route, token: token, identity: _identity, transport: network);

  SignIn signIn(ServerInfo server) =>
      SignIn(server: server, accounts: accounts, client: client(OneAddress(server.baseUrl)));
}

StackTrace? _stackOf(JSAny? error) => switch (error) {
  final JSObject error when error.isA<_Failure>() => StackTrace.fromString((error as _Failure).stack ?? ''),
  _ => null,
};

@JS('Error')
extension type _Failure(JSObject _) implements JSObject {
  external String? get stack;
}

class _Console implements Logger {
  @override
  void debug(String message) {}
  @override
  void error(String message, [Object? error, StackTrace? stack]) => web.console.error(message.toJS);
}

/// No disk cache of catalogue rows on these TVs.
class NoFiles implements SpareFiles {
  @override
  Future<Uint8List?> read(String name) async => null;
  @override
  Future<void> write(String name, Uint8List bytes) async {}
  @override
  Future<void> keepOnly(Set<String> names) async {}
}
