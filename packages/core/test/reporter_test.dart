import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _end = 'DELETE /Videos/ActiveEncodings';
const _report = 'POST /Sessions/Playing/Stopped';
const _close = 'POST /LiveStreams/Close';
const _claim = 'POST /Sessions/Playing/Progress';
const _withoutAnswer = <Object?>[401, 404, 500, ServerUnreachable('')];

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
  UserItemDataDto? marks,
  bool isAtEnd = false,
  bool isLeftEarly = false,
}) => PlaybackSnapshot(
  itemId: 'item1',
  plan: PlaybackPlan(uri: Uri.parse('http://server/video'), method: method, playSessionId: 'session1', source: source),
  position: const Duration(minutes: 1),
  isPaused: false,
  audioIndex: null,
  subtitleIndex: null,
  marks: marks,
  isAtEnd: isAtEnd,
  isLeftEarly: isLeftEarly,
);

class _Context {
  final server = FakeServer({
    'POST /Sessions/Playing': 204,
    _claim: 204,
    _end: 204,
    _report: 204,
    _close: 204,
    'GET /Items/item1': {
      'Id': 'item1',
      'UserData': {'Played': true},
    },
    'DELETE /UserPlayedItems/item1': <String, Object?>{},
  });
  final changes = <LibraryChange>[];
  Duration now = Duration.zero;
  late final sut = PlaybackReporter(
    client: server.client(),
    logger: MemoryLogger(),
    queue: PlayQueue(),
    onStopped: changes.add,
    now: () => DateTime(2026).add(now),
  );

  /// A channel plays, and the server knows it.
  Future<PlaybackSnapshot> startChannel(MediaSourceInfo source, {bool isLeftEarly = false}) async {
    final snapshot = _newSnapshot(source: source, isLeftEarly: isLeftEarly);
    await sut.claim(snapshot.plan);
    await sut.start(snapshot);
    server.requests.clear();
    return snapshot;
  }

  /// What the server is told to be on here, by each report until its end.
  Iterable<Object?> get liveStreams => server.requests
      .where((request) => {'/Sessions/Playing', '/Sessions/Playing/Progress'}.contains(request.uri.path))
      .map((request) => (request.body! as Map<String, Object?>)['LiveStreamId']);

  Iterable<Object?> get reports => server.to('/Sessions/Playing/Stopped').map((request) => request.body);

  Map<String, Object?> get report => reports.single! as Map<String, Object?>;
}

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

      Future<void> stop(Object? answer, {MediaSourceInfo source = _film}) async {
        ctx.server.answers[_report] = answer;
        timers.run(() => unawaited(ctx.sut.stop(_newSnapshot(source: source))));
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
        await stop(500, source: _channel);
        await timers.elapse(stopRetryDelays.first);

        expect(ctx.server.changes, [_end, _report]);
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

      test('goes back at once however long its picture took: $what', () async {
        final snapshot = _newSnapshot(source: _channel);
        await ctx.sut.claim(snapshot.plan);
        ctx.now += heardConversionLimit * 2;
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
        ctx.server.answers['POST /Sessions/Playing/Ping'] = 204;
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
}
