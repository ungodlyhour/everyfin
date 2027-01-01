import 'dart:async';

import 'package:core/core.dart';
import 'package:core/web.dart' show BrowserFiles;
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/web.dart';
import 'package:web/web.dart' as web;

import '../../i18n.dart';
import '../../input/gamepad.dart';
import '../platform.dart';
import 'ask_browser.dart';
import 'browser_clock.dart';
import 'browser_controls.dart';
import 'browser_gamepads.dart';
import 'browser_name.dart';
import 'browser_note.dart';
import 'browser_relay.dart';
import 'browser_small_window.dart';
import 'browser_store.dart';
import 'browser_window.dart';
import 'fetch.dart';
import 'server_around.dart';
import 'server_page.dart';
import 'web_player.dart';

/// Any browser, on a computer or on a phone.
class WebPlatform implements ClientPlatform, WithGamepads {
  WebPlatform._({
    required this.store,
    required this.page,
    required this.relay,
    required BrowserAbilities abilities,
    required Logger logger,
  }) : _abilities = abilities,
       player = WebPlayer(relay),
       spare = BrowserFiles(logger, name: nameOfStore(Uri.base)),
       _light = ScreenLight(logger) {
    Timer(_restAtStart, () => unawaited(_abilities.tryHdr()));
  }

  /// Until then the browser is busy with the first pages.
  static const _restAtStart = Duration(seconds: 2);

  /// The letters of all languages, see tool/toolchain/web_letters.py, and what hands pieces of a video to a browser.
  static const licences = {'Noto': 'noto', 'hls.js': 'hls'};

  static Future<WebPlatform> load(Logger logger) async {
    watchMouseLeave();
    final store = BrowserStore(logger, name: nameOfStore(Uri.base));
    final (page, abilities) = await (
      ServerPage.open(store, connector: ServerConnector(WebTransport(), logger)),
      BrowserAbilities.ask(),
    ).wait;
    return WebPlatform._(store: store, page: page, relay: BrowserRelay(), abilities: abilities, logger: logger);
  }

  @override
  Stream<PadReading> get gamepads => browserGamepads();

  @override
  bool get needsGamepadKeyboard => !_isHeld;

  final BrowserAbilities _abilities;
  final ScreenLight _light;
  final _fullScreen = BrowserFullScreen.find();

  /// Phones and tablets, which stop a video out of sight by themselves.
  static final bool _isHeld = thisDevice != DeviceKind.computer;

  @override
  final BrowserStore store;

  /// For all tabs.
  @override
  final SharedNote sharedNote = BrowserNote(name: nameOfStore(Uri.base));

  @override
  final ServerPage page;

  @override
  final WebPlayer player;

  @override
  final SpareFiles spare;

  @override
  String get deviceName =>
      nameBrowser(web.window.navigator.userAgent, hasTouch: web.window.navigator.maxTouchPoints > 0);

  @override
  String get software => web.window.navigator.userAgent;

  @override
  final DeviceClock clock = BrowserClock();

  @override
  PictureStore openPictures(
    DateTime Function() now, {
    required KnownAddresses? Function(String serverId) addressesOf,
  }) => BrowserPictures(addressesOf: addressesOf);

  @override
  DeviceUse get use => _isHeld ? DeviceUse.carried : DeviceUse.shared;

  @override
  WhileHidden get whileHidden => _isHeld ? WhileHidden.music : WhileHidden.everything;

  @override
  Observable<bool>? get hasWindow => null;

  @override
  final SleepWatch sleep = PageRest();

  @override
  bool get isNear => true;

  @override
  bool get isPointedAt => false;

  @override
  bool get hasTextInput => true;

  @override
  SystemKeyboard? get keyboard => null;

  @override
  bool get hasKeysOfComposing => true;

  /// On a phone its own keys do that, and an iPhone lets no page do so.
  @override
  bool get hasVolume => !_isHeld;

  @override
  bool get needsScreensaver => !_isHeld && (_fullScreen?.isScreenFilled ?? false);

  @override
  final Observable<AtHand> atHand = watchHands();

  @override
  final Observable<WindowRegions?> windowRegions = Observable(null);

  @override
  RemoteSurface? get remoteSurface => null;

  @override
  FullScreen? get fullScreen => _fullScreen;

  @override
  ScreenCare? get screenCare => null;

  @override
  late final SmallWindow? smallWindow = BrowserSmallWindow.find(player);

  @override
  CodeReader? get codeReader => null;

  @override
  PictureChooser? get pictureChooser => null;

  @override
  VoiceInput? get voiceInput => null;

  @override
  AppLinks get links => const NoLinks();

  @override
  Sibling? get sibling => null;

  @override
  StartPage? get startPage => null;

  @override
  Car? get car => null;

  @override
  AppMenus? get menus => null;

  @override
  IconChoice? get iconChoice => null;

  @override
  int get pictureMemory => (_isHeld ? 96 : 256) << 20;

  @override
  PlaybackCapabilities get capabilities => _abilities.capabilities;

  /// Nobody hears of that here.
  @override
  Observable<bool>? get hasSoundOutput => null;

  @override
  final PlaylistRelay relay;

  @override
  ServerDiscovery get discovery => const NoDiscovery();

  @override
  CastSearch? get castSearch => null;

  @override
  GoogleCast? get googleCast => null;

  @override
  Network? get network => null;

  @override
  OtherApps get otherApps => const NewTabs();

  @override
  late final MediaControls? mediaControls = BrowserControls.find(player);

  @override
  SystemPlayer? get systemPlayer => null;

  @override
  MediaTreeHost? get mediaTree => null;

  @override
  TitleKeeping? get titles => null;

  @override
  Widget buildVideo(BuildContext context) => player.buildVideo(context);

  @override
  Future<void> keepScreenOn({required bool isOn}) => _light.set(isOn: isOn);

  @override
  bool get screensaverHidesApp => false;

  @override
  bool? get isComingBack => null;

  /// To where somebody was before, by the browser.
  @override
  BackAtStart get backAtStart => BackAtStart.hides;

  @override
  final Observable<bool> wayOut = Observable(false);

  /// Only the browser goes back from the first page, because its own button does that. No page closes its tab.
  @override
  Future<void> exit() async {}

  @override
  Future<VersionWay?> findVersionWay() async => null;
}
