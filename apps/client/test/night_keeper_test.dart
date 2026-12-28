import 'dart:async';

import 'package:client/constants.dart';
import 'package:client/download_keeper.dart';
import 'package:client/platform/platform.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/fake_nights.dart';
import 'downloads_home.dart';
import 'harness.dart';
import 'night_home.dart';

/// What the server makes while nobody watches comes while nobody looks at the app: the device starts it for that, shows nothing of
/// it, and says once in the morning what is there.
void main() {
  /// Somebody has put the phone away, with these ordered for the night.
  Future<NightHome> sleep(WidgetTester tester, List<String> ids) async {
    final home = await NightHome.start(tester, time: DownloadTime.overnight);
    for (final id in ids) {
      await home.take(id);
    }
    hideApp(tester);
    await home.ctx.settle();
    home.titles.told.clear();
    home.titles.toldArrived.clear();
    return home;
  }

  Future<void> wake(NightHome home) async {
    home.titles.wake();
    await home.ctx.settle(const Duration(seconds: 2));
  }

  /// Nothing of a file comes after its first words, until it is let go of.
  void Function() hold(NightHome home) {
    final held = Completer<void>();
    home.titles.source.hold = () => held.isCompleted ? null : held.future;
    return held.complete;
  }

  /// The next test begins with an app that somebody sees.
  Future<void> finish(NightHome home) async {
    if (home.ctx.tester.binding.lifecycleState == AppLifecycleState.paused) {
      showApp(home.ctx.tester);
    }
    await home.finish();
  }

  testWidgets('the device hears when to begin the app, and that there is nothing to keep it for', (tester) async {
    final home = await sleep(tester, ['film']);
    final NightNews(:next, :isLoading, :isRunning, :mayCost) = home.titles.toldNight.last!;
    final late = next!.difference(home.nights.readyAt);
    expect(late, allOf(greaterThanOrEqualTo(nightAskDelay), lessThan(nightAskDelay + nightAskStep)));
    expect((isLoading, isRunning, mayCost), (false, false, false));
    await finish(home);
  });

  testWidgets('it hears so once where nobody has ordered anything', (tester) async {
    final home = await NightHome.start(tester);
    await home.wait();
    expect(home.titles.toldNight, [null]);
    await finish(home);
  });

  testWidgets('a film that is made comes without a word, and is told of in the morning', (tester) async {
    final home = await sleep(tester, ['film']);
    home.nights.make('order1', 5000000);
    final letGo = hold(home);
    await wake(home);
    final news = home.titles.toldNight.last!;
    expect((news.next, news.isLoading, news.isRunning), (null, true, true));
    expect(home.titles.toldArrived, isEmpty);

    letGo();
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.here.titles.single.id, 'film');
    expect(home.titles.toldNight.last, isNull);
    expect(home.nights.orders, isEmpty);
    expect(home.titles.told.nonNulls, isEmpty);
    final (:title, :detail, :kind, :at) = home.titles.toldArrived.single!;
    expect((title, detail, kind), ('The Long Way Home', 'Ready on this phone', 'Downloads'));
    final now = testNow(tester).toLocal();
    expect(at, DateTime(now.year, now.month, now.day, arrivalHour));
    await finish(home);
  });

  testWidgets('a film that is made waits for the charger, whatever the device has begun the app for', (tester) async {
    final home = await sleep(tester, ['film']);
    home.nights.make('order1', 5000);
    home.titles.wake(hasPower: false);
    await home.ctx.settle(const Duration(seconds: 2));
    final news = home.titles.toldNight.last!;
    expect((home.here.titles.length, news.isLoading, news.isRunning), (0, true, false));

    home.titles.mayLoadUnseen.value = true;
    await home.ctx.settle(const Duration(seconds: 2));
    expect((home.here.titles.length, home.titles.toldNight.last), (1, null));
    expect(home.titles.told.nonNulls, isEmpty);
    await finish(home);
  });

  testWidgets('the next one is asked for after a while, and both are told of together', (tester) async {
    final home = await sleep(tester, ['film', 'season']);
    home.nights.make('order1', 5000);
    await wake(home);
    final NightNews(:next, :isLoading, isRunning: _, mayCost: _) = home.titles.toldNight.last!;
    expect((next != null, isLoading), (true, false));

    home.nights.makeAll(5000);
    await wake(home);
    expect(home.titles.toldArrived.map((news) => news!.title), ['The Long Way Home', '3 downloads']);
    await finish(home);
  });

  testWidgets('nobody hears by name what someone with a PIN has', (tester) async {
    final home = await sleep(tester, ['film']);
    final accounts = home.ctx.services.accounts;
    await accounts.update(accounts.active.value!, (known) => known.copyWith(pin: () => '1234'));
    home.nights.make('order1', 5000);
    await wake(home);
    expect(home.titles.toldArrived.last!.title, '1 download');
    await finish(home);
  });

  testWidgets('whoever comes back meanwhile sees it come like all else, and is told nothing', (tester) async {
    final home = await sleep(tester, ['film']);
    home.nights.make('order1', 5000000);
    final letGo = hold(home);
    await wake(home);
    showApp(tester);
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.titles.told.last!.isRunning, isTrue);
    expect(home.titles.toldNight.last, isNull);

    hideApp(tester);
    letGo();
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.here.titles, hasLength(1));
    expect(home.titles.toldArrived.nonNulls, isEmpty);
    await finish(home);
  });

  testWidgets('whoever comes back later hears no more of it', (tester) async {
    final home = await sleep(tester, ['film']);
    home.nights.make('order1', 5000);
    await wake(home);
    showApp(tester);
    await home.ctx.settle();
    expect(home.titles.toldArrived.last, isNull);
    hideApp(tester);
    await wake(home);
    expect(home.titles.toldArrived.last, isNull);
    await finish(home);
  });

  testWidgets('what the device begins the app for is told of however quickly it comes, and only once', (tester) async {
    final home = DownloadsHome(tester)..have(['film1']);
    final store = home.ctx.platform.store.values;
    final film = home.titles.folder.files.keys.singleWhere((name) => !name.startsWith('wish-'));
    home.titles.folder.files.remove(film);
    store['downloads_unseen'] = film;
    // It is here before the server has said how it stands with it.
    home.ctx.server.answers['GET /Users/Me'] = (ApiRequest request) =>
        Future<Object>.delayed(const Duration(milliseconds: 800), () => const {'Id': 'u1', 'Name': 'Zed'});
    hideApp(tester);
    await home.ctx.begin(phone: DownloadsHome.phone);
    await home.ctx.settle(const Duration(seconds: 3));
    expect(home.here.titles, hasLength(1));
    expect(home.titles.toldArrived.single!.title, 'The Film1');

    home.titles.wake();
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.titles.toldArrived, hasLength(1));

    showApp(tester);
    await home.ctx.settle(const Duration(seconds: 2));
    expect((home.titles.toldArrived.length, home.titles.toldArrived.last), (2, null));
    expect(store.keys, isNot(contains(startsWith('downloads_'))));
    await home.finish();
  });

  testWidgets('what the server does not make any more comes without a word, too', (tester) async {
    final home = await sleep(tester, ['film']);
    home.nights.isOn = false;
    await wake(home);
    expect(home.isConverting, isTrue);
    expect(home.titles.told.nonNulls, isEmpty);
    expect(home.here.titles.single.id, 'film');
    expect(home.titles.toldArrived.single!.title, 'The Long Way Home');
    await finish(home);
  });

  testWidgets('it may come over any network where somebody allowed that', (tester) async {
    final home = await sleep(tester, ['film']);
    await home.here.allowCost(home.here.wishes.single, isAllowed: true);
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.titles.toldNight.last!.mayCost, isTrue);
    await finish(home);
  });

  /// The server takes its time to say how it stands, until it is let go of.
  void Function() holdAnswer(NightHome home) {
    final held = Completer<void>();
    const question = 'GET ${FakeNights.root}/orders';
    final answers = home.ctx.server.answers;
    final answer = answers[question]! as Object Function(ApiRequest request);
    answers[question] = (ApiRequest request) => held.future.then((_) => (answer(request) as ApiResponse).body);
    return held.complete;
  }

  /// A program that the device has begun without a page and without anybody. Closed again by whoever is done with it.
  Future<DownloadKeeper> beginAlone(NightHome home) async {
    final services = home.ctx.services;
    final keeper = DownloadKeeper(
      services,
      downloads: services.downloads!,
      keeping: home.titles,
      session: Observable(null),
      isSeen: () => false,
    );
    await home.ctx.settle(const Duration(seconds: 2));
    return keeper;
  }

  group('of a series that somebody follows', () {
    /// They have watched the first episode on another device, a while after they had put the phone away.
    Future<NightHome> watchElsewhere(WidgetTester tester, {bool? removesWatched, bool? mayCost}) async {
      final home = await NightHome.start(tester);
      final offer = await home.here.look(BaseItemDto(home.items['series']!), DownloadKind.next, readyCount: 1);
      await home.here.add(offer, removesWatched: removesWatched, mayCost: mayCost);
      await home.ctx.settle();
      hideApp(tester);
      await home.ctx.settle(const Duration(minutes: 1));
      expect(home.here.titles.single.id, 'e1');
      home.items['e1']!['UserData'] = {
        'Played': true,
        'LastPlayedDate': testNow(tester).toUtc().toIso8601String(),
        'Key': 'e1',
      };
      return home;
    }

    testWidgets('the device begins the app at night, over the network that somebody allowed', (tester) async {
      final home = await watchElsewhere(tester, mayCost: true);
      final NightNews(:next, :isLoading, :mayCost, isRunning: _) = home.titles.toldNight.last!;
      expect((isLoading, mayCost), (false, true));
      expect(next!.difference(testNow(tester)), greaterThan(nightAskLongPause - const Duration(minutes: 2)));
      await finish(home);
    });

    testWidgets('the next one comes without anybody opening the app', (tester) async {
      final home = await watchElsewhere(tester);
      final keeper = await beginAlone(home);
      expect(home.here.titles.map((title) => title.id), ['e1', 'e2']);
      keeper.close();
      await finish(home);
    });

    for (final isOn in [true, false]) {
      testWidgets('what was watched makes room by then${isOn ? '' : ' only'} where somebody wants that', (
        tester,
      ) async {
        final home = await watchElsewhere(tester, removesWatched: isOn);
        final keeper = await beginAlone(home);
        expect(home.here.titles.map((title) => title.id), isOn ? ['e2'] : ['e1', 'e2']);
        keeper.close();
        await finish(home);
      });
    }

    testWidgets('it makes room as well when the app is still there with somebody else, once nothing plays', (
      tester,
    ) async {
      final home = await watchElsewhere(tester, removesWatched: true);
      final person = home.here;
      final accounts = home.ctx.services.accounts;
      final (first, second) = (
        accounts.active.value,
        const Account(serverId: 's1', serverName: 'Home', userId: 'u2', userName: 'Ana', token: 't2'),
      );
      await accounts.add(second);
      await accounts.activate(second);
      await home.ctx.settle();
      expect((home.ctx.session.account.userName, person.titles.single.id), ('Ana', 'e1'));

      // Both may have the file that plays.
      unawaited(home.ctx.session.player.play(BaseItemDto(home.items['e1']!)));
      await home.ctx.settle();
      expect(home.ctx.session.player.isIdle, isFalse);
      await wake(home);
      expect(person.titles.map((title) => title.id), ['e1', 'e2']);
      unawaited(home.ctx.session.player.stop());
      await home.ctx.settle();
      expect(person.titles.map((title) => title.id), ['e2']);
      await accounts.activate(first);
      await home.ctx.settle();
      await finish(home);
    });

    testWidgets('the device hears what is on its way before it hears that nothing else is to be asked', (tester) async {
      final home = await watchElsewhere(tester);
      final letGo = hold(home);
      home.titles.toldOf.clear();
      final keeper = await beginAlone(home);
      expect(home.titles.toldUnasked.last, isNotNull);
      expect(home.titles.toldOf.take(2), ['files', 'nights']);

      letGo();
      await home.ctx.settle(const Duration(seconds: 2));
      expect((home.titles.toldUnasked.last, home.titles.toldOf.last), (null, 'files'));
      keeper.close();
      await finish(home);
    });
  });

  testWidgets('the device hears nothing new until the server has answered', (tester) async {
    final home = await sleep(tester, ['film']);
    home.nights.make('order1', 5000);
    home.titles.toldNight.clear();
    final letGo = holdAnswer(home);
    await wake(home);
    expect(home.titles.toldNight, isEmpty);
    final said = home.titles.waiting.length;

    letGo();
    await home.ctx.settle(const Duration(seconds: 2));
    expect((home.titles.toldNight.last, home.titles.waiting.length), (null, said + 1));
    await finish(home);
  });

  testWidgets('nor does it when it has just begun the app for that', (tester) async {
    final home = await sleep(tester, ['film']);
    home.titles.toldNight.clear();
    final letGo = holdAnswer(home);
    final keeper = await beginAlone(home);
    expect(home.titles.toldNight, isEmpty);

    letGo();
    await home.ctx.settle(const Duration(seconds: 2));
    expect(home.titles.toldNight.single!.next, isNotNull);
    keeper.close();
    await finish(home);
  });
}
