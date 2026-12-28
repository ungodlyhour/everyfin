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

  /// Plays a film from here for [time], with a word to the server every ten seconds.
  void watch(Duration time, {bool isHeard = false, bool isFromHere = true}) {
    for (var at = Duration.zero; at < time; at += const Duration(seconds: 10)) {
      device.pass(const Duration(seconds: 10));
      sut
        ..pass(const Duration(seconds: 10), isFromHere: isFromHere)
        ..note(isHeard: isHeard, isPlaying: true);
    }
  }

  void begin({bool isHeard = false}) => sut.note(isHeard: isHeard, isPlaying: true);
  void stop({bool isHeard = false}) => sut.note(isHeard: isHeard, isPlaying: false);

  int? get left => sut.today?.left.inMinutes;
}

void main() {
  test('goes by what the example of the plugin says', () async {
    final ctx = _Context();
    ctx.server.answers[_address] = _example('away');
    await ctx.tell();

    final TimeToday(:state, :whole, :left, :next) = ctx.sut.today!;
    expect((state, whole.inMinutes, left.inMinutes, next), (TimeState.on, 120, 12, DateTime.utc(2026, 12, 28, 3)));
    expect(ctx.sut.isAllowed, isTrue);
    final report = ctx.server.requests.single.body! as Map<String, Object?>;
    expect(report.keys, _example('away-report').keys);
    expect(report['days'], isEmpty);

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
      await ctx.tell();

      expect((ctx.sut.isAllowed, ctx.sut.isPlanned, ctx.sut.today), (false, false, null));
      ctx.watch(_minute);
      expect(ctx.sut.hasUntold, isFalse);
      expect(ctx.store.values, isEmpty);
    });
  }

  test('counts what the server does not hear, and tells it once', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_minute * 30)
      ..stop();
    expect((ctx.left, ctx.sut.hasUntold), (90, true));

    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left, ctx.sut.hasUntold), (30, 90, false));
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left), (30, 90));

    ctx
      ..begin()
      ..watch(_minute * 10);
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left), (40, 80));
    expect(ctx.told, [true, false, false, false]);
  });

  test('tells it once also when the answer got lost', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_minute * 30);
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

  test('goes on after an end of the app, and loses no more than a few seconds', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_minute * 30)
      ..restart()
      ..begin()
      ..watch(_minute * 30);
    // Nobody says how it ends.
    ctx.sut.pass(const Duration(seconds: 9), isFromHere: true);
    ctx.restart();

    expect(ctx.left, 60);
    await ctx.tell();
    expect(ctx.counting.hasHeard(_today), 60);
  });

  test('leaves to the server what that hears', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin(isHeard: true)
      ..watch(_minute * 30, isHeard: true)
      ..stop(isHeard: true);
    expect((ctx.left, ctx.sut.hasUntold, ctx.sut.isHeard), (90, false, true));

    // What comes from the server it counts by itself, too.
    ctx.watch(_minute * 10, isFromHere: false);
    expect((ctx.left, ctx.sut.hasUntold), (80, false));

    ctx.counting.elsewhere[_today] = 2400;
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left), (0, 80));
  });

  test('what came from the server is still off after an end of the app', () async {
    final ctx = _Context();
    await ctx.tell();
    // Nothing is noted of a title that is not here, so that nobody has a word for this but the clock.
    ctx.sut
      ..pass(const Duration(seconds: 10), isFromHere: false)
      ..pass(_minute * 30, isFromHere: false);
    ctx.restart();

    expect((ctx.left, ctx.sut.hasUntold), (89, false));
  });

  test('a player that is silent for a short while is still counted by the server', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin(isHeard: true)
      ..watch(_minute * 4)
      ..watch(const Duration(seconds: 10), isHeard: true);
    await ctx.tell();
    expect(ctx.counting.hasHeard(_today), 0);

    // And after a longer one it is not.
    ctx
      ..watch(_minute * 6)
      ..watch(const Duration(seconds: 10), isHeard: true);
    await ctx.tell();
    expect(ctx.counting.hasHeard(_today), closeTo(6.17, 0.01));
  });

  test('a player that has told of its end or of a pause is counted here at once', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin(isHeard: true)
      ..stop(isHeard: true)
      ..begin()
      ..watch(_minute * 2);

    await ctx.tell();
    expect(ctx.counting.hasHeard(_today), 2);
  });

  test('what was on when the app was ended is told once the server has given up on it', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin(isHeard: true)
      ..watch(_minute * 3)
      ..restart();
    await ctx.tell();
    expect(ctx.counting.hasHeard(_today), 0);

    ctx.device.pass(_minute * 3);
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left), (3, 117));
  });

  test('a day ends when the server says, and what was watched belongs to its own', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_hour * 2);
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
    expect((ctx.server.requests.last.body! as Map)['days'], {_tomorrow: 3660.0});
  });

  test('a clock that was set forward gives nobody another day', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_hour * 2);
    ctx.device.time = ctx.device.time.add(const Duration(days: 1));
    expect(ctx.left, 0);

    ctx.restart();
    expect(ctx.left, 0);
  });

  // Nothing says then how long the device was off.
  test('a day that was had too soon is gone when it comes', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_hour * 2);
    final evening = ctx.device.time;
    ctx.device.restart(off: const Duration(days: 1));
    ctx
      ..restart()
      ..watch(_hour * 2);
    expect(ctx.left, 0);

    ctx.counting.now = () => evening;
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.counting.hasHeard(_tomorrow), ctx.left), (120, 120, 0));
    expect(ctx.sut.today!.next, DateTime.utc(2026, 12, 29, 3));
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
      ..begin()
      ..watch(_minute * 30)
      ..counting.isChosen = false;
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.sut.isAllowed, ctx.sut.today), (30, false, null));
    expect(ctx.store.values, isEmpty);

    // It is chosen once more the same day, and counts on beside that.
    ctx.counting.isChosen = true;
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_minute * 15);
    await ctx.tell();
    expect((ctx.counting.hasHeard(_today), ctx.left), (45, 75));
  });

  test('nothing is written down for somebody who has left this device', () async {
    final ctx = _Context()..isKnown = false;
    await ctx.tell();
    ctx
      ..begin()
      ..watch(_minute);

    expect(ctx.store.values, isEmpty);
  });

  test('what cannot be read any more has the server asked again', () async {
    final ctx = _Context();
    await ctx.tell();
    ctx.store.values['a/away_plan'] = '{"now": "2026';
    ctx.restart();
    expect(ctx.sut.isAllowed, isFalse);
    expect(ctx.logger.errors, isNotEmpty);

    await ctx.tell();
    expect((ctx.sut.isAllowed, ctx.left), (true, 120));
  });
}
