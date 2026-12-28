import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_folder.dart';
import 'fake_home.dart';
import 'fake_nights.dart';
import 'fake_pieces.dart';

const _small = Quality.upTo(200000);
const _night = DownloadTime.overnight;
const _bytes = 3000000;

Map<String, Object?> _example(String name) =>
    jsonDecode(readFile('../../plugin/examples/downloads/$name.json')) as Map<String, Object?>;

/// Films that the server makes smaller while nobody watches, before any of them is loaded.
void main() {
  late DownloadsContext ctx;
  late FakeHome home;
  late FakeNights nights;

  Map<String, Object?> fileOf(String id, {int bytes = 900000}) => {
    'Id': id,
    'Protocol': 'File',
    'Container': 'mkv',
    'Size': bytes,
    'Bitrate': 400000,
    'RunTimeTicks': 180000000,
    'MediaStreams': [
      {
        'Type': 'Video',
        'Index': 0,
        'Codec': 'h264',
        'Width': 1920,
        'Height': 1080,
        'BitRate': 392000,
        'ReferenceFrameRate': 25,
      },
      {'Type': 'Audio', 'Index': 1, 'Codec': 'aac', 'Channels': 2, 'BitRate': 8000, 'Language': 'eng'},
      {'Type': 'Audio', 'Index': 2, 'Codec': 'aac', 'Channels': 2, 'BitRate': 8000, 'Language': 'deu'},
    ],
    'DefaultAudioStreamIndex': 1,
  };

  void addFilm(String id) {
    home.add({'Id': id, 'Type': 'Movie', 'RunTimeTicks': 180000000}, bytes: 900000);
    home.items[id]!['MediaSources'] = [fileOf(id)];
    home.addFile('/Items/$id/File', 900000);
  }

  void addEpisodes(int count) {
    home.addSeries(episodes: count, bytes: 5000);
    for (final MapEntry(key: id, value: item) in home.items.entries) {
      if (item['Type'] == 'Episode') {
        item['MediaSources'] = [fileOf(id, bytes: 5000)];
        home.addFile('/Items/$id/File', 5000);
      }
    }
  }

  void allow(String name, {String? about}) => ctx.store.values['srv/$name/plugin'] = about ?? FakeNights.about;

  setUp(() async {
    ctx = await DownloadsContext.start(people: ['ann', 'ben']);
    home = ctx.home;
    nights = FakeNights(home.source);
    home.plugin = nights.answer;
    home.source.film = FakeFilm(codec: 'avc1');
    ctx.capabilities = const PlaybackCapabilities(
      containers: ['mkv', 'mp4'],
      video: [
        VideoSupport(codec: 'h264'),
        VideoSupport(codec: 'hevc'),
        VideoSupport(codec: 'av1'),
      ],
      audioContainers: ['mp3', 'm4a'],
      audioCodecs: ['aac'],
      segmentFormat: SegmentFormat.ts,
      segmentVideoCodecs: ['h264'],
      segmentAudioCodecs: ['aac'],
    );
    allow('ann');
    allow('ben');
    addFilm('film');
    await ctx.open();
  });

  Future<void> settle() => pumpEventQueue(times: 600);

  Future<DownloadOffer> look(String id, {Quality quality = _small, DownloadKind kind = DownloadKind.title}) =>
      ctx.run(() => ctx.of().look(BaseItemDto(home.items[id]!), kind, quality: quality));

  Future<void> take(
    String id, {
    String by = 'ann',
    Quality quality = _small,
    DownloadKind kind = DownloadKind.title,
    DownloadTime time = _night,
    int? audioIndex,
    bool? mayCost,
  }) async {
    await ctx.run(() async {
      final person = ctx.of(by);
      final offer = await person.look(BaseItemDto(home.items[id]!), kind, quality: quality);
      await person.add(offer, time: time, audioIndex: audioIndex, mayCost: mayCost);
    });
    await settle();
  }

  Future<void> ask() async {
    await ctx.run(ctx.downloads.askNights);
    await settle();
  }

  Future<void> refresh() async {
    await ctx.run(ctx.downloads.refresh);
    await settle();
  }

  DownloadWish wish([String by = 'ann']) => ctx.of(by).wishes.single;

  NightState? stateOf([String by = 'ann']) => ctx.of(by).nightOf(wish(by))?.state;

  TitleCopy copy([String by = 'ann']) => TitleCopy.of(wish(by).titles.first.mediaSources.first)!;

  /// Under which name the film is here that plays.
  String? playing() => ctx.of().findFile('film')?.uri.pathSegments.last;

  bool isConverting() => home.source.asked.any((path) => path.contains('master.m3u8'));

  Iterable<String> loads() => home.source.asked.where((path) => path.endsWith('/file'));

  group('what the server says it can do', () {
    Future<NightWish?> plan({Quality quality = _small}) async =>
        chooseFile((await look('film', quality: quality)).titles.single.files)?.copy?.night;

    test('says how a film is to be ordered, in the words of the plugin', () async {
      final night = (await plan())!.toJson();
      expect(night, {
        'source': 'film',
        'codec': 'h264',
        'bitrate': 200000,
        'width': null,
        'height': null,
        'sound': 1,
        'soundCodecs': ['aac'],
        'channels': 6,
      });
      expect(night.keys, (_example('ordered')['with']! as Map<String, Object?>).keys);
      expect(NightWish.fromJson(jsonDecode(jsonEncode(night)))?.toJson(), night);
    });

    test('has the codec and the size of a quality of their own', () async {
      final night = await plan(quality: const Quality.custom(CustomQuality(codec: 'av1', lines: 720, most: 200000)));
      expect((night?.codec, night?.width, night?.height), ('av1', 1280, 720));
    });

    test('has the codec that comes where the wanted one is switched off', () async {
      home.switchedOff.add('av1');
      expect((await plan(quality: const Quality.custom(CustomQuality(codec: 'av1', most: 200000))))?.codec, 'h264');
    });

    test('is asked for nothing where a film comes as it is, or with its picture', () async {
      expect(await plan(quality: Quality.best), isNull);
      home.items['film']!['MediaSources'] = [wmvOf('film', 900000)];
      final offer = await look('film', quality: Quality.best);
      expect(chooseFile(offer.titles.single.files)?.copy, isNotNull);
      expect(chooseFile(offer.titles.single.files)?.copy?.night, isNull);
    });

    final about = jsonDecode(FakeNights.about) as Map<String, Object?>;
    String saying(Map<String, Object?> downloads) => jsonEncode({
      ...about,
      'features': {
        'downloads': {
          ...((about['features']! as Map<String, Object?>)['downloads']! as Map<String, Object?>),
          ...downloads,
        },
      },
    });
    for (final (name, said) in [
      ('is turned off', saying({'on': false, 'state': 'off'})),
      ('is not for an administrator either', saying({'state': 'not_for_you'})),
      (
        'makes no such codec',
        saying({
          'codecs': ['hevc'],
        }),
      ),
      (
        'is of a later time',
        saying({
          'v': [2],
        }),
      ),
      ('has no such feature', readFile('../../plugin/examples/about/without-features.json')),
      ('cannot be read', 'nonsense'),
    ]) {
      test('offers nothing of it where that $name', () async {
        allow('ann', about: said);
        expect(await plan(), isNull);
        await take('film');
        expect(copy().night, isNull);
        expect(isConverting(), isTrue);
        expect(nights.asked, isEmpty);
      });
    }
  });

  test('nobody asks for anything who has ordered nothing', () async {
    await take('film', time: DownloadTime.now);
    await refresh();
    await ask();
    await ctx.run(ctx.of().removeAll);
    expect(nights.asked, isEmpty);
    expect(ctx.store.values.keys.where((key) => key.contains('night')), isEmpty);
  });

  group('a film for the night', () {
    test('is ordered at once, and nothing of it is loaded before it is made', () async {
      home.items['film']!['ImageTags'] = {'Primary': 'p'};
      home.addFile('/Items/film/Images/Primary', 20);
      await take('film');
      expect(nights.asked, ['GET /orders', 'POST /orders']);
      expect(nights.wishes, [copy().night!.toJson()]);
      final progress = ctx.of().sumUp(wish());
      expect((progress.phase, progress.problem, progress.received), (FetchPhase.waiting, null, 0));
      expect(ctx.of().nightOf(wish()), (
        count: 1,
        state: NightState.waiting,
        percent: 0,
        readyAt: DateTime.utc(2026, 1, 1, 4, 10),
        trouble: null,
      ));
      expect(ctx.of().nightOfItem(BaseItemDto(home.items['film']!))?.state, NightState.waiting);
      expect((isConverting(), loads().length), (false, 0));
      // What it is shown with is here meanwhile.
      expect(ctx.file('srv-Items-film-Images-Primary'), isNotNull);
    });

    test('is loaded by itself once it is made, and the server need not keep it any more', () async {
      await take('film');
      nights.orders['order1']!.addAll({'state': 'making', 'progress': 40});
      await ask();
      expect((stateOf(), ctx.of().nightOf(wish())?.percent, loads().length), (NightState.making, 40, 0));

      nights.make('order1', _bytes);
      await ask();
      expect(ctx.files, {matches(r'^srv-film-[0-9a-f]+\.mp4$')});
      expect(ctx.file(ctx.files.single), bytesOf(_bytes, seed: 7));
      expect((isConverting(), loads().length), (false, 1));
      expect(nights.orders, isEmpty);
      expect(nights.asked.last, 'DELETE /orders/order1');
      expect((copy().made?.codec, copy().made?.bitrate, copy().isAsPromised), ('h264', _bytes * 8 ~/ 18, false));
      expect(ctx.of().nightOf(wish()), isNull);
      expect(ctx.store.values.keys.where((key) => key.contains('night')), isEmpty);
      expect(ctx.of().findFile('film')?.source.id, 'film');

      final asked = nights.asked.length;
      await refresh();
      await ask();
      expect(nights.asked, hasLength(asked));
    });

    test('goes on after a break from the same byte, also in another run of the app', () async {
      await take('film');
      nights.make('order1', _bytes);
      home.source.cutAfter = 2000000;
      await ask();
      expect(ctx.of().sumUp(wish()).received, 2000000);
      expect(nights.orders, hasLength(1));

      await ctx.restart();
      home.source.cutAfter = null;
      await ctx.run(ctx.downloads.retry);
      await settle();
      expect(loads(), ['0 ${FakeNights.root}/orders/order1/file', startsWith('2000000 ')]);
      expect(ctx.file(ctx.files.single), bytesOf(_bytes, seed: 7));
      expect(nights.orders, isEmpty);
    });

    test('is known after a restart, and not ordered twice', () async {
      await take('film');
      await ctx.restart();
      expect((stateOf(), ctx.of().nightOf(wish())?.readyAt), (NightState.waiting, DateTime.utc(2026, 1, 1, 4, 10)));
      await refresh();
      expect(nights.asked.where((question) => question.startsWith('POST')), hasLength(1));
      expect(nights.orders, hasLength(1));
    });

    test('is ordered once the server is there', () async {
      final offer = await look('film');
      home.isAway = true;
      await ctx.run(() => ctx.of().add(offer, time: _night));
      await settle();
      expect((stateOf(), nights.orders.length), (NightState.untold, 0));
      home.isAway = false;
      await refresh();
      expect((stateOf(), nights.orders.length), (NightState.waiting, 1));
    });

    test('is there once when the server took it and nobody heard that', () async {
      nights.isUnheard = true;
      await take('film');
      expect((stateOf(), nights.orders.length), (NightState.untold, 1));
      await ctx.restart();
      await refresh();
      expect((stateOf(), nights.orders.keys.join()), (NightState.waiting, 'order1'));
    });

    test('is taken back when nobody wants it any more, also one that was taken and not heard of', () async {
      nights.isUnheard = true;
      await take('film');
      home.isAway = true;
      await ctx.run(ctx.of().removeAll);
      await ctx.restart();
      expect(nights.orders, hasLength(1));
      home.isAway = false;
      await refresh();
      expect(nights.orders, isEmpty);
      final asked = nights.asked.length;
      await refresh();
      expect(nights.asked, hasLength(asked));
    });

    test('is not kept there for ever when the line breaks as soon as it is here', () async {
      await take('film');
      nights
        ..isDeaf = true
        ..makeAll(_bytes);
      await ask();
      expect((ctx.of().sumUp(wish()).phase, nights.orders.length), (FetchPhase.done, 1));
      await ctx.restart();
      nights.isDeaf = false;
      await refresh();
      expect(nights.orders, isEmpty);
      final asked = nights.asked.length;
      await refresh();
      expect(nights.asked, hasLength(asked));
    });

    test('is made at once for whoever does not wait any longer', () async {
      await take('film');
      await ctx.run(() => ctx.of().bringNow(wish()));
      await settle();
      expect(nights.orders, isEmpty);
      expect((copy().night, copy().isNightOver, isConverting()), (null, false, true));
      expect(ctx.files, {matches(r'^srv-film-[0-9a-f]+\.mp4$')});
      expect(ctx.of().sumUp(wish()).phase, FetchPhase.done);
    });

    test('is ordered for whoever has it converted already and would rather wait', () async {
      home.source.breakAt = (piece: 2, after: 100);
      await take('film', time: DownloadTime.now);
      expect(ctx.of().sumUp(wish()).received, greaterThan(0));
      await take('film');
      final progress = ctx.of().sumUp(wish());
      expect((progress.received, progress.phase, stateOf()), (0, FetchPhase.waiting, NightState.waiting));
      expect(ctx.folder.files.keys.where((name) => name.endsWith('.part')), isEmpty);
    });

    test('has the sound that somebody chose', () async {
      await take('film', audioIndex: 2);
      expect((copy().audioIndex, nights.wishes.single['sound']), (2, 2));
    });

    test('waits for its turn and for the right network like all else', () async {
      final costly = PlainFetcher(
        background: testBackground,
        folder: ctx.folder,
        source: home.source,
        logger: ctx.logger,
        now: ctx.now,
        isLineCostly: () => true,
      );
      ctx.fetcher = costly;
      ctx.downloads = ctx.newDownloads();
      await ctx.open();
      await take('film');
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.of().sumUp(wish()).problem, FetchProblem.costlyNetwork);
      expect((loads().length, nights.orders.length, stateOf()), (0, 1, null));

      await ctx.run(() => ctx.of().allowCost(wish(), isAllowed: true));
      await settle();
      expect((ctx.files.length, nights.orders.length), (1, 0));
    });

    test('takes the place of what is here in another quality only once it is here itself', () async {
      await take('film', quality: Quality.best, time: DownloadTime.now);
      await take('film');
      expect(ctx.files, {'srv-film.mkv'});
      expect((playing(), stateOf()), ('srv-film.mkv', NightState.waiting));
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.files, hasLength(1));
      expect(playing(), endsWith('.mp4'));
    });

    test('is not loaded while somebody has it wait', () async {
      await take('film');
      await ctx.run(() => ctx.of().pause(wish(), isPaused: true));
      nights.make('order1', _bytes);
      await ask();
      expect((loads().length, nights.orders.length), (0, 1));
      await ctx.run(() => ctx.of().pause(wish(), isPaused: false));
      await settle();
      expect(ctx.files, hasLength(1));
    });

    test('goes with whoever signs out', () async {
      await take('film');
      await ctx.run(ctx.of().takeBackNights);
      expect(nights.orders, isEmpty);
    });

    test('goes with them also when nobody has heard that the server took it', () async {
      nights.isUnheard = true;
      await take('film');
      expect((stateOf(), nights.orders.length), (NightState.untold, 1));
      await ctx.run(ctx.of().takeBackNights);
      expect(nights.orders, isEmpty);
    });

    test('goes with them also before the server has said anything in this run of the app', () async {
      await take('film');
      await ctx.restart();
      await ctx.run(ctx.of().takeBackNights);
      expect(nights.orders, isEmpty);
    });
  });

  group('what becomes of an order', () {
    test('when the server does nothing of the kind any more: it is made while it is loaded, and says so', () async {
      await take('film');
      var ends = 0;
      ctx.of().nightsEnd.listen((_) => ends++);
      nights.isOn = false;
      await ask();
      expect((copy().night, copy().isNightOver, isConverting(), ends), (null, true, true, 1));
      expect(ctx.of().sumUp(wish()).phase, FetchPhase.done);
      final asked = nights.asked.length;
      await refresh();
      expect(nights.asked, hasLength(asked));
    });

    test('when our plugin is gone: the same', () async {
      await take('film');
      home.plugin = null;
      await refresh();
      expect((copy().night, copy().isNightOver, isConverting()), (null, true, true));
    });

    test('when only something before the server says 404, as while that starts: it stays', () async {
      await take('film');
      home.plugin = null;
      home.statuses['/Users/Me'] = 404;
      await ask();
      expect((stateOf(), copy().night == null, isConverting()), (NightState.waiting, false, false));

      home.statuses.clear();
      home.plugin = nights.answer;
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.files, hasLength(1));
    });

    test('when the server is only in trouble: it stays', () async {
      await take('film');
      for (final status in [424, 500, 502]) {
        home.statuses['${FakeNights.root}/orders'] = status;
        await ask();
        expect((stateOf(), copy().night == null, isConverting()), (NightState.waiting, false, false));
      }
    });

    for (final (said, state, hasWayOut) in [
      ('gone', NightState.gone, false),
      ('not_for_you', NightState.notForYou, false),
      ('failed', NightState.failed, true),
    ]) {
      test('when it says $said: nothing comes of it, and nobody asks for it all the time', () async {
        await take('film');
        nights.say('order1', said);
        await ask();
        expect((stateOf(), stateOf()!.hasWayOut, ctx.of().hasNights), (state, hasWayOut, false));
        expect((isConverting(), loads().length), (false, 0));
        final asked = nights.asked.length;
        await ask();
        expect(nights.asked, hasLength(asked));

        // Somebody may have the right again.
        nights.make('order1', _bytes);
        await refresh();
        expect(ctx.files, hasLength(1));
      });
    }

    test('when the right to download goes: it stays and says so, unless it is here already', () async {
      home.addSeries(episodes: 2);
      await take('film');
      await take('s1e1', quality: Quality.best, time: DownloadTime.now);
      expect(ctx.of().titles.map((title) => title.id), ['s1e1']);
      for (final id in ['film', 's1e1']) {
        home.items[id]!['CanDownload'] = false;
      }
      nights.say('order1', 'not_for_you');
      await refresh();
      expect([for (final wish in ctx.of().wishes) wish.item.id], ['film']);
      expect((stateOf(), ctx.of().titles.length, isConverting()), (NightState.notForYou, 0, false));

      home.items['film']!['CanDownload'] = true;
      nights.make('order1', _bytes);
      await refresh();
      expect(ctx.files, hasLength(1));
    });

    test('when the server makes nothing of the question: the others are ordered all the same', () async {
      addFilm('other');
      home.plugin = (request, token) => switch (request.body) {
        {'source': 'film'} => const ApiResponse(400),
        _ => nights.answer(request, token),
      };
      await take('film');
      await take('other');
      expect(
        [for (final wish in ctx.of().wishes) ctx.of().nightOf(wish)?.state],
        [NightState.impossible, NightState.waiting],
      );
    });

    test('when the server has another version instead: that is made in the same way', () async {
      await take('film');
      home.items['film']!['MediaSources'] = [
        {...fileOf('film'), 'Id': 'other'},
      ];
      await refresh();
      expect((stateOf(), nights.wishes.single['source'], isConverting()), (NightState.waiting, 'other', false));
    });

    test('when there is no room there: it goes on by itself', () async {
      await take('film');
      nights.say('order1', 'no_room');
      await ask();
      expect((stateOf(), ctx.of().hasNights), (NightState.noRoom, true));
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.files, hasLength(1));
    });

    test('when it has failed: somebody can have it tried again', () async {
      await take('film');
      nights.say('order1', 'failed');
      await ask();
      await ctx.run(() => ctx.of().orderAgain(wish()));
      expect((stateOf(), nights.orders.keys.join()), (NightState.waiting, 'order1'));
    });

    test('when the file is another one: it is ordered anew, with the track that it has now', () async {
      await take('film', audioIndex: 1);
      final name = wish().titles.single;
      home.items['film']!['MediaSources'] = [
        {
          ...fileOf('film', bytes: 700000),
          'MediaStreams': [
            {'Type': 'Subtitle', 'Codec': 'srt', 'Index': 0},
            for (final stream in (fileOf('film')['MediaStreams']! as List<Object?>).cast<Map<String, Object?>>())
              {...stream, 'Index': (stream['Index']! as int) + 1},
          ],
        },
      ];
      nights.say('order1', 'changed');
      await ask();
      expect(wish().titles.single.mediaSources.single.size, isNot(name.mediaSources.single.size));
      expect((nights.orders.keys.join(), nights.wishes.single['sound']), ('order2', 2));
      expect((stateOf(), copy().night?.sound), (NightState.waiting, 2));
    });

    test('when nobody has fetched it for so long that the server has forgotten it: it is ordered anew', () async {
      await take('film');
      nights.orders.clear();
      await ask();
      expect((stateOf(), nights.orders.keys.join()), (NightState.waiting, 'order2'));
    });

    test('when the server has lost what it had made: it is made again', () async {
      await take('film');
      nights.make('order1', _bytes);
      home.source.cutAfter = 2000000;
      await ask();
      nights.say('order1', 'waiting');
      home.source
        ..cutAfter = null
        ..statuses['${FakeNights.root}/orders/order1/file'] = 409;
      await ctx.run(ctx.downloads.retry);
      await settle();
      expect(stateOf(), NightState.waiting);
      home.source.statuses.clear();
      nights.make('order1', _bytes - 5);
      await ask();
      expect(ctx.file(ctx.files.single), bytesOf(_bytes - 5, seed: 7));
    });

    group('when it was made anew while the app was closed', () {
      setUp(() async {
        await take('film');
        nights.make('order1', _bytes);
        home.source.cutAfter = 2000000;
        await ask();
        expect(ctx.of().sumUp(wish()).received, 2000000);
        home.source.cutAfter = null;
        // Whoever asks on and on would never end.
        home.hold = (_) {
          home.isAway |= home.requests.length > 200;
          return null;
        };
      });

      for (final (name, bytes) in [('of the same length', _bytes), ('shorter', _bytes - 5), ('longer', _bytes + 5)]) {
        test('and is $name: nothing of the one before is in there', () async {
          nights.make('order1', bytes, seed: 9);
          await ctx.restart();
          await refresh();
          expect((ctx.files.length, home.isAway), (1, false));
          expect(ctx.file(ctx.files.single), bytesOf(bytes, seed: 9));
          expect((nights.orders.length, ctx.of().sumUp(wish()).phase), (0, FetchPhase.done));
          expect(ctx.folder.files.keys.where((name) => name.endsWith('.part')), isEmpty);
        });
      }

      test('and is not as long as the server says: nobody asks for it on and on', () async {
        nights.make('order1', _bytes, seed: 9);
        nights.orders['order1']!['size'] = _bytes - 5;
        await ctx.restart();
        await refresh();
        expect((ctx.files.length, home.isAway), (0, false));
        expect(ctx.of().sumUp(wish()).problem, FetchProblem.changed);
      });

      test('and nobody has heard of that yet: the server hands out no other one', () async {
        nights.make('order1', _bytes, seed: 9);
        await ctx.restart();
        await settle();
        expect(ctx.file(ctx.files.single), bytesOf(_bytes, seed: 9));
      });
    });

    test('when it is on a card that is not in the device: the server hears that it is here', () async {
      await take('film');
      nights.make('order1', _bytes);
      await ask();
      final name = ctx.files.single;
      final bytes = ctx.folder.files.remove(name)!;
      ctx.folder.away.add(name);
      await ctx.run(ctx.downloads.recount);
      await refresh();
      expect((nights.orders.length, stateOf()), (0, null));
      expect(ctx.of().sumUp(wish()).problem, FetchProblem.placeGone);
      ctx.folder
        ..away.clear()
        ..files[name] = bytes;
      await ctx.run(ctx.downloads.recount);
      expect(ctx.of().sumUp(wish()).phase, FetchPhase.done);
    });
  });

  group('what the server does not take', () {
    test('is asked for again only when somebody opens the app', () async {
      nights.refusal = 'impossible';
      await take('film');
      expect((stateOf(), stateOf()!.isStuck, isConverting()), (NightState.impossible, true, false));
      final asked = nights.asked.length;
      await ask();
      expect(nights.asked, hasLength(asked));
      nights.refusal = null;
      await refresh();
      expect(stateOf(), NightState.waiting);
    });

    test('is no reason to ask for all the others when there are too many', () async {
      addEpisodes(5);
      nights.most = 2;
      await take('season1', kind: DownloadKind.whole);
      expect(nights.orders, hasLength(2));
      expect(nights.asked.where((question) => question.startsWith('POST')), hasLength(3));
      final progress = ctx.of().nightOf(wish())!;
      expect((progress.count, progress.state, progress.trouble), (5, NightState.waiting, NightState.tooMany));

      nights.makeAll(1000);
      await ask();
      await refresh();
      nights.makeAll(1000);
      await refresh();
      await refresh();
      nights.makeAll(1000);
      await refresh();
      expect((ctx.of().sumUp(wish()).here, nights.orders.length), (5, 0));
    });
  });

  group('several at once', () {
    test('are ordered in their order, and each is loaded as soon as it is made', () async {
      addEpisodes(3);
      await take('season1', kind: DownloadKind.whole);
      expect([for (final wish in nights.wishes) wish['source']], ['s1e1', 's1e2', 's1e3']);
      nights.orders['order2']!['readyAt'] = '2026-01-02T04:10:00+00:00';
      nights.make('order1', 1000);
      await ask();
      final progress = ctx.of().sumUp(wish());
      expect((progress.here, progress.count, progress.phase), (1, 3, FetchPhase.waiting));
      expect(ctx.of().nightOf(wish()), (
        count: 2,
        state: NightState.waiting,
        percent: 0,
        readyAt: DateTime.utc(2026, 1, 2, 4, 10),
        trouble: null,
      ));
      expect(nights.orders.keys, ['order2', 'order3']);
    });

    for (final time in DownloadTime.values) {
      test('that come next are for the night, when the first ones came ${time.name}', () async {
        addEpisodes(5);
        await take('series', kind: DownloadKind.next, time: time);
        nights.makeAll(1000);
        await ask();
        expect((ctx.of().sumUp(wish()).here, isConverting()), (3, time == DownloadTime.now));

        final converted = home.source.pieces.length;
        home.mark('s1e1', {'Played': true});
        await refresh();
        expect([for (final wish in nights.wishes) wish['source']], ['s1e4']);
        expect(home.source.pieces, hasLength(converted));
      });
    }

    test('that come next come at once where the server makes none beforehand any more', () async {
      addEpisodes(5);
      await take('series', kind: DownloadKind.next);
      nights.makeAll(1000);
      await ask();
      nights.isOn = false;
      home.mark('s1e1', {'Played': true});
      await refresh();
      expect((ctx.of().sumUp(wish()).here, nights.orders.length, isConverting()), (4, 0, true));
    });

    test('that nobody wants any more are taken back, once no more are to be ready', () async {
      addEpisodes(5);
      await take('series', kind: DownloadKind.next);
      nights.makeAll(1000);
      await ask();
      home.mark('s1e1', {'Played': true});
      await refresh();
      expect(nights.orders, hasLength(1));
      await ctx.run(() => ctx.of().keepReady(wish(), 0));
      await settle();
      expect((nights.orders.length, ctx.of().sumUp(wish()).here, wish().titles.length), (0, 3, 3));
    });

    test('of two people on this device are made once each, and one that is here is enough for both', () async {
      await take('film');
      await take('film', by: 'ben', time: DownloadTime.now);
      expect(ctx.files, hasLength(1));
      expect(ctx.of().sumUp(wish()).phase, FetchPhase.done);
      expect(nights.orders, isEmpty);
    });

    test('of two people are not made once more for the one who wants it now', () async {
      await take('film');
      await ctx.run(() => ctx.of().pause(wish(), isPaused: true));
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.files, isEmpty);
      await take('film', by: 'ben', time: DownloadTime.now);
      expect((ctx.files.length, loads().length, isConverting()), (1, 1, false));
    });

    test('of two people are no reason to begin anew what comes already for the one who wants it now', () async {
      home.source.breakAt = (piece: 2, after: 100);
      await take('film', by: 'ben', time: DownloadTime.now);
      await take('film');
      nights.make('order1', _bytes);
      await ask();

      home.source.breakAt = null;
      await ctx.run(ctx.downloads.retry);
      await settle();
      expect(home.source.pieces.where((piece) => piece == 0), hasLength(1));
      expect((ctx.files.length, loads().length, nights.orders.length), (1, 0, 0));
      expect(ctx.of().sumUp(wish()).phase, FetchPhase.done);
    });

    test('of two people who both wait belong to each of them', () async {
      await take('film');
      await take('film', by: 'ben');
      expect([for (final order in nights.orders.values) order['by']], ['ann', 'ben']);
      nights.make('order2', _bytes);
      await ask();
      expect((ctx.files.length, loads().length, nights.orders.length), (1, 1, 0));
    });

    test('of two people take nothing away that plays for the one who may not have it made any more', () async {
      await take('film', quality: Quality.best, time: DownloadTime.now);
      await take('film');
      await take('film', by: 'ben');
      nights
        ..say('order1', 'not_for_you')
        ..make('order2', _bytes);
      await ask();
      expect(ctx.files, hasLength(2));
      expect((playing(), stateOf()), ('srv-film.mkv', NightState.notForYou));
    });
  });

  group('of two people who want the same, somebody whose right to download goes', () {
    setUp(() async {
      await take('film');
      await take('film', by: 'ben');
      home.refused['ann'] = {'film'};
      nights
        ..say('order1', 'not_for_you')
        ..make('order2', _bytes);
      await ask();
    });

    test('has nothing of what comes for the other one', () async {
      expect(ctx.of('ben').findFile('film')?.source.id, 'film');
      expect(ctx.of('ben').sumUp(wish('ben')).phase, FetchPhase.done);

      expect((ctx.of().findFile('film'), ctx.of().titles.length, ctx.of().listHere(wish()).length), (null, 0, 0));
      expect(ctx.of().findHere(wish().titles.single), isNull);
      final progress = ctx.of().sumUp(wish());
      expect((progress.here, progress.received, progress.phase), (0, 0, FetchPhase.waiting));
      expect((stateOf(), ctx.of().size), (NightState.notForYou, 0));
    });

    test('has nothing of it after a restart either, and still reads why', () async {
      home.isAway = true;
      await ctx.restart();
      await settle();
      expect((ctx.of().findFile('film'), stateOf()), (null, NightState.notForYou));
      home.isAway = false;
      await refresh();
      expect((ctx.of().findFile('film'), stateOf()), (null, NightState.notForYou));
    });

    test('has it as soon as they may again', () async {
      home.refused.clear();
      nights.say('order1', 'waiting');
      await refresh();
      expect(ctx.of().findFile('film')?.source.id, 'film');
      expect((ctx.of().sumUp(wish()).phase, stateOf()), (FetchPhase.done, null));
      expect((nights.orders.length, loads().length), (0, 1));
    });

    test('has it when they take it anew as soon as they may again, before the server says anything more', () async {
      home.refused.clear();
      home.plugin = (_, _) => throw const ServerUnreachable('cut');
      await take('film', time: DownloadTime.now);
      expect(ctx.of().findFile('film')?.source.id, 'film');
      expect((ctx.of().sumUp(wish()).phase, isConverting()), (FetchPhase.done, false));
    });

    test('keeps no file here that nobody else wants any more', () async {
      await ctx.run(ctx.of('ben').removeAll);
      await settle();
      expect((ctx.files.length, stateOf()), (0, NightState.notForYou));
    });
  });

  group('while nobody looks at the app', () {
    late DateTime start;

    setUp(() {
      ctx.downloads.isSeen = () => false;
      start = ctx.now();
      nights.readyAt = start.add(const Duration(hours: 3));
    });

    /// In how many minutes.
    int? next() => ctx.downloads.findNextNight()?.difference(start).inMinutes;

    test('nobody asks again when nothing is to come', () async {
      expect(next(), isNull);
      await take('film', time: DownloadTime.now);
      expect(next(), isNull);
    });

    test('the server is asked again a little after the film should be ready', () async {
      await take('film');
      expect(next(), inInclusiveRange(185, 195));
    });

    test('the time goes by whole steps, so that the device hears of few of them', () async {
      await take('film');
      expect(ctx.downloads.findNextNight()!.millisecondsSinceEpoch % nightAskStep.inMilliseconds, 0);
    });

    test('of several the first one counts, and nobody asks twice within half an hour', () async {
      addFilm('other');
      await take('film');
      nights.readyAt = start.add(const Duration(minutes: 1));
      await take('other');
      expect(next(), inInclusiveRange(30, 40));
    });

    for (final (name, change) in [
      ('does not answer', () => home.isAway = true),
      ('cannot say when', () => nights.say('order1', 'no_room')),
    ]) {
      test('a server that $name is asked again after a longer while', () async {
        await take('film');
        change();
        await ask();
        expect(next(), inInclusiveRange(120, 130));
      });
    }

    for (final (name, hasWatched) in [('nothing else', false), ('what was watched here, too', true)]) {
      test('an app that was begun anew leaves a server alone that does not answer, and is to hear $name', () async {
        nights.readyAt = start.subtract(const Duration(hours: 1));
        await take('film');
        if (hasWatched) {
          await ctx.run(() => ctx.of().note('film', (note) => note.mark(isPlayed: true, now: start), isTold: false));
        }
        home.isAway = true;
        await ctx.restart();
        ctx.downloads.isSeen = () => false;
        await refresh();
        expect(next(), inInclusiveRange(120, 130));
        home.isAway = false;
        await refresh();
        expect(next(), inInclusiveRange(30, 40));
      });
    }

    test('nobody asks for what comes to nothing, or for what somebody has wait', () async {
      await take('film');
      await ctx.run(() => ctx.of().pause(wish(), isPaused: true));
      expect(next(), isNull);
      await ctx.run(() => ctx.of().pause(wish(), isPaused: false));
      expect(next(), isNotNull);
      nights.say('order1', 'failed');
      await ask();
      expect(next(), isNull);
    });

    group('and others of a series are to come once these were watched', () {
      /// Local hours, as people sleep by those.
      DateTime at(int hour, [int minute = 0]) => DateTime(start.year, start.month, start.day, hour, minute);

      /// Has the server last asked at that time.
      Future<void> askAt(DateTime time) async {
        await ctx.time.pass(time.difference(ctx.now()));
        await ctx.run(ctx.of().refresh);
      }

      setUp(() async {
        nights.isOn = false;
        await ctx.time.pass(at(0).add(const Duration(days: 1)).difference(ctx.now()));
        start = ctx.now();
        addEpisodes(5);
        await take('series', kind: DownloadKind.next, quality: Quality.best, time: DownloadTime.now);
      });

      test('the server is asked in the evening, and every two hours until the morning', () async {
        for (final (asked, expected) in [
          (at(9), at(22)),
          (at(19, 40), at(22)),
          (at(22), at(24)),
          (at(23, 30), at(25, 30)),
          (at(27), at(29)),
          (at(29), at(46)),
        ]) {
          await askAt(asked);
          expect(ctx.downloads.findNextNight(), expected, reason: 'after $asked');
        }
      });

      test('a server that does not answer is asked again after two hours', () async {
        await askAt(at(22));
        home.isAway = true;
        await askAt(at(24));
        expect(ctx.downloads.findNextNight(), at(26));
      });

      test('what is about ready goes first', () async {
        nights
          ..isOn = true
          ..readyAt = at(22, 50).toUtc();
        await askAt(at(22));
        await take('film');
        expect(ctx.downloads.findNextNight(), at(23));
      });

      test('nobody asks for whoever wants no more, has them wait, or may only watch for so long each day', () async {
        await askAt(at(12));
        await ctx.run(() => ctx.of().pause(wish(), isPaused: true));
        expect(ctx.downloads.findNextNight(), isNull);
        await ctx.run(() => ctx.of().pause(wish(), isPaused: false));
        expect(ctx.downloads.findNextNight(), isNotNull);
        ctx.isTimeLimited = true;
        expect(ctx.downloads.findNextNight(), isNull);
        ctx.isTimeLimited = false;
        await ctx.run(() => ctx.of().keepReady(wish(), 0));
        expect(ctx.downloads.findNextNight(), isNull);
      });
    });

    test('what is made counts as unseen until somebody looks, also when the app was ended meanwhile', () async {
      await take('film');
      expect(ctx.downloads.unseen, isEmpty);
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.downloads.unseen, ctx.files);

      await ctx.restart();
      final title = wish().titles.single;
      expect(ctx.downloads.unseen, ctx.files);
      expect(ctx.of().isUnseen(title), isTrue);
      await ctx.run(ctx.downloads.see);
      expect(ctx.downloads.unseen, isEmpty);
      expect(ctx.of().isUnseen(title), isFalse);
      await ctx.restart();
      expect(ctx.downloads.unseen, isEmpty);
    });

    test('what is made waits for power, goes on from there, and comes at once when somebody looks', () async {
      final held = Completer<void>();
      home.source.hold = () => held.isCompleted ? null : held.future;
      var hasPower = false;
      ctx.downloads.mayLoadUnseen = () => hasPower;
      Future<void> change({required bool to}) async {
        hasPower = to;
        await ctx.run(ctx.downloads.settle);
        await settle();
      }

      FetchReport report() => ctx.of().reportOf(wish().titles.single);
      await take('film');
      nights.make('order1', _bytes);
      await ask();
      expect((report().phase, loads().length), (FetchPhase.waiting, 0));
      expect(ctx.of().isUnseen(wish().titles.single), isTrue);
      expect(ctx.downloads.arrivals, isEmpty);

      await change(to: true);
      expect((report().phase, loads().length), (FetchPhase.running, 1));
      await change(to: false);
      expect((report().phase, loads().length), (FetchPhase.waiting, 1));

      held.complete();
      ctx.downloads.isSeen = () => true;
      await ctx.run(ctx.downloads.see);
      await settle();
      expect((report().phase, loads().length), (FetchPhase.done, 2));
    });

    test('nothing has to wait first when somebody opens the app without power', () async {
      ctx.downloads.mayLoadUnseen = () => false;
      await take('film');
      nights.make('order1', _bytes);
      await ask();
      ctx.fetcher = ctx.newFetcher();
      ctx.downloads = ctx.newDownloads()..mayLoadUnseen = () => false;
      await ctx.open();
      await settle();
      expect((ctx.files.length, loads().length), (1, 1));
    });

    test('what somebody has come at once waits for no power', () async {
      ctx.downloads.mayLoadUnseen = () => false;
      await take('film', time: DownloadTime.now);
      expect(ctx.files, hasLength(1));
    });

    test('people are told once of what has come, also by an app that begins anew', () async {
      addFilm('other');
      await take('film');
      await take('other');
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.downloads.arrivals, ctx.files);
      await ctx.restart();
      expect(ctx.downloads.arrivals, ctx.files);
      await ctx.downloads.noteAnnounced(ctx.downloads.arrivals);
      expect(ctx.downloads.arrivals, isEmpty);

      await ctx.restart();
      ctx.downloads.isSeen = () => false;
      expect(ctx.downloads.arrivals, isEmpty);
      nights.make('order2', _bytes);
      await ask();
      expect((ctx.downloads.arrivals.length, ctx.downloads.unseen.length), (1, 2));
      await ctx.downloads.noteAnnounced(ctx.downloads.arrivals);
      expect(ctx.downloads.arrivals, isEmpty);

      await ctx.run(ctx.downloads.see);
      expect(ctx.downloads.arrivals, isEmpty);
      expect(ctx.store.values.keys.where((key) => key.startsWith('downloads_')), isEmpty);
    });

    test('what the server does not make any more comes as unseen, too', () async {
      final held = Completer<void>();
      home.source.hold = () => held.isCompleted ? null : held.future;
      await take('film');
      nights.isOn = false;
      await refresh();
      expect(copy().isNightOver, isTrue);
      final title = wish().titles.single;
      expect((ctx.of().isUnseen(title), ctx.of().reportOf(title).phase), (true, FetchPhase.running));
      held.complete();
      await settle();
      expect(ctx.of().unseenHere, hasLength(1));
    });

    test('what is here already, or was never for the night, is not', () async {
      ctx.downloads.isSeen = () => true;
      await take('film');
      nights.make('order1', _bytes);
      await ask();
      addFilm('other');
      await take('other', by: 'ben', time: DownloadTime.now);
      final other = wish('ben').titles.single;
      await ctx.run(ctx.of('ben').removeAll);
      ctx.downloads.isSeen = () => false;
      final own = wish().titles.single;
      final now = withFile(own, copy().withoutNight().describe(own.mediaSources.first));
      await ctx.run(() => ctx.downloads.change('srv/ann', wish().key, (wish) => wish.copyWith(titles: [now, other])));
      await settle();
      expect((ctx.files.length, ctx.downloads.unseen.length), (2, 0));
    });

    test('nor is what somebody else has come already, because they did not want to wait', () async {
      final held = Completer<void>();
      home.source.hold = () => held.isCompleted ? null : held.future;
      await take('film', by: 'ben', time: DownloadTime.now);
      await take('film');
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.downloads.unseen, isEmpty);
      held.complete();
      await settle();
    });

    test('nothing is unseen that is made while somebody looks, or taken away again', () async {
      addFilm('other');
      await take('film');
      await take('other');
      ctx.downloads.isSeen = () => true;
      nights.make('order1', _bytes);
      await ask();
      expect(ctx.downloads.unseen, isEmpty);

      ctx.downloads.isSeen = () => false;
      nights.make('order2', _bytes);
      await ask();
      expect(ctx.downloads.unseen, hasLength(1));
      await ctx.run(() => ctx.of().remove(ctx.of().wishes.last));
      expect(ctx.downloads.unseen, isEmpty);
    });

    test('an episode that the app has found by itself does not wait for a moment of its own', () async {
      final fetcher = ctx.newFetcher()..holdUnasked(isHeld: true);
      ctx.fetcher = fetcher;
      ctx.downloads = ctx.newDownloads()..isSeen = () => false;
      await ctx.open();
      addEpisodes(3);
      await take('series', kind: DownloadKind.next);
      await ctx.run(
        () => ctx.downloads.change('srv/ann', wish().key, (wish) => wish.copyWith(unasked: {wish.titles.last.id!})),
      );
      nights.makeAll(3000);
      await ask();
      expect(ctx.files, hasLength(3));
    });
  });

  group('before somebody says yes', () {
    OfferDraft draftOf(List<String> ids) => OfferDraft(
      here: ctx.of(),
      items: [for (final id in ids) BaseItemDto(home.items[id]!)],
      canShrink: (_) => true,
      logger: ctx.logger,
      videos: _small,
    );

    Future<OfferDraft> begin(List<String> ids) async {
      final draft = draftOf(ids);
      await ctx.run(draft.ask);
      await ctx.run(draft.foretellNight);
      return draft;
    }

    test('it is said when it would be ready, and nothing is ordered', () async {
      final draft = await begin(['film']);
      expect((draft.canWait, draft.nightCount, draft.night?.readyAt), (true, 1, DateTime.utc(2026, 1, 1, 4, 10)));
      expect(nights.orders, isEmpty);
      await ctx.run(draft.foretellNight);
      expect(nights.asked, ['POST /forecast']);
      await ctx.run(() => draft.add(time: _night));
      expect(nights.orders, hasLength(1));
    });

    test('of several, it is asked of the first', () async {
      addFilm('other');
      final draft = await begin(['film', 'other']);
      expect((draft.canWait, draft.nightCount), (true, 2));
      expect(nights.asked, ['POST /forecast']);
    });

    test('of the next episodes only those are asked about that do not come with their season', () async {
      addEpisodes(3);
      await take('season1', kind: DownloadKind.whole, quality: Quality.best);
      await ctx.run(() => ctx.of().removeTitles({'s1e2'}));
      final draft = await begin(['series']);
      expect((draft.canWait, draft.nightCount), (true, 1));
      expect(nights.foretold.single['source'], 's1e2');
      await ctx.run(() => draft.add(time: _night));
      await settle();
      expect([for (final wish in nights.wishes) wish['source']], ['s1e2']);
    });

    test('there is nothing to wait for where the file comes as it is', () async {
      final draft = draftOf(['film']);
      await ctx.run(() => draft.chooseQuality(OfferPart.videos, Quality.best));
      expect(draft.canWait, isFalse);
      await ctx.run(draft.foretellNight);
      expect(nights.asked, isEmpty);
    });

    test('nobody is offered what the server says no to', () async {
      nights.refusal = 'impossible';
      expect((await begin(['film'])).canWait, false);
      nights
        ..refusal = null
        ..isOn = false;
      var ends = 0;
      ctx.of().nightsEnd.listen((_) => ends++);
      expect(((await begin(['film'])).canWait, ends), (false, 1));
    });

    group('and the film is here already', () {
      setUp(() => take('film', time: DownloadTime.now));

      test('there is nothing to wait for, as it is', () async {
        final draft = await begin(['film']);
        expect((draft.canWait, draft.nightCount), (false, 0));
        await ctx.run(() async => draft.chooseSound(1));
        await ctx.run(draft.foretellNight);
        expect((draft.canWait, nights.foretold.length), (false, 0));
      });

      test('another sound can be made while nobody watches', () async {
        final draft = await begin(['film']);
        await ctx.run(() async => draft.chooseSound(2));
        // Nobody waits for the server to say so.
        expect(draft.canWait, isTrue);
        await ctx.run(draft.foretellNight);
        expect((draft.canWait, draft.nightCount, draft.night?.state), (true, 1, NightState.waiting));
        await ctx.run(() => draft.add(time: _night));
        expect(nights.wishes.single['sound'], 2);
        expect(nights.foretold, nights.wishes);
      });

      test('another version can be, too', () async {
        home.items['film']!['MediaSources'] = [fileOf('film'), fileOf('other', bytes: 1800000)];
        final draft = await begin(['film']);
        draft.chooseVersion(draft.files.last);
        await ctx.run(draft.foretellNight);
        expect((draft.canWait, draft.nightCount), (true, 1));
        await ctx.run(() => draft.add(time: _night));
        expect(nights.wishes.single['source'], 'other');
        expect(nights.foretold, nights.wishes);
      });
    });

    test('of several that take the place of copies, it is asked about the version of the first', () async {
      addFilm('second');
      for (final id in ['film', 'second']) {
        home.items[id]!['MediaSources'] = [fileOf(id), fileOf('$id-large', bytes: 1800000)];
        home.addFile('/Items/$id-large/Download', 1800000);
        await ctx.run(() async {
          final person = ctx.of();
          final offer = await person.look(BaseItemDto(home.items[id]!), DownloadKind.title);
          await person.add(offer, file: offer.titles.single.files.last.source);
        });
        await settle();
      }
      final draft = OfferDraft(
        here: ctx.of(),
        items: [
          for (final id in ['film', 'second']) BaseItemDto(home.items[id]!),
        ],
        canShrink: (_) => true,
        logger: ctx.logger,
        videos: _small,
        replacing: ctx.of().titles,
      );
      await ctx.run(draft.ask);
      await ctx.run(draft.foretellNight);
      await ctx.run(() => draft.add(time: _night));
      await settle();
      expect([for (final wish in nights.wishes) wish['source']], ['film-large', 'second-large']);
      expect(nights.foretold.single, nights.wishes.first);
    });

    group('and only one of the sounds needs no right that they lack', () {
      setUp(() {
        final [picture, first, second] = (fileOf('film')['MediaStreams']! as List<Object?>)
            .cast<Map<String, Object?>>();
        home.items['film']!['MediaSources'] = [
          {
            ...fileOf('film'),
            'Container': 'avi',
            'MediaStreams': [
              picture,
              {...first, 'Codec': 'dts'},
              second,
            ],
          },
        ];
        home.policy = {'EnableAudioPlaybackTranscoding': false};
        ctx.findSound = (_, _, _) => 1;
      });

      test('that one can be made while nobody watches', () async {
        final draft = await begin(['film']);
        expect((draft.canCome, draft.canWait, draft.file?.sounds.join()), (false, false, '2'));
        await ctx.run(() async => draft.chooseSound(2));
        await ctx.run(draft.foretellNight);
        expect((draft.canCome, draft.canWait, draft.night?.state), (true, true, NightState.waiting));
        await ctx.run(() => draft.add(time: _night));
        expect(nights.wishes.single['sound'], 2);
        expect(nights.foretold, nights.wishes);
      });

      test('nobody asks about that where the server makes nothing then', () async {
        ctx.store.values.remove('srv/ann/plugin');
        final draft = await begin(['film']);
        final asked = home.requests.length;
        await ctx.run(() async => draft.chooseSound(2));
        await ctx.run(draft.foretellNight);
        expect((draft.canCome, draft.canWait, home.requests.length), (true, false, asked));
      });
    });

    test('it can be ordered all the same when nobody says when it is ready', () async {
      final draft = draftOf(['film']);
      await ctx.run(draft.ask);
      home.isAway = true;
      await ctx.run(draft.foretellNight);
      expect((draft.canWait, draft.night), (true, null));
    });
  });

  test('an order says what the examples of the plugin say', () {
    final says = _example('waiting')['says']! as Map<String, Object?>;
    final order = NightOrder((says['orders']! as List<Object?>).single! as Map<String, Object?>);
    expect(
      (order.id, order.state, order.progress, order.size, order.readyAt),
      ('7c1e0a9b8d6f4e2c9a1b3c5d7e9f0a2b', NightState.waiting, 0, 90000000, DateTime.utc(2026, 12, 28, 0, 1)),
    );
    expect(order.facts, const StreamFacts(codec: 'h264', width: 1280, height: 532, bitrate: 4000000));
    final states = _example('states').keys.toSet().difference({'off', 'unknown'});
    expect(states.difference({for (final state in NightState.values) state.word}), isEmpty);
    // A word of a later time.
    expect(const NightOrder({'state': 'resting'}).state, NightState.waiting);
  });
}
