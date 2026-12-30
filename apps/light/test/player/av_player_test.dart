import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:light/src/player/av_play.dart';
import 'package:light/src/player/av_player.dart';
import 'package:test/test.dart';

import '../../../../packages/core/test/fakes.dart' show HeldTimers;
import '../../../../packages/core/test/growing_session_test.dart' show FakeRelay;
import 'fake_av_play.dart';

final file = Uri.parse('https://test.invalid/film.mp4?tag=abc');
final list = file.resolve('live.m3u8?channel=1');
const minute = Duration(minutes: 1);
const picture = (aspectRatio: 16 / 9, frameRate: null, bitrate: null, mayScreenFollow: false);
final fails = throwsA(isA<PlayerException>());

void main() {
  late FakeAvPlay tv;
  late AvPlayer player;
  late HeldTimers time;
  setUp(() {
    player = AvPlayer(tv = FakeAvPlay());
    time = HeldTimers();
  });
  tearDown(() {
    player.rest();
    expect(tv.invalid, isEmpty);
    expect(tv.state, State.none);
    expect(tv.calls.where((c) => c == 'close'), hasLength(tv.urls.length));
    expect(tv.calls.where((c) => c == 'stop'), hasLength(tv.urls.length));
  });

  Future<AvSession> playing({Uri? uri}) async {
    final session = await player.open(uri ?? file);
    await session.prepare();
    await session.play();
    return session;
  }

  test('Only absolute files or server addresses reach the TV', () async {
    await expectLater(AvPlayer(null).open(file), throwsA(isA<PlayerMissing>()));
    for (final uri in ['relative', 'blob:piece', 'data:text/plain,wrong', 'http:relative']) {
      await expectLater(player.open(Uri.parse(uri)), fails);
    }
    expect(tv.urls, isEmpty);
    tv.refuseOpen = true;
    await expectLater(player.open(file), fails);
    expect(tv.state, State.none);
    tv.refuseOpen = false;
    await playing(uri: Uri.parse('file:///motion.mp4'));
    expect(tv.urls, ['$file', 'file:///motion.mp4']);
  });

  test('A film resumes once, shows its length, buffers, pauses and ends once', () async {
    final film = await player.open(file);
    await expectLater(film.play(), fails);
    await film.prepare(start: minute);
    await film.prepare();
    await film.seek(minute);
    expect(tv.seeks, [60000]);
    expect(film.duration, minute * 3);
    await film.pause();
    await film.play();
    await film.play();
    tv.listener!.buffering(true);
    expect(film.isBuffering, isTrue);
    expect((await film.getArrival()).buffered, Duration.zero);
    tv.listener!.buffering(false);
    expect((await film.getArrival()).buffered, isNull);
    tv.move(61000);
    await film.pause();
    await film.pause();
    tv.listener!.time(65000);
    expect(await film.getPosition(), const Duration(seconds: 61));
    await film.play();
    expect(tv.calls.where((s) => s == 'play' || s == 'pause'), ['play', 'pause', 'play']);
    final ended = expectLater(film.events, emitsInOrder([isA<PlayerEnded>(), emitsDone]));
    tv.listener!
      ..completed()
      ..completed()
      ..error('late');
    await ended;
    expect(tv.state, State.none);
    await film.close();
  });

  test('A second jump, pause and new frame wait for the first jump', () async {
    final film = await playing();
    tv.hold = true;
    final one = film.seek(minute);
    final two = film.seek(minute * 2);
    final pause = film.pause();
    await pumpEventQueue();
    expect(tv.seeks, [60000]);
    const area = (x: 100, y: 0, width: 500, height: 500);
    player.setFrame(area);
    tv.listener!
      ..resized()
      ..time(500);
    expect(await film.getPosition(), Duration.zero);
    expect(await film.listSubtitles(), isEmpty);
    expect(tv.rectangles, [fullScreen]);
    tv.pending!.done();
    await one;
    await pumpEventQueue();
    expect(tv.seeks, [60000, 120000]);
    expect(tv.rectangles, [fullScreen, area]);
    tv.pending!.done();
    await Future.wait([two, pause]);
    expect(tv.state, State.paused);
    expect(await film.getPosition(), minute * 2);
  });

  test('A missed or refused jump leaves the player usable, within the requested latitude it succeeds', () async {
    final film = await playing();
    tv.landing = 59000;
    await expectLater(film.seek(minute), fails);
    await film.seek(minute, early: const Duration(seconds: 1));
    tv.landing = 61000;
    await film.seek(minute, late: const Duration(seconds: 1));
    await expectLater(film.seek(minute * 4), fails);
    await expectLater(film.seek(-minute), fails);
    tv.hold = true;
    final refused = expectLater(film.seek(minute), fails);
    await pumpEventQueue();
    tv.pending!.fail('PLAYER_ERROR_SEEK_FAILED');
    await refused;
    await film.pause();
    expect(tv.state, State.paused);
  });

  test('Leaving during preparation fails every waiting call and the old film cannot touch the new one', () async {
    final old = await player.open(file);
    tv.hold = true;
    final pending = [expectLater(old.prepare(), fails), expectLater(old.play(), fails)];
    await pumpEventQueue();
    final late = tv.pending!;
    final previous = tv.listener!;
    tv.hold = false;
    final current = await playing(uri: list);
    await Future.wait(pending);
    late.done();
    late.fail('late');
    previous
      ..completed()
      ..time(12000)
      ..error('late')
      ..buffering(true)
      ..resized();
    await old.close();
    expect(tv.state, State.playing);
    expect(current.isBuffering, isFalse);
    expect(await current.getPosition(), Duration.zero);
    expect(tv.urls, ['$file', '$list']);
    expect(tv.calls.where((s) => ['open', 'stop', 'close'].contains(s)), ['open', 'stop', 'close', 'open']);
  });

  test('Closing an unanswered jump frees the next channel, even when stop itself throws', () async {
    final film = await playing(uri: list);
    tv
      ..hold = true
      ..refuseStop = true;
    final pending = [expectLater(film.seek(minute), fails), expectLater(film.pause(), fails)];
    await pumpEventQueue();
    final late = tv.pending!;
    await film.close();
    await Future.wait(pending);
    tv.hold = false;
    await playing(uri: list.replace(query: 'channel=2'));
    late.done();
    expect(tv.state, State.playing);
    await expectLater(film.getPosition(), fails);
    await expectLater(film.selectAudio((_) => 0), fails);
    expect(await film.getPlayedSound(), isNull);
    expect(await film.getPictureWork(), isNull);
    expect(await film.getShownRange(), isNull);
    expect((await film.getArrival()).buffered, isNull);
    expect(await film.listSubtitles(), isEmpty);
  });

  test('A format refused before play fails preparation and releases the decoder', () async {
    final film = await player.open(file);
    tv.hold = true;
    final denied = expectLater(
      film.prepare(),
      throwsA(isA<PlayerException>().having((e) => e.isRefusal, 'refused', isTrue)),
    );
    await pumpEventQueue();
    tv.pending!.fail('PLAYER_ERROR_NOT_SUPPORTED_FILE');
    await denied;
    expect(tv.state, State.none);
  });

  test('A lost connection fails once, with its name, even in the middle of a jump', () async {
    final film = await playing();
    tv.hold = true;
    final denied = expectLater(film.seek(minute), fails);
    await pumpEventQueue();
    final result = film.events.toList();
    tv.listener!
      ..error('PLAYER_ERROR_CONNECTION_FAILED')
      ..error('again');
    await denied;
    final event = (await result).single as PlayerFailed;
    expect(event.reason, 'PLAYER_ERROR_CONNECTION_FAILED');
    expect(event.isRefusal, isFalse);
  });

  for (final prepare in [false, true]) {
    test(
      'A silent ${prepare ? "preparation" : "jump"} is bounded and releases the decoder',
      () => time.run(() async {
        final film = prepare ? await player.open(file) : await playing();
        tv.hold = true;
        final events = film.events.toList();
        final denied = expectLater(prepare ? film.prepare() : film.seek(minute), fails);
        await time.elapse(prepare ? AvSession.firstMovementLimit : seekLimit);
        await denied;
        expect(await events, prepare ? isEmpty : [isA<PlayerFailed>()]);
        expect(tv.state, State.none);
      }),
    );
  }

  test(
    'A frozen clock after a resume never replaces the saved position with zero',
    () => time.run(() async {
      final film = await player.open(file);
      await film.prepare(start: minute);
      final events = film.events.toList();
      await film.play();
      tv.move(60000);
      tv.move(0);
      tv.listener!.buffering(true);
      expect(await film.getPosition(), minute);
      await time.elapse(AvSession.firstMovementLimit);
      expect(((await events).single as PlayerFailed).reason, 'AVPlayNoProgress');
      expect(tv.state, State.none);
    }),
  );

  test(
    'A pause, a jump and time away do not count as movement or a stall',
    () => time.run(() async {
      final film = await playing();
      await film.seek(minute);
      await film.pause();
      await time.elapse(minute);
      expect(film.firstMovement, isNull);
      player.setHidden(true);
      await time.elapse(minute);
      player.setHidden(false);
      await pumpEventQueue();
      expect(tv.state, State.ready);
      await film.play();
      tv.time = 61000;
      await time.elapse(minute);
      expect(film.firstMovement, isNotNull);
      expect(await film.getPosition(), const Duration(seconds: 61));
    }),
  );

  test('Hiding drops the decoder and returning restores the same picture paused', () async {
    final film = await playing();
    final events = <PlayerEvent>[];
    film.events.listen(events.add);
    final old = tv.listener!;
    tv.move(4200);
    player.setHidden(true);
    old
      ..time(5000)
      ..error('old');
    expect(tv.state, State.none);
    player.setHidden(false);
    await pumpEventQueue();
    expect(events, [isA<PlayerInterrupted>()]);
    expect(tv.state, State.ready);
    expect(tv.seeks, [4200]);
    expect(await film.getPosition(), const Duration(milliseconds: 4200));
    await film.play();
    expect(tv.state, State.playing);
  });

  test(
    'An answer in the background cannot start playback, even after the app returns',
    () => time.run(() async {
      final film = await player.open(file);
      tv.hold = true;
      final ready = film.prepare();
      final play = film.play();
      await pumpEventQueue();
      final old = tv.pending!;
      player.setHidden(true);
      old.done();
      await time.elapse(minute);
      expect(tv.state, State.none);
      tv.hold = false;
      player.setHidden(false);
      await Future.wait([ready, play]);
      expect(tv.state, State.ready);
      await film.play();
      expect(tv.state, State.playing);
    }),
  );

  test('An immediate press on return plays once and repeats a jump interrupted by hide', () async {
    final film = await playing();
    tv.move(5000);
    tv.hold = true;
    final going = film.seek(minute);
    await pumpEventQueue();
    final old = tv.pending!;
    player.setHidden(true);
    player.setHidden(false);
    tv.hold = false;
    final resume = film.play();
    old.fail('late');
    await Future.wait([going, resume]);
    expect(tv.state, State.playing);
    expect(tv.seeks, [60000, 5000, 60000]);
    expect(await film.getPosition(), minute);
  });

  test('Leaving while hidden cancels preparation without reopening on return', () async {
    player.setHidden(true);
    final film = await player.open(file);
    final waiting = expectLater(film.prepare(), fails);
    await pumpEventQueue();
    await film.close();
    player.setHidden(false);
    await waiting;
    expect(tv.urls, isEmpty);
  });

  test('Sound and words return on the new decoder and old words cannot reach the page', () async {
    final film = await playing();
    await film.selectAudio((count) => 1);
    await film.listSubtitles();
    final words = <InnerPiece>[];
    final subscription = film.readSubtitles(1).listen(words.addAll);
    final old = tv.listener!;
    player.setHidden(true);
    player.setHidden(false);
    await film.play();
    old.subtitle(1000, 'old', false);
    tv.listener!.subtitle(1000, 'new', false);
    await pumpEventQueue();
    expect((words.single as InnerCue).text, 'new');
    expect(tv.selections, [('AUDIO', 12), ('TEXT', 23), ('AUDIO', 12), ('TEXT', 23)]);
    await subscription.cancel();
  });

  test(
    'The channel that never prepares is closed at the live limit',
    () => time.run(() async {
      final film = await player.open(list, isGrowing: true);
      tv.hold = true;
      final failed = expectLater(film.prepare(), fails);
      await time.elapse(growingWaitLimit);
      await failed;
      expect(tv.state, State.none);
    }),
  );

  test(
    'A channel has longer to start and can go back only within the current live window',
    () => time.run(() async {
      tv
        ..hold = true
        ..window = '0|10000';
      final channel = await player.open(list, isGrowing: true);
      final ready = channel.prepare();
      await time.elapse(AvSession.firstMovementLimit);
      tv.pending!.done();
      await ready;
      tv.hold = false;
      await channel.play();
      expect(tv.seeks, isEmpty);
      await channel.seek(const Duration(seconds: 7));
      await expectLater(channel.seek(const Duration(seconds: 11)), fails);
      tv.window = '5000|20000';
      await channel.seek(const Duration(seconds: 11));
      await expectLater(channel.seek(Duration.zero), fails);
      expect(channel.duration, const Duration(seconds: 20));
      expect(tv.seeks, [7000, 11000]);
    }),
  );

  test('Core can pause behind live, follow new pieces and jump ahead on the same stream', () async {
    final relay = FakeRelay()..seconds = List.filled(10, 3, growable: true);
    var now = DateTime.utc(2020);
    final session = GrowingSession(uri: list, player: player, relay: relay, now: () => now, canPlayerSeek: true);
    await session.prepare();
    await session.play();
    await session.seek(const Duration(seconds: 12));
    await session.pause();
    relay.seconds.addAll([3, 3, 3, 3, 3]);
    now = now.add(const Duration(seconds: 15));
    await session.seek(const Duration(seconds: 35));
    expect(session.position, const Duration(seconds: 45) - growingLiveDistance);
    expect(tv.seeks.last, session.position.inMilliseconds);
    expect(tv.urls, ['$list']);
    await session.close();
  });

  test('The server corrects non-square pixels, fill uses the full frame and repeated sizes are ignored', () async {
    final film = await player.open(
      file,
      picture: (aspectRatio: 4 / 3, frameRate: null, bitrate: null, mayScreenFollow: false),
    );
    await film.prepare();
    expect(tv.rectangles.last, (x: 240, y: 0, width: 1440, height: 1080));
    player.setPictureShape(PictureShape.stretch);
    expect(tv.rectangles.last, fullScreen);
    player.setPictureShape(PictureShape.zoom);
    player.setFrame(fullScreen);
    expect(tv.rectangles, hasLength(4));
    expect(tv.modes.last, 'PLAYER_DISPLAY_MODE_FULL_SCREEN');
    tv.tracks[0] = AvTrack('VIDEO', 0, '{"Width":"135","Height":"100"}');
    tv.listener!.resized();
    expect(tv.rectangles.last.width, 1458);
  });

  test('Clipping the page clips both edges and both axes independently', () {
    AvRect? scale(double x, double y, double w, double h) =>
        pageRect(left: x, top: y, width: w, height: h, pageWidth: 1280, pageHeight: 540);
    expect(scale(80, 12, 640, 200), (x: 120, y: 24, width: 960, height: 400));
    expect(scale(-80, -12, 1600, 560), fullScreen);
    expect(scale(1280, 0, 1, 2), isNull);
  });

  for (final uri in [file, list]) {
    test('Track choices in ${uri.path} use the TV indices, not Jellyfin stream numbers', () async {
      final film = await playing(uri: uri);
      expect(tv.calls, contains('silent true'));
      expect(await film.selectAudio((count) => count == 2 ? 1 : null), isTrue);
      expect(await film.getPlayedSound(), (codec: 'ac3', channels: 6, sampleRate: null));
      final tracks = await film.listSubtitles();
      final source = MediaSourceInfo({
        'MediaStreams': [
          {'Type': 'Subtitle', 'Index': 2, 'Codec': 'pgssub'},
          for (final (id, language) in [(8, 'eng'), (11, 'fra')])
            {'Type': 'Subtitle', 'Index': id, 'Language': language, 'Codec': 'srt', 'IsTextSubtitleStream': true},
        ],
      });
      final place = findInner(tracks, source, 11);
      expect(place, 2);
      expect(findInner(tracks, source, 2), isNull);
      final words = <InnerPiece>[];
      final subscription = film.readSubtitles(place!).listen(words.addAll);
      expect(tv.selections, [('AUDIO', 12), ('TEXT', 31)]);
      tv.move(1200);
      tv.listener!.subtitle(1800, 'Bonjour', false);
      await film.seek(minute);
      await pumpEventQueue();
      final cue = words.first as InnerCue;
      expect(cue.text, 'Bonjour');
      expect(cue.start.inMilliseconds, 1200);
      expect(cue.end?.inMilliseconds, 3000);
      expect((words.last as InnerJump).to, minute);
      await expectLater(film.readSubtitles(1), emitsError(isA<PlayerException>()));
      await subscription.cancel();
      tv.listener!.subtitle(1000, 'late', false);
      await pumpEventQueue();
      expect(words, hasLength(2));
    });
  }

  test('Unsupported tracks fall back to the server without pausing playback', () async {
    final film = await playing();
    expect(await film.selectAudio((count) => null), isFalse);
    expect(await film.selectAudio((count) => count), isFalse);
    tv.refuseTrack = true;
    expect(await film.selectAudio((_) => 1), isFalse);
    await film.listSubtitles();
    await expectLater(film.readSubtitles(1), emitsError(isA<PlayerException>()));
    tv.unknownTracks = true;
    expect(await film.listSubtitles(), isEmpty);
    expect(await film.selectAudio((_) => 0), isFalse);
    expect(tv.state, State.playing);
    tv
      ..unknownTracks = false
      ..unsupportedText = true;
    final other = await playing();
    expect(await other.listSubtitles(), isEmpty);
  });

  test('Audio cannot change while paused, but words can', () async {
    final film = await playing();
    await film.pause();
    expect(await film.selectAudio((_) => 1), isFalse);
    await film.listSubtitles();
    final failed = expectLater(film.readSubtitles(1), emitsError(isA<PlayerException>()));
    tv.listener!.subtitle(100, '', true);
    await failed;
    expect(tv.state, State.paused);
  });

  for (final type in ['AUDIO', 'VIDEO']) {
    test('Missing expected $type is a refusal when the clock moves', () async {
      tv.tracks.removeWhere((track) => track.type == type);
      final film = await player.open(file, picture: picture, hasSound: true);
      await film.prepare();
      await film.play();
      final events = film.events.toList();
      tv.move(1);
      expect(((await events).single as PlayerFailed).isRefusal, isTrue);
    });
  }

  test('Only normal speed is promised and the TV volume stays alone', () async {
    final film = await playing();
    final count = tv.calls.length;
    expect(await film.setSpeed(1), isTrue);
    expect(await film.setSpeed(2), isFalse);
    await film.setVolume(0);
    await film.setBitrate(10000);
    player.expect(null);
    expect(tv.calls, hasLength(count));
  });
}
