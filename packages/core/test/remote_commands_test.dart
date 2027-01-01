import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/fake.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';
import 'queue_player_test.dart' as queue;

class _Screen implements RemoteScreen {
  final log = <String>[];
  final unused = <RemoteButton>{};

  @override
  bool press(RemoteButton button) {
    log.add('press ${button.name}');
    return !unused.contains(button);
  }

  @override
  void type(String text) => log.add('type $text');

  @override
  void open(Place place) => log.add('open ${place.name}');

  @override
  void show(BaseItemDto item) => log.add('show ${item.id}');

  @override
  void tell(RemoteMessage message) => log.add('tell ${message.title}: ${message.text} for ${message.duration}');

  @override
  void tellTime(TimeNews news) => log.add('time ${news.name}');

  @override
  void tellDevice({required bool isAllowed}) => log.add('device $isAllowed');

  @override
  void showVolume(PlaybackVolume volume) => log.add('volume ${volume.level}${volume.isMuted ? ' off' : ''}');

  @override
  void explain(RemoteProblem problem) => log.add('explain ${problem.name}');
}

/// Another device that was chosen here, and which nothing sent here may reach.
class _Elsewhere extends Fake implements PlaybackDirector {}

/// Playing goes through the real queue player, with a player that pretends.
class _Context {
  _Context({String type = 'Movie', bool isLimited = false}) : playing = queue.TestContext(type: type) {
    server.answers['GET /Items'] = () => {
      'Items': [
        // Not in the order asked for, and without one that this person cannot see.
        for (final id in ['e3', 'e1', 'e2']) server.answers['GET /Items/$id'],
      ],
    };
    server.answers['POST /Sessions/Capabilities/Full'] = 204;
    final client = server.client();
    final library = Library(client: client, logger: playing.logger);
    final events = line.events(client);
    final music = MusicPlayer(
      player: playing.sut,
      music: Music(client: client, library: library, logger: playing.logger, store: MemoryStore(), accountId: 'p'),
      library: library,
      events: events.all,
      logger: playing.logger,
    );
    final plugin = ServerPlugin(
      client: client,
      events: events,
      store: MemoryStore({if (isLimited) 'p/plugin': readFile('../../plugin/examples/about/with-a-limit.json')}),
      accountId: 'p',
      isKnown: () => true,
      logger: playing.logger,
    );
    sut = RemoteCommands(
      client: client,
      events: events,
      player: playing.sut,
      entrance: Entrance(player: playing.sut, music: music, library: library),
      library: library,
      profile: Profile(client: client, logger: playing.logger),
      time: WatchTime(
        client: client,
        plugin: plugin,
        events: events,
        player: playing.sut,
        isOver: () => false,
        now: () => playing.now,
        logger: playing.logger,
      ),
      logger: playing.logger,
    );
  }

  final queue.TestContext playing;
  final line = FakeLine();
  final screen = _Screen();
  late final RemoteCommands sut;

  FakeServer get server => playing.server;

  QueuePlayer get player => playing.sut;

  PlaybackState get state => player.playback.state.value;

  List<String?> get entries => [for (final entry in player.queue.state.value.entries) entry.item.id];

  Future<void> start() async {
    sut
      ..screen = screen
      ..start();
    line.open();
    await pumpEventQueue();
  }

  Future<void> receive(SessionMessageType type, Map<String, Object?> data) async {
    line.emit(type, data);
    await pumpEventQueue();
  }

  Future<void> play(Map<String, Object?> request) =>
      receive(SessionMessageType.play, {'PlayCommand': 'PlayNow', ...request});

  Future<void> control(String command, {int? position}) =>
      receive(SessionMessageType.playstate, {'Command': command, 'SeekPositionTicks': ?position});

  Future<void> obey(String name, [Map<String, Object?> arguments = const {}]) =>
      receive(SessionMessageType.generalCommand, {'Name': name, 'Arguments': arguments});
}

Future<_Context> _newContext({String type = 'Movie'}) async {
  final ctx = _Context(type: type);
  await ctx.start();
  addTearDown(ctx.sut.stop);
  return ctx;
}

