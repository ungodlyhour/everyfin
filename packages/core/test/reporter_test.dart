import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'memory_note.dart';

const _end = 'DELETE /Videos/ActiveEncodings';
const _report = 'POST /Sessions/Playing/Stopped';
const _close = 'POST /LiveStreams/Close';
const _claim = 'POST /Sessions/Playing/Progress';
const _ping = 'POST /Sessions/Playing/Ping';
const _withoutAnswer = <Object?>[401, 404, 500, ServerUnreachable('')];

/// What the server shows of a conversion that runs, and of one that has ended or just begun.
const _running = {'Bitrate': 1000000, 'Framerate': 25};
const _still = {'Bitrate': 1000000};

const _film = MediaSourceInfo({'Id': 'source1'});
const _channel = MediaSourceInfo({
  'Id': 'source1',
  'LiveStreamId': 'tuner1',
  'Path': 'http://10.0.0.5:8096/LiveTv/LiveStreamFiles/abc/stream.ts',
});
const _unsharedChannel = MediaSourceInfo({
  'Id': 'source1',
  'LiveStreamId': 'tuner1',
  'Path': 'http://provider/one.m3u8',
});

PlaybackSnapshot _newSnapshot({
  PlayMethod method = PlayMethod.transcode,
  MediaSourceInfo source = _film,
  String playSessionId = 'session1',
  UserItemDataDto? marks,
  bool isAtEnd = false,
  bool isLeftEarly = false,
}) => PlaybackSnapshot(
  itemId: 'item1',
  plan: PlaybackPlan(
    uri: Uri.parse('http://server/video'),
    method: method,
    playSessionId: playSessionId,
    source: source,
  ),
  position: const Duration(minutes: 1),
  isPaused: false,
  audioIndex: null,
  subtitleIndex: null,
  marks: marks,
  isAtEnd: isAtEnd,
  isLeftEarly: isLeftEarly,
);

class _SlowStore extends MemoryStore {
  Completer<void>? writing;

  @override
  Future<void> write(String key, String? value) async {
    await super.write(key, value);
    await writing?.future;
  }
}

class _Context {
  final server = FakeServer({
    'POST /Sessions/Playing': 204,
    _claim: 204,
    _end: 204,
    _report: 204,
    _close: 204,
    'GET /LiveTv/Timers': {'Items': <Object?>[]},
    'GET /Items/item1': {
      'Id': 'item1',
      'UserData': {'Played': true},
    },
    'DELETE /UserPlayedItems/item1': <String, Object?>{},
  });
  final changes = <LibraryChange>[];
  final store = _SlowStore();
  final note = MemoryNote();
  OpenStreams streams = OpenStreams();
  bool isKnown = true;
  Duration now = Duration.zero;
  DateTime get time => DateTime(2026).add(now);
  late KeptChannel kept = _startKept();
  late PlaybackReporter sut = _start();

  KeptChannel _startKept() => KeptChannel(
    store: store,
    accountId: 'server1/user1',
    userId: 'user1',
    streams: streams,
    isKnown: () => isKnown,
    logger: MemoryLogger(),
  );

  PlaybackReporter _start() => PlaybackReporter(
    client: server.client(),
    logger: MemoryLogger(),
    queue: PlayQueue(),
    streams: streams,
    kept: kept,
    onStopped: changes.add,
    now: () => time,
  );

  /// A channel plays, and the server knows it.
  Future<PlaybackSnapshot> startChannel(MediaSourceInfo source, {bool isLeftEarly = false}) async {
    final snapshot = _newSnapshot(source: source, isLeftEarly: isLeftEarly);
    await sut.claim(snapshot.plan);
    await sut.start(snapshot);
    server.requests.clear();
    return snapshot;
  }

  /// The app has ended after a channel was opened, and starts again.
  Future<void> startAgain({PlayMethod method = PlayMethod.transcode}) async {
    await sut.claim(_newSnapshot(source: _channel, method: method).plan);
    restart();
  }

  void restart() {
    server.requests.clear();
    streams = OpenStreams();
    kept = _startKept();
    sut = _start();
  }

  Future<void> returnLeft({bool Function() isIdle = _isIdle}) => sut.returnLeft(isIdle: isIdle);

  static bool _isIdle() => true;

  /// What the server says is on here. Of a conversion it shows [before], and [after] somebody ended one.
  void showSession({
    String? channel,
    String user = 'user1',
    String client = 'test',
    String? playing = 'source1',
    bool isPaused = false,
    List<Map<String, Object?>?> before = const [_running],
    List<Map<String, Object?>?> after = const [_still],
  }) {
    final first = [...before];
    final next = [...after];
    server.answers['GET /Sessions'] = () {
      final shown = server.to('/Videos/ActiveEncodings').isEmpty ? first : next;
      final conversion = shown.length > 1 ? shown.removeAt(0) : shown.single;
      return [
        {
          'UserId': user,
          'Client': client,
          'PlayState': {'LiveStreamId': ?channel, 'MediaSourceId': ?playing, 'IsPaused': isPaused},
          'NowPlayingItem': ?playing == null ? null : const {'Id': 'item1'},
          'TranscodingInfo': ?conversion,
        },
      ];
    };
  }

  /// The server has seen the app go, and knows this device only since the new start.
  void showNewSession({
    List<Map<String, Object?>?> before = const [_running],
    List<Map<String, Object?>?> after = const [_still],
  }) => showSession(playing: null, before: before, after: after);

  /// Another copy of the app on the same device, as another tab of a browser is.
  PlaybackReporter openCopy() => PlaybackReporter(
    client: server.client(),
    logger: MemoryLogger(),
    queue: PlayQueue(),
    seats: ChannelSeats(note: note, now: () => time),
    now: () => time,
  );

  /// Who told the server what, and about which channel and conversion.
  Iterable<(String?, String, Object?, Object?)> get told => server.requests.map((request) {
    final body = request.body as Map<String, Object?>?;
    final device = RegExp('DeviceId="([^"]+)"').firstMatch(request.headers['Authorization']!)?[1];
    return (device, '${request.method} ${request.uri.path}', body?['LiveStreamId'], body?['PlaySessionId']);
  });

  /// What the server is told to be on here, by each report until its end.
  Iterable<Object?> get liveStreams => server.requests
      .where((request) => {'/Sessions/Playing', '/Sessions/Playing/Progress'}.contains(request.uri.path))
      .map((request) => (request.body! as Map<String, Object?>)['LiveStreamId']);

  Iterable<Object?> get reports => server.to('/Sessions/Playing/Stopped').map((request) => request.body);

  Map<String, Object?> get report => reports.single! as Map<String, Object?>;
}

Matcher isToldBy(String device) =>
    predicate<(String?, String, Object?, Object?)>((told) => told.$1 == device, 'told by $device');

