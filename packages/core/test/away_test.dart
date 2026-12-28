import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'counting_server.dart';
import 'fake_home.dart';
import 'fake_line.dart';
import 'fakes.dart';
import 'here_app.dart';

const _chosen = '../../plugin/examples/about/with-a-limit-away.json';
const _notChosen = '../../plugin/examples/about/with-a-limit.json';
const _minute = Duration(minutes: 1);

/// Somebody with a limit of 120 minutes, on the one device on which they may take films along, with a film and two episodes
/// of 50 minutes and a song on it.
class _Away {
  _Away(this.ctx) {
    ctx.home.plugin = (request, token) => switch (request.uri.path) {
      CountingServer.address => ApiResponse(200, server.answer(request)),
      '/everyfin/api/about' => ApiResponse(200, jsonDecode(readFile(server.isChosen ? _chosen : _notChosen))),
      _ => const ApiResponse(404),
    };
  }

  static Future<_Away> start() async {
    final ctx = await DownloadsContext.start();
    ctx.home
      ..addSeries(episodes: 2)
      ..add({'Id': 'film', 'Type': 'Movie'}, bytes: 100)
      ..add({'Id': 'song', 'Type': 'Audio'}, bytes: 100);
    await ctx.open();
    for (final id in ['s1e1', 's1e2', 'film', 'song']) {
      await ctx.take(id);
    }
    ctx.isTimeLimited = true;
    final sut = _Away(ctx);
    await sut.open();
    return sut;
  }

  final DownloadsContext ctx;
  late final server = CountingServer(now: ctx.time.now);
  late HereApp app;
  late WatchTime time;
  late ServerPlugin plugin;
  late FakeLine line;
  final news = <TimeNews>[];

  /// As after a start of the app.
  Future<void> open() async {
    app = HereApp(ctx);
    line = FakeLine();
    final events = line.events(app.client);
    final store = MemoryStore({'p/plugin': readFile(_chosen)});
    time = WatchTime(
      client: app.client,
      plugin: plugin = ServerPlugin(
        client: app.client,
        events: events,
        store: store,
        accountId: 'p',
        isKnown: () => true,
        logger: ctx.logger,
      ),
      events: events,
      player: app.player,
      isOver: () => false,
      now: ctx.now,
      logger: ctx.logger,
      away: app.here.away,
    )..news.listen(news.add);
    await ctx.run(() async => time.start());
  }

  /// The line goes, and the app knows it.
  Future<void> leave() async {
    ctx.home.isAway = true;
    await ctx.run(app.client.look);
  }

  Future<void> comeBack() async {
    ctx.home.isAway = false;
    await ctx.run(app.client.look);
    await ctx.run(ctx.downloads.refresh);
  }

  /// Watches what is on for so long.
  Future<void> watch(Duration length) async {
    for (var at = Duration.zero; at < length && app.device.sessions.isNotEmpty; at += const Duration(seconds: 10)) {
      if (!isOn) {
        return;
      }
      app.device.current.position += const Duration(seconds: 10);
      await ctx.run(() => ctx.time.pass(const Duration(seconds: 10)));
      await ctx.run(app.player.tick);
    }
  }

  bool get isOn => app.player.state.value.phase == QueuePhase.open && !app.player.hasFailed;
  bool get isTimeOver => app.player.state.value.failure is TimeIsOver;
  int? get left => time.today.value?.left.inMinutes;
  String get today => server.dayAt();
}

