import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:client/platform/web/browser_relay.dart';
import 'package:client/platform/web/browser_small_window.dart';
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
  final relay = BrowserRelay();
  final sut = WebPlayer(relay);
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

  group('A video that is still being made', () {
    Future<(VideoSource, PlayerSession)> grow() async {
      final server = await FarVideos.serve();
      addTearDown(server.close);
      final session = await sut.open(server.find(VideoSource.grown), isGrowing: true);
      addTearDown(session.close);
      await session.prepare();
      await session.play();
      return (server, session);
    }

    test('is read once, and then only what is new', () async {
      final (server, session) = await grow();
      final ending = session.events.first;
      final making = Timer.periodic(const Duration(milliseconds: 900), (_) => server.pieces++);
      addTearDown(making.cancel);

      expect(await ending.timeout(const Duration(seconds: 25)), isA<PlayerEnded>());

      expect(await server.countAsked(VideoSource.grown), 1);
      expect(await server.countAsked(VideoSource.grownFile), greaterThan(5));
      await session.seek(const Duration(seconds: 1));
      expect((await session.getPosition()).inMilliseconds, inInclusiveRange(900, 1500));
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('says that nothing comes once it has stood still for a while without a way to the server', () async {
      final (server, session) = await grow();
      final news = <PlayerEvent>[];
      session.events.listen(news.add);

      await server.close();
      await Future<void>.delayed(const Duration(seconds: 7));
      expect(news, isEmpty);

      await Future<void>.delayed(const Duration(seconds: 10));
      expect(news, [isA<PlayerFailed>()]);
    });

    test('says that it is gone when the server no longer has it', () async {
      final (server, session) = await grow();
      final news = session.events.first;

      server.isEmpty = true;

      expect(await news.timeout(const Duration(seconds: 10)), isA<PlayerFailed>());
    });
  });

  group('What a page reads for the player', () {
    late VideoSource server;
    setUp(() async => server = await FarVideos.serve());
    tearDown(() => server.close());

    test('is all of a text, the rest of one, and how large something is', () async {
      final whole = await relay.read(server.find(VideoSource.grownFile));

      expect(whole, startsWith('#EXTM3U'));
      expect(await relay.readFrom(server.find(VideoSource.grownFile), 8), whole.substring(8));
      expect(await relay.readFrom(server.find(VideoSource.grown), 8), isNull);
      expect(await relay.getSize(server.find('film.$kind')), greaterThan(10000));
    });

    test('is nothing where the server has nothing, or where there is none', () async {
      final missing = server.find('missing.ts');
      await expectLater(relay.read(missing), throwsA(isA<StreamRefused>()));
      expect(await relay.readFrom(missing, 0), isNull);
      expect(await relay.getSize(missing), isNull);

      await server.close();
      final gone = throwsA(isA<PlayerException>().having((error) => error is StreamRefused, 'is refused', isFalse));
      await expectLater(relay.read(missing), gone);
      await expectLater(relay.readFrom(missing, 0), gone);
    });

    test('is a list of ours with pieces that are here already, which play without the server', () async {
      final list = WholeList(await relay.read(server.find('far.m3u8')), of: server.find('far.m3u8'));
      final ahead = [for (final piece in list.pieces.take(3)) await relay.fetch(piece.uri)];
      await [for (final piece in ahead) piece.whole].wait;
      expect(ahead.first.received, greaterThan(1000));
      final before = await server.countAsked('far0.mp4');

      final session = await sut.open(
        await relay.offer(
          () async =>
              list.write(instead: {for (final (index, piece) in ahead.indexed) list.pieces[index].uri: piece.address}),
        ),
      );
      addTearDown(session.close);
      await session.prepare();
      await session.play();
      while (await session.getPosition() < const Duration(seconds: 1)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(await server.countAsked('far0.mp4'), before);
      for (final piece in ahead) {
        piece.drop();
      }
      expect(ahead.first.address, list.pieces.first.uri);
    });

    test('is a piece that breaks off', () async {
      final piece = await relay.fetch(server.find('missing.ts'));

      await expectLater(piece.whole, throwsA(isA<PlayerException>()));
      expect(piece.address, server.find('missing.ts'));
    });
  });

  test('Only a pause for the new film stops it', () async {
    final server = await FarVideos.serve();
    addTearDown(server.close);
    final last = await open(server, 'film.$kind');
    await last.prepare();
    await last.play();
    final previous = sut.video;
    unawaited(last.close());

    final next = await open(server, 'short.$kind');
    await next.prepare();
    await next.play();

    previous.pause();
    expect(sut.video.paused, isFalse);

    final news = next.events.first;
    sut.video.pause();
    expect(await news, isA<PlayerInterrupted>());
  });

  if (BrowserSmallWindow.find(sut) case final window?) {
    test('The small window can close for the last film and open for the next', () async {
      final server = await FarVideos.serve();
      addTearDown(server.close);
      await open(server, 'film.$kind');
      final previous = sut.video;
      await window.offer(const Size(320, 180));
      addTearDown(() => window.offer(null));
      window.isOn.value = true;

      await open(server, 'short.$kind');
      previous.dispatchEvent(web.Event('leavepictureinpicture'));

      expect(window.isOn.value, isFalse);
      expect((sut.video['autoPictureInPicture'] as JSBoolean).toDart, isTrue);
    });
  }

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
