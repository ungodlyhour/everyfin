import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

const _gigabyte = 1000000000;

ComingFile newFile({
  String id = 'a',
  DownloadStage stage = DownloadStage.loading,
  int size = 10 * _gigabyte,
  double done = 0.4,
  Duration? timeLeft,
  List<EpisodeRef> episodes = const [],
}) => ComingFile(
  id: id,
  stage: stage,
  size: size,
  left: (size * (1 - done)).round(),
  timeLeft: timeLeft,
  episodes: episodes,
);

EpisodeRef newRef(int season, int number) => (season: season, number: number, name: null);

void main() {
  const hour = Duration(hours: 1);
  final start = DateTime(2026, 12, 28, 20);

  group('ArrivalTimes', () {
    late DateTime now;
    late ArrivalTimes sut;

    setUp(() {
      now = start;
      sut = ArrivalTimes(() => now);
    });

    DateTime? tell(ComingFile file) => sut.tell(Download([file])).firstArrival;

    test('add what comes after the download', () {
      expect(tell(newFile(timeLeft: hour)), start.add(hour + importTime));
    });

    for (final (reason, file) in [
      ('nothing was said', newFile()),
      ('it has only just begun', newFile(done: 0.01, timeLeft: hour)),
      ('whoever says so knows nothing', newFile(timeLeft: Duration.zero)),
      ('it takes for ever', newFile(timeLeft: const Duration(days: 8))),
      ('it is paused', newFile(stage: DownloadStage.paused, timeLeft: hour)),
      ('it does not move', newFile(stage: DownloadStage.stalled, timeLeft: hour)),
      ('that is only until it begins', newFile(stage: DownloadStage.delayed, timeLeft: hour)),
      ('it failed', newFile(stage: DownloadStage.failed, timeLeft: hour)),
    ]) {
      test('are not known when $reason', () => expect(tell(file), isNull));
    }

    test('are known of what waits for others, though nothing of it is here', () {
      expect(tell(newFile(stage: DownloadStage.waiting, done: 0, timeLeft: hour)), start.add(hour + importTime));
    });

    for (final (name, later, guess, isKept) in [
      ('a little later far ahead', Duration.zero, const Duration(minutes: 70), true),
      ('a little earlier far ahead', Duration.zero, const Duration(minutes: 50), true),
      ('much later', Duration.zero, const Duration(minutes: 90), false),
      ('much earlier', Duration.zero, const Duration(minutes: 30), false),
      ('ten minutes later shortly before', const Duration(minutes: 50), const Duration(minutes: 20), false),
      ('just as foreseen', const Duration(minutes: 50), const Duration(minutes: 10), true),
    ]) {
      test('${isKept ? 'stay' : 'move'} when the new guess is $name', () {
        final told = tell(newFile(timeLeft: hour));
        now = start.add(later);

        expect(tell(newFile(done: 0.5, timeLeft: guess)), isKept ? told : now.add(guess + importTime));
      });
    }

    test('move on when they have passed', () {
      tell(newFile(timeLeft: const Duration(minutes: 1)));
      now = start.add(const Duration(minutes: 7));

      expect(tell(newFile(done: 0.8, timeLeft: const Duration(minutes: 1))), now.add(const Duration(minutes: 3)));
    });

    test('the same figures from Seerr never put the clock back', () {
      final file = newFile(timeLeft: const Duration(minutes: 2));
      final first = tell(file);
      expect(first, start.add(const Duration(minutes: 4)));
      now = start.add(const Duration(seconds: 75));
      expect(tell(file), first);
      now = start.add(const Duration(minutes: 5));
      expect(tell(file), isNull);
    });

    test('near the end a minute counts, but a change of direction has to last', () {
      DateTime? at(int second, int left) {
        now = start.add(Duration(seconds: second));
        return tell(
          newFile(
            done: 0.4 + second / 1000,
            timeLeft: Duration(seconds: left),
          ),
        );
      }

      final first = at(0, 240);
      expect(at(15, 284), first); // 59 seconds later.
      final later = start.add(const Duration(minutes: 7));
      expect(at(30, 270), later); // A whole minute later.
      expect(at(45, 180), later);
      expect(at(60, 240), later);
      expect(at(75, 150), later);
      expect(at(75, 150), later); // A second reader of the same answer.
      expect(at(90, 150), start.add(const Duration(minutes: 6)));
    });

    test('at ten minutes the wider margin still applies', () {
      final first = tell(newFile(timeLeft: const Duration(minutes: 8)));
      expect(tell(newFile(timeLeft: const Duration(minutes: 10))), first);
      now = start.add(const Duration(seconds: 1));
      expect(tell(newFile(timeLeft: const Duration(minutes: 11))), now.add(const Duration(minutes: 13)));
    });

    test('getting ready counts down from the first complete answer, then loses the time', () {
      final whole = newFile(stage: DownloadStage.importing, done: 1);
      final first = tell(whole);
      now = start.add(const Duration(seconds: 90));
      expect(tell(whole), first);
      now = start.add(const Duration(minutes: 2));
      expect(tell(whole), isNull);
      expect(sut.tell(Download([whole])).isLate, isFalse);
    });

    test('of one file say nothing about another', () {
      tell(newFile(timeLeft: hour));

      expect(tell(newFile(id: 'b', timeLeft: hour * 1.1)), start.add(hour * 1.1 + importTime));
    });

    test('are near once all of it is here, until that takes too long', () {
      final whole = newFile(stage: DownloadStage.importing, done: 1);
      expect(tell(whole), start.add(importTime));

      now = start.add(importLimit);
      expect(sut.tell(Download([whole])).isLate, isFalse);
      now = start.add(importLimit + const Duration(minutes: 1));
      final late = sut.tell(Download([whole]));

      expect(late.isLate, isTrue);
      expect(late.firstArrival, isNull);
    });

    for (final minutes in [5, 31]) {
      test('leaving the queue after $minutes minutes keeps the original half-hour limit', () {
        const item = BaseItemDto({});
        final whole = Download([newFile(stage: DownloadStage.importing, done: 1)]);
        sut.tell(whole);
        now = start.add(Duration(minutes: minutes));
        final download = sut.tell(whole);
        expect(download.firstArrival, isNull);
        expect(download.isLate, minutes > 30);
        final shown = OutsideTitle(
          item: item,
          normal: Report(standing: Standing.loading, download: download),
        );
        final approved = OutsideTitle(
          item: item,
          normal: const Report(standing: Standing.approved),
        );
        final gone = approved.foundAs(null, previous: (shown, now));
        expect(gone.normal.endedAt, minutes > 30 ? null : start);
        now = start.add(importLimit + const Duration(seconds: 1));
        final later = approved.foundAs(null, previous: (gone, now));
        expect(later.normal.endedAt, isNull);
        expect(later.refreshAfter(now), requestRefresh);
      });
    }

    test('begin anew when what was here is loaded once more', () {
      final whole = newFile(stage: DownloadStage.importing, done: 1);
      tell(whole);
      now = start.add(importLimit);
      tell(newFile(timeLeft: hour));
      now = start.add(importLimit + hour);

      expect(sut.tell(Download([whole])).isLate, isFalse);
    });

    test('are late for as long as somebody has to look into it', () {
      final whole = newFile(stage: DownloadStage.importing, done: 1);
      tell(whole);
      now = start.add(const Duration(days: 3));

      expect(sut.tell(Download([whole])).isLate, isTrue);
    });
  });

  group('a download of several files', () {
    final early = start.add(hour);
    final late = start.add(hour * 2);
    ComingFile at(DateTime? arrival, {int season = 1, int number = 1, DownloadStage stage = DownloadStage.loading}) =>
        ComingFile(id: '$season $number', stage: stage, arrivesAt: arrival, episodes: [newRef(season, number)]);

    test('has its first and its last arrival', () {
      final download = Download([at(late, number: 2), at(early)]);

      expect(download.firstArrival, early);
      expect(download.lastArrival, late);
    });

    test('has no last arrival while that of one is not known, or there may be more', () {
      expect(Download([at(early), at(null, number: 2)]).lastArrival, isNull);
      expect(Download([at(early), at(late, number: 2)], isCut: true).lastArrival, isNull);
    });

    for (final (stages, stage) in [
      ([DownloadStage.paused, DownloadStage.loading], DownloadStage.loading),
      ([DownloadStage.waiting, DownloadStage.importing], DownloadStage.loading),
      ([DownloadStage.waiting, DownloadStage.waiting], DownloadStage.waiting),
      ([DownloadStage.failed, DownloadStage.stalled], DownloadStage.stalled),
      ([DownloadStage.importing], DownloadStage.importing),
    ]) {
      test('of which some are ${stages.map((stage) => stage.name).join(' and ')} is ${stage.name}', () {
        expect(Download([for (final stage in stages) at(null, stage: stage)]).stage, stage);
      });
    }

    test('knows those of a season and of an episode', () {
      final pack = ComingFile(id: 'pack', stage: DownloadStage.loading, episodes: [newRef(2, 2), newRef(2, 1)]);
      final sut = Download([pack, at(early, number: 3)], isCut: true);

      expect(sut.episodes.map((episode) => (episode.season, episode.number)), [(1, 3), (2, 1), (2, 2)]);
      expect(sut.ofSeasons([2])!.episodes, hasLength(2));
      expect(sut.ofSeasons([3]), isNull);
      expect(sut.ofEpisode(1, 3)!.lastArrival, early);
      expect(sut.ofEpisode(2, 1)!.episodes, [newRef(2, 1)]);
      expect(sut.ofEpisode(1, 1), isNull);
    });
  });

  test('an episode that comes in two files is one', () {
    final file = ComingFile(id: 'a', stage: DownloadStage.loading, episodes: [newRef(1, 1)]);
    final other = ComingFile(id: 'b', stage: DownloadStage.waiting, episodes: [newRef(1, 1), newRef(1, 2)]);

    expect(Download([file, other]).episodes, [newRef(1, 1), newRef(1, 2)]);
  });

  test('a queued file with a short estimate says nothing about whether a download ended', () {
    final download = ArrivalTimes(() => start).tell(
      Download([
        newFile(stage: DownloadStage.waiting, done: 0, timeLeft: const Duration(minutes: 3)),
        newFile(id: 'b', timeLeft: hour),
      ]),
    );
    expect(download.firstArrival, start.add(const Duration(minutes: 5)));
    expect(download.canBeOver(start), isFalse);
  });

  for (final (name, file, canBeOver) in [
    (
      'that was about to end',
      ComingFile(id: 'a', stage: DownloadStage.loading, arrivesAt: start.add(importTime)),
      true,
    ),
    ('in the middle of it', ComingFile(id: 'a', stage: DownloadStage.loading, arrivesAt: start.add(hour * 3)), false),
    ('of which nobody knew when', newFile(), true),
    ('that had not begun', newFile(stage: DownloadStage.waiting, done: 0), false),
    ('of which nobody knew anything', newFile(size: 0), true),
    ('marked complete before the figures caught up', newFile(stage: DownloadStage.importing, done: 0), true),
    ('that was held up', newFile(stage: DownloadStage.importing, done: 1), true),
    for (final stage in [DownloadStage.paused, DownloadStage.stalled, DownloadStage.failed, DownloadStage.waiting])
      ('that was ${stage.name} in the middle of it', newFile(stage: stage), false),
  ]) {
    test('a download $name ${canBeOver ? 'can' : 'cannot'} be over when it is gone', () {
      expect(Download([file]).canBeOver(start), canBeOver);
    });
  }

  test('isLike sees what somebody would', () {
    final sut = Download([newFile()]);

    expect(sut.isLike(Download([newFile()])), isTrue);
    expect(sut.isLike(Download([newFile(done: 0.5)])), isFalse);
    expect(sut.isLike(Download([newFile(stage: DownloadStage.paused)])), isFalse);
    expect(sut.isLike(Download([newFile()], isCut: true)), isFalse);
    expect(sut.isLike(Download([newFile(), newFile()])), isFalse);
    expect(sut.isLike(null), isFalse);
  });
}
