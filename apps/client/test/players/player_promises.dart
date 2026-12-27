import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart' show VideoRangeType;

import 'video_source.dart';

/// What the app counts on from every [VideoPlayer], tried on a real one. It gets the videos of `tool/make_test_videos.sh` from
/// [serve], in files of the [kind] that this was told to make.
///
/// Some players leave something to the device: whether it says what the screen shows of an ordinary film ([knowsSdr]) and
/// of one in HDR ([knowsHdr]), whether it counts what comes from the device itself ([countsOwn]), and whether it decodes
/// E-AC-3 ([decodesEac3]). Not all of them hand out the subtitles in a file ([handsOutSubtitles]), can be told to keep some
/// of what they have played ([keepsPlayed]), let anybody choose among its sounds ([picksSound]) or know which one comes out
/// ([knowsSound]). What [opensPieceLists] is never told what a list calls the pieces in another. One that never
/// [reconnects] by itself has to say that nothing comes any more. One that is [isGapless] goes over into the next song.
void describePlayer(
  Future<VideoPlayer> Function() create, {
  required Serve serve,
  String kind = 'mkv',
  bool knowsSdr = true,
  bool knowsHdr = true,
  bool countsOwn = true,
  bool decodesEac3 = true,
  bool handsOutSubtitles = false,
  bool keepsPlayed = false,
  bool picksSound = true,
  bool knowsSound = true,
  bool opensPieceLists = false,
  bool reconnects = true,
  bool isGapless = false,
}) {
  /// How far apart two pictures are, and what is lost by asking.
  const near = Duration(milliseconds: 60);

  /// Longer than anything here takes, also on a busy computer.
  const limit = Duration(seconds: 10);

  /// Nobody notices this.
  const instant = Duration(milliseconds: 300);

  late VideoPlayer sut;
  late VideoSource server;
  setUpAll(() async => sut = await create());
  setUp(() async => server = await serve());
  tearDown(() => server.close());

  Future<PlayerSession> open(
    String name, {
    Duration? start,
    bool isGrowing = false,
    ExpectedPicture? picture = (aspectRatio: null, frameRate: null, bitrate: null, mayScreenFollow: false),
  }) async {
    final session = await sut.open(server.find(name), isGrowing: isGrowing, picture: picture);
    addTearDown(session.close);
    await session.prepare(start: start);
    return session;
  }

  /// How far it gets in a [span] of real time.
  Future<Duration> measure(PlayerSession session, {Duration span = const Duration(seconds: 1)}) async {
    final (before, watch) = (await session.getPosition(), Stopwatch()..start());
    await Future<void>.delayed(span);
    final after = await session.getPosition();
    return (after - before) * (span.inMicroseconds / watch.elapsedMicroseconds);
  }

  Future<void> waitUntil(FutureOr<bool> Function() isSo) async {
    final watch = Stopwatch()..start();
    while (!await isSo()) {
      expect(watch.elapsed, lessThan(limit), reason: 'It never came to that');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Matcher isNear(Duration place, {Duration by = near}) =>
      predicate<Duration>((position) => (position - place).abs() <= by, 'within ${by.inMilliseconds} ms of $place');
  Matcher fails({required bool isRefusal}) =>
      throwsA(isA<PlayerException>().having((error) => error.isRefusal, 'isRefusal', isRefusal));

  group('A player that opens', () {
    const place = Duration(milliseconds: 7320);

    test('begins where it was told to, and has nothing left to jump', () async {
      final session = await open('film.$kind', start: place);
      expect(await session.getPosition(), isNear(place));

      await session.seek(place).timeout(instant);
      await session.play();
      expect(await session.getPosition(), isNear(place, by: const Duration(seconds: 1)));
    });

    test('goes elsewhere after all', () async {
      final session = await open('film.$kind', start: place);

      await session.seek(Duration.zero);

      expect(await session.getPosition(), isNear(Duration.zero));
    });

    test('says that it is over when told to begin past the end', () async {
      final session = await open('short.$kind', start: const Duration(minutes: 1));
      final ending = session.events.first;
      await session.play();

      expect(await ending.timeout(limit), isA<PlayerEnded>());
    });

    test('fails where there is no video, which may be better next time', () async {
      await expectLater(open('missing.$kind'), fails(isRefusal: false));
    });

    test('takes nothing from a server that nobody vouches for, as someone may stand between', () async {
      final untrusted = await serve(isTrusted: false);
      addTearDown(untrusted.close);
      final session = await sut.open(untrusted.find('film.$kind'));
      addTearDown(session.close);

      await expectLater(session.prepare(), fails(isRefusal: false));
    });

    test('refuses what is no video', () => expectLater(open('noise.$kind'), fails(isRefusal: true)));

    test('refuses a film whose picture it cannot decode, rather than play the sound of it', () async {
      await expectLater(open('unknown.$kind'), fails(isRefusal: true));
    });

    test('closes at once while the server does not answer, and the next one plays', () async {
      final stuck = await sut.open(server.find(VideoSource.silent));
      final failing = expectLater(stuck.prepare(), throwsA(isA<PlayerException>()));
      await Future<void>.delayed(const Duration(milliseconds: 200));

      await stuck.close().timeout(instant);
      await failing.timeout(instant);
      final next = await open('film.$kind').timeout(limit);
      await next.play();

      expect(await measure(next), isNear(const Duration(seconds: 1), by: const Duration(milliseconds: 300)));
    });

    test('takes the next video while it closes the last', () async {
      final last = await open('film.$kind');
      await last.play();
      unawaited(last.close());

      final next = await open('short.$kind');
      final ending = next.events.first;
      await next.play();

      expect(await ending.timeout(limit), isA<PlayerEnded>());
    });
  });

  group('A player that plays', () {
    test('goes as fast as it is told', () async {
      final session = await open('film.$kind');
      await session.play();
      await waitUntil(() async => await session.getPosition() > const Duration(milliseconds: 200));

      expect(await session.setSpeed(2), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(await measure(session), isNear(const Duration(seconds: 2), by: const Duration(milliseconds: 400)));
    });

    test('begins each video at normal speed', () async {
      final last = await open('film.$kind');
      await last.setSpeed(2);
      await last.close();

      final next = await open('film.$kind');
      await next.play();
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(await measure(next), isNear(const Duration(seconds: 1), by: const Duration(milliseconds: 300)));
    });

    test('stands still while it is paused', () async {
      final session = await open('film.$kind');
      await session.play();
      await waitUntil(() async => await session.getPosition() > const Duration(milliseconds: 200));

      await session.pause();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(await measure(session), Duration.zero);
    });

    test('jumps to the very place, back and ahead', () async {
      final session = await open('film.$kind');
      for (final place in const [Duration(milliseconds: 9480), Duration(milliseconds: 3200), Duration(seconds: 16)]) {
        await session.seek(place).timeout(limit);
        expect(await session.getPosition(), isNear(place));
      }
    });

    if (keepsPlayed) {
      test(
        'goes back a little without asking for anything again, also between two pictures that stand alone',
        () async {
          final session = await open('film.$kind');
          await session.play();
          await waitUntil(() async => await session.getPosition() > const Duration(seconds: 6));
          await session.pause();
          final place = await session.getPosition();
          final kept = (await session.getArrival()).kept;
          expect(kept, greaterThan(const Duration(seconds: 4)));

          server.isEmpty = true;
          const room = Duration(seconds: 1);
          for (final (back, isRough) in const [(Duration(seconds: 3), false), (Duration(seconds: 4), true)]) {
            final asked = await server.countAsked();
            final to = place - back;
            await (isRough ? session.seek(to, early: room, late: room) : session.seek(to)).timeout(limit);

            expect(await session.getPosition(), isNear(to, by: isRough ? room + near : near));
            expect(await server.countAsked(), asked);
          }

          await session.play();
          expect(await measure(session), greaterThan(const Duration(milliseconds: 500)));
        },
      );
    }

    test('ends up at the last of several jumps', () async {
      final session = await open('film.$kind');
      await session.play();
      const last = Duration(seconds: 12);

      await [const Duration(seconds: 15), const Duration(seconds: 3), last].map(session.seek).wait.timeout(limit);

      expect(await session.getPosition(), isNear(last, by: const Duration(milliseconds: 500)));
    });

    test(picksSound ? 'chooses its sound by the order in the file' : 'says that nobody chooses its sound', () async {
      final session = await open('film.$kind');
      int? count;

      expect(await session.selectAudio((found) => (count = found) - 1), picksSound);
      expect(count, picksSound ? 2 : null);
      expect(await session.selectAudio((_) => null), isFalse);
    });

    test('says which sound comes out, and nothing where there is none', () async {
      Future<PlayedSound?> play(String name) async {
        final session = await open(name);
        await session.play();
        await waitUntil(() async => await session.getPosition() > const Duration(milliseconds: 500));
        return session.getPlayedSound();
      }

      expect(await play('film.$kind'), knowsSound ? (codec: 'aac', channels: 1, sampleRate: 48000) : null);
      expect(await play('hdr.$kind'), isNull);
    });

    if (picksSound && knowsSound) {
      test('says so of another sound as well once that is chosen', () async {
        final session = await open('film.$kind');
        await session.play();
        await session.selectAudio((count) => count - 1);

        PlayedSound? sound;
        await waitUntil(() async => (sound = await session.getPlayedSound())?.channels == 2);

        expect(sound, (codec: 'aac', channels: 2, sampleRate: 48000));
      });
    }

    for (final (list, codec, isDecoded) in [
      (opensPieceLists ? 'live' : 'aac-called-eac3', 'aac', true),
      (opensPieceLists ? 'eac3' : 'eac3-called-aac', 'eac3', decodesEac3),
    ]) {
      test('goes by the sound in the pieces and not by what their list calls it, as in $list', () async {
        if (!isDecoded) {
          return expectLater(open('$list.m3u8'), fails(isRefusal: true));
        }

        final session = await open('$list.m3u8');
        await session.play();

        PlayedSound? sound;
        await waitUntil(() async => (sound = await session.getPlayedSound()) != null);

        expect(sound!.codec, codec);
      });
    }

    test('says once that it is over', () async {
      final session = await open('short.$kind');
      final events = <PlayerEvent>[];
      session.events.listen(events.add);
      await session.play();

      await waitUntil(() => events.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      expect(events, [isA<PlayerEnded>()]);
    });

    test('says that it is over after a jump past the end', () async {
      final session = await open('film.$kind');
      final ending = session.events.first;
      await session.play();

      await session.seek(const Duration(minutes: 1)).timeout(limit);

      expect(await ending.timeout(limit), isA<PlayerEnded>());
    });

    test('does not take a connection that broke off for the end', () async {
      final session = await sut.open(server.find('${VideoSource.cut}.$kind'));
      addTearDown(session.close);
      final ending = session.events.first..ignore();
      Future<PlayerEvent> play() async {
        await session.prepare(start: const Duration(seconds: 8));
        await session.setSpeed(2);
        await session.play();
        return ending;
      }

      // One player reads so far ahead that it says so at once.
      final heard = play().onError<PlayerException>((error, _) => PlayerFailed(error.reason));

      expect(await heard.timeout(const Duration(seconds: 20)), isA<PlayerFailed>());
    });

    test('goes on to the end when the connection comes back', () async {
      final session = await open('${VideoSource.interrupted}.$kind', start: const Duration(seconds: 8));
      await session.setSpeed(2);
      final ending = session.events.first;
      await session.play();

      expect(await ending.timeout(const Duration(seconds: 20)), reconnects ? isA<PlayerEnded>() : isA<PlayerFailed>());
    });

    test('plays a song', () async {
      final session = await open('song.flac', picture: null);
      final ending = session.events.first;
      await session.setVolume(0.5);
      await session.play();

      expect(await ending.timeout(limit), isA<PlayerEnded>());
    });

    test('tells what came in, and what waits to be shown', () async {
      final session = await open('film.$kind');
      await session.play();

      await waitUntil(() async {
        final arrival = await session.getArrival();
        return (!countsOwn || (arrival.received ?? 0) > 0) &&
            (arrival.buffered ?? Duration.zero) > const Duration(seconds: 2);
      });
    });

    if (countsOwn) {
      test('counts nothing while nothing comes in', () async {
        final session = await open('${VideoSource.stalled}.$kind');
        await session.play();
        Future<int> count() async => (await session.getArrival()).received ?? 0;
        await waitUntil(() async => await count() > 0);

        // Some of it is still on its way, and players look at this about once a second.
        await Future<void>.delayed(const Duration(seconds: 5));
        final before = await count();
        await Future<void>.delayed(const Duration(seconds: 2));

        expect(await count() - before, 0);
      });
    }

    for (final (file, isHdr) in [if (knowsSdr) ('film.$kind', false), if (knowsHdr) ('hdr.$kind', true)]) {
      test('says what the screen shows of ${isHdr ? 'a film in HDR' : 'an ordinary film'}', () async {
        final session = await open(file);
        await session.play();

        ShownRange? shown;
        await waitUntil(() async => (shown = await session.getShownRange()) != null);

        expect(shown!.range != VideoRangeType.sdr || shown!.isConverted, isHdr);
      });
    }

    test('never fails where someone only wants to know how it goes, also once it is closed', () async {
      final session = await open('film.$kind');
      List<Future<Object?>> ask() => [
        session.getShownRange(),
        session.getPictureWork(),
        session.getPlayedSound(),
        session.getArrival(),
      ];

      final before = ask();
      await session.close();

      await expectLater([...before, ...ask()].wait, completes);
    });

    test('refuses everything once it is closed', () async {
      final session = await open('film.$kind');
      await session.close();

      await expectLater(session.play(), throwsA(isA<PlayerException>()));
      await expectLater(session.getPosition(), throwsA(isA<PlayerException>()));
    });
  });

  if (handsOutSubtitles) {
    group('A player that hands out subtitles', () {
      const english = 0;
      const danish = 1;
      const inFirst = Duration(seconds: 3);
      const inSecond = Duration(seconds: 10);

      /// What is read of those at a [place] from now on.
      InnerWords listen(PlayerSession session, int place, {List<InnerPiece>? into}) {
        final words = InnerWords(isStyled: place == danish);
        final listening = session.readSubtitles(place).listen((pieces) {
          words.addAll(pieces);
          into?.addAll(pieces);
        });
        addTearDown(listening.cancel);
        return words;
      }

      test('says which are in the file', () async {
        final session = await open('subtitles.mkv');

        // Each player has its own way to write a language.
        final listed = await session.listSubtitles();
        expect(
          [for (final (:kind, :language) in listed) (kind, shortLanguage(language))],
          [(SubtitleKind.text, 'en'), (SubtitleKind.styled, 'da')],
        );
      });

      test('has the line of this moment while it stands still, and that of another place after a jump', () async {
        final session = await open('subtitles.mkv', start: inFirst);
        final words = listen(session, english);
        await waitUntil(() => words.at(inFirst).main.isNotEmpty);
        expect(words.at(inFirst).main.runs, [
          (text: 'Good ', style: (isItalic: false, isBold: false, color: null)),
          (text: 'morning', style: (isItalic: true, isBold: false, color: null)),
        ]);
        // Some versions of mpv end a line a little early.
        expect(words.changeAfter(inFirst)!.inMilliseconds, closeTo(6000, 50));

        await session.seek(inSecond);

        await waitUntil(() => words.at(inSecond).main.isNotEmpty);
        expect(words.at(inSecond).main.runs, [
          (text: 'Good & ', style: (isItalic: false, isBold: false, color: 0xff8000)),
          (text: 'bright', style: (isItalic: false, isBold: true, color: 0xff8000)),
          (text: ' evening', style: (isItalic: false, isBold: false, color: null)),
        ]);
      });

      test('has two at once, and says how styled ones look before their first line', () async {
        final session = await open('subtitles.mkv');
        final pieces = <InnerPiece>[];
        final styled = listen(session, danish, into: pieces);
        final words = listen(session, english);
        await session.play();

        await waitUntil(() => styled.at(inFirst).main.isNotEmpty && words.at(inFirst).main.isNotEmpty);

        expect(styled.at(inFirst).main.text, 'Bakery, open\nCome in');
        final file = StyledFile.read(utf8.encode((pieces.first as InnerHeader).text))..add(pieces);
        expect(file.events.map((event) => (event.style, event.layer, event.text)), [
          ('Sign', 3, 'Bakery, open'),
          ('Sign', 3, r'{\i1}Come in'),
        ]);
        expect(file.findStyle('Sign')?.family, 'Arial');
      });

      test('goes on as it did when they are turned on and off, and with the next video none are on', () async {
        final session = await open('subtitles.mkv');
        await session.play();
        final pieces = <InnerPiece>[];
        final listening = session.readSubtitles(danish).listen(pieces.addAll);
        await waitUntil(() => pieces.isNotEmpty);
        await listening.cancel();
        final read = pieces.length;
        expect(await measure(session), isNear(const Duration(seconds: 1), by: const Duration(milliseconds: 300)));

        await open('subtitles.mkv', start: inFirst);
        await Future<void>.delayed(instant);

        expect(pieces, hasLength(read));
      });
    });
  }

  if (isGapless) {
    group('A player that goes over into the next song', () {
      const song = 'song.flac';

      /// Plays a song to its end, where the next one begins by itself.
      Future<void> goOver({void Function()? beforeEnd}) async {
        final session = await open(song, picture: null);
        sut.expect((uri: server.find(song), volume: 1));
        await session.play();
        final end = session.events.first;
        await Future<void>.delayed(const Duration(milliseconds: 1800));
        beforeEnd?.call();
        await end;
        await session.close();
      }

      Future<Duration> openLate() async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final session = await open(song, picture: null);
        return session.getPosition();
      }

      test('leaves no gap, however long the app takes to open it', () async {
        await goOver();

        expect((await openLate()).inMilliseconds, inInclusiveRange(400, 800));
      });

      test('keeps what it has of that one when it is only to be louder or quieter', () async {
        await goOver(
          beforeEnd: () {
            server.isEmpty = true;
            sut.expect((uri: server.find(song), volume: 0.5));
          },
        );

        expect((await openLate()).inMilliseconds, inInclusiveRange(400, 800));
      });

      test('stops when that one is taken back, although it has begun', () async {
        await goOver();
        sut.expect(null);

        expect(await openLate(), Duration.zero);
      });

      test('stands still when it is told to pause, and never was to play', () async {
        await goOver();
        final next = await open(song, picture: null);
        await next.pause();
        final place = await next.getPosition();

        await Future<void>.delayed(const Duration(milliseconds: 500));

        expect(await next.getPosition() - place, lessThan(const Duration(milliseconds: 100)));
      });

      test('plays that one anew when it was over before the app opened it', () async {
        await goOver();
        await Future<void>.delayed(const Duration(milliseconds: 3500));

        final next = await open(song, picture: null);
        await next.play();

        await expectLater(next.events.first.timeout(const Duration(seconds: 6)), completion(isA<PlayerEnded>()));
      });
    });
  }

  group('A video that is still being made', () {
    test('starts at its beginning, goes on as it grows, and ends when all of it is there', () async {
      final session = await open('live.m3u8', isGrowing: true);
      final ending = session.events.first;
      await session.play();
      await session.seek(Duration.zero).timeout(limit);
      expect(await session.getPosition(), isNear(Duration.zero, by: const Duration(milliseconds: 500)));

      final making = Timer.periodic(const Duration(milliseconds: 900), (_) => server.pieces++);
      addTearDown(making.cancel);
      await waitUntil(() async => await session.getPosition() > const Duration(seconds: 4));
      await session.seek(const Duration(seconds: 1)).timeout(limit);
      expect(await session.getPosition(), isNear(const Duration(seconds: 1), by: const Duration(milliseconds: 500)));

      expect(await ending.timeout(const Duration(seconds: 25)), isA<PlayerEnded>());
      expect(server.pieces, greaterThanOrEqualTo(12));
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('is gone to where the server has only just got to, and no jump counts that did not get there', () async {
      final session = await open('live.m3u8', isGrowing: true);
      await session.play();
      await waitUntil(() async => await session.getPosition() > const Duration(milliseconds: 500));
      const place = Duration(seconds: 7);
      server.pieces = 11;

      // Until the player has looked at the list again it knows of nothing there.
      await waitUntil(() => session.seek(place).then((_) => true, onError: (_) => false));

      expect(await session.getPosition(), isNear(place, by: const Duration(milliseconds: 500)));
      await waitUntil(() async => await session.getPosition() > const Duration(milliseconds: 7500));
    });

    test('is never said to have got to where there is nothing of it', () async {
      final session = await open('live.m3u8', isGrowing: true);
      await session.play();
      await waitUntil(() async => await session.getPosition() > const Duration(milliseconds: 500));

      final jump = session.seek(const Duration(hours: 1)).then((_) => true, onError: (_) => false);

      // One player says no, and another waits for it.
      expect(await jump.timeout(const Duration(seconds: 3), onTimeout: () => false), isFalse);
    });
  });
}
