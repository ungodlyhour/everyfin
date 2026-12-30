import 'dart:async';
import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../constants.dart';
import '../../input/gamepad.dart';
import '../../theme.dart';
import '../platform.dart';
import '../shared/apple_clock.dart';
import '../shared/computer_platform.dart';
import '../shared/host_voice_input.dart';
import '../shared/input_methods.dart';
import '../shared/lan_discovery.dart';
import '../shared/missing_player.dart';
import '../shared/mpv/mpv.dart';
import '../shared/mpv/mpv_capabilities.dart';
import '../shared/mpv/mpv_player.dart';
import '../shared/mpv/player_licences.dart';
import '../shared/system_cast_search.dart';
import '../shared/video_hole.dart';
import '../shared/window_icon.dart';
import 'mac_computer.dart';
import 'mac_installer.dart';
import 'mac_menus.dart';
import 'mpv_library.dart';
import 'video_layer.dart';

class MacPlatform extends ComputerPlatform implements WithRestart, WithTitleBar {
  MacPlatform._({
    required this.deviceName,
    required MacComputer computer,
    required super.iconChoice,
    required super.files,
    required super.http,
    required Mpv? mpv,
    required VideoLayer video,
    required Logger logger,
  }) : _mac = computer,
       _installer = isForShops || !kReleaseMode || devBridgeUrl.isNotEmpty
           ? null
           : MacInstaller(File(Platform.resolvedExecutable).parent.parent.parent, files.store),
       _video = video,
       _abilities = mpv?.abilities ?? ComputerPlatform.withoutPlayer,
       _player = mpv == null ? null : MpvPlayer(mpv, screen: video, logger: logger),
       super(computer: computer) {
    if (_player case final MpvPlayer player) {
      video.follow(player);
    }
  }

  /// [http] fetches the pictures.
  static Future<MacPlatform> load(
    Logger logger, {
    required HttpClient http,
    Future<Mpv?> Function(Logger logger) openMpv = openMpv,
  }) async {
    final opening = openMpv(logger);
    final program = File(Platform.resolvedExecutable).parent.parent.path;
    LicenseRegistry.addLicense(() => readPlayerLicences(Directory('$program/Resources/licences')));
    final computer = MacComputer(logger);
    InputMethods().follow();
    final (deviceName, files) = await (computer.findName(), computer.openFolders()).wait;
    final mpv = await opening;
    return MacPlatform._(
      deviceName: deviceName,
      computer: computer,
      iconChoice: WindowIcon(files.store, logger, reach: IconReach.whileOpen),
      files: files,
      http: http,
      mpv: mpv,
      video: await VideoLayer.open(),
      logger: logger,
    );
  }

  @override
  Stream<PadReading> get gamepads => const EventChannel('client/gamepads').receiveBroadcastStream().map(macReading);

  final MacComputer _mac;
  final MacInstaller? _installer;
  final VideoLayer _video;
  final MpvAbilities _abilities;
  final MpvPlayer? _player;

  @override
  final String deviceName;

  @override
  final DeviceClock clock = AppleClock();

  @override
  Future<VersionWay?> findVersionWay() async {
    final installer = _installer;
    if (installer == null) return null;
    final prefix = Platform.environment['HOMEBREW_PREFIX'] ?? '/opt/homebrew';
    return await isInCaskroom(installer.bundle, prefix) ? null : installer.findWay();
  }

  @override
  Future<void> opened() async => _installer?.opened();

  /// Homebrew leaves a link to the app it installed, even with a custom applications folder.
  @visibleForTesting
  static Future<bool> isInCaskroom(Directory bundle, String prefix) async {
    final link = Link('$prefix/Caskroom/everyfin/$appVersion/Everyfin.app');
    try {
      return await link.exists() && await FileSystemEntity.identical(await link.resolveSymbolicLinks(), bundle.path);
    } on FileSystemException {
      return false;
    }
  }

  @override
  VideoPlayer get player => _player ?? const MissingPlayer();

  @override
  Observable<bool> get hasWindow => _mac.hasWindow;

  @override
  WhileHidden get whileHidden => hasWindow.value ? super.whileHidden : WhileHidden.music;

  @override
  final AppMenus menus = MacMenus();

  @override
  void pressTitleBar() => unawaited(_mac.pressTitleBar());

  @override
  PlaybackCapabilities get capabilities => mpvCapabilities(_abilities, hdr: _video.hdr);

  /// Each build is another app to a Mac, which would ask every time whether this one may look around at home.
  static const _onlyHere = devBridgeUrl != '' || String.fromEnvironment('TRY_SIGNING') == 'yes';

  @override
  ServerDiscovery get discovery => !_onlyHere ? super.discovery : const NoDiscovery();

  /// The system looks, as on an iPhone, and says so when the owner of the Mac does not want that.
  @override
  late final CastSearch castSearch = SystemCastSearch(isHereOnly: _onlyHere, openSettings: _mac.openSettings);

  @override
  GoogleCast? get googleCast => null;

  @override
  final VoiceInput voiceInput = HostVoiceInput();

  @override
  Widget buildVideo(BuildContext context) => switch (_player) {
    MpvPlayer(:final pictureSize, :final shape) => VideoHole(
      picture: pictureSize,
      shape: shape,
      onFrame: _video.moveTo,
    ),
    null => const ColoredBox(color: Palette.background, child: SizedBox.expand()),
  };
}

/// Gamepads.swift sends only the number when a controller goes away.
PadReading macReading(Object? event) {
  if (event is int) {
    return PadReading.gone(event);
  }
  final values = event! as List<Object?>;
  return PadReading(
    values[0]! as int,
    (values[1]! as List<Object?>).cast<String>().map(PadButton.values.byName).toSet(),
    x: values[2]! as double,
    y: values[3]! as double,
    leftTrigger: values[4]! as double,
    rightTrigger: values[5]! as double,
    isInitial: values[6]! as bool,
  );
}
