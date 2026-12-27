import 'dart:async';
import 'dart:convert';

import 'package:cast/cast.dart';
import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'cast_context.dart';

/// What the app and the page say to each other. The page is tried with the same file.
final _words = jsonDecode(readFile('../../tool/cast_page_words.json')) as Json;
final _appWords = _words['app']! as Json;

/// A test on a device that knows our own page, by an app that does. It is about our own line as well.
void checkOurs(String description, Future<void> Function(CastContext ctx) body) =>
    check(description, body, ownPage: 'ours');

/// The same about nothing but our page, so it has to come out the same without any line, and with Google.
void checkPage(String description, Future<void> Function(CastContext ctx) body) {
  checkOurs(description, body);
  check(
    '$description, without any line',
    (ctx) async {
      await body(ctx);
      expect(ctx.lines, 0);
    },
    ownPage: 'ours',
    path: CastPath.other,
  );
  check(
    '$description, with Google',
    (ctx) async {
      await body(ctx);
      final words = [for (final device in ctx.devices.values) ...device.asked.map((message) => message.words)];
      expect(words.where((words) => words?['type'] == 'LAUNCH' && words?['appId'] == 'ours'), isEmpty);
    },
    ownPage: 'ours',
    path: CastPath.google,
  );
}

const _hub = (
  id: 'den',
  name: 'Den',
  model: 'Google Nest Hub',
  address: '192.168.1.7',
  port: 8009,
  hasPicture: true,
  playing: '',
);

