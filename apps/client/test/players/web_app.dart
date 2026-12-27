import 'dart:async';
import 'dart:js_interop_unsafe';

import 'package:client/platform/web/web_player.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'far_videos.dart';
import 'player_promises.dart';

/// Tries the player that a browser has, as a page of its own that `tool/test_web_player.sh` makes and opens. What happens is
/// told to where the page comes from.
void main() =>
    runZoned<void>(_try, zoneSpecification: ZoneSpecification(print: (_, _, _, line) => FarVideos.say(line)));

Future<void> _try() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sut = WebPlayer();
  runApp(Builder(builder: sut.buildVideo));

  final asked = Uri.base.queryParameters;
  // Some browsers cannot be told that a page may play before that.
  if (asked.containsKey('press')) {
    await web.EventStreamProviders.clickEvent.forTarget(web.window).first;
  }
  // The others know no such thing.
  final isSafari = web.window.has('AudioTrackList');
  final isFirefox = web.window.has('mozInnerScreenX');
  describePlayer(
    () async => sut,
    serve: FarVideos.serve,
    kind: asked['kind'] ?? 'mp4',
    knowsSdr: !isFirefox,
    knowsHdr: !isFirefox,
    countsOwn: false,
    // Not in the pieces that these lists have.
    decodesEac3: false,
    picksSound: isSafari,
    knowsSound: false,
    opensPieceLists: true,
    reconnects: !isSafari,
    isGapless: true,
    keepsPlayed: true,
  );
}