void main() {
  late _Away sut;
  late DownloadsContext ctx;
  setUp(() async {
    sut = await _Away.start();
    ctx = sut.ctx;
  });

  test('a failed question eight seconds later leaves only one of nine seconds', () async {
    sut.server.elsewhere[sut.today] = 7191;
    await ctx.run(sut.time.ask);
    await sut.app.play('film');
    final waiting = Completer<void>();
    ctx.home.hold = (request) => request.uri.path == CountingServer.address ? waiting.future : null;
    final answer = ctx.time.run(sut.time.ask);
    await ctx.time.settle();
    await ctx.time.pass(const Duration(seconds: 8));
    ctx.home.isAway = true;
    waiting.complete();
    await answer;
    await ctx.time.pass(const Duration(seconds: 3));
    expect((sut.isTimeOver, sut.app.device.current.isClosed), (true, true));
  });

  test('a failed question leaves the next save at ten seconds', () async {
    await sut.app.play('film');
    await ctx.time.pass(const Duration(seconds: 8));
    await sut.leave();
    await ctx.run(sut.time.ask);
    await ctx.time.pass(const Duration(seconds: 2));
    await ctx.restart();
    await sut.open();
    expect(sut.time.today.value?.left.inSeconds, 7190);
  });

  test('a new day begins during the last two seconds of waiting', () async {
    sut.server.elsewhere[sut.today] = 7199;
    await ctx.run(sut.time.ask);
    await ctx.time.pass(const Duration(hours: 2, minutes: 59, seconds: 58));
    await sut.app.play('film');
    final waiting = Completer<void>();
    ctx.home.hold = (request) => request.uri.path == CountingServer.address ? waiting.future : null;
    await ctx.time.pass(const Duration(seconds: 3));
    expect((sut.isOn, sut.time.today.value?.left.inSeconds), (true, 7199));
    waiting.complete();
  });

  test('yesterday being over does not end a film in the new day', () async {
    await ctx.time.pass(const Duration(hours: 2, minutes: 59, seconds: 59));
    await sut.app.play('film');
    sut.server.elsewhere[sut.today] = 7200;
    final at = ctx.time.now();
    sut.server.now = () => at;
    final waiting = Completer<void>();
    ctx.home.hold = (request) => request.uri.path == CountingServer.address ? waiting.future : null;
    final answer = ctx.time.run(sut.time.ask);
    await ctx.time.settle();
    await ctx.time.pass(const Duration(seconds: 2));
    waiting.complete();
    await answer;
    expect((sut.isOn, sut.time.today.value?.left.inSeconds), (true, 7199));
  });

  for (final when in ['the line returns', 'the server answers again', 'a film opens']) {
    test('a restored limit is heard when $when even if the offer looks the same', () async {
      sut.server.isChosen = false;
      await ctx.run(sut.plugin.ask);
      final usual = ctx.home.plugin;
      ctx.home.plugin = (request, token) => request.uri.path == CountingServer.address
          ? const ApiResponse(200, {'state': 'off', 'away': null})
          : const ApiResponse(503);
      await ctx.run(sut.time.ask);
      expect(sut.time.isLimited, isFalse);

      ctx.home.plugin = usual;
      await ctx.run(sut.plugin.ask);
      if (when == 'the line returns') {
        await ctx.run(() async => sut.line.open());
      } else if (when == 'the server answers again') {
        await sut.leave();
        ctx.home.isAway = false;
        await ctx.run(sut.app.client.look);
      } else {
        await sut.app.play('film');
      }
      expect((sut.time.isLimited, sut.left), (true, 120));
      expect(sut.app.here.away.isAllowed, isFalse);
    });
  }

  test('a stream refused because the time is over stays on the page for more time', () async {
    ctx.home
      ..add({'Id': 'other', 'Type': 'Movie'}, bytes: 100)
      ..statuses['/Items/other/PlaybackInfo'] = 403;
    sut.server.elsewhere[sut.today] = 7200;
    await sut.app.play('other');
    expect((sut.isTimeOver, sut.app.player.state.value.item?.id), (true, 'other'));
  });

  for (final offerFirst in [true, false]) {
    test('a film goes on when the limit is lifted, offer first $offerFirst', () async {
      await sut.app.play('film');
      final session = sut.app.device.current;
      ctx.home.plugin = (request, token) => switch (request.uri.path) {
        '/everyfin/api/about' => const ApiResponse(200, {'plugin': '0.5.0', 'features': <String, Object?>{}}),
        CountingServer.address => const ApiResponse(200, {'state': 'off', 'away': null}),
        _ => const ApiResponse(404),
      };
      if (offerFirst) {
        await ctx.run(sut.plugin.ask);
      } else {
        await ctx.run(sut.time.ask);
      }
      await ctx.time.pass(_minute);
      expect((sut.isOn, session.isClosed, sut.time.isLimited, sut.time.today.value), (true, false, false, null));
    });
  }

  test('an episode cannot start with finishing time on a day without minutes', () async {
    sut.server.elsewhere[sut.server.dayAt(1)] = 7200;
    await ctx.run(sut.time.ask);
    await sut.leave();
    await ctx.time.pass(const Duration(hours: 4));
    await sut.app.play('s1e1');
    if (sut.isOn) {
      await sut.app.goTo(_minute * 45);
      await ctx.time.pass(const Duration(seconds: 12));
    }
    expect(sut.isTimeOver, isTrue);
    expect(sut.app.device.sessions, isEmpty);
  });

  test('films play from the one device, with the server and without', () async {
    expect((sut.left, sut.time.isLimited), (120, true));
    await sut.app.play('film');
    expect(sut.app.uri.scheme, 'file');

    await sut.leave();
    await sut.app.play('s1e1');
    expect(sut.app.uri.scheme, 'file');
  });

  test('on any other device they need the server', () async {
    sut.server.isChosen = false;
    await ctx.run(sut.time.ask);
    expect(sut.left, 120);
    await sut.app.play('film');
    expect(sut.app.uri.host, 'home');

    await sut.leave();
    await sut.app.play('film');
    expect((sut.app.player.hasFailed, sut.isTimeOver), (true, false));
  });

  test('what is watched without the server is told together with the place, once', () async {
    await sut.leave();
    await sut.app.play('film');
    await sut.watch(_minute * 30);
    await ctx.run(sut.app.player.stop);
    expect((sut.left, ctx.downloads.hasUntold.value), (90, true));

    await sut.comeBack();
    expect((sut.server.hasHeard(sut.today), ctx.downloads.hasUntold.value), (30, false));
    expect(ctx.home.marks['ann/film'], containsPair('PlaybackPositionTicks', (_minute * 30).inTicks));
    await ctx.run(ctx.downloads.refresh);
    expect(sut.server.hasHeard(sut.today), 30);
    expect(sut.left, 90);
  });

  test('even while the server hears the player it gets the stretches', () async {
    await sut.app.play('film');
    await sut.watch(_minute * 30);
    await ctx.run(sut.app.player.stop);

    expect((sut.server.hasHeard(sut.today), ctx.downloads.hasUntold.value), (30, false));
  });

  test('a film streamed on the chosen device counts here too', () async {
    ctx.home.add({'Id': 'other', 'Type': 'Movie'}, bytes: 100);
    await sut.app.play('other');
    expect(sut.app.uri.host, 'home');
    await sut.watch(_minute);
    expect((sut.left, ctx.downloads.hasUntold.value), (119, true));
    await ctx.run(sut.app.player.stop);
    expect(sut.server.hasHeard(sut.today), 1);
  });

  test('the line goes in the middle and the device tells all of it', () async {
    await sut.app.play('film');
    await sut.watch(_minute * 10);

    await sut.leave();
    await sut.watch(_minute * 20);
    expect(sut.left, 90);

    await sut.comeBack();
    await sut.watch(_minute * 5);
    await ctx.run(sut.app.player.stop);
    expect(sut.server.hasHeard(sut.today), closeTo(35, 0.01));
  });

  test('without the server the end comes by itself, with a word before', () async {
    sut.server.elsewhere[sut.today] = 5400;
    await ctx.run(sut.time.ask);
    await sut.leave();
    await sut.app.play('film');
    await sut.watch(_minute * 50);

    expect(sut.news, [TimeNews.little, TimeNews.little]);
    expect((sut.isTimeOver, sut.left, sut.time.today.value?.isOver), (true, 0, true));
    expect(sut.app.here.find('film')?.resumePosition, const Duration(minutes: 29, seconds: 50));
    expect(sut.time.today.value?.next, isNotNull);

    // Neither does anything else begin, except for what costs no time.
    await sut.app.play('s1e1');
    expect(sut.isTimeOver, isTrue);
    await sut.app.play('song');
    expect(sut.isOn, isTrue);
  });

  test('it is still over after a start of the app, and tomorrow there is more', () async {
    sut.server.elsewhere[sut.today] = 6600;
    await ctx.run(sut.time.ask);
    await sut.leave();
    await sut.app.play('film');
    await sut.watch(_minute * 11);
    await ctx.restart();
    await sut.open();
    await ctx.run(sut.app.client.look);

    expect(sut.time.today.value?.isOver, isTrue);
    await sut.app.play('film');
    expect(sut.isTimeOver, isTrue);

    await ctx.time.pass(const Duration(hours: 5));
    await ctx.run(sut.time.ask);
    expect(sut.left, 120);
    await ctx.run(() async => sut.app.player.unpause());
    expect(sut.isOn, isTrue);
  });

  test('an episode with little left may finish, once, and nothing after it begins', () async {
    sut.server.elsewhere[sut.today] = 7200 - 45 * 60;
    await ctx.run(sut.time.ask);
    await sut.leave();
    await sut.app.play('s1e1');
    await sut.watch(_minute * 47);
    expect((sut.isOn, sut.time.today.value?.state), (true, TimeState.finishing));
    expect(sut.news.last, TimeNews.finishing);
    expect(sut.app.player.offer.value, isNull);

    // Whoever goes back in it does not watch it once more.
    sut.app.device.current.position = Duration.zero;
    await sut.watch(_minute * 10);
    expect(sut.isTimeOver, isTrue);
    expect(sut.news.where((news) => news == TimeNews.finishing), hasLength(1));
  });

  test('a film with little left does not', () async {
    sut.server.elsewhere[sut.today] = 7200 - 45 * 60;
    await ctx.run(sut.time.ask);
    await sut.leave();
    await sut.app.play('film');
    await sut.watch(_minute * 47);

    expect(sut.isTimeOver, isTrue);
  });

  test('with the server there it is asked before anything ends, and has given more meanwhile', () async {
    sut.server.elsewhere[sut.today] = 7200 - 300;
    await ctx.run(sut.time.ask);
    await sut.app.play('film');
    sut.server.elsewhere[sut.today] = 0;
    await sut.watch(_minute * 8);
    expect((sut.isOn, sut.isTimeOver), (true, false));

    // It says so itself, so nobody hears it twice.
    expect(sut.news, isEmpty);
  });

  test('with the server there it is ended here as well, in case nobody can order that', () async {
    sut.server.elsewhere[sut.today] = 7200 - 300;
    await ctx.run(sut.time.ask);
    await sut.app.play('film');
    sut.server.elsewhere[sut.today] = 7200;
    await sut.watch(_minute * 8);
    expect(sut.isTimeOver, isTrue);

    // The order comes all the same, and does not close the page that says why.
    await ctx.run(sut.time.obey);
    expect(sut.isTimeOver, isTrue);

    // Whoever stops it once more means the page.
    await ctx.run(sut.time.obey);
    expect(sut.app.player.isIdle, isTrue);
  });

  test('an episode that may finish by the word of the server does', () async {
    sut.server
      ..elsewhere[sut.today] = 7200 - 45 * 60
      ..now = ctx.time.now;
    await ctx.run(sut.time.ask);
    await sut.app.play('s1e1');
    sut.server
      ..elsewhere[sut.today] = 7200
      ..isFinishing = true;
    await sut.watch(_minute * 49);

    expect((sut.isOn, sut.time.today.value?.state), (true, TimeState.finishing));
  });

  test('another device takes its place while the app is open', () async {
    sut.server.isChosen = false;
    expect(await ctx.run(sut.time.hearOfDevice), isFalse);
    expect(sut.app.here.findFile('film'), isNull);

    sut.server.isChosen = true;
    expect(await ctx.run(sut.time.hearOfDevice), isTrue);
    expect(sut.app.here.findFile('film'), isNotNull);

    ctx.home.isAway = true;
    expect(await ctx.run(sut.time.hearOfDevice), isNull);
    expect(sut.app.here.findFile('film'), isNotNull);
  });

  test('a short cut is told even when the next answer takes the film away', () async {
    await sut.app.play('film');
    await sut.leave();
    await sut.watch(_minute * 3);
    sut.server.isChosen = false;
    await sut.comeBack();
    await ctx.time.pass(const Duration(seconds: 2));

    expect((sut.server.hasHeard(sut.today), sut.isTimeOver), (3, true));
    expect(sut.app.here.findFile('film'), isNull);
    expect(sut.app.here.find('film')?.resumePosition, isNotNull);
  });

  test('even between ticks the last plan ends the film and keeps its place', () async {
    await sut.leave();
    await ctx.time.pass(const Duration(days: 29, hours: 2, minutes: 59, seconds: 47));
    await sut.app.play('film');
    await sut.watch(const Duration(seconds: 10));
    await ctx.time.pass(const Duration(seconds: 5));
    expect((sut.isTimeOver, sut.app.device.current.isClosed), (true, true));
    expect(sut.app.here.away.hasUntold, isTrue);
    await sut.comeBack();
    expect(sut.server.hasHeard('2026-01-29') * 60, closeTo(13, 0.01));
  });

  test('one last question can wait for two seconds at most', () async {
    sut.server.elsewhere[sut.today] = 7197;
    await ctx.run(sut.time.ask);
    await sut.app.play('film');
    final waiting = Completer<void>();
    ctx.home
      ..requests.clear()
      ..hold = (request) => request.uri.path == CountingServer.address ? waiting.future : null;
    await ctx.time.pass(const Duration(seconds: 5));
    expect((sut.isTimeOver, sut.app.device.current.isClosed), (true, true));
    await ctx.time.pass(_minute);
    expect(ctx.home.to('POST ${CountingServer.address}'), hasLength(1));
    waiting.complete();
  });

  test('a short cut before any word of the player leaves work to do even after a restart', () async {
    await sut.leave();
    await sut.app.play('film');
    await ctx.time.pass(const Duration(seconds: 18));
    await ctx.restart();
    await sut.open();
    expect(ctx.downloads.hasUntold.value, isTrue);
    expect(sut.app.here.away.hasUntold, isTrue);
    await sut.comeBack();
    expect(sut.server.hasHeard(sut.today) * 60, 10);
  });

  test('the downloads and the player ask in turn and only the latest answer applies', () async {
    await sut.app.play('film');
    await sut.watch(_minute);
    final waiting = Completer<void>();
    ctx.home
      ..requests.clear()
      ..hold = (request) => request.uri.path == CountingServer.address ? waiting.future : null;
    final first = ctx.time.run(ctx.downloads.refresh);
    await ctx.time.settle();
    final second = ctx.time.run(sut.time.hearOfDevice);
    await ctx.time.settle();
    expect(ctx.home.to('POST ${CountingServer.address}'), hasLength(1));
    sut.server.isChosen = false;
    waiting.complete();
    await first;
    expect(await second, isFalse);
    expect((sut.isTimeOver, sut.server.hasHeard(sut.today)), (true, 1));
  });

  test('a slow progress answer cannot take away what played afterwards', () async {
    await sut.app.play('film');
    final waiting = Completer<void>();
    ctx.home.hold = (request) => request.uri.path.endsWith('/Progress') ? waiting.future : null;
    await sut.watch(_minute);
    waiting.complete();
    await ctx.time.settle();
    await ctx.run(sut.app.player.stop);
    expect(sut.server.hasHeard(sut.today), 1);
  });

  test('whoever was signed out has nothing here until they are back', () async {
    await sut.app.play('film');
    await sut.watch(_minute);
    await ctx.run(() => ctx.accounts.expire('ann'));
    await ctx.time.pass(const Duration(seconds: 2));
    await ctx.run(sut.time.ask);
    expect(sut.app.here.away.isAllowed, isFalse);
    expect((sut.isTimeOver, sut.app.here.away.hasUntold), (true, true));
    expect(sut.app.here.isHeld(sut.app.here.find('film')!), isTrue);
    expect(sut.app.here.isHeld(sut.app.here.find('song')!), isFalse);
  });

  test('what was watched before signing out is told when the same person returns', () async {
    await sut.leave();
    await sut.app.play('film');
    await sut.watch(_minute);
    final account = ctx.accounts.all.value.single;
    await ctx.run(() => ctx.accounts.remove(account));
    expect(sut.isTimeOver, isTrue);
    await ctx.run(() => ctx.accounts.signIn(account, address: homeAddress));
    expect(ctx.of().away.isAllowed, isFalse);
    await sut.comeBack();
    expect(sut.server.hasHeard(sut.today), 1);
  });

  test('after the device changes the same film resumes from the server', () async {
    await sut.app.play('film');
    await sut.watch(_minute);
    sut.server.isChosen = false;
    await ctx.run(sut.time.hearOfDevice);
    expect(sut.isTimeOver, isTrue);
    await ctx.run(() async => sut.app.player.unpause());
    expect((sut.app.uri.host, sut.app.device.current.position), ('home', _minute));
  });

  test('a plugin from before there was such a device is asked as always', () async {
    await sut.app.play('film');
    await sut.watch(_minute);
    final about = jsonDecode(readFile(_notChosen)) as Map<String, Object?>;
    ((about['features']! as Map<String, Object?>)['limits']! as Map<String, Object?>).remove('away');
    ctx.home
      ..requests.clear()
      ..plugin = (request, token) => switch (request.uri.path) {
        '/everyfin/api/about' => ApiResponse(200, about),
        '/everyfin/api/limits/1/me' => ApiResponse(200, jsonDecode(readFile('../../plugin/examples/limits/me.json'))),
        _ => const ApiResponse(404),
      };
    await ctx.run(sut.time.hearOfDevice);
    ctx.home.requests.clear();
    await ctx.run(sut.time.ask);

    expect((sut.left, sut.time.isLimited), (48, true));
    expect((sut.app.here.findFile('film'), sut.isTimeOver, sut.app.here.away.hasUntold), (null, true, true));
    expect(ctx.home.requests, ['GET /everyfin/api/limits/1/me']);
  });

  test('the next episodes come by themselves on this device alone', () async {
    await ctx.take('series', kind: DownloadKind.next, readyCount: 1);
    expect(ctx.downloads.findNextNight(), isNotNull);

    sut.server.isChosen = false;
    await ctx.run(ctx.downloads.refresh);
    expect(ctx.downloads.findNextNight(), isNull);
  });
}
