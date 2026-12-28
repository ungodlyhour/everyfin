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
      plugin: ServerPlugin(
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

  test('what is watched here with the server there is counted by that alone', () async {
    await sut.app.play('film');
    await sut.watch(_minute * 30);
    await ctx.run(sut.app.player.stop);

    expect((sut.server.hasHeard(sut.today), ctx.downloads.hasUntold.value), (0, false));
  });

  test('the line goes in the middle, and only what comes after that is told', () async {
    await sut.app.play('film');
    await sut.watch(_minute * 10);
    sut.server.elsewhere[sut.today] = 600;
    await sut.leave();
    await sut.watch(_minute * 20);
    expect(sut.left, 90);

    await sut.comeBack();
    await sut.watch(_minute * 5);
    await ctx.run(sut.app.player.stop);
    expect(sut.server.hasHeard(sut.today), closeTo(20, 0.4));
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

  test('whoever was signed out has nothing here until they are back', () async {
    await ctx.run(() => ctx.accounts.expire('ann'));
    expect(sut.app.here.isHeld(sut.app.here.find('film')!), isTrue);
    expect(sut.app.here.isHeld(sut.app.here.find('song')!), isFalse);
  });

  test('a plugin from before there was such a device is asked as always', () async {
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