void main() {
  test('every word is as the page takes it', () {
    final sender = CastSender(
      server: Uri.parse('https://films.example.org/jellyfin'),
      serverId: 's',
      userId: '5a1e',
      token: 'a-token-for-this-device',
      device: 'Living room TV',
      deviceId: '5a1e-cast',
      bitrate: 100000000,
    );
    const wishes = CastWishes(
      skip: {
        MediaSegmentType.intro: SegmentAction.ask,
        MediaSegmentType.outro: SegmentAction.ask,
        MediaSegmentType.recap: SegmentAction.skip,
        MediaSegmentType.commercial: SegmentAction.skip,
        MediaSegmentType.preview: SegmentAction.none,
      },
      language: 'en-GB',
    );

    final load = writeLoad(
      run: '5f2c',
      sender: sender,
      version: '1.2.3',
      items: ['a1', 'b2', 'c3'],
      index: 1,
      from: const Duration(milliseconds: 62500),
      tracks: const TrackChoice(sourceId: 'b2', audioIndex: 2, subtitleIndex: noSubtitles),
      wishes: wishes,
    );

    expect(load, _appWords['LOAD']);
  });

  test('reads all that the page says', () {
    final state = EveryfinState.read((namespace: everyfinNamespace, words: _words['page']! as Json))!;

    expect((state.run, state.phase, state.index, state.itemId), ('5f2c', EveryfinPhase.playing, 1, 'b2'));
    expect(state.trouble, null);
    expect(state.offer, MediaSegmentType.intro);
    expect((state.isTold, state.phones), (true, 2));
    expect((state.tracks.sourceId, state.tracks.audioIndex, state.tracks.subtitleIndex), ('b2', 2, noSubtitles));
    expect((state.place, state.end), (const Duration(milliseconds: 62500), const Duration(milliseconds: 1800500)));
    expect(state.items, ['a1', 'b2', 'c3']);
    expect(state.streams!.single['DisplayTitle'], 'English - AAC - Stereo');
  });

  test('a page that is newer than this app says something that it can still show, unless it speaks otherwise', () {
    EveryfinState? read({required int version}) => EveryfinState.read((
      namespace: everyfinNamespace,
      words: {'type': 'state', 'version': version, 'run': 'a', 'phase': 'dreaming', 'offer': 'Next', 'at': 'soon'},
    ));

    final state = read(version: 2)!;
    expect((state.phase, state.offer, state.place), (EveryfinPhase.opening, null, Duration.zero));
    expect(read(version: 1), isNull);
    expect(read(version: 3), isNull);
  });

  group('without a page of ours', () {
    test('the app names one as Google does', () {
      expect(everyfinCastPage, matches(RegExp(r'^[0-9A-F]{8}$')));
    });

    check('everything is as it was, also on a device that would know one', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);

      expect(ctx.lines, 1);
      expect(ctx.deviceWords(), isNot(contains('GET_APP_AVAILABILITY')));
      expect(ctx.pages.length, 1);
      expect(ctx.ourPages, isEmpty);
      expect(ctx.told, ['PlayNow']);
      final kept = ctx.store.values.entries.singleWhere((entry) => entry.key.endsWith('/castDevice')).value;
      expect(jsonDecode(kept), isNot(contains('run')));
    }, ownPage: '');
  });

  group('what somebody else has cast', () {
    checkPage('has its remote here once the device is chosen, and goes on', (ctx) async {
      await ctx.playElsewhere(['b', 'c']);

      expect(await ctx.cast(), isTrue);

      expect((ctx.remote.item!.id, ctx.remote.item!.name, ctx.remote.isTheirs), ('b', 'Film b', true));
      expect((ctx.remote.isPlaying, ctx.remote.isWaiting), (true, false));
      expect(ctx.remote.position, greaterThan(second * 3));
      expect(ctx.remote.duration, minute * 40);
      expect(ctx.remote.audioStreams, hasLength(2));
      expect(ctx.questions, isEmpty);
      expect(ctx.ours.play['credentials'], 'token-of-u2');
      expect(ctx.tokens, isNot(contains('cast-token-1')));
      expect(ctx.news, ['connecting', 'ready']);
    });

    checkPage('can be paused, moved, turned down and stopped, and has other tracks', (ctx) async {
      await ctx.playElsewhere(['b']);
      await ctx.cast();

      unawaited(ctx.remote.pause());
      await ctx.time.pass(second);
      expect(ctx.ours.phase, 'paused');
      unawaited(ctx.remote.seekTo(minute * 20));
      unawaited(ctx.remote.setVolume(20));
      unawaited(ctx.remote.selectAudio(2));
      await ctx.time.pass(second * 2);
      expect(ctx.ours.place, greaterThanOrEqualTo(20 * 60));
      expect((ctx.device.level, ctx.ours.audio), (0.2, 2));

      unawaited(ctx.remote.stop());
      await ctx.time.pass(second);
      expect(ctx.ours.phase, 'ready');
      expect(ctx.remote.item, isNull);
      expect(ctx.questions, isEmpty);
    });

    checkPage('has no other title, and stays there when somebody here goes on without it', (ctx) async {
      await ctx.playElsewhere(['b', 'c']);
      await ctx.cast();

      expect((ctx.remote.hasNext, ctx.remote.queue.value.items.length), (false, 1));
      unawaited(ctx.remote.next());
      await ctx.time.pass(second);
      expect(ctx.ours.asked.last['type'], 'LOAD');
      expect(ctx.sut.canTakeBack, isFalse);

      unawaited(ctx.sut.takeBack());
      await ctx.time.pass(second * 5);
      expect((ctx.ours.phase, ctx.ours.items[ctx.ours.index]), ('playing', 'b'));
      expect(ctx.player.isIdle, isTrue);
      expect(ctx.device.lines, 0);
      expect(ctx.store.values.keys.where((key) => key.endsWith('/castDevice')), isEmpty);
    });

    checkPage('plays on when somebody here signs out', (ctx) async {
      await ctx.playElsewhere(['b']);
      await ctx.cast();

      unawaited(ctx.casts.signOut());
      await ctx.time.pass(second * 5);

      expect((ctx.device.page, ctx.ours.phase, ctx.device.lines), (ctx.ours, 'playing', 0));
      expect(ctx.ours.items, ['b']);
      expect(ctx.stops, isEmpty);
    });

    checkPage('plays on then also after a page that was there for somebody here', (ctx) async {
      await ctx.cast();
      expect(ctx.tokens, contains('cast-token-1'));
      await ctx.playElsewhere(['b']);

      unawaited(ctx.casts.signOut());
      await ctx.time.pass(second * 5);

      expect((ctx.device.page, ctx.ours.phase), (ctx.ours, 'playing'));
      expect(ctx.stops, isEmpty);
      expect(ctx.ended, ['cast-token-1']);
    });

    checkPage('is not what ends in place of their own film on another device when they sign out', (ctx) async {
      await ctx.cast(kitchen);
      await ctx.play(['a']);
      await ctx.playElsewhere(['b']);
      await ctx.cast();

      unawaited(ctx.casts.signOut());
      await ctx.time.pass(second * 5);

      expect((ctx.device.page, ctx.ours.phase), (ctx.ours, 'playing'));
      expect(ctx.stops, ['a']);
      expect(ctx.ended, ['cast-token-1']);
      expect((ctx.devices['kitchen']!.page, ctx.refusedReports), (null, 0));
    });

    /// Their page is newer than the app here, which cannot tell what it has on.
    Future<void> playUnheard(CastContext ctx) async {
      await ctx.playElsewhere(['b']);
      ctx.ours.version++;
    }

    checkPage('plays on when its page says nothing here, and ends only after a question', (ctx) async {
      await playUnheard(ctx);
      final done = ctx.choose();
      await ctx.time.pass(second * 15);
      expect(await done, isTrue);
      expect((ctx.device.page, ctx.ours.phase, ctx.questions.length), (ctx.ours, 'playing', 0));

      ctx.answer = false;
      await ctx.play(['a']);
      expect((ctx.ours.phase, ctx.questions.length), ('playing', 1));

      ctx.answer = true;
      await ctx.play(['a'], wait: second * 6);
      expect((ctx.questions.last as InsteadQuestion).app, 'Everyfin');
      expect((ctx.device.page, ctx.page.itemId), (ctx.page, 'a'));
    });

    checkPage('is asked about as often as somebody plays there when its page came later and says nothing', (ctx) async {
      ctx.device.show('other');
      await ctx.cast();
      ctx.device.show('ours');
      await ctx.time.pass(second);
      await playUnheard(ctx);
      ctx.answer = false;

      for (var plays = 1; plays <= 2; plays++) {
        await ctx.play(['a'], wait: second * 12);
        expect((ctx.ours.phase, ctx.questions.length), ('playing', plays));
      }

      ctx.sut.release();
      await ctx.time.pass(second * 5);
      expect((ctx.device.page, ctx.ours.phase, ctx.device.lines), (ctx.ours, 'playing', 0));
      expect(ctx.ours.items, ['b']);
    });

    checkPage('plays on when somebody signs out here whose own film was on that page before', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.release();
      await ctx.time.pass(second);
      await playUnheard(ctx);

      unawaited(ctx.casts.signOut());
      await ctx.time.pass(second * 15);

      expect((ctx.device.page, ctx.ours.phase, ctx.device.lines), (ctx.ours, 'playing', 0));
      expect(ctx.ended, ['cast-token-1']);
    });

    checkPage('ends only after a question when something is to play or to come next', (ctx) async {
      await ctx.playElsewhere(['b']);
      await ctx.cast();
      ctx.answer = false;

      await ctx.play(['a']);
      await ctx.remote.add([BaseItemDto(newFilm('c'))], isNext: true);
      await ctx.time.pass(second);

      expect(ctx.questions, hasLength(2));
      final question = ctx.questions.first as InsteadQuestion;
      expect((question.name, question.title, question.device), ('Den', 'Film b', den));
      expect(ctx.ours.items, ['b']);
      expect((ctx.remote.item!.id, ctx.remote.isPlaying), ('b', true));

      ctx.answer = true;
      await ctx.play(['a']);
      expect(ctx.ours.items, ['a']);
      expect(ctx.ours.play['credentials'], 'cast-token-1');
      expect((ctx.remote.item!.id, ctx.remote.isTheirs), ('a', false));
      await ctx.play(['c']);
      expect(ctx.questions, hasLength(3));
    });

    checkPage('is there also when it comes later, and while nothing of this person is on', (ctx) async {
      await ctx.cast();
      expect(ctx.remote.item, isNull);

      await ctx.playElsewhere(['b']);
      expect((ctx.remote.item!.id, ctx.remote.isTheirs), ('b', true));
      await ctx.playElsewhere(['c'], owner: 'u3', run: 'another');
      expect((ctx.remote.item!.id, ctx.remote.isTheirs), ('c', true));
      ctx.ours.finish();
      await ctx.time.pass(remoteGapLimit + second);

      expect(ctx.remote.item, isNull);
      expect(ctx.last!.step, CastStep.ready);
      expect(ctx.news.where((said) => said.endsWith('!')), isEmpty);
    });

    checkPage('plays on when somebody lets go of the device', (ctx) async {
      await ctx.playElsewhere(['b']);
      await ctx.cast();
      expect(ctx.sut.endsThere, isFalse);

      await ctx.sut.letGo();
      await ctx.time.pass(second);

      expect(ctx.sut.current.value, isNull);
      expect(ctx.ours.phase, 'playing');
      expect(ctx.ours.items, ['b']);
      expect(ctx.ours.asked.where((words) => words['type'] == 'STOP'), isEmpty);
    });

    checkPage('is no trouble here when it goes, or its server does', (ctx) async {
      await ctx.playElsewhere(['b']);
      await ctx.cast();
      ctx.ours.fail('serverAway');
      await ctx.time.pass(second);
      expect((ctx.remote.item!.id, ctx.remote.isWaiting), ('b', true));

      ctx.ours.fail('signedOut');
      await ctx.time.pass(second * 25);
      expect(ctx.remote.item, isNull);
      await ctx.playElsewhere(['c'], run: 'another');
      ctx.device.leavePage();
      await ctx.time.pass(second * 25);

      expect(ctx.sut.current.value, isNotNull);
      expect(ctx.remote.item, isNull);
      expect(ctx.news.where((said) => said.endsWith('!')), isEmpty);
      await ctx.play(['a'], wait: second * 6);
      expect(ctx.remote.item!.id, 'a');
    });

    checkPage('is all theirs when they cast it with another phone', (ctx) async {
      await ctx.playElsewhere(['b', 'c'], owner: 'u1');
      await ctx.cast();

      expect((ctx.remote.isTheirs, ctx.remote.hasNext, ctx.sut.canTakeBack), (false, true, true));
      expect(ctx.remote.queue.value.items.map((item) => item.name), ['Film b', 'Film c']);
      unawaited(ctx.remote.next());
      await ctx.time.pass(second * 2);
      expect(ctx.ours.index, 1);
      await ctx.remote.add([BaseItemDto(newFilm('a'))], isNext: false);
      await ctx.time.pass(second);
      expect(ctx.ours.items, ['b', 'c', 'a']);
      expect(ctx.questions, isEmpty);

      await ctx.play(['a']);
      expect(ctx.questions, isEmpty);
      expect(ctx.ours.items, ['a']);
    });

    checkPage('is not taken for what this person has left there', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.release();
      await ctx.time.pass(second);
      await ctx.playElsewhere(['b']);

      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(remoteGapLimit + second);

      expect(ctx.sut.current.value, isNull);
      expect(ctx.ours.phase, 'playing');
      expect(ctx.device.lines, 0);
    });
  });

  group('choosing a device', () {
    checkOurs('that knows our page has it there, and says the same steps', (ctx) async {
      expect(await ctx.cast(), isTrue);

      expect(ctx.news, ['connecting', 'ready']);
      expect(ctx.lines, 1);
      expect(ctx.pages, isEmpty);
      expect(ctx.ourPages.length, 1);
      expect(ctx.device.page, ctx.ours);
      expect(ctx.ours.asked, isEmpty);
      expect(ctx.remote.item, isNull);
    });

    checkOurs('that does not know it has the one of Jellyfin, without a word, and is not asked again', (ctx) async {
      ctx.device.pages.remove('ours');

      expect(await ctx.cast(), isTrue);

      expect(ctx.news, ['connecting', 'ready']);
      expect(ctx.lines, 1);
      expect(ctx.deviceWords().where((word) => word == 'GET_APP_AVAILABILITY'), hasLength(1));
      expect(ctx.deviceWords().where((word) => word == 'LAUNCH'), hasLength(1));
      expect(ctx.device.page, ctx.page);

      ctx.sut.release();
      await ctx.time.pass(second * 5);
      ctx.device.asked.clear();
      expect(await ctx.cast(), isTrue);
      expect(ctx.deviceWords(), isNot(contains('GET_APP_AVAILABILITY')));
    });

    checkOurs('that says nothing to the question has the one of Jellyfin after two seconds, once', (ctx) async {
      ctx.device.ignores = (words) => words['type'] == 'GET_APP_AVAILABILITY';

      final done = ctx.choose();
      await ctx.time.pass(second);
      expect(ctx.deviceWords(), isNot(contains('LAUNCH')));
      await ctx.time.pass(second * 7);

      expect(await done, isTrue);
      expect(ctx.device.page, ctx.page);

      ctx.sut.release();
      await ctx.time.pass(second * 5);
      ctx.device.asked.clear();
      expect(await ctx.cast(), isTrue);
      expect(ctx.deviceWords(), isNot(contains('GET_APP_AVAILABILITY')));
    });

    checkOurs('that refuses it has the one of Jellyfin, and is not asked again', (ctx) async {
      ctx.device.refuses = (words) => words['type'] == 'LAUNCH' && words['appId'] == 'ours';

      final done = ctx.choose();
      await ctx.time.pass(second * 8);

      expect(await done, isTrue);
      expect(ctx.news, ['connecting', 'ready']);
      expect(ctx.device.page, ctx.page);

      await ctx.play(['a']);
      expect(ctx.remote.item!.id, 'a');
      await ctx.remote.stop();
      await ctx.time.pass(second);
      ctx.sut.release();
      await ctx.time.pass(second * 5);
      ctx.device.asked.clear();
      expect(await ctx.cast(), isTrue);
      expect(ctx.deviceWords(), isNot(contains('GET_APP_AVAILABILITY')));
    });

    checkPage('has the one of Jellyfin when ours is silent for ten seconds', (ctx) async {
      ctx.newOwnPage = () => ctx.makeOwnPage(wakes: null);

      final done = ctx.choose();
      await ctx.time.pass(second * 11);
      expect(ctx.device.page, ctx.ours);
      await ctx.time.pass(second * 6);

      expect(await done, isTrue);
      expect(ctx.news, ['connecting', 'ready']);
      expect(ctx.device.page, ctx.page);
      await ctx.play(['a']);
      expect(ctx.remote.item!.id, 'a');
      expect(ctx.tokens, hasLength(2));
    });

    checkPage('has the one of Jellyfin for the first title when ours does not come up for that', (ctx) async {
      ctx.device.isActiveInput = false;
      ctx.newOwnPage = () => ctx.makeOwnPage(wakes: null);
      expect(await ctx.cast(), isTrue);
      expect(ctx.device.page, isNull);

      await ctx.play(['a', 'b'], start: 1, from: minute, wait: second * 11);
      expect(ctx.device.page, ctx.ours);
      expect((ctx.remote.item!.id, ctx.remote.isWaiting), ('b', true));
      await ctx.time.pass(second * 8);

      expect((ctx.page.itemId, ctx.page.state), ('b', 'PLAYING'));
      expect((ctx.remote.item!.id, ctx.remote.queue.value.items.length), ('b', 2));
      expect(ctx.news, ['connecting', 'ready', 'starting', 'ready']);
      expect(ctx.tokens, {'t1', 'cast-token-1'});
      expect(ctx.ended, isEmpty);
      await ctx.remote.pause();
      await ctx.time.pass(second);
      expect(ctx.page.state, 'PAUSED');
    });

    checkPage('has nothing on another page either when that was stopped or left meanwhile', (ctx) async {
      for (final give in [() => unawaited(ctx.remote.stop()), () => ctx.sut.release()]) {
        ctx.device.isActiveInput = false;
        ctx.newOwnPage = () => ctx.makeOwnPage(wakes: null);
        ctx.restart();
        await ctx.cast();
        await ctx.play(['a'], wait: second * 4);

        give();
        await ctx.time.pass(second * 20);

        expect(ctx.pages.expand((page) => page.asked), isEmpty);
        ctx.sut.release();
        await ctx.time.pass(second * 10);
        expect(ctx.device.page, isNull);
        expect(ctx.tokens, ['t1']);
      }
    });

    checkPage('waits for a page that takes nine seconds', (ctx) async {
      ctx.newOwnPage = () => ctx.makeOwnPage(wakes: second * 9);

      final done = ctx.choose();
      await ctx.time.pass(second * 13);

      expect(await done, isTrue);
      expect(ctx.device.page, ctx.ours);
    });

    checkOurs('says what is wrong with the device, and not twice', (ctx) async {
      ctx.device.isAway = true;

      expect(await ctx.cast(), isFalse);

      expect(ctx.news, ['connecting', 'unanswered!']);
      expect(ctx.lines, 1);
    });

    checkOurs('puts nothing there when the person says no', (ctx) async {
      ctx
        ..finding = ProofFinding.values.firstWhere(
          (finding) => finding != ProofFinding.genuine && finding != ProofFinding.outdated,
        )
        ..answer = false;

      expect(await ctx.cast(), isFalse);

      expect(ctx.questions, hasLength(1));
      expect(ctx.pages, isEmpty);
      expect(ctx.device.page, isNull);
      expect(ctx.ourPages.expand((page) => page.asked), isEmpty);
      expect(ctx.deviceWords(), isNot(contains('LAUNCH')));
    });

    checkOurs('gives way to another one that is chosen meanwhile', (ctx) async {
      ctx.device.ignores = (words) => words['type'] == 'GET_APP_AVAILABILITY';
      final first = ctx.choose();
      await ctx.time.pass(second);
      final last = ctx.choose(kitchen);
      await ctx.time.pass(second * 8);

      expect((await first, await last), (false, true));
      expect(ctx.device.page, isNull);
      expect(ctx.device.lines, 0);
      expect(ctx.devices['kitchen']!.page, ctx.ours);
    });

    checkPage('that has something else to show than a television has the one of Jellyfin', (ctx) async {
      for (final device in [_hub, speaker]) {
        expect(await ctx.cast(device), isTrue);
        expect(ctx.devices[device.id]!.page, ctx.page);
        ctx.sut.release();
        await ctx.time.pass(second * 5);
      }
      expect(ctx.ourPages, isEmpty);
    });

    checkOurs('reaches nothing while Chromecasts are switched off', (ctx) async {
      ctx.isOn.value = false;

      expect(await ctx.cast(), isFalse);

      expect(ctx.lines, 0);
      expect(ctx.ourPages, isEmpty);
      expect(ctx.pages, isEmpty);
    });

    checkPage('ends when they are switched off', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);

      ctx.isOn.value = false;
      await ctx.time.pass(second);

      expect(ctx.sut.current.value, isNull);
      expect(ctx.device.lines, 0);
      expect(await ctx.casts.rejoin(), isNull);
    });

    checkPage('still refuses channels, which our page does not have yet', (ctx) async {
      await ctx.cast();
      final channel = BaseItemDto(const {'Id': 'ch', 'Type': 'TvChannel', 'MediaType': 'Video'});

      unawaited(ctx.player.play(channel));
      await ctx.time.pass(second);

      expect(ctx.last!.trouble, CastTrouble.live);
      expect(ctx.ours.asked, isEmpty);
    });
  });

  group('a film', () {
    checkPage('is sent with everything that the page needs, and with a sign-in of its own', (ctx) async {
      ctx
        ..bitrate = 8000000
        ..wishes = const CastWishes(
          skip: {MediaSegmentType.recap: SegmentAction.skip},
          is24Hour: false,
          language: 'fr',
        );
      await ctx.cast();
      await ctx.play(
        ['a', 'b'],
        start: 1,
        from: minute,
        tracks: const TrackChoice(sourceId: 'b', audioIndex: 2),
      );

      expect(ctx.ours.asked.single, {
        'type': 'LOAD',
        'requestId': isA<int>(),
        'autoplay': true,
        'currentTime': 60.0,
        'credentials': 'cast-token-1',
        'media': {'contentId': 'b', 'streamType': 'BUFFERED'},
        'customData': {
          'run': isA<String>(),
          'server': {'address': 'http://192.168.1.2', 'user': 'u1'},
          'device': {'name': 'Den', 'id': CastContext.ownDeviceId, 'version': isA<String>()},
          'items': ['a', 'b'],
          'index': 1,
          'tracks': {'source': 'b', 'audio': 2},
          'limit': 8000000,
          'wishes': {
            'skip': {'Recap': 'skip'},
            'is24Hour': false,
            'language': 'fr',
          },
        },
      });
      expect((ctx.remote.item!.id, ctx.remote.isPlaying, ctx.remote.isWaiting), ('b', true, false));
      expect(ctx.remote.position, greaterThan(minute));
      expect(ctx.remote.tracks.audioIndex, 2);
      expect(ctx.remote.queue.value.items.map((item) => item.id), ['a', 'b']);
      expect(ctx.isOwnListed, isTrue);
    });

    checkPage('is shown as on its way until it moves', (ctx) async {
      ctx.newOwnPage = () => ctx.makeOwnPage()..loads = second * 30;
      await ctx.cast();
      await ctx.play(['a'], wait: second * 2);
      expect((ctx.remote.item!.id, ctx.remote.isWaiting, ctx.last!.step), ('a', true, CastStep.starting));

      await ctx.time.pass(castPatience);
      expect(ctx.last!.step, CastStep.waiting);

      await ctx.time.pass(second * 5);
      expect((ctx.remote.isWaiting, ctx.last!.step), (false, CastStep.ready));
    });

    checkPage('that the page never says anything about has not come', (ctx) async {
      await ctx.cast();
      ctx.ours.isDeaf = true;
      await ctx.play(['a'], wait: castTakeLimit + second);

      expect(ctx.last!.trouble, CastTrouble.gaveUp);
      expect(ctx.sut.canTakeBack, isTrue);
    });

    checkPage('does what is asked, and the phone keeps up with it', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b', 'c']);
      final remote = ctx.remote;

      await remote.pause();
      await ctx.time.pass(second);
      expect((ctx.ours.phase, remote.isPlaying), ('paused', false));
      final place = remote.position;
      await ctx.time.pass(minute);
      expect(remote.position, place);

      await remote.unpause();
      await remote.seekTo(minute * 10);
      await ctx.time.pass(second);
      expect(ctx.ours.place, greaterThan(600));
      expect(remote.position.inMinutes, 10);

      await remote.selectAudio(2);
      await remote.selectSubtitle(3);
      await ctx.time.pass(second * 3);
      expect((remote.tracks.audioIndex, remote.tracks.subtitleIndex), (2, 3));
      expect(remote.audioStreams.map((stream) => stream.displayTitle), ['English', 'French']);

      await remote.setVolume(20);
      await remote.toggleMute();
      await ctx.time.pass(second);
      expect((ctx.device.level, ctx.device.isMuted), (0.2, true));

      await remote.next();
      await ctx.time.pass(second * 3);
      expect((ctx.ours.index, remote.item!.id), (1, 'b'));
      await remote.previous();
      await ctx.time.pass(second * 3);
      expect((ctx.ours.index, remote.item!.id), (0, 'a'));

      await remote.add([BaseItemDto(newFilm('n'))], isNext: true);
      await remote.add([BaseItemDto(newFilm('z'))], isNext: false);
      await ctx.time.pass(second);
      expect(ctx.ours.items, ['a', 'n', 'b', 'c', 'z']);
      expect(remote.queue.value.items.map((item) => item.name), ['Film a', 'Film n', 'Film b', 'Film c', 'Film z']);

      for (final asked in ctx.ours.asked.skip(1)) {
        final example = _appWords[asked['type']]! as Json;
        expect(asked.keys, unorderedEquals([...example.keys, 'requestId']), reason: '${asked['type']}');
      }
      List<Json> find(String type) => [...ctx.ours.asked.where((words) => words['type'] == type)];
      expect(find('QUEUE_UPDATE').map((words) => words['customData']), everyElement({'owner': 'u1'}));
      final [next, last] = find('QUEUE_INSERT');
      expect(next['customData'], {'owner': 'u1', 'isNext': true});
      expect(last['items'], [
        {
          'media': {'contentId': 'z', 'streamType': 'BUFFERED'},
        },
      ]);
    });

    checkPage('whose page has to come up again hears what is asked meanwhile, and after it', (ctx) async {
      await ctx.cast();
      ctx.device.leavePage();
      await ctx.time.pass(second);

      await ctx.play(['a'], wait: second ~/ 2);
      unawaited(ctx.remote.seekTo(minute * 10));
      await ctx.time.pass(second * 6);

      expect(ctx.ourPages, hasLength(2));
      expect(ctx.ours.asked.map((words) => words['type']), ['LOAD', 'SEEK']);
      expect(ctx.remote.position.inMinutes, 10);
      expect(ctx.last!.trouble, isNull);
    });

    checkPage('keeps what is asked while it opens, and does all of it then', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b']);
      ctx.ours.loads = second * 15;

      await ctx.remote.selectAudio(2);
      // Each of these is for the film as it was before.
      await ctx.remote.selectSubtitle(3);
      await ctx.remote.seekTo(minute * 10);
      await ctx.remote.pause();
      await ctx.time.pass(second * 40);

      expect((ctx.ours.audio, ctx.ours.subtitle, ctx.ours.phase), (2, 3, 'paused'));
      expect((ctx.ours.place, ctx.remote.position, ctx.remote.isPlaying), (600, minute * 10, false));
      expect(ctx.last!.trouble, isNull);

      await ctx.remote.selectSubtitle(null);
      await ctx.time.pass(second * 20);
      expect((ctx.ours.audio, ctx.ours.subtitle), (2, noSubtitles));
    });

    checkPage('is not left for the next one when that has just begun by itself', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b', 'c']);

      ctx.ours.endTitle();
      unawaited(ctx.remote.next());
      unawaited(ctx.remote.seekTo(minute * 10));
      await ctx.time.pass(second * 5);

      expect((ctx.ours.index, ctx.remote.item!.id), (1, 'b'));
    });

    for (final (what, presses, index) in [
      ('twice next', ['next', 'next'], 2),
      ('next and back again', ['next', 'previous'], 0),
    ]) {
      checkPage('is the one where quick presses lead, such as $what', (ctx) async {
        await ctx.cast();
        await ctx.play(['a', 'b', 'c']);

        for (final press in presses) {
          unawaited(press == 'next' ? ctx.remote.next() : ctx.remote.previous());
        }
        await ctx.time.pass(second * 5);

        expect((ctx.ours.index, ctx.remote.item!.id), (index, ['a', 'b', 'c'][index]));
      });
    }

    for (final (what, presses, index) in [
      ('twice next', [1, 1], 2),
      ('next and back again', [1, -1], 0),
      ('twice next and back again', [1, 1, -1, -1], 0),
      ('back and twice next', [-1, 1, 1], 2),
    ]) {
      Future<void> press(CastContext ctx, {Duration pause = Duration.zero}) async {
        for (final by in presses) {
          unawaited(by > 0 ? ctx.remote.next() : ctx.remote.previous());
          await ctx.time.pass(pause);
        }
      }

      checkPage('is told once where presses lead that come before it is there, such as $what', (ctx) async {
        await ctx.cast();
        // Whoever takes the TV for something else ends the page.
        ctx.device.leavePage();
        await ctx.time.pass(second);
        ctx.newOwnPage = () => ctx.makeOwnPage(wakes: second * 4);
        await ctx.play(['a', 'b', 'c'], from: minute * 10, wait: second);

        await press(ctx);
        await ctx.time.pass(second * 20);

        expect((ctx.ours.index, ctx.remote.item!.id), (index, ['a', 'b', 'c'][index]));
        expect(
          [
            for (final words in ctx.ours.asked)
              if (words case {'jump': final int jump}) jump,
          ],
          [if (index > 0) index],
        );
        expect(ctx.remote.position, index > 0 ? lessThan(minute) : greaterThan(minute * 10));
      });

      checkPage('is where presses lead that come while the first one opens, such as $what', (ctx) async {
        ctx.newOwnPage = () => ctx.makeOwnPage()..loads = second * 5;
        await ctx.cast();
        await ctx.play(['a', 'b', 'c']);
        expect((ctx.ours.phase, ctx.ours.index), ('opening', 0));

        await press(ctx, pause: second ~/ 4);
        await ctx.time.pass(second * 40);

        expect((ctx.ours.phase, ctx.ours.index, ctx.remote.item!.id), ('playing', index, ['a', 'b', 'c'][index]));
        // It has gone to the one after the first by then, and from there to where they lead.
        expect(ctx.ours.session, 3);
      });
    }

    checkPage('that is put next between two presses is where the second one leads', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b', 'c']);

      unawaited(ctx.remote.next());
      unawaited(ctx.remote.add([BaseItemDto(newFilm('n'))], isNext: true));
      unawaited(ctx.remote.next());
      await ctx.time.pass(second * 20);

      expect(ctx.ours.items, ['a', 'b', 'n', 'c']);
      expect((ctx.ours.index, ctx.remote.item!.id), (2, 'n'));
    });

    checkPage('is where presses lead with something else in between, also before the page is there', (ctx) async {
      await ctx.cast();
      ctx.device.leavePage();
      await ctx.time.pass(second);
      await ctx.play(['a', 'b', 'c'], start: 1, wait: second);

      unawaited(ctx.remote.next());
      unawaited(ctx.remote.seekTo(minute * 10));
      unawaited(ctx.remote.previous());
      await ctx.time.pass(second * 20);

      expect((ctx.ours.index, ctx.remote.item!.id), (1, 'b'));
    });

    checkPage('is where presses lead also when the one before opens anew first', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b', 'c']);

      unawaited(ctx.remote.selectAudio(2));
      unawaited(ctx.remote.next());
      unawaited(ctx.remote.seekTo(minute * 10));
      unawaited(ctx.remote.next());
      await ctx.time.pass(second * 20);

      expect((ctx.ours.index, ctx.remote.item!.id), (2, 'c'));
    });

    checkOurs('hears nothing that was asked for the one before it', (ctx) async {
      await ctx.cast();
      ctx.device.leavePage();
      await ctx.time.pass(second);
      await ctx.play(['a', 'b', 'c'], wait: second);

      unawaited(ctx.remote.seekTo(minute * 10));
      unawaited(ctx.remote.next());
      unawaited(ctx.remote.next());
      await ctx.play(['d', 'e', 'f'], wait: second ~/ 2);
      expect(ctx.ourPages, hasLength(1));
      unawaited(ctx.remote.next());
      await ctx.time.pass(second * 20);

      expect((ctx.ours.index, ctx.remote.item!.id), (1, 'e'));
      expect(ctx.ours.asked.map((words) => words['type']), ['LOAD', 'QUEUE_UPDATE']);
    });

    checkPage('is one further with each of two presses, also when the next one has just begun by itself', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b', 'c', 'd']);

      ctx.ours.endTitle();
      unawaited(ctx.remote.next());
      unawaited(ctx.remote.next());
      await ctx.time.pass(second * 5);

      expect((ctx.ours.index, ctx.remote.item!.id), (2, 'c'));
    });

    checkPage('that has not come yet is stopped together with the page, and the next one brings that back', (
      ctx,
    ) async {
      ctx.newOwnPage = () => ctx.makeOwnPage()..loads = minute;
      await ctx.cast();
      await ctx.play(['a'], wait: second * 2);

      unawaited(ctx.remote.stop());
      await ctx.time.pass(second);
      expect((ctx.device.page, ctx.remote.item, ctx.last!.trouble), (null, null, null));

      ctx.newOwnPage = ctx.makeOwnPage;
      await ctx.play(['b']);
      expect((ctx.ours.phase, ctx.remote.item!.id), ('playing', 'b'));
    });

    checkPage('is stopped also when the next one has just taken its place', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b']);

      ctx.ours
        ..loads = Duration.zero
        ..endTitle();
      unawaited(ctx.remote.stop());
      await ctx.time.pass(second * 5);

      expect(ctx.device.page, isNull);
      expect(ctx.stops, contains('a'));
    });

    checkPage('that another remote pauses is paused here as well', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);

      ctx.ours.change('paused');
      await ctx.time.settle();

      expect(ctx.remote.isPlaying, isFalse);
    });

    checkPage('is followed by the next one by itself, and then by nothing', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b']);

      ctx.ours.endTitle();
      await ctx.time.pass(second * 2);
      expect((ctx.remote.item!.id, ctx.remote.queue.value.index), ('b', 1));
      expect(ctx.remote.position, lessThan(second * 3));

      ctx.ours.endTitle();
      await ctx.time.pass(second * 5);
      expect((ctx.remote.item, ctx.last!.step), (null, CastStep.ready));
      expect(ctx.stops, ['a', 'b']);
    });

    checkPage('that stops is told to the server by the page before its sign-in ends', (ctx) async {
      await ctx.cast();
      await ctx.play(['a'], from: minute * 5);
      ctx.reportTime = second * 2;

      await ctx.remote.stop();
      ctx.sut.release();
      await ctx.time.pass(second * 4);

      expect(ctx.stops, ['a']);
      expect((ctx.places['a']!.inMinutes, ctx.refusedReports), (5, 0));
      expect(ctx.ended, ['cast-token-1']);
      expect(ctx.device.page, isNull);
    });

    checkPage('goes on in place of the one before', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      await ctx.play(['b']);

      expect(ctx.remote.item!.id, 'b');
      expect(ctx.notices, isEmpty);
      expect(ctx.last!.trouble, null);
      expect(ctx.ours.asked.map((words) => words['type']), ['LOAD', 'LOAD']);
    });

    checkPage('that stands for a moment shows the place where it goes on', (ctx) async {
      await ctx.cast();
      await ctx.play(['a'], from: minute * 5);
      ctx.ours.loads = second * 4;

      await ctx.remote.selectAudio(2);
      await ctx.time.pass(second * 2);

      expect((ctx.remote.isWaiting, ctx.remote.position.inMinutes), (true, 5));
      expect((ctx.remote.audioStreams.length, ctx.remote.tracks.audioIndex), (2, 2));
    });
  });

  group('looking for a place', () {
    checkPage('shows it there now and then while a finger moves, and jumps once', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.ours.asked.clear();

      for (var step = 1; step <= 100; step++) {
        ctx.remote.aim(second * step);
        await ctx.time.pass(const Duration(milliseconds: 10));
      }
      expect(ctx.ours.asked.length, inInclusiveRange(4, 7));
      expect(ctx.ours.aim, greaterThan(75));
      await ctx.time.pass(minute);
      expect(ctx.ours.asked.length, lessThan(8));
      expect(ctx.ours.aim, 100);

      await ctx.remote.seekTo(second * 100);
      await ctx.time.pass(second);
      expect((ctx.ours.aim, ctx.ours.asked.last['type'], ctx.remote.position.inSeconds), (null, 'SEEK', 101));
    });

    checkPage('ends there when the finger lets go without a jump', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);

      ctx.remote.aim(minute);
      await ctx.time.settle();
      expect(ctx.ours.aim, 60);
      ctx.remote.aim(null);
      await ctx.time.settle();

      expect(ctx.ours.aim, isNull);
      expect(ctx.ours.asked.last, {'type': 'aim', 'at': null});
    });

    group('with a key', () {
      RemoteMark markOf(CastContext ctx) => RemoteMark(
        remote: ctx.remote,
        profile: Profile(client: ctx.server.client(), logger: ctx.playing.logger),
        steady: ctx.steady,
      );

      checkPage('runs along the line there as well while it is held, and jumps once', (ctx) async {
        await ctx.cast();
        await ctx.play(['a']);
        await ctx.time.pass(second);
        ctx.ours.asked.clear();
        final sut = markOf(ctx)..press(1);
        for (var i = 0; i < 20; i++) {
          await ctx.time.pass(const Duration(milliseconds: 100));
          sut.repeat(1);
        }
        await ctx.time.pass(const Duration(milliseconds: 50));

        expect(ctx.ours.aim, greaterThan(60));
        expect(ctx.ours.asked.where((words) => words['type'] == 'SEEK'), isEmpty);
        sut.release(1);
        final there = sut.target.value!;
        await ctx.time.pass(heldScrubDelay);
        await ctx.time.settle();
        expect(ctx.ours.asked.where((words) => words['type'] == 'SEEK').single['currentTime'], toSeconds(there));
        // Not a word of the old place before the jump.
        expect(ctx.ours.asked.where((words) => words['type'] == 'aim' && words['at'] == null), isEmpty);
        expect(ctx.ours.asked.length, lessThan(16));
      });

      checkPage('is a skip, and leaves the last seconds, which would begin what comes next', (ctx) async {
        await ctx.cast();
        await ctx.play(['a']);
        await ctx.time.pass(second);
        final sut = markOf(ctx)
          ..press(1)
          ..release(1);
        await ctx.time.pass(scrubDelay);
        await ctx.time.settle();
        expect(ctx.remote.position.inSeconds, inInclusiveRange(30, 35));

        for (var i = 0; i < 100; i++) {
          sut
            ..press(1)
            ..release(1);
        }
        expect(sut.target.value, ctx.remote.duration - scrubMargin);
        sut.cancel();
      });
    });
  });

  group('an intro', () {
    checkPage('can be skipped from here, once', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      expect(ctx.remote.offer, isNull);

      ctx.ours.offerToSkip('Intro');
      await ctx.time.settle();
      expect(ctx.remote.offer, MediaSegmentType.intro);

      final skipping = ctx.remote.skipOffer();
      expect(ctx.remote.offer, isNull);
      await skipping;
      await ctx.time.pass(second);
      expect(ctx.remote.position, greaterThan(minute));
      await ctx.remote.skipOffer();
      expect(ctx.ours.asked.where((words) => words['type'] == 'skip'), hasLength(1));
    });

    check('is not offered by the page of Jellyfin, which takes no place to look for either', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      final told = ctx.told.length;

      ctx.remote.aim(minute);
      await ctx.remote.skipOffer();
      await ctx.time.pass(second);

      expect((ctx.remote.offer, ctx.told.length), (null, told));
    });
  });

  group('what goes wrong there', () {
    checkPage('is said, and can be watched here from where it was', (ctx) async {
      await ctx.cast();
      await ctx.play(['a'], from: minute * 5);

      ctx.ours.fail('cannotPlay');
      await ctx.time.pass(second);

      expect(ctx.last!.trouble, CastTrouble.stopped);
      expect(ctx.remote.place!.position.inMinutes, 5);
      expect(ctx.sut.canTakeBack, isTrue);
    });

    checkPage('is said once when the server is away, and is over when it is back', (ctx) async {
      await ctx.cast();
      await ctx.play(['a'], from: minute * 5);
      ctx.news.clear();

      ctx.isCutOff = true;
      ctx.ours.fail('serverAway');
      await ctx.time.pass(second * 20);
      expect(ctx.news, ['outOfReach!']);
      expect((ctx.remote.item!.id, ctx.remote.position.inMinutes), ('a', 5));

      ctx.isCutOff = false;
      await ctx.time.pass(second * 8);
      expect((ctx.last!.step, ctx.remote.isPlaying, ctx.remote.isWaiting), (CastStep.ready, true, false));
    });

    checkPage('is that somebody has to sign in again', (ctx) async {
      await ctx.cast();
      ctx.tokens.clear();
      await ctx.play(['a']);

      expect(ctx.last!.trouble, CastTrouble.signedOut);
    });

    checkPage('is that somebody else uses the device', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);

      ctx.device.leavePage();
      await ctx.time.pass(second);

      expect((ctx.last!.trouble, ctx.sut.current.value), (CastTrouble.gone, null));
    });

    checkPage('is that somebody else sent something to our page, which then stays there', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);

      ctx.ours.hear('another', mediaNamespace, {
        ...ctx.ours.play,
        'credentials': 't1',
        'customData': {
          ...ctx.ours.play['customData']! as Json,
          'run': 'theirs',
          'items': ['x'],
        },
      });
      await ctx.time.pass(second * 5);

      expect((ctx.last!.trouble, ctx.sut.current.value), (CastTrouble.gone, null));
      expect(ctx.ours.items, ['x']);
      expect((ctx.device.page, ctx.ours.phase), (ctx.ours, 'playing'));
    });
  });

  group('a line that is cut', () {
    checkPage('while a film is on its way leaves nobody waiting without a word', (ctx) async {
      ctx.newOwnPage = () => ctx.makeOwnPage()..loads = minute;
      await ctx.cast();
      await ctx.play(['a'], wait: second * 2);

      ctx.device.cutLines();
      await ctx.time.pass(castPatience + second * 5);

      expect(ctx.last!.step, CastStep.waiting);
      await ctx.time.pass(minute);
      expect(ctx.last!.step, CastStep.ready);
    });

    checkPage('comes back to the same film', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b']);

      ctx.device.cutLines();
      ctx.ours.endTitle();
      await ctx.time.pass(second * 5);

      expect((ctx.remote.item!.id, ctx.last!.step), ('b', CastStep.ready));
      expect(ctx.ours.asked, hasLength(1));
    });

    checkPage('is cut while the phone rests, and nothing is said of a film that is over by then', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      await ctx.sut.rest();
      await ctx.time.pass(second);
      expect(ctx.device.lines, ctx.linesAtRest);

      ctx.ours.endTitle();
      await ctx.time.pass(minute);
      ctx.sut
        ..wake()
        ..show();
      await ctx.time.pass(second * 5);

      expect((ctx.remote.item, ctx.last!.trouble), (null, null));
    });

    checkPage('that rests right after a stop has told the page of it', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.reportTime = second;

      unawaited(ctx.remote.stop());
      unawaited(ctx.sut.rest());
      await ctx.time.pass(second ~/ 2);
      expect(ctx.device.lines, 1);
      await ctx.time.pass(second * 3);

      expect(ctx.stops, ['a']);
      expect((ctx.ours.phase, ctx.device.lines), ('ready', ctx.linesAtRest));
    });
  });

  group('coming back', () {
    checkPage('goes on with what plays there, on our page', (ctx) async {
      await ctx.cast();
      await ctx.play(['a', 'b'], from: minute * 5);
      ctx
        ..sut.stop()
        ..restart();
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(second * 3);

      expect((ctx.remote.item!.id, ctx.remote.item!.name, ctx.remote.isPlaying), ('a', 'Film a', true));
      expect(ctx.remote.position.inMinutes, 5);
      expect(ctx.remote.queue.value.items, hasLength(2));
      expect((ctx.ourPages.length, ctx.ours.asked.length), (1, 1));

      await ctx.remote.next();
      await ctx.time.pass(second * 3);
      expect(ctx.remote.item!.id, 'b');
    });

    checkPage('starts nothing when it is over, and ends the sign-in', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx
        ..sut.stop()
        ..restart()
        ..device.leavePage();
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(second * 3);

      expect((ctx.sut.current.value, ctx.device.page, ctx.ourPages.length), (null, null, 1));
    });

    checkPage('chooses the page on which something of theirs still plays', (ctx) async {
      ctx.device.pages.remove('ours');
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.release();
      await ctx.time.pass(second);
      ctx.device.pages['ours'] = () => ctx.newOwnPage();

      expect(await ctx.cast(), isTrue);

      expect((ctx.remote.item!.id, ctx.device.page), ('a', ctx.page));
      expect(ctx.ourPages, isEmpty);
    });

    checkPage('is possible for a copy for shops, which takes the one of Jellyfin after that', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx
        ..sut.stop()
        ..ownPage = ''
        ..restart();
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(second * 3);

      expect((ctx.remote.item!.id, ctx.device.page), ('a', ctx.ours));

      unawaited(ctx.remote.stop());
      await ctx.time.pass(second);
      expect(ctx.ours.phase, 'ready');
      ctx.sut.release();
      await ctx.time.pass(second * 5);
      expect(await ctx.cast(), isTrue);

      expect((ctx.device.page, ctx.ourPages.length), (ctx.page, 1));
    });

    checkPage('is possible after the device was let go of, and signs out with everything', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.release();
      await ctx.time.pass(second);
      expect(ctx.ours.phase, 'playing');
      expect(ctx.ended, isEmpty);

      unawaited(ctx.casts.signOut());
      await ctx.time.pass(second * 5);

      expect(ctx.stops, ['a']);
      expect(ctx.ended, ['cast-token-1']);
      expect(ctx.device.page, isNull);
    });
  });
}