void main() {
  group('announcing', () {
    test('happens again on every new line', () async {
      final ctx = await _newContext();

      ctx.line.drop();
      ctx.line.open();
      await pumpEventQueue();

      final requests = ctx.server.to('/Sessions/Capabilities/Full').toList();
      expect(requests, hasLength(2));
      expect(requests.last.body, allOf(containsPair('SupportsMediaControl', true), contains('SupportedCommands')));
    });

    test('is tried again while the line is up', () async {
      final timers = HeldTimers();
      await timers.run(() async {
        final ctx = _Context();
        addTearDown(ctx.sut.stop);
        ctx.server.answers['POST /Sessions/Capabilities/Full'] = const Sequence([503, ServerUnreachable(''), 204]);
        Iterable<Object> announced() => ctx.server.to('/Sessions/Capabilities/Full');

        await ctx.start();
        expect(announced(), hasLength(1));
        await timers.elapse(reconnectDelays[0]);
        await timers.elapse(reconnectDelays[1]);
        expect(announced(), hasLength(3));

        await timers.elapse(reconnectDelays[2]);
        expect(announced(), hasLength(3));
      });
    });

    test('is not tried again without a line', () async {
      final timers = HeldTimers();
      await timers.run(() async {
        final ctx = _Context();
        addTearDown(ctx.sut.stop);
        ctx.server.answers['POST /Sessions/Capabilities/Full'] = 503;
        await ctx.start();

        ctx.line.drop();
        await timers.elapse(reconnectDelays.last);

        expect(ctx.server.to('/Sessions/Capabilities/Full'), hasLength(1));
      });
    });
  });

  group('play', () {
    test('starts at the item, place and tracks asked for', () async {
      final ctx = await _newContext();

      await ctx.play({
        'ItemIds': ['e1', 'hidden', 'e2', 'e3'],
        'StartIndex': 2,
        'StartPositionTicks': const Duration(minutes: 3).inTicks,
        'AudioStreamIndex': 4,
      });

      expect(ctx.entries, ['e1', 'e2', 'e3']);
      expect(ctx.playing.playing, 'e2');
      expect(ctx.player.playback.position.value, const Duration(minutes: 3));
      expect(ctx.state.audioIndex, 4);
    });

    test('takes the part of an endless list around the start', () async {
      final ctx = await _newContext();
      ctx.server.answers['GET /Items'] = {'Items': <Object>[]};

      await ctx.play({
        'ItemIds': [for (var i = 0; i < 5000; i++) 'x$i'],
        'StartIndex': 2000,
      });

      final asked = ctx.server.to('/Items').expand((request) => request.uri.queryParametersAll['ids']!).toList();
      expect(asked, hasLength(queueLimit));
      expect(asked, contains('x2000'));
      expect(ctx.server.to('/Items').map((request) => '${request.uri}'.length), everyElement(lessThan(8000)));
      expect(ctx.screen.log, ['explain notAllowed']);
    });

    test('plays the last thing asked for, however slow the answers are', () async {
      final ctx = await _newContext();
      final slow = Completer<Object?>();
      ctx.server.answers['GET /Items'] = Sequence([
        slow,
        {
          'Items': [ctx.server.answers['GET /Items/e2']],
        },
      ]);

      await ctx.play({
        'ItemIds': ['e1'],
      });
      await ctx.play({
        'ItemIds': ['e2'],
      });
      slow.complete({
        'Items': [ctx.server.answers['GET /Items/e1']],
      });
      await pumpEventQueue();

      expect(ctx.entries, ['e2']);
    });

    for (final (what, request, ask) in [
      (
        'a film',
        'GET /Items',
        (_Context ctx) => ctx.play({
          'ItemIds': ['e1'],
        }),
      ),
      ('a trailer', 'GET /Items/e1/LocalTrailers', (_Context ctx) => ctx.obey('PlayTrailers', {'ItemId': 'e1'})),
      (
        'something to add',
        'GET /Items',
        (_Context ctx) => ctx.play({
          'ItemIds': ['e1'],
          'PlayCommand': 'PlayLast',
        }),
      ),
    ]) {
      Future<_Context> askSlowly({required Future<void> Function(QueuePlayer player) meanwhile}) async {
        final ctx = await _newContext();
        final slow = Completer<Object?>();
        ctx.server.answers[request] = slow;
        await ctx.player.play(BaseItemDto(queue.newItem('e3', type: 'Movie')));
        await ask(ctx);
        await meanwhile(ctx.player);

        final found = [ctx.server.answers['GET /Items/e1']];
        slow.complete(request == 'GET /Items' ? {'Items': found} : found);
        await pumpEventQueue();
        return ctx;
      }

      test('$what does not replace what was chosen at the TV since', () async {
        final ctx = await askSlowly(
          meanwhile: (player) => player.play(BaseItemDto(queue.newItem('e2', type: 'Movie'))),
        );

        expect(ctx.playing.playing, 'e2');
      });

      test('$what does not start after someone has stopped', () async {
        final ctx = await askSlowly(meanwhile: (player) => player.stop());

        expect(ctx.player.isIdle, isTrue);
      });
    }

    test('goes on when someone looks at another page meanwhile', () async {
      final ctx = await _newContext();
      final slow = Completer<Object?>();
      ctx.server.answers['GET /Items'] = slow;

      await ctx.play({
        'ItemIds': ['e1'],
      });
      await ctx.obey('DisplayContent', {'ItemId': 'e3'});
      slow.complete({
        'Items': [ctx.server.answers['GET /Items/e1']],
      });
      await pumpEventQueue();

      expect(ctx.playing.playing, 'e1');
    });

    test('is not followed by a page asked for before it', () async {
      final ctx = await _newContext();
      final film = ctx.server.answers['GET /Items/e3'];
      final slow = Completer<Object?>();
      ctx.server.answers['GET /Items/e3'] = slow;

      await ctx.obey('DisplayContent', {'ItemId': 'e3'});
      await ctx.obey('PlayTrailers', {'ItemId': 'e1'});
      slow.complete(film);
      await pumpEventQueue();

      expect(ctx.screen.log, isNot(contains('show e3')));
    });

    test('is not followed by a page asked for before something was chosen at the TV', () async {
      final ctx = await _newContext(type: 'Audio');
      final album = ctx.server.answers['GET /Items/e3'];
      final slow = Completer<Object?>();
      ctx.server.answers['GET /Items/e3'] = slow;

      await ctx.obey('DisplayContent', {'ItemId': 'e3'});
      ctx.player.ask();
      slow.complete(album);
      await pumpEventQueue();

      expect(ctx.screen.log, isEmpty);
    });

    test('says so when the server cannot be asked', () async {
      final ctx = await _newContext();
      ctx.server.answers['GET /Items'] = const ServerUnreachable('');

      await ctx.play({
        'ItemIds': ['e1'],
      });

      expect(ctx.screen.log, ['explain failed']);
      expect(ctx.player.isIdle, isTrue);
    });

    for (final (command, entries) in [
      ('PlayNext', ['e1', 'e3', 'e2']),
      ('PlayLast', ['e1', 'e2', 'e3']),
    ]) {
      test('$command puts items in the queue', () async {
        final ctx = await _newContext();
        await ctx.play({
          'ItemIds': ['e1', 'e2'],
        });

        await ctx.play({
          'ItemIds': ['e3'],
          'PlayCommand': command,
        });

        expect(ctx.entries, entries);
        expect(ctx.playing.playing, 'e1');
      });

      test('$command says so when nothing of it may be played', () async {
        final ctx = await _newContext();
        ctx.server.answers['GET /Items'] = {'Items': <Object>[]};

        await ctx.play({
          'ItemIds': ['hidden'],
          'PlayCommand': command,
        });

        expect(ctx.screen.log, ['explain notAllowed']);
      });

      test('$command plays when nothing does', () async {
        final ctx = await _newContext();

        await ctx.play({
          'ItemIds': ['e3'],
          'PlayCommand': command,
        });

        expect(ctx.playing.playing, 'e3');
      });
    }
  });

  group('playing', () {
    Future<_Context> newPlaying() async {
      final ctx = await _newContext();
      await ctx.play({
        'ItemIds': ['e1', 'e2', 'e3'],
        'StartIndex': 1,
        'StartPositionTicks': const Duration(minutes: 5).inTicks,
      });
      return ctx;
    }

    test('is paused, resumed and toggled', () async {
      final ctx = await newPlaying();
      final phases = <PlaybackPhase>[];

      for (final command in ['Pause', 'Unpause', 'PlayPause', 'PlayPause']) {
        await ctx.control(command);
        phases.add(ctx.state.phase);
      }

      expect(phases, [PlaybackPhase.paused, PlaybackPhase.playing, PlaybackPhase.paused, PlaybackPhase.playing]);
    });

    for (final command in ['Unpause', 'PlayPause']) {
      test('$command tries what has failed again', () async {
        const request = 'POST /Items/e2/PlaybackInfo';
        final ctx = await _newContext();
        final answer = ctx.server.answers[request];
        ctx.server.answers[request] = 404;
        await ctx.play({
          'ItemIds': ['e1', 'e2', 'e3'],
          'StartIndex': 1,
        });
        expect(ctx.player.hasFailed, isTrue);

        ctx.server.answers[request] = answer;
        await ctx.control(command);

        expect((ctx.playing.playing, ctx.state.phase), ('e2', PlaybackPhase.playing));
      });
    }

    for (final (command, seconds) in [('Seek', 90), ('Rewind', 290), ('FastForward', 330)]) {
      test('$command moves to $seconds s', () async {
        final ctx = await newPlaying();

        await ctx.control(command, position: const Duration(seconds: 90).inTicks);

        expect(ctx.player.playback.position.value.inSeconds, seconds);
      });
    }

    test('moves through the queue', () async {
      final ctx = await newPlaying();

      await ctx.control('NextTrack');
      expect(ctx.playing.playing, 'e3');
      await ctx.control('PreviousTrack');

      expect(ctx.playing.playing, 'e2');
    });

    test('counts as someone who is still watching', () async {
      final ctx = await _newContext(type: 'Episode');
      ctx.playing.person.stillWatching.value = StillWatchingLimit.short;
      await ctx.play({
        'ItemIds': ['e1', 'e2'],
      });
      await ctx.playing.wait(const Duration(minutes: 61));

      await ctx.obey('SetVolume', {'Volume': '40'});
      await ctx.playing.finishItem();

      expect(ctx.player.state.value.isAskingToGoOn, isFalse);
    });

    test('stops', () async {
      final ctx = await newPlaying();

      await ctx.control('Stop');

      expect(ctx.player.isIdle, isTrue);
    });

    test('is told to change the queue, volume and quality', () async {
      final ctx = await newPlaying();

      await ctx.obey('SetRepeatMode', {'RepeatMode': 'RepeatAll'});
      await ctx.obey('SetShuffleQueue', {'ShuffleMode': 'Shuffle'});
      await ctx.obey('SetVolume', {'Volume': '35'});
      await ctx.obey('VolumeUp');
      await ctx.obey('ToggleMute');
      await ctx.obey('SetMaxStreamingBitrate', {'Bitrate': '8000000'});

      final queue = ctx.player.queue.state.value;
      expect((queue.repeat, queue.order), (RepeatMode.repeatAll, PlaybackOrder.shuffle));
      expect(ctx.screen.log, ['volume 35', 'volume 40', 'volume 40 off']);
      expect(ctx.state.maxBitrate, 8000000);
    });

    test('ignores tracks and modes that do not exist', () async {
      final ctx = await newPlaying();

      await ctx.obey('SetAudioStreamIndex', {'Index': '9'});
      await ctx.obey('SetSubtitleStreamIndex', {'Index': '9'});
      await ctx.obey('SetRepeatMode', {'RepeatMode': 'RepeatSometimes'});

      expect((ctx.state.audioIndex, ctx.state.subtitleIndex), (null, null));
      expect(ctx.player.queue.state.value.repeat, RepeatMode.repeatNone);
    });

    test('turns subtitles off', () async {
      final ctx = await newPlaying();
      await ctx.player.playback.selectSubtitle(3);

      await ctx.obey('SetSubtitleStreamIndex', {'Index': '-1'});

      expect(ctx.state.subtitleIndex, isNull);
    });

    test('is not covered by what someone looks at on the phone, also while it is only heard', () async {
      final ctx = await newPlaying();
      await ctx.obey('DisplayContent', {'ItemId': 'e3'});
      expect(ctx.screen.log, isEmpty);

      ctx.player.hidePicture(PictureHiding.unseen);
      await ctx.obey('DisplayContent', {'ItemId': 'e3'});

      expect(ctx.screen.log, isEmpty);
    });

    test('goes to the next item when nothing on screen changes channels', () async {
      final ctx = await newPlaying();
      await ctx.obey('ChannelUp');
      expect(ctx.playing.playing, 'e2');

      ctx.screen.unused.add(RemoteButton.channelUp);
      await ctx.obey('ChannelUp');

      expect(ctx.playing.playing, 'e3');
    });
  });

  test('the screens do what they are told', () async {
    final ctx = await _newContext();
    ctx.server.answers['GET /Items/e1/LocalTrailers'] = <Object>[];

    for (final (name, arguments) in [
      ('MoveLeft', const <String, Object?>{}),
      ('Back', const <String, Object?>{}),
      ('SendString', {'String': 'harbour'}),
      ('GoToSearch', const <String, Object?>{}),
      ('Guide', const <String, Object?>{}),
      ('DisplayContent', {'ItemId': 'e1'}),
      ('DisplayMessage', {'Header': 'Dinner', 'Text': 'is ready', 'TimeoutMs': '4000'}),
      ('DisplayMessage', {'Text': 'Read me'}),
      ('DisplayMessage', {'Everyfin': 'simple', 'Text': 'silent'}),
      ('DisplayMessage', {'Everyfin': 'debug'}),
      ('PlayTrailers', {'ItemId': 'e1'}),
      ('TakeScreenshot', const <String, Object?>{}),
    ]) {
      await ctx.obey(name, arguments);
    }

    expect(ctx.screen.log, [
      'press left',
      'press back',
      'type harbour',
      'open search',
      'open guide',
      'show e1',
      'tell Dinner: is ready for 0:00:04.000000',
      'tell null: Read me for null',
      'explain noTrailer',
    ]);
  });

  group('the time that somebody has for today', () {
    const me = 'GET /everyfin/api/limits/1/me';
    const news = {'Header': 'Everyfin', 'Text': 'From the server', 'TimeoutMs': '10000', 'Everyfin': 'time'};
    Object? example(String name) => jsonDecode(readFile('../../plugin/examples/limits/$name.json'));

    test('is told of in words of our own', () async {
      final ctx = _Context(isLimited: true);
      await ctx.start();
      ctx.server.answers[me] = Sequence([
        for (final name in ['me', 'me-finishing', 'me-finishing', 'me']) example(name),
      ]);
      for (var i = 0; i < 4; i++) {
        await ctx.obey('DisplayMessage', news);
      }

      expect(ctx.screen.log, ['time little', 'time finishing', 'time more']);
    });

    test('is told of in those of the server when nobody knows more', () async {
      final ctx = _Context(isLimited: true);
      await ctx.start();
      await ctx.obey('DisplayMessage', news);

      expect(ctx.screen.log, ['tell Everyfin: From the server for 0:00:10.000000']);
    });

    for (final (what, isLimited, answer, isHeld) in [
      ('holds back what plays when it is over', true, 'me-over', true),
      ('ends nothing while there is some left', true, 'me', false),
      ('is not asked about without a limit', false, 'me-over', false),
    ]) {
      test(what, () async {
        final ctx = _Context(isLimited: isLimited);
        await ctx.start();
        await ctx.play({
          'ItemIds': ['e1'],
        });
        ctx.server.answers[me] = example(answer);
        await ctx.control('Stop');

        expect((ctx.player.isIdle, ctx.player.state.value.failure is TimeIsOver), (!isHeld, isHeld));
        expect(ctx.server.to('/everyfin/api/limits/1/me').isEmpty, !isLimited);

        await ctx.control('Stop');
        expect(ctx.player.isIdle, isTrue);
      });
    }

    test('says on which device films may be taken along', () async {
      final ctx = _Context(isLimited: true);
      await ctx.start();
      ctx.server.answers[me] = example('me');
      const away = {'Header': 'Everyfin', 'Text': 'Films can be downloaded on this device now.', 'Everyfin': 'away'};
      await ctx.obey('DisplayMessage', away);
      expect(ctx.screen.log, ['device false']);

      // Nobody knows what has changed then, and it is asked again with everything else.
      ctx.server.answers[me] = const ServerUnreachable('away');
      await ctx.obey('DisplayMessage', away);
      expect(ctx.screen.log, ['device false']);
    });

    for (final (what, begin) in [
      ('music', (_Context ctx) => ctx.player.playAll([BaseItemDto(queue.newItem('e2', type: 'Audio'))])),
      ('another film', (_Context ctx) => ctx.player.playAll([BaseItemDto(queue.newItem('e2', type: 'Movie'))])),
      ('the next in line', (_Context ctx) => ctx.player.next()),
    ]) {
      test('ends nothing that began while the server was asked, such as $what', () async {
        for (final answer in ['me-over', 'me']) {
          final ctx = _Context(isLimited: true);
          await ctx.start();
          await ctx.play({
            'ItemIds': ['e1', 'e2'],
          });
          final slow = ctx.server.answers[me] = Completer<Object?>();
          await ctx.control('Stop');
          await begin(ctx);
          slow.complete(example(answer));
          await pumpEventQueue();

          expect((ctx.playing.phase, ctx.playing.playing), (QueuePhase.open, 'e2'), reason: answer);
        }
      });
    }

    for (final slow in [me, 'GET /everyfin/api/about']) {
      test('holds back what plays when the first limit there ever was leaves nothing, and $slow is slow', () async {
        final ctx = _Context();
        await ctx.start();
        await ctx.play({
          'ItemIds': ['e1'],
        });
        final said = <String, Object?>{
          me: example('me-over'),
          'GET /everyfin/api/about': jsonDecode(readFile('../../plugin/examples/about/with-a-limit.json')),
        };
        final held = Completer<Object?>();
        ctx.server.answers
          ..addAll(said)
          ..[slow] = held;
        await ctx.obey('DisplayMessage', news);
        await ctx.control('Stop');
        held.complete(said[slow]);
        await pumpEventQueue();

        expect(ctx.player.state.value.failure, isA<TimeIsOver>());
        expect(ctx.screen.log, ['time over']);
      });
    }
  });

  test('what is over is not opened again by a change to it', () async {
    final ctx = await _newContext();
    final film = ctx.server.answers['GET /Items/e1']! as Map<String, Object?>;
    final source = {
      ...(film['MediaSources']! as List<Object?>).single! as Map<String, Object?>,
      'MediaStreams': [
        {'Type': 'Audio', 'Index': 1, 'Codec': 'aac'},
        {'Type': 'Audio', 'Index': 2, 'Codec': 'ac3'},
      ],
    };
    ctx.server.answers['GET /Items/e1'] = {
      ...film,
      'MediaSources': [source],
    };
    ctx.server.answers['POST /Items/e1/PlaybackInfo'] = {
      'PlaySessionId': 'e1',
      'MediaSources': [source],
    };
    await ctx.play({
      'ItemIds': ['e1'],
      'AudioStreamIndex': 1,
    });
    await ctx.control('Stop');

    await ctx.obey('SetAudioStreamIndex', {'Index': '2'});
    await ctx.obey('SetSubtitleStreamIndex', {'Index': '-1'});
    await ctx.obey('SetMaxStreamingBitrate', {'Bitrate': '8000000'});

    expect(ctx.playing.player.sessions, hasLength(1));
    expect(ctx.state.phase, PlaybackPhase.stopped);
  });

  test('nothing playing means nothing to control, here or on the device chosen here', () async {
    final ctx = await _newContext();
    ctx.player.director = _Elsewhere();

    for (final command in ['Pause', 'Seek', 'NextTrack', 'FastForward']) {
      await ctx.control(command);
    }
    await ctx.obey('SetVolume', {'Volume': '0'});
    await ctx.obey('SetSubtitleStreamIndex', {'Index': '-1'});
    await ctx.obey('SetRepeatMode', {'RepeatMode': 'RepeatAll'});
    await ctx.obey('SetShuffleQueue', {'ShuffleMode': 'Shuffle'});

    expect(ctx.player.playback.volume.value.level, PlaybackVolume.highest);
    expect(ctx.player.playback.position.value, Duration.zero);
    expect(ctx.screen.log, isEmpty);
  });
}
