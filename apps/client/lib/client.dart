import 'dart:async';
import 'dart:io';

import 'package:cast/io.dart';
import 'package:core/core.dart';
import 'package:core/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/io.dart';

import 'constants.dart';
import 'dev/dev_bridge.dart';
import 'dev/night_notes.dart';
import 'dev/timing.dart';
import 'i18n.dart';
import 'launch.dart';
import 'logger.dart';
import 'platform/platform.dart';
import 'platform/shared/github_releases.dart';
import 'platform/shared/http_file_reader.dart';
import 'platform/shared/lan_letter_boxes.dart';
import 'platform/shared/system_ways.dart';
import 'scope.dart';

/// Finds out what this device is. The pictures are fetched through [http].
typedef PlatformLoader = Future<ClientPlatform> Function(Logger logger, {required HttpClient http});

/// The app, on the platform of whoever calls this. [licences] are those of what only that one ships, by their name with
/// their file. In a browser it begins in `main_web.dart`.
void runClient(PlatformLoader loadPlatform, {required DeviceKind on, Map<String, String> licences = const {}}) {
  final opening = devBridgeUrl.isEmpty ? null : beginRun();
  launch(
    (logger) => _load(logger, loadPlatform),
    on: on,
    licences: licences,
    onBegin: opening == null ? null : (logger) => DevBridge(Uri.parse(devBridgeUrl), logger).start(opening),
  );
}

/// Only does this [work], for a device that starts the app just for that, with nobody in front of it.
void runUnseen(PlatformLoader loadPlatform, {required DeviceKind on, required void Function(Services services) work}) {
  thisDevice = on;
  final logger = ClientLogger();
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    work(await _load(logger, loadPlatform));
  }, (error, stack) => logger.error('Unhandled error', error, stack));
}

Future<Services> _load(ClientLogger logger, PlatformLoader loadPlatform) async {
  // One for answers and pictures, so that pictures come over the lines that answers have opened.
  final http = HttpClient();
  final platform = await loadPlatform(logger, http: http);
  if (devBridgeUrl.isNotEmpty) {
    await NightNotes.begin(platform, logger);
  }
  return openServices(
    platform,
    logger,
    Surroundings(
      openTransport: ({required onDate}) {
        final server = IoTransport(client: http, onDate: onDate);
        return devBridgeUrl.isEmpty ? server : TimedTransport(server);
      },
      requestsTransport: IoTransport(),
      socketConnector: const IoSocketConnector(),
      files: HttpFileReader(),
      letterBoxes: const LanLetterBoxes(),
      background: const IsolateBackground(),
      inflater: const ZLibInflater(),
      // Asked first, or else the compiler keeps all of it in a copy for shops as well.
      releases: !isForShops && kReleaseMode && devBridgeUrl.isEmpty ? GithubReleases() : null,
      castReach: platform.castSearch == null
          ? null
          : (
              ways: const SystemWays(),
              open: (device) => openCastLine(InternetAddress(device.address), port: device.port),
              openFCast: (device) => openFCastLine(
                InternetAddress(device.address),
                port: device.port,
                fingerprint: device.fcast!.fingerprint,
                advertisedVersion: device.fcast!.version,
              ),
              google: platform.googleCast,
            ),
    ),
  );
}
