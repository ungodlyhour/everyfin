import 'package:client/format.dart';
import 'package:client/i18n.dart';
import 'package:client/screens/requests/arrival_texts.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'outside.dart';

void main() {
  void showTimes({required bool is24Hour}) {
    final (:language, :local, :texts, is24Hour: _, :dates) = reading.value;
    reading.value = (language: language, local: local, texts: texts, is24Hour: is24Hour, dates: dates);
  }

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher.localeTestValue = const Locale('en', 'GB');
    await loadStrings();
    showTimes(is24Hour: false);
  });

  // Tuesday, 8 pm.
  final now = today;
  DateTime at(int hour, int minute, {int days = 0}) => DateTime(now.year, now.month, now.day + days, hour, minute);

  group('describeArrival', () {
    for (final (arrival, text) in [
      (at(20, 0), null),
      (at(20, 0).add(const Duration(milliseconds: 1)), 'in about a minute'),
      (at(20, 1), 'in about a minute'),
      (at(20, 1).add(const Duration(milliseconds: 1)), 'in about 2 minutes'),
      (at(20, 9), 'in about 9 minutes'),
      (at(20, 10), 'in about 10 minutes'),
      (at(20, 11), 'in about 15 minutes'),
      (at(20, 41), 'in about 45 minutes'),
      (at(20, 55), 'in about 55 minutes'),
      (at(20, 59), 'in about 60 minutes'),
      (at(21, 0), 'about 9:00 pm'),
      (at(21, 37), 'about 9:45 pm'),
      (at(23, 50), 'about midnight'),
      (at(0, 20, days: 1), 'about 12:30 am tomorrow'),
      (at(7, 40, days: 1), 'about 8:00 am tomorrow'),
      (at(9, 10, days: 1), 'about 10:00 am tomorrow'),
      (at(9, 10, days: 2), 'on Thursday'),
      (at(23, 0, days: 6), 'on Monday'),
      (at(20, 3, days: 7), 'on 29 December'),
      (at(19, 59), null),
      (null, null),
    ]) {
      test('says "$text" at ${arrival == null ? 'no time' : formatDateTime(arrival)}', () {
        expect(describeArrival(arrival, now: now), text);
      });
    }

    test('only the page has both times, also over midnight and on a 24-hour clock', () {
      final download = newDownload(progress: 0.23, arrivals: [at(0, 1, days: 1).toUtc()]);
      final late = at(23, 57);
      expect(
        describeDownload(download, now: late),
        'On its way: 23%. You can watch it in about 4 minutes, at 12:01 am tomorrow.',
      );
      expect(captionComing(download, now: late), ['in about 4 minutes']);
      addTearDown(() => showTimes(is24Hour: false));
      showTimes(is24Hour: true);
      expect(describeDownload(download, now: late), endsWith('in about 4 minutes, at 00:01 tomorrow.'));
    });

    test('says the time as everywhere else', () {
      addTearDown(() => showTimes(is24Hour: false));
      showTimes(is24Hour: true);

      expect(describeArrival(at(21, 37), now: now), 'about 21:45');
    });
  });

  group('describeArrival in the night when the clocks go back', () {
    const hour = Duration(hours: 1);
    // When the hour that comes twice begins again.
    final again = [
      for (var hours = 0; hours < 365 * 24; hours++) DateTime.utc(2026).add(hour * hours).toLocal(),
    ].where((time) => time.subtract(hour).hour == time.hour).firstOrNull;
    final skip = again == null ? 'They never do here' : null;

    for (final (name, before, left) in [
      ('a time that has been', 10, 20),
      ('one that comes once more before', 50, 80),
    ]) {
      test('never says $name', () {
        final now = again!.subtract(Duration(minutes: before));

        final time = now.add(Duration(minutes: left));
        expect(describeDownload(newDownload(arrivals: [time]), now: now), contains(formatTime(again.add(hour))));
      }, skip: skip);
    }

    test('says a time before that as ever', () {
      final now = again!.subtract(const Duration(minutes: 50));

      expect(
        describeDownload(newDownload(arrivals: [now.add(const Duration(minutes: 20))]), now: now),
        contains(formatTime(again.subtract(const Duration(minutes: 30)))),
      );
    }, skip: skip);
  });

  const stages = DownloadStage.values;
  group('of a download that is', () {
    for (final (name, download, sentences, line, brief) in [
      (
        'loading',
        newDownload(arrivals: [at(21, 37)]),
        'On its way: 40%. It should be here about 9:45 pm.',
        'On its way · 40% · about 9:45 pm',
        '40% · about 9:45 pm',
      ),
      (
        'loading for nobody knows how long',
        newDownload(),
        "On its way: 40%. There's no telling yet how long it takes.",
        'On its way · 40%',
        'On its way · 40%',
      ),
      (
        'loading, and should have been here',
        newDownload(arrivals: [at(19, 0)]),
        "On its way: 40%. There's no telling yet how long it takes.",
        'On its way · 40%',
        'On its way · 40%',
      ),
      (
        'loading, of a size that nobody knows',
        newDownload(progress: null, arrivals: [at(21, 37)]),
        'On its way. It should be here about 9:45 pm.',
        'On its way · about 9:45 pm',
        'about 9:45 pm',
      ),
      (
        'at its beginning',
        newDownload(progress: 0),
        "On its way: 0%. There's no telling yet how long it takes.",
        'On its way · 0%',
        'On its way · 0%',
      ),
      (
        'getting ready',
        newDownload(stage: DownloadStage.importing, progress: 1, arrivals: [at(20, 5)]),
        'Getting ready. You can watch it in about 5 minutes, at 8:05 pm.',
        'Getting ready · in about 5 minutes',
        'in about 5 minutes',
      ),
      (
        'held up',
        newDownload(stage: DownloadStage.importing, progress: 1, isLate: true),
        "Held up. It's all downloaded, but hasn't got into your library yet. "
            'Whoever runs your server can find out why.',
        'Held up',
        'Held up',
      ),
      (
        'waiting, with a time',
        newDownload(stage: DownloadStage.waiting, progress: 0, arrivals: [at(22, 0)]),
        'Waits its turn. It should be here about 10:00 pm.',
        'Waits its turn · about 10:00 pm',
        'Waits its turn',
      ),
      (
        'waiting',
        newDownload(stage: DownloadStage.waiting, progress: 0),
        'Waits its turn. It starts once others are done.',
        'Waits its turn',
        'Waits its turn',
      ),
      (
        'delayed',
        newDownload(stage: DownloadStage.delayed, progress: 0),
        'Starts later. It was found, and starts later in case a better one turns up.',
        'Starts later',
        'Starts later',
      ),
      (
        'not moving',
        newDownload(stage: DownloadStage.stalled),
        "Not moving: 40%. That often passes by itself. If it doesn't, whoever runs your server can look into it.",
        'Not moving · 40%',
        'Not moving · 40%',
      ),
      (
        'paused',
        newDownload(stage: DownloadStage.paused),
        'Paused: 40%. Whoever runs your server can let it go on.',
        'Paused · 40%',
        'Paused · 40%',
      ),
      (
        'not to be had yet',
        newDownload(stage: DownloadStage.unreachable, progress: 0),
        "Can't start yet. It was found, and starts once your server can reach what downloads it.",
        "Can't start yet",
        "Can't start yet",
      ),
      (
        'failed',
        newDownload(stage: DownloadStage.failed),
        'Download failed: 40%. Your server usually looks for another one by itself.',
        'Download failed · 40%',
        'Download failed · 40%',
      ),
      (
        'several episodes in one',
        newDownload(episodes: 3, arrivals: [at(21, 37)]),
        'On its way: 3 episodes, 40%. They should be here about 9:45 pm.',
        'On its way · 40% · about 9:45 pm',
        '40% · about 9:45 pm',
      ),
      (
        'one episode after the other',
        newDownload(episodes: 3, arrivals: [at(21, 37), at(22, 10), at(23, 5)]),
        'On its way: 3 episodes, 40%. The first should be here about 9:45 pm, the last about 11:15 pm.',
        'On its way · 40% · the first about 9:45 pm',
        '40% · about 9:45 pm',
      ),
      (
        'several episodes, of which not all have a time',
        newDownload(episodes: 2, arrivals: [null, at(21, 37)]),
        'On its way: 2 episodes, 40%. The first should be here about 9:45 pm.',
        'On its way · 40% · the first about 9:45 pm',
        '40% · about 9:45 pm',
      ),
      (
        'more than the service was told',
        newDownload(episodes: 10, arrivals: [at(21, 37)], isCut: true),
        'On its way: at least 10 episodes, 40%. The first should be here about 9:45 pm.',
        'On its way · 40% · the first about 9:45 pm',
        '40% · about 9:45 pm',
      ),
    ]) {
      test(name, () {
        expect(describeDownload(download, what: countEpisodes(download), now: now), sentences);
        expect(describeComing(download, now: now).join(' · '), line);
        expect(describeComingBriefly(download, now: now).join(' · '), brief);
        expect(captionComing(download, now: now).join(' · '), brief.split(RegExp(' · (?=about)')).last);
      });
    }
  });

  test('countEpisodes names the seasons they are of', () {
    expect(countEpisodes(newDownload(episodes: 2), seasons: 'Season 1'), '2 episodes of Season 1');
    expect(countEpisodes(null, seasons: 'Season 1'), 'Season 1');
    expect(countEpisodes(newDownload()), isNull);
  });

  test('describeComingShortly leaves out how far it is', () {
    expect(describeComingShortly(newDownload(arrivals: [at(21, 37)]), now: now), ['On its way', 'about 9:45 pm']);
    expect(describeComingShortly(newDownload(stage: DownloadStage.paused), now: now), ['Paused']);
  });

  test('describeUnsaid tells a screen reader what only a sign says', () {
    final timed = newDownload(arrivals: [at(21, 37)]);

    expect(describeUnsaid(timed, said: captionComing(timed, now: now)), 'On its way · 40%');
    expect(describeUnsaid(timed, said: describeComingBriefly(timed, now: now)), 'On its way');
    for (final stage in stages) {
      final untimed = newDownload(stage: stage);
      expect(describeUnsaid(untimed, said: captionComing(untimed, now: now)), isNull);
    }
  });
}
