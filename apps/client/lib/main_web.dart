import 'dart:async';
import 'dart:ui_web' as page;

import 'package:core/web.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/web.dart';

import 'launch.dart';
import 'platform/web/browser_window.dart';
import 'platform/web/fetch.dart';
import 'platform/web/web_platform.dart';

void main() {
  // The history of the tab is kept in `BrowserTrail`. Flutter's own way back works for one page only.
  page.urlStrategy = null;
  launch(
    (logger) async {
      try {
        return await openServices(
          await WebPlatform.load(logger),
          logger,
          Surroundings(
            openTransport: ({required onDate}) => WebTransport(onDate: onDate),
            socketConnector: const WebSocketConnector(),
            files: const BrowserFileReader(),
            background: const PageBackground(),
            inflater: const WebInflater(),
          ),
        );
      } finally {
        unawaited(_uncover());
      }
    },
    on: findDeviceKind(),
    isInBrowser: true,
    licences: WebPlatform.licences,
  );
}

/// Takes the start of the page away, which is there before any of this is, see web/index.html.
Future<void> _uncover() async {
  // The app comes with the next picture, and is on the screen for certain when there are two more.
  for (var picture = 0; picture < 3; picture++) {
    await WidgetsBinding.instance.endOfFrame;
  }
  endStart();
}
