import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:client/platform/web/web_player.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

import 'far_videos.dart';
import 'player_promises.dart';
import 'video_source.dart';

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
  final kind = asked['kind'] ?? 'mp4';

  Future<PlayerSession> open(VideoSource server, String name) async {
    const picture = (aspectRatio: null, frameRate: null, bitrate: null, mayScreenFollow: false);
    final session = await sut.open(server.find(name), picture: picture);
    addTearDown(session.close);
    return session;
  }

  // Comes first, because the script stays once it is there.
  test('A film in pieces that is left before there is a script for them takes nothing from the next film', () async {
    final (others, server) = (await FarVideos.serve(), await FarVideos.serve());
    addTearDown(() => [others.close(), server.close()].wait);
    final left = await open(others, 'far.m3u8');
    final failing = expectLater(left.prepare(), throwsA(isA<PlayerException>()));

    final next = await open(server, 'film.$kind');
    expect(web.window.has('Hls'), isFalse);
    await failing;
    await next.prepare();
    while (!web.window.has('Hls')) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await next.play();
    await Future<void>.delayed(const Duration(seconds: 1));

    expect(await next.getPosition(), greaterThan(const Duration(milliseconds: 300)));
    expect(await others.countAsked(), 0);
  });

  describePlayer(
    () async => sut,
    serve: FarVideos.serve,
    kind: kind,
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
    final session = await open(server, 'far.m3u8');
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
      final session = await open(server, 'late.m3u8');

      await session.prepare().timeout(const Duration(seconds: 5));
      await session.play();
      final begin = await session.getPosition();
      await session.seek(const Duration(seconds: 4));
      await session.seek(Duration.zero).timeout(const Duration(seconds: 5));

      expect(begin.inMilliseconds, lessThan(2000));
      expect((await session.getPosition()).inMilliseconds, lessThan(2000));
    },
  );

  test('A film in pieces that is paused says so when none come from where somebody goes', () async {
    final server = await FarVideos.serve();
    addTearDown(server.close);
    final session = await open(server, 'far.m3u8');
    await session.prepare();
    final news = session.events.first;
    server.isEmpty = true;
    await server.countAsked();

    // It never has that much waiting.
    await expectLater(session.seek(const Duration(seconds: 40)), throwsA(isA<PlayerException>()));

    expect(await news.timeout(const Duration(seconds: 1)), isA<PlayerFailed>());
  });

  /// Longer than a film that plays may stand still.
  const longBreak = Duration(seconds: 13);

  test('A film that may not play before a press waits for that, however long it takes', () async {
    final server = await FarVideos.serve();
    addTearDown(server.close);
    final session = await open(server, 'film.$kind');
    await session.prepare();
    final news = <PlayerEvent>[];
    session.events.listen(news.add);
    final refusal = web.DOMException('', 'NotAllowedError');
    JSPromise refuse() => JSPromise(((JSFunction _, JSFunction fail) => fail.callAsFunction(null, refusal)).toJS);
    sut.video['play'] = refuse.toJS;

    await session.play();
    await Future<void>.delayed(longBreak);
    sut.video.delete('play'.toJS);
    expect(news, [isA<PlayerInterrupted>().having((event) => event.needsPress, 'needsPress', isTrue)]);

    await session.play();
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(await session.getPosition(), greaterThan(const Duration(milliseconds: 300)));
  });

  test(
    'A film that somebody pauses by a button of the browser waits, and is looked after again once it goes on',
    () async {
      final server = await FarVideos.serve();
      addTearDown(server.close);
      final session = await open(server, '${VideoSource.stalled}.$kind');
      await session.prepare(start: const Duration(seconds: 7));
      final news = <PlayerEvent>[];
      session.events.listen(news.add);
      await session.play();
      await sut.video.play().toDart;

      sut.video.pause();
      await Future<void>.delayed(longBreak);
      expect(news, [isA<PlayerInterrupted>()]);

      // Nothing comes from its middle on.
      await sut.video.play().toDart;
      await Future<void>.delayed(longBreak + const Duration(seconds: 5));
      expect(news, [isA<PlayerInterrupted>(), isA<PlayerFailed>()]);
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
