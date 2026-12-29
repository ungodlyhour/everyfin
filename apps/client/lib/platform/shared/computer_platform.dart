import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../constants.dart';
import '../../input/gamepad.dart';
import '../browser_page.dart';
import '../platform.dart';
import 'computer.dart';
import 'computer_sleep.dart';
import 'disk_files.dart';
import 'disk_pictures.dart';
import 'host_controls.dart';
import 'host_links.dart';
import 'lan_cast_search.dart';
import 'lan_discovery.dart';
import 'mpv/mpv_player.dart';
import 'playlist_relay.dart';
import 'window_full_screen.dart';

/// On a disk that has no locks nobody can write without another copy doing it as well.
class _UnreadableNote implements SharedNote {
  const _UnreadableNote();

  @override
  Future<void> change(String Function(String? text) write) => Future.error(UnsupportedError('This disk has no locks'));
}

/// What is the same on every computer.
abstract class ComputerPlatform implements ClientPlatform, WithGamepads {
  /// [http] fetches the pictures.
  ComputerPlatform({
    required this.computer,
    required this.iconChoice,
    bool canLeaveFullScreen = true,
    required KeptFiles files,
    required HttpClient http,
  }) : store = files.store,
       sharedNote = files.isAlone ? null : const _UnreadableNote(),
       _cache = files.cache,
       _http = http {
    fullScreen = canLeaveFullScreen ? WindowFullScreen(hasWindow: hasWindow) : null;
  }

  /// The name of the computer without the network it is in, as most routers add one.
  static String nameDevice(String host, {required String system}) => switch (host.split('.').first) {
    '' || 'localhost' => system,
    final name => name,
  };

  /// For asking the server where there is no player. What it answers then does not play, and the app says why.
  static const withoutPlayer = (codecs: {'h264', 'aac'}, files: {'mov', 'mpegts'});

  final Computer computer;
  final Directory _cache;
  final HttpClient _http;

  @override
  String get software => Platform.operatingSystemVersion;

  @override
  final KeyValueStore store;

  @override
  final SharedNote? sharedNote;

  @override
  final PlaylistRelay relay = LoopbackRelay();

  @override
  bool get isNear => true;

  @override
  bool get isPointedAt => false;

  @override
  bool get hasTextInput => true;

  @override
  bool get needsGamepadKeyboard => true;

  @override
  SystemKeyboard? get keyboard => null;

  @override
  bool get hasKeysOfComposing => true;

  @override
  bool get hasVolume => true;

  @override
  bool get needsScreensaver => fullScreen?.isOn.value ?? true;

  @override
  final Observable<AtHand> atHand = Observable(const (touch: false, pointer: true, keyboard: true));

  @override
  final Observable<Rect?> windowButtons = Observable(null);

  @override
  RemoteSurface? get remoteSurface => null;

  @override
  late final FullScreen? fullScreen;

  @override
  ScreenCare? get screenCare => null;

  @override
  SmallWindow? get smallWindow => null;

  @override
  DeviceUse get use => DeviceUse.shared;

  @override
  WhileHidden get whileHidden => WhileHidden.everything;

  @override
  Observable<bool>? get hasWindow => null;

  @override
  AppMenus? get menus => null;

  @override
  final IconChoice? iconChoice;

  @override
  final SleepWatch sleep = ComputerSleep();

  /// Large screens have large pictures, and a computer has memory for more of them than a TV.
  @override
  int get pictureMemory => 256 << 20;

  @override
  PictureStore openPictures(
    DateTime Function() now, {
    required KnownAddresses? Function(String serverId) addressesOf,
  }) => DiskPictures(Directory('${_cache.path}/pictures'), http: _http, now: now, addressesOf: addressesOf);

  @override
  late final SpareFiles spare = DiskFiles(Directory('${_cache.path}/names'));

  @override
  Observable<bool>? get hasSoundOutput => switch (player) {
    MpvPlayer(:final sound) => sound.isThere,
    _ => null,
  };

  @override
  ServerDiscovery get discovery => const LanDiscovery();

  @override
  CodeReader? get codeReader => null;

  /// Linux has nobody for that, and Windows only for apps that are installed as a package.
  @override
  VoiceInput? get voiceInput => null;

  @override
  PictureChooser? get pictureChooser => null;

  @override
  final AppLinks links = HostLinks();

  @override
  Sibling? get sibling => null;

  @override
  BrowserPage? get page => null;

  @override
  StartPage? get startPage => null;

  @override
  CastSearch? get castSearch =>
      LanCastSearch(findOwn: devBridgeUrl.isEmpty ? LanCastSearch.findOwnAddresses : LanCastSearch.findLoopback);

  @override
  GoogleCast? get googleCast => null;

  @override
  Network? get network => null;

  @override
  OtherApps get otherApps => computer;

  @override
  final MediaControls mediaControls = HostControls();

  @override
  Future<void> keepScreenOn({required bool isOn}) => computer.keepScreenOn(isOn: isOn);

  @override
  SystemPlayer? get systemPlayer => null;

  @override
  MediaTreeHost? get mediaTree => null;

  @override
  TitleKeeping? get titles => null;

  @override
  Car? get car => null;

  /// Music needs no screen, so that goes dark as at any other time.
  @override
  bool get screensaverHidesApp => false;

  @override
  bool? get isComingBack => null;

  @override
  BackAtStart get backAtStart => BackAtStart.nothing;

  @override
  Observable<bool>? get wayOut => null;

  /// As with the button of the window, or with Cmd+Q on a Mac, where the app goes on without one. The window goes at
  /// once, and the app does behind it what is left to do.
  @override
  Future<void> exit() => Computer.channel.invokeMethod('close');

  @override
  Future<VersionWay?> findVersionWay() async {
    final program = File(Platform.resolvedExecutable).parent;
    return await File('${program.path}/managed').exists() ? null : const VersionOnPage();
  }
}
