import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fake_time.dart';
import 'fakes.dart';
import 'growing_session_test.dart' show FakeRelay;
import 'live_tv_context.dart';
import 'playback_test.dart' show testCapabilities;
import 'queue_player_test.dart' as film;

const _batch = '/everyfin/api/debug/1/batch';
const _about = 'GET /everyfin/api/about';
const _tick = Duration(seconds: 15);
final _on = jsonDecode(readFile('../../plugin/examples/about/with-debug.json'));
final _ok = jsonDecode(readFile('../../plugin/examples/debug/accepted.json'));
const _off = {
  'plugin': '1',
  'features': {
    'debug': {
      'on': false,
      'v': [1],
    },
  },
};

class _WaitingAddress extends OneAddress {
  _WaitingAddress(this.retry) : super(Uri.parse('http://server'));

  final bool retry;
  final ready = Completer<void>();

  @override
  Future<T> reach<T>(Future<T> Function() ask, {bool isRepeatable = true, bool isLasting = false}) async {
    if (!isRepeatable && !ready.isCompleted) {
      if (retry) {
        try {
          return await ask();
        } on ServerUnreachable {
          // Try the next address once it is known.
        }
      }
      await ready.future;
    }
    return ask();
  }
}

const _account = Account(serverId: 's', userId: 'a', userName: 'Kim', serverName: 'Home', token: 'token');

class _Context {
  ServerRoute? route;
  final time = FakeTime();
  final store = MemoryStore();
  final server = FakeServer({
    _about: _on,
    'POST $_batch': _ok,
    'GET /Users/Me': {'Id': 'a'},
  });
  final line = FakeLine();
  late final client = server.client(route: route);
  late Journal journal = Journal()..now = time.now;
  bool here = true;
  QueuePlayer? player;
  late final plugin = ServerPlugin(
    steadyNow: time.now,
    client: client,
    events: line.events(client),
    store: store,
    accountId: _account.id,
    isKnown: () => here,
    logger: MemoryLogger(),
  );
  late final sut = make();
  DebugInformation make() => DebugInformation(
    plugin: plugin,
    client: client,
    journal: journal,
    store: store,
    accountId: _account.id,
    isHere: () => here,
    player: () => player,
    app: 'Everyfin 1',
    device: 'TV',
    capabilities: () => testCapabilities,
    isClockWrong: () => false,
  );

  List<Map<String, Object?>> get sent => [for (final r in server.to(_batch)) r.body! as Map<String, Object?>];
  String get text => sent.map((batch) => batch['text']).join();
  int get asked => server.to('/everyfin/api/about').length;

  void changed() => line.emit(SessionMessageType.generalCommand, {
    'Name': 'DisplayMessage',
    'Arguments': {'Everyfin': 'debug'},
  });

  Future<void> run(Future<void> Function() check) => time.run(() async {
    sut.start();
    await plugin.start();
    await time.pass(Duration.zero);
    await check();
    sut.close();
    expect(time.repeating, 0);
  });
}

