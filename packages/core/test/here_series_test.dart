import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fake_home.dart';
import 'fakes.dart';

void main() {
  late DownloadsContext ctx;
  late FakeHome home;
  late HereClient sut;

  setUp(() async {
    ctx = await DownloadsContext.start();
    home = ctx.home;
  });

  /// Takes these along, and then the server is gone.
  Future<void> leaveWith(Iterable<String> episodes, {Iterable<String> seasons = const []}) async {
    await ctx.open();
    for (final id in episodes) {
      await ctx.take(id);
    }
    for (final id in seasons) {
      await ctx.take(id, kind: DownloadKind.whole);
    }
    sut = ctx.clientOf();
    home.isAway = true;
    expect(await ctx.run(sut.look), isFalse);
  }

  Library library() => Library(client: sut, logger: ctx.logger);
  Future<void> watch(String id, {bool isPlayed = true}) => ctx.run(() => library().setPlayed(id, isPlayed: isPlayed));
  Future<void> begin(String id) => ctx.run(
    () => sut.session.reportPlaybackStopped(
      body: PlaybackStopInfo.of(itemId: id, positionTicks: const Duration(minutes: 20).inTicks),
    ),
  );
  Future<String?> findNext() async => (await ctx.run(() => library().getSeriesNextUp('series')))?.id;

  group('what comes next in a series, without the server', () {
    // As the servers 10.11 and 12.4 say it of the same series, see the live test.
    for (final (name, :watched, :next) in [
      ('starts at the first', watched: '', next: 's1e1'),
      ('goes on after what was watched', watched: 's1e1', next: 's1e2'),
      ('goes on in the next season', watched: 's1e1 s1e2 s1e3', next: 's2e1'),
      ('goes on after the last one, whatever was left out', watched: 's1e1 s1e3', next: 's2e1'),
      ('begins anew once all were watched', watched: 's1e1 s1e2 s1e3 s2e1 s2e2 s2e3', next: 's1e1'),
      ('begins anew after the last one, also when one is left', watched: 's1e1 s1e3 s2e3', next: 's1e1'),
    ]) {
      test(name, () async {
        home.addSeries(episodes: 3);
        await leaveWith(const [], seasons: ['season1', 'season2']);
        for (final id in watched.split(' ').where((id) => id.isNotEmpty)) {
          await watch(id);
        }

        expect(await findNext(), next);
      });
    }

    test('is among those that are here', () async {
      home.addSeries(episodes: 6);
      await leaveWith(['s2e4', 's2e5', 's2e6']);
      expect(await findNext(), 's2e4');
      await watch('s2e4');
      expect(await findNext(), 's2e5');
      await watch('s2e5');
      await watch('s2e6');
      expect(await findNext(), 's2e4');
    });

    test('goes on where somebody is who watches it once more', () async {
      home.addSeries(episodes: 1);
      await leaveWith(['s1e1', 's2e1']);
      await watch('s1e1');
      await watch('s2e1');
      await begin('s1e1');
      final next = await ctx.run(() => library().getSeriesNextUp('series'));
      expect((next?.id, next?.resumePosition), ('s1e1', const Duration(minutes: 20)));
    });

    test('is nothing of a series of which nothing is here', () async {
      home.addSeries(episodes: 1);
      await leaveWith(['s1e1']);
      await expectLater(ctx.run(() => library().getSeriesNextUp('other')), throwsA(isA<ServerUnreachable>()));
    });
  });
}
