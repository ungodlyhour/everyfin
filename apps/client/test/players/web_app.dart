import 'dart:async';
import 'dart:js_interop_unsafe';

import 'package:client/platform/web/web_player.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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

  test('A film in pieces goes back over more than it has kept', () async {
    final server = await FarVideos.serve();
    addTearDown(server.close);
    final session = await sut.open(
      server.find('far.m3u8'),
      picture: (aspectRatio: null, frameRate: null, bitrate: null, mayScreenFollow: false),
    );
    addTearDown(session.close);
    await session.prepare();

    // The browser has a piece only up to where both its picture and its sound go, which is not quite its end.
    for (final beforeEnd in [120, 80, 40, 0]) {
      final place = Duration(milliseconds: 20 * 2080 - beforeEnd);
      await session.seek(const Duration(seconds: 100));
      await session.seek(place);

      expect(((await session.getPosition()) - place).inMilliseconds, inInclusiveRange(-10, 150));
    }
  });

  test(
    'A film in pieces whose picture begins after its sound starts at once, also when somebody goes back there',
    () async {
      final server = await FarVideos.serve();
      addTearDown(server.close);
      final session = await sut.open(
        server.find('late.m3u8'),
        picture: (aspectRatio: null, frameRate: null, bitrate: null, mayScreenFollow: false),
      );
      addTearDown(session.close);

      await session.prepare().timeout(const Duration(seconds: 5));
      await session.play();
      final begin = await session.getPosition();
      await session.seek(const Duration(seconds: 4));
      await session.seek(Duration.zero).timeout(const Duration(seconds: 5));

      expect(begin.inMilliseconds, lessThan(2000));
      expect((await session.getPosition()).inMilliseconds, lessThan(2000));
    },
  );
}