void main() {
  test('private playback stays out before collection and through a change while playing', () async {
    final queue = film.TestContext();
    final ctx = _Context()..player = queue.sut;
    ctx.server.answers[_about] = _off;
    await queue.sut.play(BaseItemDto(film.newItem('e1')));
    await ctx.run(() async {
      queue.sut.isUnnoted.value = true;
      ctx.journal.add('secret before the offer');
      ctx.server.answers[_about] = _on;
      await ctx.plugin.ask();
      ctx.journal.debug('secret film at 12:34');
      ctx.journal.error('secret failure');
      await ctx.time.pass(_tick);
      queue.sut.isUnnoted.value = false;
      await ctx.time.pass(_tick);
      ctx.journal.add('ERROR public');
      await ctx.time.pass(Duration.zero);
      expect(ctx.text, isNot(contains('secret')));
      expect('Playback DirectPlay'.allMatches(ctx.text), hasLength(2));
      queue.sut.isUnnoted.value = true;
      ctx.journal.add('another secret');
      await ctx.time.pass(_tick);
      expect(ctx.text, isNot(contains('secret')));
      expect('Playback DirectPlay'.allMatches(ctx.text), hasLength(2));
    });
    await queue.sut.close();
  });

  test('what fails in private playback is still in the log of the device, for a report by hand', () async {
    final queue = film.TestContext();
    final device = MemoryLogger();
    final ctx = _Context()
      ..player = queue.sut
      ..journal = Journal(also: device);
    await ctx.run(() async {
      queue.sut.isUnnoted.value = true;
      ctx.journal.debug('opening');
      ctx.journal.error('the film stopped');
      await ctx.time.pass(_tick);
      expect(device.notes, contains('opening'));
      expect(device.errors.single, startsWith('the film stopped'));
      expect(ctx.journal.toString(), isEmpty);
    });
    await queue.sut.close();
  });

  test('the report comes first, followed every 15 seconds and at once for an error, all cleaned', () {
    final ctx = _Context();
    ctx.journal.add('opened https://media.example.org/?api_key=password1&SearchTerm=searched');
    ctx.journal.hidden = () => {'media.example.org': 'server', 'ticket': '…'};
    return ctx.run(() async {
      expect(ctx.text, startsWith('Everyfin 1 on TV\nwith Jellyfin 12.4.0'));
      expect(ctx.text, contains('opened https://server'));
      ctx.journal.add('second ticket');
      await ctx.time.pass(const Duration(seconds: 14));
      expect(ctx.sent, hasLength(1));
      await ctx.time.pass(const Duration(seconds: 1));
      expect(ctx.sent.last['text'], contains('second …'));
      ctx.journal.add('ERROR third Token=key3');
      await ctx.time.pass(Duration.zero);
      expect(ctx.sent.last['text'], contains('ERROR third'));
      expect(ctx.sent.map((batch) => batch['number']), [1, 2, 3]);
      for (final secret in ['password1', 'ticket', 'key3', 'searched', 'example.org']) {
        expect(ctx.text, isNot(contains(secret)));
      }
    });
  });

  test('a lost receipt sends the same batch again and a long absence leaves a counted gap', () {
    final ctx = _Context();
    ctx.server.answers['POST $_batch'] = const ServerUnreachable('away');
    return ctx.run(() async {
      for (var i = 0; i < 60; i++) {
        ctx.journal.add('entry $i ${'界' * 7900}');
      }
      ctx.server.answers['POST $_batch'] = _ok;
      await ctx.time.pass(_tick);
      expect(ctx.sent[1], ctx.sent.first);
      expect(ctx.text, contains('journal entries missing'));
      expect(ctx.text, isNot(contains('entry 0 ')));
      expect(ctx.text, contains('entry 59 '));
      for (final batch in ctx.sent) {
        expect((batch['text']! as String).length, lessThanOrEqualTo(200000));
        expect(utf8.encode(jsonEncode(batch)).length, lessThanOrEqualTo(256 * 1024));
      }
    });
  });

  test('no plugin, an old one and an unknown version cost no request, even with a saved offer', () async {
    for (final reply in [
      404,
      {'plugin': '1', 'features': {}},
      {
        'plugin': '2',
        'features': {
          'debug': {
            'on': true,
            'v': [2],
          },
        },
      },
    ]) {
      final ctx = _Context();
      await ctx.store.write('s/a/plugin', jsonEncode(_on));
      ctx.server.answers[_about] = reply;
      await ctx.run(() async {
        ctx.journal.add('ERROR');
        ctx.plugin.show();
        await ctx.time.pass(const Duration(days: 2));
        expect(ctx.server.requests, hasLength(1));
      });
    }
  });

  test('without a line an app finds out on return', () {
    final ctx = _Context();
    ctx.server.answers[_about] = _off;
    return ctx.run(() async {
      ctx.server.answers[_about] = _on;
      ctx.plugin.show();
      await ctx.time.pass(Duration.zero);
      expect(ctx.sut.until.value, isNotNull);
      expect(ctx.sent, hasLength(1));
      ctx.server.answers[_about] = _off;
      await ctx.time.pass(const Duration(minutes: 2));
      expect(ctx.asked, 2);
      ctx.plugin.show();
      await ctx.time.pass(Duration.zero);
      expect(ctx.asked, 3);
      expect(ctx.sut.until.value, isNull);
      expect(ctx.sent, hasLength(1));
    });
  });

  test('a day with the feature switched off costs just the usual question at startup', () {
    final ctx = _Context();
    ctx.server.answers[_about] = _off;
    return ctx.run(() async {
      await ctx.time.pass(const Duration(days: 1));
      expect(ctx.server.requests, hasLength(1));
    });
  });

  test('only a change on the line asks again, and stopping discards the next batch at once', () {
    final ctx = _Context();
    ctx.server.answers[_about] = _off;
    return ctx.run(() async {
      ctx.line.open();
      await ctx.time.pass(Duration.zero);
      ctx.line.emit(SessionMessageType.generalCommand, {
        'Name': 'DisplayMessage',
        'Arguments': {'Text': 'debug'},
      });
      await ctx.time.pass(Duration.zero);
      expect(ctx.asked, 1);
      expect(ctx.sent, isEmpty);
      ctx.server.answers[_about] = _on;
      ctx.changed();
      await ctx.time.pass(Duration.zero);
      expect(ctx.asked, 2);
      expect(ctx.sent, hasLength(1));
      await ctx.time.pass(const Duration(minutes: 2));
      expect(ctx.asked, 2);
      expect(ctx.sent, hasLength(1));
      ctx.journal.add('unsent');
      ctx.server.answers[_about] = _off;
      ctx.changed();
      await ctx.time.pass(Duration.zero);
      expect(ctx.asked, 3);
      expect(ctx.sut.until.value, isNull);
      ctx.journal.add('ERROR later');
      await ctx.time.pass(_tick);
      expect(ctx.sent, hasLength(1));
      ctx.line.drop();
    });
  });

  test('the answer after a cut catches a start or stop that the app missed', () {
    final ctx = _Context();
    ctx.server.answers[_about] = _off;
    return ctx.run(() async {
      ctx.line.open();
      await ctx.time.pass(Duration.zero);
      for (final answer in [_on, _off]) {
        ctx.line.drop();
        ctx.server.answers[_about] = answer;
        ctx.line.open();
        await ctx.time.pass(Duration.zero);
        expect(ctx.sut.until.value != null, answer == _on);
      }
      expect(ctx.asked, 3);
      ctx.line.drop();
    });
  });

  test('a refusal while uploading ends the offer even if about still has the old answer', () {
    final ctx = _Context();
    ctx.server.answers['POST $_batch'] = 404;
    return ctx.run(() async {
      expect(ctx.sut.until.value, isNull);
      expect(ctx.server.to('/everyfin/api/about'), hasLength(2));
      ctx.journal.add('ERROR later');
      await ctx.time.pass(_tick);
      expect(ctx.sent, hasLength(1));
    });
  });

  test('an error while a batch travels follows the receipt, with no other request in flight', () {
    final ctx = _Context();
    final wait = Completer<Object?>();
    ctx.server.answers['POST $_batch'] = wait;
    return ctx.run(() async {
      ctx.journal.add('ERROR while waiting');
      await ctx.time.pass(_tick);
      expect(ctx.sent, hasLength(1));
      ctx.server.answers['POST $_batch'] = _ok;
      wait.complete(_ok);
      await ctx.time.pass(Duration.zero);
      expect(ctx.sent, hasLength(2));
      expect(ctx.sent.last['text'], contains('ERROR while waiting'));
      expect(ctx.sent.last['number'], 2);
    });
  });

  test('turning off with a report on its way discards the rest', () {
    final ctx = _Context();
    final wait = Completer<Object?>();
    ctx.server.answers['POST $_batch'] = wait;
    return ctx.run(() async {
      ctx.journal.add('unsent');
      ctx.sut.turnOff();
      ctx.server.answers['POST $_batch'] = _ok;
      wait.complete(_ok);
      await ctx.time.pass(_tick);
      expect(ctx.sent, hasLength(2));
      expect(ctx.sent.last['off'], true);
      expect(ctx.text, isNot(contains('unsent')));
      expect(ctx.sut.until.value, isNull);
    });
  });

  test('an offer that arrives after its remaining time cannot start collection', () {
    final ctx = _Context();
    final waiting = Completer<Object?>();
    ctx.server.answers[_about] = waiting;
    return ctx.time.run(() async {
      ctx.sut.start();
      final asking = ctx.plugin.start();
      await ctx.time.pass(const Duration(seconds: 12));
      final reply = jsonDecode(jsonEncode(_on));
      reply['features']['debug']['remainingMs'] = 12000;
      waiting.complete(reply);
      await asking;
      await ctx.time.pass(Duration.zero);
      expect(ctx.sut.until.value, isNull);
      expect(ctx.sent, isEmpty);
      ctx.sut.close();
    });
  });

  test('a new collection cannot pick up a batch still waiting for an address', () {
    final route = _WaitingAddress(false);
    final ctx = _Context()..route = route;
    ctx.journal.add('old report');
    return ctx.run(() async {
      ctx.server.answers[_about] = _off;
      await ctx.plugin.ask();
      ctx.journal.add('since then');
      final next = jsonDecode(jsonEncode(_on));
      next['features']['debug']['period'] = 'next';
      ctx.server.answers[_about] = next;
      await ctx.plugin.ask();
      route.ready.complete();
      await ctx.time.pass(_tick);
      expect(ctx.sent.single['period'], 'next');
      expect(ctx.text, contains('since then'));
      expect(ctx.text, isNot(contains('old report')));
    });
  });

  test('a film opening while a batch waits for an address delays sending it', () async {
    final queue = film.TestContext();
    final route = _WaitingAddress(false);
    final ctx = _Context()
      ..route = route
      ..player = queue.sut;
    final waiting = Completer<Object?>();
    final info = queue.server.answers['POST /Items/e1/PlaybackInfo'];
    queue.server.answers['POST /Items/e1/PlaybackInfo'] = waiting;
    await ctx.run(() async {
      final opening = queue.sut.play(BaseItemDto(film.newItem('e1')));
      route.ready.complete();
      await ctx.time.pass(Duration.zero);
      expect(ctx.sent, isEmpty);
      waiting.complete(info);
      await opening;
      await ctx.time.pass(_tick);
      expect(ctx.sent.map((batch) => batch['number']), [1, 2]);
    });
    await queue.sut.close();
  });

  for (final days in [-3, 3]) {
    test('twelve seconds remain even with the clock off by $days days and a second offer', () {
      final ctx = _Context();
      ctx.journal.now = () => ctx.time.now().add(Duration(days: days));
      final reply = jsonDecode(jsonEncode(_on));
      reply['features']['debug']['remainingMs'] = 12000;
      ctx.server.answers[_about] = reply;
      return ctx.run(() async {
        expect(ctx.sent, hasLength(1));
        await ctx.time.pass(const Duration(seconds: 8));
        await ctx.plugin.ask();
        expect(ctx.sut.until.value, isNotNull);
        await ctx.time.pass(const Duration(seconds: 4));
        expect(ctx.sut.until.value, isNull);
        await ctx.plugin.ask();
        expect(ctx.sent, hasLength(1));
      });
    });
  }

  for (final code in [401, 403]) {
    test('a $code from about stops sharing even when a time limit must stay', () {
      final ctx = _Context();
      final reply = jsonDecode(jsonEncode(_on));
      reply['features']['limits'] = {
        'v': [1],
        'on': true,
        'minutes': 15,
      };
      ctx.server.answers[_about] = reply;
      return ctx.run(() async {
        ctx.server.answers[_about] = code;
        await ctx.plugin.ask();
        expect(ctx.plugin.offer(PluginFeature.limits).value?.values['minutes'], 15);
        ctx.journal.add('ERROR later');
        await ctx.time.pass(_tick);
        expect(ctx.sent, hasLength(1));
        expect(ctx.sut.until.value, isNull);
      });
    });
  }

  for (final reason in ['stop', 'change viewer', 'sign out', 'turn off', 'time up', 'retry']) {
    test('a batch waiting for an address stays here after $reason', () {
      final route = _WaitingAddress(reason == 'retry');
      final ctx = _Context()..route = route;
      if (route.retry) ctx.server.answers['POST $_batch'] = const ServerUnreachable('away');
      return ctx.run(() async {
        expect(ctx.sent, hasLength(route.retry ? 1 : 0));
        switch (reason) {
          case 'stop':
          case 'retry':
            ctx.server.answers[_about] = _off;
            await ctx.plugin.ask();
          case 'change viewer':
            ctx.here = false;
          case 'turn off':
            ctx.sut.turnOff();
          case 'time up':
            await ctx.time.pass(const Duration(days: 1));
          case 'sign out':
            ctx.sut.close();
        }
        route.ready.complete();
        await ctx.time.pass(_tick);
        expect(ctx.sent.where((batch) => batch.containsKey('text')), hasLength(route.retry ? 1 : 0));
        if (reason == 'turn off') expect(ctx.sent.single['off'], true);
      });
    });
  }

  test('the end holds even offline, also for a retry', () {
    final ctx = _Context();
    final reply = jsonDecode(jsonEncode(_on));
    reply['features']['debug']['until'] = '2026-01-01T00:00:12Z';
    reply['features']['debug']['remainingMs'] = 12000;
    ctx.server.answers[_about] = reply;
    ctx.server.answers['POST $_batch'] = const ServerUnreachable('away');
    return ctx.run(() async {
      await ctx.time.pass(const Duration(seconds: 12));
      expect(ctx.sut.until.value, isNull);
      await ctx.time.pass(_tick);
      expect(ctx.sent, hasLength(1));
    });
  });

  test('changing people discards the retry and the next report starts with their own lines', () {
    final ctx = _Context();
    final wait = Completer<Object?>();
    ctx.server.answers['POST $_batch'] = wait;
    return ctx.run(() async {
      ctx.here = false;
      ctx.journal.add('ERROR previous');
      wait.complete(_ok);
      await ctx.time.pass(_tick);
      ctx.sut.close();
      expect(ctx.sent, hasLength(1));
      ctx.here = true;
      ctx.journal = Journal()..now = ctx.time.now;
      ctx.journal.add('new person');
      ctx.server.answers['POST $_batch'] = _ok;
      final next = ctx.make()..start();
      await ctx.time.pass(Duration.zero);
      expect(ctx.sent.last['text'], allOf(contains('new person'), isNot(contains('previous'))));
      next.close();
    });
  });

  test('turning off here survives signing out and back in offline, only the refusal goes out', () {
    final ctx = _Context();
    return ctx.run(() async {
      ctx.server.answers['POST $_batch'] = const ServerUnreachable('away');
      ctx.sut.turnOff();
      expect(ctx.sut.until.value, isNull);
      await ctx.time.pass(Duration.zero);
      ctx.sut.close();
      final accounts = AccountStore(ctx.store);
      await accounts.add(_account);
      await accounts.remove(_account);
      await accounts.add(_account);
      ctx.journal.add('ERROR after');
      ctx.server.answers['POST $_batch'] = _ok;
      final next = ctx.make()..start();
      await ctx.time.pass(_tick);
      expect(next.until.value, isNull);
      expect(ctx.sent.skip(1), hasLength(2));
      for (final batch in ctx.sent.skip(1)) {
        expect(batch, {'off': true, 'period': ctx.sent.first['period']});
      }
      next.close();
    });
  });

  test('a cached private buffer and dropped pictures do not follow someone out of private playback', () async {
    final queue = film.TestContext();
    final ctx = _Context()..player = queue.sut;
    await queue.sut.play(BaseItemDto(film.newItem('e1')));
    final session = queue.player.current;
    PictureWork pictures(int count) =>
        (decoder: null, name: null, dropped: count, screenRate: null, tries: null, layers: null);
    await ctx.run(() async {
      queue.sut.isUnnoted.value = true;
      session.pictureWork = pictures(42);
      session.arrival = const Arrival(received: 100, buffered: Duration(seconds: 17));
      await queue.sut.playback.liveStats.measureHere();
      queue.sut.isUnnoted.value = false;
      session.arrival = const Arrival(received: 200);
      const gap = Duration(seconds: 10);
      await ctx.time.pass(gap);
      expect(ctx.journal.toString(), isNot(contains('0:00:17')));
      expect(ctx.journal.toString(), isNot(contains('dropped 42')));
      queue.now = queue.now.add(gap);
      session.pictureWork = pictures(44);
      await ctx.time.pass(gap);
      expect(ctx.journal.toString(), contains('dropped 2'));
    });
    await queue.sut.close();
  });

  test('a live channel tells how fast it arrives without opening playback information', () async {
    final relay = FakeRelay()..seconds = List.filled(20, 3);
    final tv = LiveTvContext(relay: relay);
    final ctx = _Context()..player = tv.queuePlayer;
    await tv.queuePlayer.play(BaseItemDto(newChannel(1)));
    expect(tv.queuePlayer.playback.liveStats.view.session, isA<GrowingSession>());
    await ctx.run(() async {
      Future<void> sample(int bytes) async {
        const gap = Duration(seconds: 10);
        tv.now = tv.now.add(gap);
        tv.player.current.arrival = Arrival(received: bytes);
        await ctx.time.pass(gap);
      }

      await sample(100);
      await sample(5000100);
      expect(ctx.journal.toString(), contains('incoming 4000000 bit/s'));
      tv.queuePlayer.isUnnoted.value = true;
      await sample(6000100);
      tv.queuePlayer.isUnnoted.value = false;
      await sample(9000100);
      expect(ctx.journal.toString().split('\n').last, contains('incoming ? bit/s'));
      expect('Playback '.allMatches(ctx.journal.toString()), hasLength(3));
      expect(relay.weighed, isEmpty);
    });
    await tv.queuePlayer.close();
  });

  test('opening a video holds even an error, then the playing video has a line every ten seconds', () async {
    final queue = film.TestContext();
    final waiting = Completer<Object?>();
    final info = queue.server.answers['POST /Items/e1/PlaybackInfo'];
    queue.server.answers['POST /Items/e1/PlaybackInfo'] = waiting;
    final opening = queue.sut.play(BaseItemDto(film.newItem('e1')));
    final ctx = _Context()..player = queue.sut;
    await ctx.run(() async {
      ctx.journal.add('ERROR waiting');
      await ctx.time.pass(_tick);
      expect(ctx.sent, isEmpty);
      waiting.complete(info);
      await opening;
      await ctx.time.pass(const Duration(seconds: 15));
      expect(ctx.text, contains('ERROR waiting'));
      expect(ctx.text, contains('Playback DirectPlay'));
      expect(ctx.text, contains('buffer '));
      expect(ctx.text, contains('incoming '));
      expect(ctx.text, contains('dropped '));
      expect('Playback DirectPlay'.allMatches(ctx.journal.toString()), hasLength(2));
    });
    await queue.sut.close();
  });
}
