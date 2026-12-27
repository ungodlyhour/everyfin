import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fake_home.dart';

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

  /// How many are left in it, and whether it is watched, as its picture shows it.
  (int, bool) look(String id) {
    final item = ctx.of().find(id)!;
    return (item.unplayedCount, item.isPlayed);
  }

  test('a season that was chosen hears of what was watched elsewhere', () async {
    home.addSeries(episodes: 3);
    await ctx.open();
    await ctx.take('season1', kind: DownloadKind.whole);
    expect(look('season1'), (3, false));
    home.mark('s1e1', {'Played': true});
    await ctx.run(ctx.of().refresh);
    expect(look('season1'), (2, false));
    expect(look('series'), (5, false));
  });

  group('what comes next in a series, without the server', () {
    // As the servers 10.11 and 12.4 say it of the same series, see the live test.
    for (final (name, :watched, :begun, :next) in [
      ('starts at the first', watched: '', begun: '', next: 's1e1'),
      ('goes on after what was watched', watched: 's1e1', begun: '', next: 's1e2'),
      ('goes on in the next season', watched: 's1e1 s1e2 s1e3', begun: '', next: 's2e1'),
      ('goes on after the last one, whatever was left out', watched: 's1e1 s1e3', begun: '', next: 's2e1'),
      ('goes on after what was watched, not where another was begun', watched: 's1e1', begun: 's2e3', next: 's1e2'),
      ('does not go back to one that was begun', watched: 's1e3', begun: 's1e2', next: 's2e1'),
      ('begins anew once all were watched', watched: 's1e1 s1e2 s1e3 s2e1 s2e2 s2e3', begun: '', next: 's1e1'),
      ('begins anew after the last one, also when one is left', watched: 's1e1 s1e3 s2e3', begun: '', next: 's1e1'),
    ]) {
      test(name, () async {
        home.addSeries(episodes: 3);
        await leaveWith(const [], seasons: ['season1', 'season2']);
        for (final id in watched.split(' ').where((id) => id.isNotEmpty)) {
          await watch(id);
        }
        if (begun.isNotEmpty) {
          await begin(begun);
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

    group('with specials', () {
      void addSpecial(int number, [Map<String, Object?> place = const {}]) => home.add({
        'Id': 'special$number',
        'Type': 'Episode',
        'SeriesId': 'series',
        'SeasonId': 'season0',
        'ParentIndexNumber': 0,
        'IndexNumber': number,
        ...place,
      }, bytes: 100);

      setUp(() {
        home.addSeries(episodes: 2);
        home.add({'Id': 'season0', 'Type': 'Season', 'SeriesId': 'series', 'IndexNumber': 0});
        addSpecial(1);
      });

      test('none counts that belongs nowhere', () async {
        await leaveWith(['special1', 's1e1', 's1e2']);
        expect(await findNext(), 's1e1');
        await watch('special1');
        await watch('s1e1');
        await watch('s1e2');
        expect(await findNext(), 's1e1');
      });

      test('a series begins anew with none of them, however many there are', () async {
        for (var number = 2; number <= followingLimit; number++) {
          addSpecial(number);
        }
        await leaveWith(['s2e2'], seasons: ['season0']);
        await watch('s2e2');
        expect(await findNext(), 's2e2');
      });

      test('it is one where there is nothing else', () async {
        await leaveWith(['special1']);
        expect(await findNext(), 'special1');
      });

      test('those between the others come where they belong', () async {
        addSpecial(2, {'AirsBeforeSeasonNumber': 1});
        addSpecial(3, {'AirsBeforeSeasonNumber': 2, 'AirsBeforeEpisodeNumber': 2});
        addSpecial(4, {'AirsAfterSeasonNumber': 2});
        await leaveWith(
          [for (var number = 1; number <= 4; number++) 'special$number'],
          seasons: ['season1', 'season2'],
        );
        final order = <String?>[];
        for (var count = 0; count < 7; count++) {
          final next = await findNext();
          order.add(next);
          await watch(next!);
        }
        expect(order, ['special2', 's1e1', 's1e2', 's2e1', 'special3', 's2e2', 'special4']);
      });
    });
  });

  group('how many are left, without the server,', () {
    setUp(() async {
      home.addSeries(episodes: 3);
      home.mark('s1e2', {'Played': true});
      await leaveWith(['s1e1', 's1e2'], seasons: ['season2']);
      expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
    });

    test('goes down with each that is watched, and has those in it that are not here', () async {
      await watch('s1e1');
      expect((look('series'), look('season1'), look('season2')), ((4, false), (1, false), (3, false)));
      for (final id in ['s2e1', 's2e2', 's2e3']) {
        await watch(id);
      }
      expect((look('series'), look('season1'), look('season2')), ((1, false), (1, false), (0, true)));
    });

    test('goes up with one that somebody wants to see again', () async {
      await watch('s1e2', isPlayed: false);
      expect((look('series'), look('season1')), ((6, false), (3, false)));
    });

    test('stays with one that was only begun, or watched once more', () async {
      await begin('s1e1');
      await watch('s1e2');
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('is the same on every page, and after the app was ended', () async {
      await watch('s1e1');
      await ctx.restart();
      sut = ctx.clientOf();
      await ctx.run(sut.look);
      expect((await ctx.run(() => library().getItem('series'))).unplayedCount, 4);
      final seasons = await ctx.run(() => library().getSeasons('series'));
      expect([for (final season in seasons) season.unplayedCount], [1, 3]);
      expect(groupTitles(ctx.of()).single.item.unplayedCount, 4);
    });

    test('is right once the server is back', () async {
      await watch('s1e1');
      home.mark('s2e2', {'Played': true});
      home.isAway = false;
      await ctx.run(ctx.of().refresh);
      expect((look('series'), look('season1'), look('season2')), ((3, false), (1, false), (2, false)));
    });
  });

  group('how many are left stays right', () {
    setUp(() async {
      home.addSeries(episodes: 3);
      await leaveWith(['s1e1', 's1e2']);
    });

    test('when the server only heard of it, and is gone again', () async {
      await watch('s1e1');
      home.isAway = false;
      expect(await ctx.run(ctx.of().tell), isTrue);
      home.isAway = true;
      expect((look('series'), look('season1')), ((5, false), (2, false)));
      await ctx.restart();
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('when it was watched with the server there, and more of the series comes', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      await watch('s1e1');
      expect((look('series'), look('season1')), ((5, false), (2, false)));
      await ctx.take('s2e1');
      expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
      await ctx.take('season1', kind: DownloadKind.whole);
      expect((look('series'), look('season1')), ((5, false), (2, false)));

      home.isAway = true;
      await ctx.run(sut.look);
      await watch('s2e1');
      expect((look('series'), look('season1'), look('season2')), ((4, false), (2, false), (2, false)));
    });

    for (final (name, remove) in [
      ('is taken away', (PersonDownloads here) => here.removeTitles({'s1e1'})),
      ('goes with what was chosen', (PersonDownloads here) => here.remove(here.wishes.first)),
    ]) {
      test('when one that was watched $name', () async {
        await watch('s1e1');
        await ctx.run(() => remove(ctx.of()));
        expect([for (final title in ctx.of().titles) title.id], ['s1e2']);
        expect((look('series'), look('season1')), ((5, false), (2, false)));
        await ctx.restart();
        expect((look('series'), look('season1')), ((5, false), (2, false)));

        home.isAway = false;
        await ctx.run(ctx.of().refresh);
        expect(home.marks['ann/s1e1'], containsPair('Played', true));
        expect((look('series'), look('season1')), ((5, false), (2, false)));
      });
    }

    test('when more of the series is wanted by what was asked before the last comparison', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      final person = ctx.of();
      final offer = await ctx.run(() => person.look(BaseItemDto(home.items['s2e1']!), DownloadKind.title));
      home.mark('s1e1', {'Played': true});
      await ctx.run(person.compare);
      await ctx.run(() => person.add(offer));
      expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
    });

    test('when more of the series is wanted by what was asked before the server heard of one', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      final person = ctx.of();
      final offer = await ctx.run(() => person.look(BaseItemDto(home.items['s2e1']!), DownloadKind.title));
      home.isAway = true;
      await ctx.run(sut.look);
      await watch('s1e1');
      home.isAway = false;
      await ctx.run(person.tell);
      await ctx.run(() => person.add(offer));
      expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
    });

    group('when what was asked before is wanted without the server,', () {
      late DownloadOffer offer;

      setUp(() async {
        home.isAway = false;
        await ctx.run(sut.look);
        offer = await ctx.run(() => ctx.of().look(BaseItemDto(home.items['s2e1']!), DownloadKind.title));
      });

      Future<void> leave() async {
        home.isAway = true;
        await ctx.run(sut.look);
      }

      for (final (name, watchOne) in [
        (
          'and the app has compared since',
          () async {
            home.mark('s1e1', {'Played': true});
            await ctx.run(ctx.of().compare);
          },
        ),
        (
          'and the server has heard of one since',
          () async {
            await leave();
            await watch('s1e1');
            home.isAway = false;
            await ctx.run(ctx.of().tell);
          },
        ),
        ('and one was watched since', () => watch('s1e1')),
        (
          'and one was watched and taken away since',
          () async {
            await watch('s1e1');
            await ctx.run(() => ctx.of().removeTitles({'s1e1'}));
          },
        ),
        (
          'and one was watched and taken away since, of which the server has not heard',
          () async {
            await leave();
            await watch('s1e1');
            await ctx.run(() => ctx.of().removeTitles({'s1e1'}));
          },
        ),
      ]) {
        test(name, () async {
          await watchOne();
          await leave();
          await ctx.run(() => ctx.of().add(offer));
          expect(ctx.of().hasTitle('s2e1'), isTrue);
          expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
          await ctx.restart();
          expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
        });
      }
    });

    test('when an older offer is wanted while the app writes down what it has compared', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      final person = ctx.of();
      final offer = await ctx.run(() => person.look(BaseItemDto(home.items['s2e1']!), DownloadKind.title));
      home.mark('s1e1', {'Played': true});
      final written = Completer<void>();
      ctx.folder.hold = (_) => written.future;
      final compared = ctx.run(person.compare);
      await pumpEventQueue();
      home.isAway = true;
      final added = ctx.run(() => person.add(offer));
      await pumpEventQueue();
      written.complete();
      await (compared, added).wait;
      expect(person.hasTitle('s2e1'), isTrue);
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('when one is watched here that was watched elsewhere before more of the series came', () async {
      home
        ..isAway = false
        ..mark('s1e1', {'Played': true});
      await ctx.take('s2e1');
      expect(look('series'), (5, false));
      home.isAway = true;
      await ctx.run(sut.look);
      await watch('s1e1');
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('when one is taken away while the server hears of it', () async {
      await watch('s1e1');
      home.isAway = false;
      final person = ctx.of();
      await ctx.run(
        () => Future.wait([
          person.tell(),
          person.removeTitles({'s1e1'}),
        ]),
      );
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('when one was taken away of which the server has not heard yet', () async {
      await watch('s1e1');
      await ctx.run(() => ctx.of().removeTitles({'s1e1'}));
      home.isAway = false;
      await ctx.run(ctx.of().refreshAgain);
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    group('when one was taken away and the server takes no word of it', () {
      setUp(() async {
        await watch('s1e1');
        await ctx.run(() => ctx.of().removeTitles({'s1e1'}));
        home
          ..isAway = false
          ..statuses['/UserItems/s1e1/UserData'] = 500;
      });

      test('until it does', () async {
        await ctx.run(ctx.of().refresh);
        expect(home.marks['ann/s1e1'], isNull);
        expect((look('series'), look('season1')), ((5, false), (2, false)));
        await ctx.restart();
        expect((look('series'), look('season1')), ((5, false), (2, false)));

        home
          ..statuses.clear()
          ..mark('s2e1', {'Played': true});
        await ctx.run(ctx.of().tell);
        expect(home.marks['ann/s1e1'], containsPair('Played', true));
        expect((look('series'), look('season1')), ((5, false), (2, false)));
        await ctx.run(ctx.of().compare);
        expect((look('series'), look('season1')), ((4, false), (2, false)));
      });

      test('and more of the series comes', () async {
        await ctx.take('s2e1');
        expect((look('series'), look('season1'), look('season2')), ((5, false), (2, false), (3, false)));
        await ctx.take('series', kind: DownloadKind.next);
        expect((look('series'), look('season1')), ((5, false), (2, false)));
      });

      test('which has it as watched by now', () async {
        home.mark('s1e1', {'Played': true});
        await ctx.run(ctx.of().refresh);
        expect((look('series'), look('season1')), ((5, false), (2, false)));
      });

      test('and does not have it any more', () async {
        home.items.remove('s1e1');
        await ctx.run(ctx.of().refresh);
        expect((look('series'), look('season1')), ((5, false), (2, false)));
      });

      test('and it is taken along once more', () async {
        await ctx.take('s1e1');
        expect(ctx.of().find('s1e1')?.isPlayed, isTrue);
        expect((look('series'), look('season1')), ((5, false), (2, false)));
      });
    });

    test('when an older offer brings one back that was watched here, taken away, and watched elsewhere', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      final person = ctx.of();
      final offer = await ctx.run(() => person.look(BaseItemDto(home.items['s1e1']!), DownloadKind.title));
      home.isAway = true;
      await ctx.run(sut.look);
      await watch('s1e1');
      await ctx.run(() => person.removeTitles({'s1e1'}));
      home
        ..isAway = false
        ..statuses['/UserItems/s1e1/UserData'] = 500
        ..mark('s1e1', {'Played': true});
      await ctx.run(person.refresh);
      home.isAway = true;
      await ctx.run(() => person.add(offer));
      expect(person.find('s1e1')?.isPlayed, isTrue);
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('when one that was watched goes because this person may not see it any more', () async {
      await watch('s1e1');
      home
        ..isAway = false
        ..policy = {'MaxParentalRating': 5}
        ..items.remove('s1e1');
      await ctx.run(ctx.of().refresh);
      expect(ctx.of().hasTitle('s1e1'), isFalse);
      expect((look('series'), look('season1')), ((5, false), (2, false)));
    });

    test('when another is watched elsewhere while the app compares', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      final person = ctx.of();
      home.requests.clear();
      var isWatched = false;
      home.hold = (request) {
        // By then the marks are here.
        if (!isWatched && request.uri.path == '/Users/Me') {
          isWatched = true;
          home.mark('s2e1', {'Played': true});
          unawaited(person.refreshAgain());
        }
        return null;
      };
      await ctx.run(person.compare);
      expect((isWatched, look('series')), (true, (5, false)));
      expect(home.to('GET /Users/Me'), hasLength(2));
    });

    test('when another is watched while the app looks for the next ones', () async {
      home.isAway = false;
      await ctx.run(sut.look);
      await ctx.take('series', kind: DownloadKind.next);
      var isWatched = false;
      home.hold = (request) {
        if (isWatched || request.uri.path != '/Shows/NextUp') {
          return null;
        }

        isWatched = true;
        return library().setPlayed('s1e2', isPlayed: true);
      };
      await watch('s1e1');
      await ctx.time.settle();
      expect(isWatched, isTrue);
      expect([for (final title in ctx.of().titles) title.id], contains('s2e1'));
      expect((look('series'), look('season1')), ((4, false), (1, false)));
    });
  });

  test('a playlist of videos says how many are left, and one of songs or an album says nothing', () async {
    for (final id in ['film1', 'film2']) {
      home.add({'Id': id, 'Type': 'Movie'}, bytes: 100);
    }
    home
      ..addAlbum(1)
      ..add({'Id': 'films', 'Type': 'Playlist'})
      ..mark('films', {'UnplayedItemCount': 2})
      ..playlists['films'] = ['film1', 'film2'];
    await leaveWith(const [], seasons: ['films', 'album']);
    await watch('film1');
    expect(look('films'), (1, false));
    await watch('film2');
    expect(look('films'), (0, true));
    await watch('song1');
    expect(look('album'), (0, false));
  });
}
