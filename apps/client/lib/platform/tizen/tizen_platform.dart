import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player_videohole/video_player_platform_interface.dart' show PlayerLine, VideoPlayerTizen;

import '../../constants.dart';
import '../../dev/held.dart';
import '../browser_page.dart';
import '../platform.dart';
import '../shared/disk_files.dart';
import '../shared/disk_pictures.dart';
import '../shared/file_store.dart';
import '../shared/lan_cast_search.dart';
import '../shared/lan_discovery.dart';
import '../shared/linux_clock.dart';
import '../shared/playlist_relay.dart';
import '../shared/video_hole.dart';
import 'memory_signs.dart';
import 'onlooker.dart';
import 'player_watch.dart';
import 'tizen_capabilities.dart';
import 'tizen_links.dart';
import 'tizen_player.dart';
import 'tv_apps.dart';
import 'tv_facts.dart';

class TizenPlatform implements ClientPlatform {
  TizenPlatform._({
    required this.deviceName,
    required this.software,
    required this.store,
    required this.relay,
    required this.capabilities,
    required this.otherApps,
    required String directory,
    required HttpClient http,
    Onlooker? onlooker,
  }) : _directory = directory,
       _http = http,
       _onlooker = onlooker;

  /// What only the TV's package holds, by its name, and the file with its licence.
  static const licences = {
    // Inside the video plugin.
    'JSON for Modern C++': 'nlohmann_json',
    'flutter-tizen': 'flutter_tizen',
  };
  static const _device = TvDevice();

  /// [http] fetches the pictures.
  static Future<TizenPlatform> load(Logger logger, {required HttpClient http}) async {
    final relay = LoopbackRelay();
    final watch = PlayerWatch(
      log: logger.debug,
      relay: relay,
      countEvents: () => VideoPlayerTizen.eventCount,
      describeHeld: _describeHeld,
      isThorough: devBridgeUrl.isNotEmpty,
    );
    PlayerLine.onCall = (name, time) => unawaited(watch.follow(name, time));
    VideoPlayerTizen.onClosing = (steps) => unawaited(watch.followClosing(steps));
    final facts = await _device.describe();
    final directory = facts['dataDirectory'] as String?;
    if (directory == null) {
      throw StateError('The TV did not name a data directory: $facts');
    }

    final onlooker = devBridgeUrl.isEmpty ? null : watch.onlooker = await _lookOn(logger, directory);
    final store = await FileStore.open(Directory(directory));
    final software = facts['software'] as String? ?? '';
    final model = facts['model'] as String? ?? '';
    TvDecoders? decoders;
    try {
      decoders = await _device.askDecoders(
        video: videoQuestions,
        sound: soundQuestions,
        store: store,
        software: software,
      );
    } on Exception catch (error, stack) {
      logger.error('The TV was not asked what it decodes', error, stack);
    }
    return TizenPlatform._(
      deviceName: 'Samsung TV $model'.trim(),
      software: software,
      store: store,
      relay: relay,
      capabilities: tizenCapabilities(TvFacts.of(facts, decoders: decoders)),
      otherApps: TvApps(logger),
      directory: directory,
      http: http,
      onlooker: onlooker,
    );
  }

  static String _describeHeld() {
    final cache = PaintingBinding.instance.imageCache;
    return [
      'pictures ${cache.currentSizeBytes ~/ 1000} kB (${cache.liveImageCount} shown, ${cache.pendingImageCount} to come)',
      for (final MapEntry(key: what, value: bytes) in heldForVideo.entries) '$what ${bytes ~/ 1000} kB',
    ].join(', ');
  }

  /// For builds for development.
  static Future<Onlooker> _lookOn(Logger logger, String directory) async {
    final onlooker = await Onlooker.begin(
      note: File('$directory/last_time'),
      bridge: Uri.parse(devBridgeUrl),
      onLeftOpen: (last) =>
          logger.debug('The app did not end in the ordinary way last time. What was noted last:\n  $last'),
    );
    VideoPlayerTizen.onStep = onlooker.lines;
    AppLifecycleListener(onHide: onlooker.leave, onShow: onlooker.comeBack);
    MemorySigns((line) {
      logger.debug(line);
      onlooker.lines.send(line);
    });
    return onlooker;
  }