void main() {
  late _Context ctx;
  setUp(() => ctx = _Context());

  group('the end of a film', () {
    test('has its place noted first, and the page behind it told', () async {
      final ending = ctx.server.answers[_end] = Completer<Object?>();

      unawaited(ctx.sut.stop(_newSnapshot(isLeftEarly: true)));
      await pumpEventQueue();

      expect(ctx.server.changes, [_report, 'DELETE /UserPlayedItems/item1', _end]);
      expect(ctx.changes, hasLength(1));
      ending.complete();
      await ctx.sut.isDone;
      expect(ctx.changes, hasLength(1));
    });

    group('that has other versions', () {
      const mark = 'POST /UserPlayedItems/source1';
      const place = 'PlaybackPositionTicks';
      final later = const Duration(minutes: 5).inTicks;

      /// Ends it after the version was left like this. A server before version 12 leaves that so.
      Future<void> end(Object? answer, {MediaSourceInfo source = _film, bool isAtEnd = true}) async {
        ctx.server.answers.addAll({'GET /Items/source1': answer, mark: <String, Object?>{}});
        await ctx.sut.stop(_newSnapshot(method: PlayMethod.directPlay, source: source, isAtEnd: isAtEnd));
      }

      Map<String, Object?> version(Map<String, Object?> marks) => {'Id': 'source1', 'UserData': marks};

      for (final (reason, marks) in [
        ('was not watched before', <String, Object?>{}),
        ('was left somewhere once', {'Played': true, place: later}),
      ]) {
        test('marks the one that was on when it $reason', () async {
          await end(version(marks));

          expect(ctx.server.changes, [_report, mark]);
          expect(ctx.changes, hasLength(1));
        });
      }

      test('marks nothing where the server has done that', () async {
        await end(version({'Played': true}));

        expect(ctx.server.changes, [_report]);
      });

      test('is noted also when nobody knows that version', () async {
        await end(404);

        expect(ctx.server.changes, [_report]);
        expect(ctx.changes, hasLength(1));
      });

      for (final (reason, source, isAtEnd) in [
        ('somebody left before the end', _film, false),
        ('the version is the title itself', const MediaSourceInfo({'Id': 'item1'}), true),
      ]) {
        test('is not asked about them when $reason', () async {
          await end(version({}), source: source, isAtEnd: isAtEnd);

          expect(ctx.server.requests, hasLength(1));
        });
      }
    });

    test('does not have the server clear up before it notes the place', () async {
      await ctx.sut.stop(_newSnapshot());

      expect(ctx.report, isNot(contains('PlaySessionId')));
      expect(ctx.server.to('/Videos/ActiveEncodings').single.uri.queryParameters, {
        'deviceId': 'test',
        'playSessionId': 'session1',
      });
    });

    group('that the server does not hear', () {
      late HeldTimers timers;
      setUp(() => timers = HeldTimers());

      Future<void> stop(Object? answer, [PlaybackSnapshot? snapshot]) async {
        ctx.server.answers[_report] = answer;
        timers.run(() => unawaited(ctx.sut.stop(snapshot ?? _newSnapshot())));
        await pumpEventQueue();
      }

      for (final answer in [500, const ServerUnreachable('')]) {
        test('is told again: $answer', () async {
          await stop(answer);
          expect(ctx.server.changes, [_report]);
          expect(ctx.changes, isEmpty);

          ctx.server.answers[_report] = 204;
          await timers.elapse(stopRetryDelays.first);

          expect(ctx.server.changes, [_report, _report, _end]);
          expect(ctx.changes, hasLength(1));
        });
      }

      test('ends the conversion in the end', () async {
        await stop(500);
        for (final delay in stopRetryDelays) {
          await timers.elapse(delay);
        }

        expect(ctx.server.changes, [_report, _report, _report, _end]);
        expect(ctx.changes, isEmpty);
      });

      test('is not told again to one that says no', () async {
        await stop(404);

        expect(ctx.server.changes, [_report, _end]);
      });

      test('is told once of a channel, because the server counts that', () async {
        await stop(500, await ctx.startChannel(_channel));
        await timers.elapse(stopRetryDelays.first);

        expect(ctx.server.changes, [_end, _claim, _report]);
      });
    });

    test('ends nothing when the file was played as it is', () async {
      await ctx.sut.stop(_newSnapshot(method: PlayMethod.directPlay));

      expect(ctx.server.changes, [_report]);
    });

    for (final answer in _withoutAnswer) {
      test('is noted when the conversion does not end: $answer', () async {
        ctx.server.answers[_end] = answer;

        await ctx.sut.stop(_newSnapshot());
        await ctx.sut.progress(_newSnapshot());

        expect(ctx.changes, hasLength(1));
        expect(ctx.server.changes, [_report, _end, 'POST /Sessions/Playing']);
      });
    }
  });

  group('the end of a channel', () {
    for (final (what, leave) in [
      ('stopped', (PlaybackReporter sut, PlaybackSnapshot snapshot) => sut.stop(snapshot, isGoodbye: true)),
      ('given back', (PlaybackReporter sut, PlaybackSnapshot snapshot) => sut.abandon(snapshot.plan, isGoodbye: true)),
    ]) {
      test('is a single report when the app may end before a second one: $what', () async {
        final snapshot = await ctx.startChannel(_channel);

        await leave(ctx.sut, snapshot);

        expect(ctx.server.changes, [_report]);
        expect(ctx.report, allOf(containsPair('LiveStreamId', 'tuner1'), containsPair('PlaySessionId', 'session1')));
        expect(ctx.kept.read(), isNull);
      });

      test('names nothing that the server may have back by itself, also when the app may end: $what', () async {
        final snapshot = await ctx.startChannel(_channel);
        ctx.now += heardConversionLimit;

        await leave(ctx.sut, snapshot);

        for (final report in ctx.reports) {
          expect(report, allOf(isNot(contains('LiveStreamId')), isNot(contains('PlaySessionId'))));
        }
        expect(ctx.server.changes, isNot(contains(_end)));
      });

      test(
        'ends the conversion first when the server never heard whose it is, also when the app may end: $what',
        () async {
          final snapshot = _newSnapshot(source: _channel);

          await leave(ctx.sut, snapshot);

          expect(ctx.server.changes.first, _end);
          expect(ctx.server.changes.last, _close);
          expect(
            ctx.reports.whereType<Map<String, Object?>>().map((report) => report['LiveStreamId']),
            everyElement(isNull),
          );
        },
      );

      // An app out of sight hangs up after a while, and the session would give the channel back beside the report.
      test('takes it out of the session first when that still has it, also when the app may end: $what', () async {
        final snapshot = _newSnapshot(source: _channel);
        await ctx.sut.claim(snapshot.plan);
        ctx.server.requests.clear();

        await leave(ctx.sut, snapshot);

        expect(ctx.server.changes, [_end, _claim, _report]);
      });
    }

    test('gives the tuner back once nothing reads from it any more', () async {
      final snapshot = await ctx.startChannel(_channel);
      final ending = ctx.server.answers[_end] = Completer<Object?>();

      unawaited(ctx.sut.stop(snapshot));
      await pumpEventQueue();
      expect(ctx.reports, isEmpty);
      ending.complete();
      await ctx.sut.isDone;

      expect(ctx.report, allOf(containsPair('LiveStreamId', 'tuner1'), containsPair('PlaySessionId', 'session1')));
      expect(ctx.changes, hasLength(1));
    });

    for (final (what, isStopped, end) in [
      ('stopped', true, (PlaybackReporter sut, PlaybackSnapshot snapshot) => sut.stop(snapshot)),
      ('given back', false, (PlaybackReporter sut, PlaybackSnapshot snapshot) => sut.abandon(snapshot.plan)),
    ]) {
      test('leaves it to the session while its conversion ends, in case the app ends in between: $what', () async {
        final snapshot = await ctx.startChannel(_channel);
        ctx.server.answers[_end] = Completer<Object?>();
        ctx.now += heardConversionLimit - const Duration(seconds: 1);

        unawaited(end(ctx.sut, snapshot));
        await pumpEventQueue();

        expect(ctx.server.changes, [_end, _claim]);
        expect(ctx.liveStreams, ['tuner1']);
      });

      for (final (silence, isHeardAgain) in [('a silence', false), ('a silence that is over', true)]) {
        // Given back by the app as well, it would be taken away from someone else.
        test('is left to its conversion after $silence, because the server may have ended that: $what', () async {
          final snapshot = await ctx.startChannel(_channel);
          ctx.now += heardConversionLimit;
          if (isHeardAgain) {
            await ctx.sut.progress(snapshot);
          }
          ctx.server.requests.clear();

          await end(ctx.sut, snapshot);

          expect(ctx.server.changes, isStopped ? [_report] : isEmpty);
          for (final report in ctx.reports) {
            expect(report, allOf(isNot(contains('LiveStreamId')), isNot(contains('PlaySessionId'))));
          }
          expect(
            ctx.streams.findLeft('tuner1', now: ctx.time),
            isNotNull,
            reason: 'it is not said to be here again before',
          );
          ctx.streams.settle('tuner1');
        });
      }

      // An app that is hidden hangs up meanwhile, and the session gives back what it has.
      test('leaves it to the session for a moment only: $what', () async {
        final timers = HeldTimers();
        final snapshot = await ctx.startChannel(_channel);
        final ending = ctx.server.answers[_end] = Completer<Object?>();

        unawaited(timers.run(() => end(ctx.sut, snapshot)));
        await timers.elapse(sessionLoanLimit);
        expect(ctx.liveStreams, ['tuner1', null]);
        ending.complete();
        await pumpEventQueue();

        expect(ctx.reports, hasLength(1));
        expect(sessionLoanLimit, lessThan(lastReportLimit));
      });

      for (final (answer, besides) in [(204, ''), (500, ', and the session may still have it')]) {
        test('is left to its conversion after a sleep before its picture was there: $what$besides', () async {
          final snapshot = _newSnapshot(source: _channel);
          await ctx.sut.claim(snapshot.plan);
          ctx.server.answers[_claim] = answer;
          await ctx.sut.handOver(snapshot.plan);
          ctx.now += heardConversionLimit;
          ctx.server.requests.clear();

          await end(ctx.sut, snapshot);

          expect(ctx.server.changes, isStopped ? [_report] : isEmpty);
          for (final report in ctx.reports) {
            expect(report, allOf(isNot(contains('LiveStreamId')), isNot(contains('PlaySessionId'))));
          }
        });
      }

      test('is left to its conversion when the picture came after a sleep: $what', () async {
        final snapshot = _newSnapshot(source: _channel);
        await ctx.sut.claim(snapshot.plan);
        await ctx.sut.handOver(snapshot.plan);
        ctx.now += heardConversionLimit;
        await ctx.sut.start(snapshot);
        ctx.server.requests.clear();

        await end(ctx.sut, snapshot);

        expect(ctx.server.changes, isStopped ? [_report] : isEmpty);
      });

      test(
        'is left to its conversion after a sleep in which the server still had to hear that it is here: $what',
        () async {
          final snapshot = _newSnapshot(source: _channel);
          final knowing = ctx.server.answers[_claim] = Completer<Object?>();
          unawaited(ctx.sut.claim(snapshot.plan));
          // The player begins now, whether or not the server has answered.
          unawaited(ctx.sut.handOver(snapshot.plan));
          await pumpEventQueue();
          ctx.now += heardConversionLimit;
          knowing.complete();
          await ctx.sut.isDone;
          ctx.server.requests.clear();

          await end(ctx.sut, snapshot);

          expect(ctx.server.changes, isStopped ? [_report] : isEmpty);
        },
      );

      test('goes back at once however long its picture took: $what', () async {
        final snapshot = _newSnapshot(source: _channel);
        ctx.server.answers[_ping] = 204;
        await ctx.sut.claim(snapshot.plan);
        await ctx.sut.handOver(snapshot.plan);
        for (var waited = Duration.zero; waited < heardConversionLimit * 2; waited += progressReportInterval) {
          ctx.now += progressReportInterval;
          await ctx.sut.wait(snapshot.plan);
        }
        await ctx.sut.start(snapshot);
        ctx.server.requests.clear();

        await end(ctx.sut, snapshot);

        expect(ctx.server.changes, [_end, _claim, _report]);
      });

      test('goes back also when the session cannot be told: $what', () async {
        final snapshot = await ctx.startChannel(_channel);
        ctx.server.answers[_claim] = 500;

        await end(ctx.sut, snapshot);

        expect(ctx.server.changes, [_end, _claim, _report]);
      });
    }

    test('is not put off by a picture that takes long when the channel plays as it is sent', () async {
      final snapshot = _newSnapshot(source: _channel, method: PlayMethod.directPlay);
      await ctx.sut.claim(snapshot.plan);
      ctx.server.requests.clear();

      await ctx.sut.wait(snapshot.plan);

      expect(ctx.server.changes, isEmpty);
    });

    test('waits until the server has cleared up when the converter has a line of its own', () async {
      final snapshot = await ctx.startChannel(_unsharedChannel);

      await ctx.sut.stop(snapshot);

      expect(ctx.server.changes, [_report]);
      expect(ctx.report, allOf(containsPair('LiveStreamId', 'tuner1'), containsPair('PlaySessionId', 'session1')));
      expect(ctx.changes, hasLength(1));
    });

    for (final answer in _withoutAnswer) {
      test('leaves the conversion to the report when it does not end: $answer', () async {
        final snapshot = await ctx.startChannel(_channel, isLeftEarly: true);
        ctx.server.answers[_end] = answer;

        await ctx.sut.stop(snapshot);

        expect(ctx.server.changes, [_end, _claim, _report, 'DELETE /UserPlayedItems/item1']);
        expect(ctx.report, containsPair('PlaySessionId', 'session1'));
        expect(ctx.changes, hasLength(1));
      });
    }
  });

  group('tells what the server has noted something about', () {
    const series = BaseItemDto({
      'Id': 'series1',
      'Type': 'Series',
      'UserData': {'Key': '305074'},
    });
    const others = [
      BaseItemDto({'Id': 'item2'}),
      BaseItemDto({
        'Id': 'series2',
        'Type': 'Series',
        'UserData': {'Key': '305075'},
      }),
    ];

    test('with the series that says how many episodes are left', () async {
      await ctx.sut.stop(_newSnapshot(marks: const UserItemDataDto({'Key': '305074001002'})));

      final change = ctx.changes.single;
      expect(
        change.isAbout(const [
          BaseItemDto({'Id': 'item1'}),
        ]),
        isTrue,
      );
      expect(change.isAbout(const [series]), isTrue);
      expect(change.isAbout(others), isFalse);
      expect(change.isContent, isFalse);
    });

    test('by its ids alone when it has several versions', () async {
      await ctx.sut.stop(_newSnapshot());

      for (final id in ['item1', 'source1']) {
        expect(
          ctx.changes.single.isAbout([
            BaseItemDto({'Id': id}),
          ]),
          isTrue,
        );
      }
      expect(ctx.changes.single.isAbout(const [series, ...others]), isFalse);
    });

    test('when it is taken back, because nobody is to know of it any more', () async {
      await ctx.sut.start(_newSnapshot());
      ctx.sut.isUnnoted.value = true;

      await ctx.sut.stop(_newSnapshot());

      expect(
        ctx.changes.single.isAbout(const [
          BaseItemDto({'Id': 'item1'}),
        ]),
        isTrue,
      );
    });
  });

  group('from the moment it is open', () {
    const known = {'LiveStreamId': 'tuner1', 'PlaySessionId': 'session1', 'IsPaused': true};

    for (final isUnnoted in [false, true]) {
      final besides = isUnnoted ? ', also when nobody is to know' : '';

      for (final method in [PlayMethod.directPlay, PlayMethod.transcode]) {
        test('a channel is known to be here, without its title: ${method.value}$besides', () async {
          ctx.sut.isUnnoted.value = isUnnoted;

          await ctx.sut.claim(_newSnapshot(source: _channel, method: method).plan);

          expect(ctx.server.changes, [_claim]);
          expect(ctx.server.requests.single.body, known);
        });
      }

      test('only the end of its conversion gives a channel back once that begins, or the server would do so twice'
          '$besides', () async {
        ctx.sut.isUnnoted.value = isUnnoted;
        final snapshot = _newSnapshot(source: _channel);
        await ctx.sut.claim(snapshot.plan);
        ctx.server.requests.clear();

        await ctx.sut.handOver(snapshot.plan);
        await ctx.sut.start(snapshot);
        await ctx.sut.progress(snapshot);

        expect(ctx.server.requests.first.body, {'IsPaused': true});
        expect(ctx.liveStreams, isNot(contains('tuner1')));
      });

      test('the end of the session gives back a channel that plays as it is sent$besides', () async {
        ctx.sut.isUnnoted.value = isUnnoted;
        final snapshot = _newSnapshot(source: _channel, method: PlayMethod.directPlay);
        await ctx.sut.claim(snapshot.plan);

        await ctx.sut.handOver(snapshot.plan);
        await ctx.sut.start(snapshot);
        await ctx.sut.progress(snapshot);

        expect(ctx.liveStreams, everyElement('tuner1'));
      });
    }

    for (final (kind, method, last) in [
      ('is known to be here again', PlayMethod.directPlay, known),
      ('that is converted stays known to be here', PlayMethod.transcode, null),
    ]) {
      test('a channel $kind once nobody is to know its title any more', () async {
        final snapshot = _newSnapshot(source: _channel, method: method);
        await ctx.sut.claim(snapshot.plan);
        await ctx.sut.start(snapshot);
        ctx.server.requests.clear();
        ctx.sut.isUnnoted.value = true;

        await ctx.sut.progress(snapshot);

        expect(ctx.reports.single, {'ItemId': 'item1', 'Failed': true});
        expect(ctx.server.to('/Sessions/Playing/Progress').map((request) => request.body), [?last]);
      });
    }

    test(
      'it is said again that only the end of the conversion gives it back when the server did not hear that',
      () async {
        ctx.sut.isUnnoted.value = true;
        final snapshot = _newSnapshot(source: _channel);
        await ctx.sut.claim(snapshot.plan);
        ctx.server.answers[_claim] = 500;
        await ctx.sut.handOver(snapshot.plan);
        ctx.server.answers[_claim] = 204;
        ctx.server.answers[_ping] = 204;
        ctx.server.requests.clear();

        await ctx.sut.start(snapshot);
        await ctx.sut.progress(snapshot);

        expect(ctx.liveStreams, [null]);
      },
    );

    test('a channel is known to be here later when the server was away', () async {
      final snapshot = _newSnapshot(source: _channel);
      ctx.server.answers[_claim] = const ServerUnreachable('', wasHeard: false);
      await ctx.sut.claim(snapshot.plan);
      await ctx.sut.handOver(snapshot.plan);
      ctx.server.answers[_claim] = 204;
      ctx.server.requests.clear();

      await ctx.sut.start(snapshot);
      await ctx.sut.progress(snapshot);

      expect(ctx.server.changes, [_claim, _claim, 'POST /Sessions/Playing', _claim]);
      expect(ctx.server.requests.first.body, known);
      expect(ctx.liveStreams.skip(1), everyElement(isNull));
    });

    test('a film is not, because it keeps nothing open', () async {
      final snapshot = _newSnapshot();

      await ctx.sut.claim(snapshot.plan);
      await ctx.sut.handOver(snapshot.plan);

      expect(ctx.server.requests, isEmpty);
    });
  });

  group('a channel that is open here', () {
    const open = (liveStreamId: 'tuner1', playSessionId: 'session1', sourceId: 'source1', isConverted: true);
    final plan = _newSnapshot(source: _channel).plan;

    test('is written down without waiting for the server, and struck out once that has it back', () async {
      final knowing = ctx.server.answers[_claim] = Completer<Object?>();
      unawaited(ctx.sut.claim(plan));
      await pumpEventQueue();
      expect(ctx.kept.read(), open);
      knowing.complete();

      await ctx.sut.stop(_newSnapshot(source: _channel));

      expect(ctx.store.values, isEmpty);
    });

    test('is struck out as well when it never started', () async {
      await ctx.sut.claim(plan);

      await ctx.sut.abandon(plan);

      expect(ctx.store.values, isEmpty);
    });

    test('stays written down when the server does not hear of its end', () async {
      await ctx.sut.claim(plan);
      ctx.server.answers[_report] = const ServerUnreachable('');

      await ctx.sut.abandon(plan);

      expect(ctx.kept.read(), isNotNull);
    });

    test('is not written down for someone who is no longer on this device', () async {
      ctx.isKnown = false;

      await ctx.sut.claim(plan);

      expect(ctx.store.values, isEmpty);
    });

    test('is not replaced by the one before it when the server did not hear that it goes back', () async {
      await ctx.sut.claim(plan);

      ctx.kept.putBack((liveStreamId: 'tuner0', playSessionId: 'session0', sourceId: 'source0', isConverted: true));

      expect(ctx.kept.read(), open);
    });

    test('is not struck out with the one before it', () async {
      await ctx.sut.claim(plan);

      ctx.kept.strike((liveStreamId: 'tuner1', playSessionId: 'session0', sourceId: 'source1', isConverted: true));

      expect(ctx.kept.read(), isNotNull);
    });
  });

  group('what the last start has left open', () {
    for (final (how, method, show, changes) in <(String, PlayMethod, void Function(_Context ctx), List<String>)>[
      // Its conversion first, or the end of that would give the channel back a second time.
      ('it converts it', PlayMethod.transcode, (ctx) => ctx.showSession(), [_end, _report]),
      ('it plays as it is sent', PlayMethod.directPlay, (ctx) => ctx.showSession(channel: 'tuner1'), [_report]),
      (
        'it plays as it is sent, and is paused',
        PlayMethod.directPlay,
        (ctx) => ctx.showSession(channel: 'tuner1', isPaused: true),
        [_report],
      ),
      (
        'nothing was converted yet',
        PlayMethod.transcode,
        (ctx) => ctx.showSession(channel: 'tuner1', playing: null, before: const [null]),
        [_end, _report],
      ),
    ]) {
      test('goes back once when the server has not noticed the end, and $how', () async {
        await ctx.startAgain(method: method);
        show(ctx);

        await ctx.returnLeft();
        await ctx.returnLeft();

        expect(ctx.server.changes, changes);
        expect(ctx.report, {'LiveStreamId': 'tuner1', 'Failed': true});
        expect(ctx.server.to('/Sessions').single.uri.queryParameters, {'deviceId': 'test'});
        expect(ctx.store.values, isEmpty);
      });
    }

    for (final (how, show) in <(String, void Function(_Context ctx))>[
      ('runs', (ctx) => ctx.showNewSession()),
      ('has only just begun', (ctx) => ctx.showNewSession(before: const [null, _still, _running])),
      ('takes a moment to end', (ctx) => ctx.showNewSession(after: const [_running, _running, _still])),
      ('runs although it was paused', (ctx) => ctx.showSession(isPaused: true)),
      ('runs beside something else', (ctx) => ctx.showSession(playing: 'source2')),
    ]) {
      test('goes back when its conversion $how', () async {
        final timers = HeldTimers();
        await ctx.startAgain();
        show(ctx);

        unawaited(timers.run(ctx.returnLeft));
        for (var look = 0; look < endedConversionLooks; look++) {
          await timers.elapse(conversionPause);
        }

        expect(ctx.server.changes, [_end, _report]);
        expect(ctx.server.to('/Videos/ActiveEncodings').single.uri.queryParameters, {
          'deviceId': 'test',
          'playSessionId': 'session1',
        });
        expect(ctx.report, {'LiveStreamId': 'tuner1', 'Failed': true});
        expect(ctx.store.values, isEmpty);
        expect(timers.delays, isEmpty);
      });
    }

    for (final (reason, show) in <(String, void Function(_Context ctx))>[
      ('nothing is converted here', (ctx) => ctx.showNewSession(before: const [null])),
      // Told to end now, one that has just begun does so only after seconds, and then nobody gives the channel back.
      ('a conversion has ended or just begun', (ctx) => ctx.showNewSession(before: const [_still])),
      (
        'something is being recorded, which may be this very channel',
        (ctx) => (ctx..showNewSession()).server.answers['GET /LiveTv/Timers'] = {
          'Items': [
            {'Id': 'timer1'},
          ],
        },
      ),
    ]) {
      test('is left to the server when that says that $reason', () async {
        final timers = HeldTimers();
        await ctx.startAgain();
        show(ctx);

        unawaited(timers.run(ctx.returnLeft));
        for (var look = 0; look < runningConversionLooks; look++) {
          await timers.elapse(conversionPause);
        }

        expect(ctx.server.changes, isEmpty);
        expect(ctx.kept.readLeft(), isNotNull, reason: 'in case the app ends once more');
        expect(timers.delays, hasLength(1), reason: 'nobody asks any more');
        await timers.elapse(leftConversionLimit);
        expect(ctx.store.values, isEmpty);
      });
    }

    test('keeps no channel waiting while the server does not say whether it converts it', () async {
      final timers = HeldTimers();
      await ctx.startAgain();
      ctx.showNewSession(before: const [null]);
      unawaited(timers.run(ctx.returnLeft));
      await timers.elapse(conversionPause);

      const other = MediaSourceInfo({'Id': 'source2', 'LiveStreamId': 'tuner2'});
      unawaited(timers.run(() => ctx.sut.claim(_newSnapshot(source: other).plan)));
      await timers.elapse(conversionPause);

      expect(ctx.server.changes, [_claim]);
      expect(ctx.liveStreams, ['tuner2']);
    });

    for (final (reason, show) in <(String, void Function(_Context ctx))>[
      ('it knows nothing of this device', (ctx) => ctx.server.answers['GET /Sessions'] = <Object?>[]),
      ('nothing is open here', (ctx) => ctx.showSession(playing: null)),
      ('another one is open here', (ctx) => ctx.showSession(channel: 'tuner2', isPaused: true)),
      ('it is open for someone else on this device', (ctx) => ctx.showSession(channel: 'tuner1', user: 'user2')),
      ('it is open in another app', (ctx) => ctx.showSession(channel: 'tuner1', client: 'other')),
    ]) {
      test(
        'has gone back with the last start, when it was played as it is sent and the server says that $reason',
        () async {
          await ctx.startAgain(method: PlayMethod.directPlay);
          show(ctx);

          await ctx.returnLeft();

          expect(ctx.server.changes, isEmpty);
          expect(ctx.store.values, isEmpty);
        },
      );
    }

    test('is left to the server when something may have begun here since', () async {
      await ctx.startAgain();
      ctx.showNewSession();

      await ctx.returnLeft(isIdle: () => false);

      expect(ctx.server.changes, isEmpty);
    });

    test('goes back later when it was not sure at first', () async {
      await ctx.startAgain();
      ctx.showNewSession();
      await ctx.returnLeft(isIdle: () => false);

      await ctx.returnLeft();

      expect(ctx.server.changes, [_end, _report]);
      expect(ctx.streams.findLeft('tuner1', now: ctx.time), isNull);
    });

    for (final (what, hasBegun) in [('goes back', false), ('may be back, and stays', true)]) {
      test(
        '$what when its conversion takes long to end and ${hasBegun ? 'one has' : 'none has'} begun since',
        () async {
          final timers = HeldTimers();
          await ctx.startAgain();
          ctx.showNewSession();
          final ending = ctx.server.answers[_end] = Completer<Object?>();
          var isClear = false;
          var isIdle = true;

          unawaited(timers.run(() => ctx.returnLeft(isIdle: () => isIdle)));
          await pumpEventQueue();
          unawaited(ctx.streams.isLeftClear.then((_) => isClear = true));
          await pumpEventQueue();
          expect(isClear, isFalse);
          await timers.elapse(endedConversionLimit);
          expect(isClear, isTrue, reason: 'nobody waits any longer');
          isIdle = !hasBegun;
          ending.complete();
          await timers.elapse(Duration.zero);

          expect(ctx.reports, hasLength(hasBegun ? 0 : 1));
        },
      );
    }

    test('keeps a player waiting until it is clear for everyone on this device', () async {
      final [first, second] = [Completer<void>(), Completer<void>()];
      var isClear = false;
      ctx.streams.waitFor(first.future);
      ctx.streams.waitFor(second.future);
      unawaited(ctx.streams.isLeftClear.then((_) => isClear = true));

      second.complete();
      await pumpEventQueue();
      expect(isClear, isFalse);
      first.complete();
      await pumpEventQueue();

      expect(isClear, isTrue);
    });

    for (final (reason, before, after) in [
      ('does not say that it ended', _running, null),
      ('was over, and another one runs', _running, _running),
    ]) {
      test('may be back when its conversion $reason', () async {
        final timers = HeldTimers();
        await ctx.startAgain();
        ctx.showNewSession(before: [before], after: [after]);

        unawaited(timers.run(ctx.returnLeft));
        for (var look = 0; look < endedConversionLooks; look++) {
          await timers.elapse(conversionPause);
        }

        expect(ctx.server.changes, [_end]);
        expect(ctx.store.values, isEmpty);
      });
    }

    test('is asked for again when the server was away', () async {
      await ctx.startAgain();
      ctx.server.answers['GET /Sessions'] = const ServerUnreachable('');
      await ctx.returnLeft();
      expect(ctx.kept.read(), isNotNull);

      ctx.showSession();
      await ctx.returnLeft();

      expect(ctx.server.changes, [_end, _report]);
    });

    test('is asked for again when the server did not end its conversion', () async {
      await ctx.startAgain();
      ctx.showSession();
      ctx.server.answers[_end] = 500;
      await ctx.returnLeft();
      expect(ctx.server.changes, [_end]);

      ctx.server.answers[_end] = 204;
      await ctx.returnLeft();

      expect(ctx.server.changes, [_end, _end, _report]);
    });

    for (final (how, method, show, changes) in <(String, PlayMethod, void Function(_Context ctx), List<String>)>[
      ('is converted', PlayMethod.transcode, (ctx) => ctx.showSession(), [_end, _report]),
      ('plays as it is sent', PlayMethod.directPlay, (ctx) => ctx.showSession(channel: 'tuner1'), [_report]),
    ]) {
      test('goes back later when the server surely did not hear that, and $how', () async {
        await ctx.startAgain(method: method);
        show(ctx);
        ctx.server.answers[_report] = const ServerUnreachable('', wasHeard: false);
        await ctx.returnLeft();
        ctx.server.answers[_report] = 204;

        await ctx.returnLeft();
        await ctx.returnLeft();

        expect(ctx.server.changes, [...changes, ...changes]);
        expect(ctx.store.values, isEmpty);
      });
    }

    for (final answer in _withoutAnswer) {
      // A second time it would be taken away from someone else.
      test('does not go back again when the server may have heard that: $answer', () async {
        await ctx.startAgain();
        ctx.showSession();
        ctx.server.answers[_report] = answer;
        await ctx.returnLeft();

        await ctx.returnLeft();

        expect(ctx.server.changes, [_end, _report]);
      });
    }

    test('is not written down again for someone who is no longer on this device', () async {
      await ctx.startAgain();
      ctx.showSession();
      ctx.server.answers[_report] = const ServerUnreachable('', wasHeard: false);
      ctx.isKnown = false;

      await ctx.returnLeft();

      expect(ctx.store.values, isEmpty);
    });

    test('goes back before the same channel is known to be here again', () async {
      await ctx.startAgain();
      ctx.showSession();

      await ctx.sut.claim(_newSnapshot(source: _channel).plan);

      expect(ctx.server.changes, [_end, _report, _claim]);
      expect(ctx.kept.read(), isNotNull);
    });

    test('keeps only the same channel from being known when the server does not answer', () async {
      const other = MediaSourceInfo({'Id': 'source2', 'LiveStreamId': 'tuner2'});
      await ctx.startAgain();
      ctx.server.answers['GET /Sessions'] = const ServerUnreachable('');

      await ctx.sut.claim(_newSnapshot(source: _channel).plan);
      expect(ctx.server.changes, isEmpty);
      await ctx.sut.claim(_newSnapshot(source: other).plan);

      expect(ctx.liveStreams, ['tuner2']);
    });

    test('goes back once when somebody goes to another person and comes back meanwhile', () async {
      await ctx.startAgain();
      ctx.showSession();
      final again = ctx._start();

      await Future.wait([ctx.returnLeft(), again.returnLeft(isIdle: () => true)]);

      expect(ctx.report, {'LiveStreamId': 'tuner1', 'Failed': true});
    });

    test('is not what this start has opened itself, whoever asks', () async {
      ctx.showSession();
      await ctx.sut.claim(_newSnapshot(source: _channel).plan);

      // As it happens each time the line to the server is back, and after going to another person and back.
      await ctx.returnLeft();
      await ctx._start().returnLeft(isIdle: () => true);

      expect(ctx.server.changes, [_claim]);
      expect(ctx.server.to('/Sessions'), isEmpty);
      expect(ctx.kept.read(), isNotNull);
    });

    for (final text in ['', '[]', '{"liveStreamId": 1}', '{"liveStreamId": "tuner1", "playSessionId": "session1"}']) {
      test('is nothing when what was written down makes no sense: $text', () async {
        ctx.store.values['server1/user1/open_channel'] = text;

        await ctx.returnLeft();

        expect(ctx.server.requests, isEmpty);
      });
    }

    test('costs nothing when that is nothing', () async {
      await ctx.returnLeft();

      expect(ctx.server.requests, isEmpty);
    });
  });

  group('a channel whose end was reported as the app went out of sight', () {
    late HeldTimers timers;
    late PlaybackSnapshot snapshot;
    setUp(() async {
      timers = HeldTimers();
      snapshot = await ctx.startChannel(_channel);
    });

    Future<void> hide() => timers.run(() => ctx.sut.abandon(snapshot.plan, isGoodbye: true));

    test('is known to be here again as soon as the server has it back', () async {
      await hide();
      await ctx.sut.claim(snapshot.plan);

      expect(ctx.liveStreams, ['tuner1']);
    });

    for (final (how, elapse, isKnown) in <(String, Future<void> Function(_Context ctx, HeldTimers timers), bool)>[
      ('before', (ctx, timers) => timers.elapse(leftConversionLimit - const Duration(seconds: 1)), false),
      ('once', (ctx, timers) => timers.elapse(leftConversionLimit), true),
      // The timers of the app rest while the device sleeps.
      ('after a sleep once', (ctx, timers) async => ctx.now += leftConversionLimit, true),
    ]) {
      test('is${isKnown ? '' : ' not'} known to be here again $how the server has it back without a report', () async {
        ctx.server.answers[_report] = const ServerUnreachable('', wasHeard: false);
        await hide();

        await elapse(ctx, timers);
        await timers.run(() => ctx.sut.claim(snapshot.plan));

        expect(ctx.liveStreams, isKnown ? ['tuner1'] : isEmpty);
      });
    }

    for (final (how, end) in <(String, Future<void> Function())>[
      ('the server has not answered', hide),
      (
        'the server had heard nothing for long',
        () {
          ctx.now += heardConversionLimit;
          return timers.run(() => ctx.sut.stop(snapshot));
        },
      ),
    ]) {
      test('is left to the server by the next start when $how', () async {
        ctx.server.answers[_report] = Completer<Object?>();
        unawaited(end());
        await pumpEventQueue();
        ctx.restart();
        // It still takes the new start for the old one.
        ctx.showSession();

        await timers.run(ctx.returnLeft);
        await timers.run(() => ctx.sut.claim(snapshot.plan));

        expect(ctx.server.changes, isEmpty);
      });
    }

    test('stays written down after a silence, because the server says nothing of the end of a conversion', () async {
      ctx.now += heardConversionLimit;

      await timers.run(() => ctx.sut.stop(snapshot));

      expect(ctx.kept.read(), snapshot.plan.channel);
    });

    for (final (what, leave) in <(String, Future<void> Function())>[
      ('stopped', () => ctx.sut.stop(snapshot, isGoodbye: true)),
      ('given back', () => ctx.sut.abandon(snapshot.plan, isGoodbye: true)),
    ]) {
      test('is written down as on its way back before the server hears of its end: $what', () async {
        final writing = ctx.store.writing = Completer<void>();
        unawaited(leave());
        await pumpEventQueue();
        expect(ctx.server.changes, isEmpty);

        writing.complete();
        await pumpEventQueue();

        expect(ctx.server.changes, [_report]);
      });
    }

    // Ended by the app, the conversion would no longer give the channel back.
    test('is left to its conversion also when that begins late', () async {
      ctx.server.answers[_report] = const ServerUnreachable('');
      await hide();
      ctx.server.requests.clear();

      await ctx.sut.endLate(snapshot.plan);

      expect(ctx.server.changes, isEmpty);
    });

    test('does not keep the conversion of the same channel going that was opened after it', () async {
      ctx.server.answers[_report] = const ServerUnreachable('');
      await hide();
      final next = _newSnapshot(source: _channel, playSessionId: 'session2').plan;
      await timers.run(() => ctx.sut.claim(next));
      await ctx.sut.abandon(next);
      ctx.server.requests.clear();

      await ctx.sut.endLate(next);

      expect(ctx.server.changes, [_end]);
    });

    test('is forgotten once the server must have it back', () async {
      ctx.server.answers[_report] = const ServerUnreachable('');
      await hide();
      expect(ctx.kept.read(), snapshot.plan.channel);

      await timers.elapse(leftConversionLimit);

      expect(ctx.store.values, isEmpty);
    });
  });

  group('while the server is still to take back the same channel of the last start', () {
    late HeldTimers timers;
    setUp(() async {
      timers = HeldTimers();
      await ctx.startAgain();
      ctx.showNewSession();
      await timers.run(() => ctx.returnLeft(isIdle: () => false));
      ctx.server.requests.clear();
    });

    for (final method in [PlayMethod.transcode, PlayMethod.directPlay]) {
      final snapshot = _newSnapshot(source: _channel, method: method);

      // The server would forget the one before, and never take it back.
      test('it is not known to be here again: ${method.value}', () async {
        await timers.run(() => ctx.sut.claim(snapshot.plan));
        await ctx.sut.handOver(snapshot.plan);
        await ctx.sut.start(snapshot);
        await timers.elapse(leftConversionLimit - const Duration(seconds: 1));
        await ctx.sut.progress(snapshot);

        expect(ctx.server.changes, ['POST /Sessions/Playing', _claim]);
        expect(ctx.liveStreams, everyElement(isNull));
        expect(ctx.kept.read(), snapshot.plan.channel, reason: 'in case the app ends once more');
      });

      test('it is known to be here afterwards: ${method.value}', () async {
        await timers.run(() => ctx.sut.claim(snapshot.plan));
        await ctx.sut.start(snapshot);
        ctx.server.requests.clear();

        await timers.elapse(leftConversionLimit);
        await ctx.sut.progress(snapshot);

        final isConverted = method == PlayMethod.transcode;
        expect(ctx.liveStreams, isConverted ? ['tuner1', null, null] : ['tuner1', 'tuner1']);
      });

      test('it goes back by its number, which does not count for the one before: ${method.value}', () async {
        await timers.run(() => ctx.sut.claim(snapshot.plan));
        await ctx.sut.start(snapshot);

        await ctx.sut.stop(snapshot);

        expect(ctx.report, isNot(contains('LiveStreamId')));
        expect(ctx.server.to('/LiveStreams/Close').single.uri.queryParameters, {'liveStreamId': 'tuner1'});
        expect(ctx.store.values, isEmpty);
      });
    }

    for (final answer in _withoutAnswer) {
      test('it goes back by its number also when the server does not hear where it stopped: $answer', () async {
        final snapshot = _newSnapshot(source: _channel);
        await timers.run(() => ctx.sut.claim(snapshot.plan));
        await ctx.sut.start(snapshot);
        ctx.server.answers[_report] = answer;

        await ctx.sut.stop(snapshot);

        expect(ctx.server.to('/LiveStreams/Close').single.uri.queryParameters, {'liveStreamId': 'tuner1'});
        expect(ctx.store.values, isEmpty);
      });
    }

    test('it is not known to be here again for whoever comes back to this device either', () async {
      final again = ctx._start();

      await timers.run(() => again.claim(_newSnapshot(source: _channel).plan));

      expect(ctx.server.changes, isEmpty);
    });

    test('it is not known to be here again where nothing is kept either', () async {
      final sut = PlaybackReporter(
        client: ctx.server.client(),
        logger: MemoryLogger(),
        queue: PlayQueue(),
        streams: ctx.streams,
        now: () => ctx.time,
      );

      await sut.claim(_newSnapshot(source: _channel).plan);

      expect(ctx.server.changes, isEmpty);
    });

    test('another channel is known to be here at once', () async {
      const other = MediaSourceInfo({'Id': 'source2', 'LiveStreamId': 'tuner2'});

      await timers.run(() => ctx.sut.claim(_newSnapshot(source: other).plan));

      expect(ctx.liveStreams, ['tuner2']);
    });
  });

  group('gives back', () {
    for (final (name, end) in [
      ('what never started', (PlaybackReporter sut, PlaybackSnapshot snapshot) => sut.abandon(snapshot.plan)),
      (
        'what nobody is to know of',
        (PlaybackReporter sut, PlaybackSnapshot snapshot) {
          sut.isUnnoted.value = true;
          return sut.stop(snapshot);
        },
      ),
    ]) {
      for (final (kind, source, order) in [
        ('film', _film, [_end]),
        ('channel', _channel, [_end, _close]),
        ('channel with a line of its own', _unsharedChannel, [_report, _close]),
      ]) {
        test('$name: a $kind', () async {
          await end(ctx.sut, _newSnapshot(source: source));

          expect(ctx.server.changes, order);
          expect(ctx.changes, isEmpty);
        });
      }

      test('$name: nothing of a file that was played as it is', () async {
        await end(ctx.sut, _newSnapshot(method: PlayMethod.directPlay));

        expect(ctx.server.changes, isEmpty);
      });
    }

    for (final (kind, source, order) in [
      ('channel', _channel, [_claim, _end, _claim, _report]),
      ('channel with a line of its own', _unsharedChannel, [_claim, _report]),
    ]) {
      test('a $kind that the server knows to be here with the report of its end alone', () async {
        final plan = _newSnapshot(source: source).plan;
        await ctx.sut.claim(plan);

        await ctx.sut.abandon(plan);

        expect(ctx.server.changes, order);
        expect(ctx.report, {
          'LiveStreamId': 'tuner1',
          'PlaySessionId': ?source == _unsharedChannel ? 'session1' : null,
          'Failed': true,
        });
      });
    }

    test('a channel by its number when the server does not know that it is here', () async {
      final plan = _newSnapshot(source: _channel).plan;
      ctx.server.answers[_claim] = const ServerUnreachable('', wasHeard: false);
      await ctx.sut.claim(plan);

      await ctx.sut.abandon(plan);

      expect(ctx.server.changes, [_claim, _end, _close]);
    });

    for (final answer in <Object?>[500, const ServerUnreachable('')]) {
      // Given back by its number as well, it would be taken away from someone else.
      test('a channel with the report of its end when the server may know that it is here: $answer', () async {
        final plan = _newSnapshot(source: _channel).plan;
        ctx.server.answers[_claim] = answer;
        await ctx.sut.claim(plan);

        await ctx.sut.abandon(plan);

        expect(ctx.server.changes, [_claim, _end, _claim, _report]);
      });
    }

    test('one that came too late by itself, and leaves the one that is here', () async {
      final here = _newSnapshot(source: _channel).plan;
      await ctx.sut.claim(here);

      await ctx.sut.abandon(_newSnapshot(source: _channel).plan);
      expect(ctx.server.changes, [_claim, _end, _close]);
      await ctx.sut.abandon(here);

      expect(ctx.server.changes, [_claim, _end, _close, _end, _claim, _report]);
    });

    test('a channel by its number, and names no title', () async {
      await ctx.sut.abandon(_newSnapshot(source: _unsharedChannel).plan);

      expect(ctx.report, {'PlaySessionId': 'session1', 'Failed': true});
      expect(ctx.server.to('/LiveStreams/Close').single.uri.queryParameters, {'liveStreamId': 'tuner1'});
    });

    for (final answer in _withoutAnswer) {
      test('a channel whose conversion does not end: $answer', () async {
        ctx.server.answers[_end] = answer;

        await ctx.sut.abandon(_newSnapshot(source: _channel).plan);

        expect(ctx.server.changes, [_end, _close]);
      });
    }
  });

  group('a channel that two copies of the app have on this device', () {
    final snapshot = _newSnapshot(source: _channel);
    late PlaybackReporter first;
    late PlaybackReporter second;
    setUp(() async {
      (first, second) = (ctx.openCopy(), ctx.openCopy());
      await first.claim(snapshot.plan);
      await first.start(snapshot);
      ctx.server.requests.clear();
    });

    Future<void> openSecond() async {
      await second.claim(snapshot.plan);
      await second.start(snapshot);
    }

    test('is claimed by each under a name of its own, while both play as this device', () async {
      await openSecond();

      expect(ctx.told, [
        ('test-2', _claim, 'tuner1', 'session1'),
        ('test-2', _claim, null, null),
        ('test', 'POST /Sessions/Playing', null, 'session1'),
      ]);
    });

    for (final isGoodbye in [false, true]) {
      test('is given back by each under that name${isGoodbye ? ' when the copy ends' : ''}', () async {
        await openSecond();
        ctx.server.requests.clear();

        await second.stop(snapshot, isGoodbye: isGoodbye);
        await first.stop(snapshot, isGoodbye: isGoodbye);

        final reports = ctx.told.where((told) => told.$2 == _report);
        expect(reports, [
          ('test', _report, null, null),
          ('test-2', _report, 'tuner1', 'session1'),
          ('test', _report, 'tuner1', 'session1'),
        ]);
      });
    }

    test('is given back under that name also when it never played', () async {
      await second.claim(snapshot.plan);
      ctx.server.requests.clear();

      await second.abandon(snapshot.plan);

      expect(ctx.told.last, ('test-2', _report, 'tuner1', null));
    });

    test('has this device to itself again once the first has given it back', () async {
      await first.stop(snapshot);
      ctx.server.requests.clear();

      await openSecond();

      expect(ctx.told.map((told) => told.$1), everyElement('test'));
    });

    test('leaves that name to the first for as long as the server may count that', () async {
      await first.stop(snapshot, isGoodbye: true);
      await openSecond();
      expect(ctx.told.last.$1, 'test');
      expect(ctx.told.where((told) => told.$2 == _claim), everyElement(isToldBy('test-2')));

      ctx.now += leftConversionLimit;
      ctx.server.requests.clear();
      await ctx.openCopy().claim(snapshot.plan);
      expect(ctx.told.first.$1, 'test');
    });

    test('keeps its name while it goes on', () async {
      for (var span = 0; span < 4; span++) {
        ctx.now += heardConversionLimit;
        await first.progress(snapshot);
      }
      ctx.server.requests.clear();

      await openSecond();

      expect(ctx.told.first.$1, 'test-2');
    });

    test('is one of this device where nothing is converted, because its session gives that back', () async {
      final plain = _newSnapshot(source: _channel, method: PlayMethod.directPlay);

      await second.claim(plain.plan);

      expect(ctx.told, [('test', _claim, 'tuner1', 'session1')]);
    });
  });
}
