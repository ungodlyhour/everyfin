import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'counting_server.dart';
import 'fake_device.dart';
import 'fakes.dart';

const _address = 'POST ${CountingServer.address}';
const _today = '2026-12-27';
const _tomorrow = '2026-12-28';
const _minute = Duration(minutes: 1);
const _hour = Duration(hours: 1);

Map<String, Object?> _example(String name) =>
    jsonDecode(readFile('../../plugin/examples/limits/$name.json')) as Map<String, Object?>;

/// A device of somebody with 120 minutes a day of which nothing was watched yet, on 27 December at noon.
class _Context {
  _Context() {
    server.answers[_address] = counting.answer;
  }

  final device = FakeDevice(DateTime.utc(2026, 12, 27, 12), uptime: _hour);
  final store = MemoryStore();
  final logger = MemoryLogger();
  final server = FakeServer();
  late final counting = CountingServer(now: () => device.time);
  final told = <bool>[];
  bool isKnown = true;
  late AwayTime sut = open();

  AwayTime open() =>
      AwayTime(store: store, accountId: 'a', clock: device, isKnown: () => isKnown, logger: logger)
        ..onTold = ({required isOther}) => told.add(isOther);

  /// The app was ended, whether or not it could still do something.
  void restart() => sut = open();

  Future<Object?> tell() => sut.tell(server.client());

  void watch(Duration time) {
    sut.playing = true;
    device.pass(time);
    sut.playing = false;
  }

  Map<String, Object?> get saved => jsonDecode(store.values['away/a']!) as Map<String, Object?>;

  int? get left => sut.today?.left.inMinutes;
}