  final Onlooker? _onlooker;
  final String _directory;
  final HttpClient _http;

  @override
  final String deviceName;

  @override
  final String software;

  @override
  final KeyValueStore store;

  @override
  SharedNote? get sharedNote => null;

  @override
  final DeviceClock clock = LinuxClock();

  @override
  final TizenVideoPlayer player = TizenVideoPlayer();

  @override
  final PlaylistRelay relay;

  @override
  DeviceUse get use => DeviceUse.shared;

  /// The TV takes the player away from hidden apps.
  @override
  WhileHidden get whileHidden => WhileHidden.nothing;

  @override
  Observable<bool>? get hasWindow => null;

  @override
  SleepWatch? get sleep => null;

  @override
  bool get isNear => false;

  @override
  bool get isPointedAt => false;

  @override
  bool get hasTextInput => false;

  @override
  SystemKeyboard? get keyboard => null;

  @override
  bool get hasKeysOfComposing => false;

  @override
  bool get hasVolume => false;

  @override
  bool get needsScreensaver => true;

  /// From a mouse, or a remote that points, a TV gets clicks and the wheel. It always worked like that here.
  @override
  final Observable<AtHand> atHand = Observable(const (touch: false, pointer: false, keyboard: false));

  @override
  final Observable<WindowRegions?> windowRegions = Observable(null);

  @override
  RemoteSurface? get remoteSurface => null;

  @override
  FullScreen? get fullScreen => null;

  @override
  ScreenCare? get screenCare => null;

  @override
  SmallWindow? get smallWindow => null;

  @override
  AppMenus? get menus => null;

  /// A TV shows what the package came with, and the app shows its icon nowhere itself.
  @override
  IconChoice? get iconChoice => null;

  /// Posters take little, and a TV has little to spare.
  @override
  int get pictureMemory => 80 << 20;

  @override
  final PlaybackCapabilities capabilities;

  @override
  PictureStore openPictures(
    DateTime Function() now, {
    required KnownAddresses? Function(String serverId) addressesOf,
  }) => DiskPictures(Directory('$_directory/pictures'), http: _http, now: now, addressesOf: addressesOf);

  @override
  late final SpareFiles spare = DiskFiles(Directory('$_directory/names'));

  @override
  ServerDiscovery get discovery => const LanDiscovery();

  @override
  CastSearch get castSearch =>
      LanCastSearch(findOwn: devBridgeUrl.isEmpty ? LanCastSearch.findOwnAddresses : LanCastSearch.findLoopback);

  @override
  GoogleCast? get googleCast => null;

  @override
  CodeReader? get codeReader => null;

  /// Samsung says nowhere that an app may do that on a TV.
  @override
  VoiceInput? get voiceInput => null;

  @override
  PictureChooser? get pictureChooser => null;

  @override
  final AppLinks links = TizenLinks();

  @override
  Sibling? get sibling => null;

  @override
  BrowserPage? get page => null;

  @override
  StartPage? get startPage => null;

  @override
  Network? get network => null;

  @override
  final OtherApps otherApps;

  @override
  MediaControls? get mediaControls => null;

  @override
  Observable<bool>? get hasSoundOutput => null;

  @override
  Widget buildVideo(BuildContext context) => VideoHole(picture: player.pictureSize, shape: player.shape);

  /// The TV's player sees to that.
  @override
  Future<void> keepScreenOn({required bool isOn}) async {}

  @override
  SystemPlayer? get systemPlayer => null;

  @override
  MediaTreeHost? get mediaTree => null;

  @override
  TitleKeeping? get titles => null;

  @override
  Car? get car => null;

  @override
  bool get screensaverHidesApp => false;

  @override
  bool? get isComingBack => null;

  /// Samsung wants TV apps to, and Back is easily pressed once too often.
  @override
  BackAtStart get backAtStart => BackAtStart.asks;

  @override
  Observable<bool>? get wayOut => null;

  @override
  Future<void> exit() async {
    await _onlooker?.leave();
    await SystemNavigator.pop();
  }

  /// Only a computer puts this app on a TV.
  @override
  Future<VersionWay?> findVersionWay() async => const VersionTold();
}
