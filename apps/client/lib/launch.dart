import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'components/broken_view.dart';
import 'constants.dart';
import 'dev/timing.dart';
import 'i18n.dart';
import 'licences.dart';
import 'logger.dart';
import 'platform/platform.dart';
import 'scope.dart';
import 'start.dart';
import 'transport.dart';

/// Shows the app with what [load] finds out about this device, or of this browser. [onBegin] comes before that. [licences] are
/// those of what only one platform ships, by their name with their file.
void launch(
  Future<Services> Function(ClientLogger logger) load, {
  required DeviceKind on,
  bool isInBrowser = false,
  Map<String, String> licences = const {},
  void Function(ClientLogger logger)? onBegin,
}) {
  thisDevice = on;
  isPage = isInBrowser;
  final logger = ClientLogger();
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (details) => logger.error('Interface error', details.exceptionAsString(), details.stack);
    ErrorWidget.builder = (_) => const BrokenView();
    LicenseRegistry.addLicense(() => readOwnLicences(licences));
    SchedulerBinding.instance.addTimingsCallback(logger.noteFrames);
    onBegin?.call(logger);
    unawaited(startApp(() => load(logger), logger: logger));
  }, (error, stack) => logger.error('Unhandled error', error, stack));
}

/// What [platform] cannot say itself, because it is the same on all of its kind: how to get to servers, and where work is done.
class Surroundings {
  const Surroundings({
    required this.openTransport,
    required this.socketConnector,
    required this.files,
    required this.background,
    required this.inflater,
    this.requestsTransport,
    this.releases,
    this.castReach,
    this.letterBoxes,
  });

  /// [onDate] gets what time it is on a server.
  final ApiTransport Function({required void Function(DateTime date) onDate}) openTransport;
  final ApiSocketConnector socketConnector;
  final FileReader files;
  final Background background;
  final Inflater inflater;
  final ApiTransport? requestsTransport;
  final ReleasePage? releases;
  final CastReach? castReach;
  final LetterBoxes? letterBoxes;
}

/// Puts together what the app needs, with the texts for whoever was here last.
Future<Services> openServices(ClientPlatform platform, ClientLogger logger, Surroundings around) async {
  mark(Moment.platform);
  PaintingBinding.instance.imageCache.maximumSizeBytes = platform.pictureMemory;
  final services = _newServices(platform, logger, around);
  await loadStrings(services.readingOf(services.accounts.active.value));
  return services;
}

Services _newServices(ClientPlatform platform, ClientLogger logger, Surroundings around) {
  final identity = ClientIdentity(
    client: appTitle,
    version: appVersion,
    device: platform.deviceName,
    deviceId: _readDeviceId(platform),
  );
  late final Services services;
  final transport = around.openTransport(onDate: (date) => services.clock.learn(date));
  return services = Services(
    platform: platform,
    logger: logger,
    journal: logger.journal,
    transport: transport,
    requestsTransport: around.requestsTransport,
    socketConnector: around.socketConnector,
    files: around.files,
    background: around.background,
    inflater: around.inflater,
    releases: around.releases,
    castReach: around.castReach,
    letterBoxes: around.letterBoxes,
    createClient: (route, {token}) => JellyfinClient(
      route: route,
      identity: identity,
      token: token,
      transport: token == null
          ? transport
          : SignedInTransport(transport, onRefused: () => unawaited(services.checkSignIn(token))),
    ),
  );
}

/// The server ties a sign-in to this ID, so it has to stay the same.
String _readDeviceId(ClientPlatform platform) {
  const key = 'device_id';
  final stored = platform.store.read(key);
  if (stored != null) {
    return stored;
  }

  final random = Random.secure();
  final created = [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  unawaited(platform.store.write(key, created));
  return created;
}