void main() {
  for (final seconds in [8, 20]) {
    test('of twenty seconds while waiting, the server saw $seconds and each costs once', () async {
      final ctx = _Context();
      await ctx.tell();
      ctx.sut.playing = true;
      final start = ctx.device.time;
      final answer = Completer<Object?>();
      ctx.server.answers[_address] = answer;
      final waiting = ctx.tell();
      await pumpEventQueue();
      ctx.device.pass(const Duration(seconds: 20));
      ctx.counting.watched.add((from: start, to: start.add(Duration(seconds: seconds))));
      answer.complete(ctx.counting.answer(ctx.server.requests.last));
      await waiting;
      expect(ctx.sut.today!.left.inSeconds, 7180);
      ctx.restart();
      expect((ctx.sut.today!.left.inSeconds, ctx.sut.hasUntold), (7180, true));
      ctx.server.answers[_address] = ctx.counting.answer;
      await ctx.tell();
      expect(ctx.counting.watched, hasLength(2));
      expect(ctx.counting.watched, contains((from: start, to: start.add(const Duration(seconds: 20)))));
      expect(ctx.sut.hasUntold, isFalse);
    });
  }

  test('each report says which plan is still on this device, even after a lost answer', () async {
    final ctx = _Context();
    await ctx.tell();
    final until = DateTime.utc(2027, 1, 26, 3);
    ctx.counting.isChosen = false;
    ctx.server.answers[_address] = (ApiRequest request) => throw const ServerUnreachable('cut');
    await expectLater(ctx.tell(), throwsA(isA<ServerUnreachable>()));
    ctx.server.answers[_address] = ctx.counting.answer;
    await ctx.tell();
    await ctx.tell();
    expect(ctx.server.requests.map((request) => (request.body! as Map<String, Object?>)['until']), [
      null,
      until.toIso8601String(),
      until.toIso8601String(),
      null,
    ]);
  });

  test('reading what is left between saves includes what just played', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.sut.playing = true;
    ctx.device.pass(const Duration(seconds: 8));
    expect(ctx.sut.today!.left.inSeconds, 7192);
  });

  test('a second question waits and only its answer counts', () async {
    final ctx = _Context();
    final first = Completer<Object?>();
    ctx.server.answers[_address] = Sequence([first, _example('away-elsewhere')]);
    final earlier = ctx.tell();
    await pumpEventQueue();
    final later = ctx.tell();
    await pumpEventQueue();
    final asked = ctx.server.requests.length;
    first.complete(_example('away'));
    await Future.wait([earlier, later]);
    expect((asked, ctx.sut.isAllowed), (1, false));
    expect(ctx.told, [false]);
  });

  test('ten minutes across midnight belong to the same day', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.device.pass(const Duration(hours: 11, minutes: 55));
    ctx.watch(_minute * 10);
    await ctx.tell();
    expect(ctx.counting.hasHeard(_today), 10);
    expect(ctx.counting.watched, hasLength(1));
  });

  test('a stretch across four belongs to both days', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.device.pass(const Duration(hours: 14, minutes: 59, seconds: 51));
    ctx.watch(const Duration(seconds: 10));
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today) * 60, ctx.counting.hasHeard(_tomorrow) * 60), (9, 1));
  });

  for (final damage in [
    'missing',
    'cut short',
    'no stretches',
    'empty stretches',
    'no clock',
    'too late',
    'bad uptime',
    'bad day',
    'bad stretch',
  ]) {
    test('after an end with a file that is $damage the server must be asked', () async {
      final ctx = _Context();
      await ctx.tell();
      ctx.watch(_hour * 2);
      expect(ctx.store.values, hasLength(1));
      final kept = ctx.saved;
      final clock = kept['clock']! as Map<String, Object?>;
      final plan = kept['plan']! as Map<String, Object?>;
      switch (damage) {
        case 'no stretches':
          kept.remove('watched');
        case 'empty stretches':
          kept['watched'] = <Object>[];
        case 'no clock':
          kept.remove('clock');
        case 'too late':
          clock['time'] = 9000000000000000000;
        case 'bad uptime':
          clock['uptime'] = -10;
        case 'bad day':
          (plan['days']! as List<Object?>)[1] = null;
        case 'bad stretch':
          kept['watched'] = [
            {'from': 3, 'to': 0},
          ];
      }
      ctx.store.values['away/a'] = damage == 'cut short' ? '{"clock":' : jsonEncode(kept);
      if (damage == 'missing') {
        ctx.store.values.clear();
      }
      ctx.restart();
      expect((ctx.sut.isAllowed, ctx.sut.today), (false, null));
      await ctx.tell();
      expect(ctx.sut.isAllowed, isTrue);
    });
  }

  test('even before the first playback report something is waiting to go', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.sut.playing = true;
    ctx.device.pass(_minute);
    ctx.sut.keep();
    ctx.restart();
    expect(ctx.sut.hasUntold, isTrue);
  });

  test('goes by what the example of the plugin says', () async {
    final ctx = _Context();
    ctx.server.answers[_address] = _example('away');
    await ctx.tell();

    final TimeToday(:state, :whole, :left, :next) = ctx.sut.today!;
    expect((state, whole.inMinutes, left.inMinutes, next), (TimeState.on, 120, 12, DateTime.utc(2026, 12, 28, 3)));
    expect(ctx.sut.isAllowed, isTrue);
    final report = ctx.server.requests.single.body! as Map<String, Object?>;
    expect(report.keys, _example('away-report').keys);
    expect(report['watched'], isEmpty);

    // Tomorrow is short, as something was watched on it too soon. Saturday has more.
    ctx.device.pass(const Duration(hours: 16));
    expect(ctx.left, 110);
    ctx.device.pass(const Duration(days: 5));
    expect((ctx.left, ctx.sut.today!.whole.inMinutes), (180, 180));
  });

  for (final (what, away) in [
    ('nothing', null),
    ('no days', {'now': '2026-12-27T12:00:00Z', 'until': '2027-01-26T03:00:00Z', 'days': <Object>[]}),
    ('no time', {'now': 'soon', 'until': '2027-01-26T03:00:00Z', 'days': (_example('away')['away']! as Map)['days']}),
    (
      'days of a later plugin',
      {
        'now': '2026-12-27T12:00:00Z',
        'until': '2027-01-26T03:00:00Z',
        'days': [
          {'day': 'sunday'},
        ],
      },
    ),
  ]) {
    test('lets nobody take anything along when the server says $what', () async {
      final ctx = _Context();
      ctx.server.answers[_address] = {..._example('away'), 'away': away};
      if (away == null) {
        await ctx.tell();
      } else {
        await expectLater(ctx.tell(), throwsFormatException);
      }
      expect((ctx.sut.isAllowed, ctx.sut.isPlanned, ctx.sut.today), (false, false, null));
      ctx.watch(_minute);
      expect(ctx.sut.hasUntold, isFalse);
      expect(ctx.store.values, isEmpty);
    });
  }

  test('thirty minutes are one stretch, also after an end of the app', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.sut.playing = true;
    for (var i = 0; i < 180; i++) {
      ctx.device.pass(const Duration(seconds: 10));
      ctx.sut.keep();
    }
    ctx.device.pass(const Duration(seconds: 9));
    ctx.restart();
    expect((ctx.left, ctx.sut.hasUntold), (90, true));
    await ctx.tell();
    expect(ctx.counting.watched, hasLength(1));
    expect((ctx.counting.hasHeard(_today), ctx.sut.hasUntold), (30, false));
  });

  test('a lost answer costs nothing twice after a restart', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.watch(_minute * 30);
    ctx.server.answers[_address] = (ApiRequest request) {
      ctx.counting.answer(request);
      throw const ServerUnreachable('cut');
    };
    await expectLater(ctx.tell(), throwsA(isA<ServerUnreachable>()));
    expect((ctx.sut.hasUntold, ctx.left), (true, 90));

    ctx.server.answers[_address] = ctx.counting.answer;
    ctx
      ..restart()
      ..watch(_minute * 5);
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left, ctx.sut.hasUntold), (35, 85, false));
  });

  for (final chosen in [true, false]) {
    test('what plays while the server answers stays to be told with a new plan $chosen', () async {
      final ctx = _Context();
      await ctx.tell();
      ctx.sut.playing = true;
      ctx.device.pass(_minute);
      final answer = Completer<Object?>();
      ctx.counting.isChosen = chosen;
      ctx.server.answers[_address] = answer;
      final waiting = ctx.tell();
      await pumpEventQueue();
      final said = ctx.counting.answer(ctx.server.requests.last);
      ctx.device.pass(_minute * 3);
      answer.complete(said);
      await waiting;
      expect((ctx.left, ctx.sut.hasUntold), (chosen ? 116 : null, true));
      ctx.restart();
      ctx.server.answers[_address] = ctx.counting.answer;
      await ctx.tell();
      expect((ctx.counting.hasHeard(_today), ctx.sut.hasUntold), (4, false));
    });
  }

  test('a question in flight cannot undo the end of permission', () async {
    final ctx = _Context();
    await ctx.tell();
    final answer = Completer<Object?>();
    ctx.server.answers[_address] = answer;
    final waiting = ctx.tell();
    await pumpEventQueue();
    ctx
      ..watch(_minute)
      ..sut.revoke();
    answer.complete(_example('away'));
    await waiting;
    ctx.restart();
    expect((ctx.sut.isAllowed, ctx.sut.hasUntold), (false, true));
  });

  for (final hours in [23, 24, 25]) {
    test('a ten second stretch across the end of a $hours hour day is cut there', () async {
      final ctx = _Context();
      final answer = _example('away');
      final plan = answer['away']! as Map<String, Object?>;
      final days = plan['days']! as List<Object?>;
      final first = days.first! as Map<String, Object?>;
      first['from'] = DateTime.utc(2026, 12, 28, 3 - hours).toIso8601String();
      final second = days[1]! as Map<String, Object?>;
      second
        ..['minutes'] = 30
        ..['left'] = 1800;
      ctx.server.answers[_address] = answer;
      await ctx.tell();
      ctx.device.pass(const Duration(hours: 14, minutes: 59, seconds: 51));
      ctx.watch(const Duration(seconds: 10));
      ctx.restart();
      expect(ctx.sut.today!.left.inSeconds, 1799);
      ctx.server.answers[_address] = ctx.counting.answer;
      await ctx.tell();
      expect(ctx.counting.watched.map((one) => one.to.difference(one.from).inSeconds), [9, 1]);
    });
  }

  test('a day ends when the server says, and what was watched belongs to its own', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.watch(_hour * 2);
    expect((ctx.sut.today!.state, ctx.left), (TimeState.over, 0));
    expect(ctx.sut.today!.next, DateTime.utc(2026, 12, 28, 3));

    ctx.device.pass(const Duration(hours: 13, minutes: 30));
    expect((ctx.sut.today!.state, ctx.left), (TimeState.on, 120));
    ctx.watch(_hour);

    ctx.counting.now = () => DateTime.utc(2026, 12, 28, 5);
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.counting.hasHeard(_tomorrow), ctx.left), (120, 60, 60));

    // The server needs to hear no more of what is over.
    ctx.watch(_minute);
    await ctx.tell();
    expect(ctx.counting.watched.last.to.difference(ctx.counting.watched.last.from), _minute);
  });

  test('a clock that was set forward gives nobody another day', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.watch(_hour * 2);
    ctx.device.time = ctx.device.time.add(const Duration(days: 1));
    expect(ctx.left, 0);

    ctx.restart();
    expect(ctx.left, 0);
  });

  test('it is over when the server has not been heard for too long, and good again after that', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.device.pass(const Duration(days: 29));
    expect(ctx.sut.isAllowed, isTrue);
    ctx.device.pass(const Duration(days: 1));
    expect((ctx.sut.isAllowed, ctx.sut.today, ctx.sut.isPlanned), (false, null, true));

    await ctx.tell();
    expect((ctx.sut.isAllowed, ctx.left), (true, 120));
    expect(ctx.told, [true, true]);
  });

  test('another device takes its place, and what was watched here still counts', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..watch(_minute * 30)
      ..counting.isChosen = false;
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.sut.isAllowed, ctx.sut.today), (30, false, null));
    expect(ctx.store.values, isEmpty);

    // It is chosen once more the same day, and counts on beside that.
    ctx.counting.isChosen = true;
    await ctx.tell();
    ctx.watch(_minute * 15);
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left), (45, 75));
  });

  test('nothing is written down for somebody who has left this device', () async {
    final ctx = _Context()..isKnown = false;
    await ctx.tell();
    ctx.watch(_minute);

    expect(ctx.store.values, isEmpty);
  });
}
