import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fakes.dart';

const _address = '/everyfin/api/limits/1/people';
const _kim = '7a1d3c526f0e4b7b9d5e0c1f2a3b4c5d';
const _tom = '0f9e8d7c6b5a49382716051423324150';

Map<String, Object?> _example() =>
    jsonDecode(readFile('../../plugin/examples/limits/people.json')) as Map<String, Object?>;

/// Takes what an app sets, and refuses what somebody has not seen.
class _Context {
  _Context() {
    server.answers
      ..['GET $_address'] = (() => {'people': _people})
      ..['PUT $_address/$_kim'] = _set
      ..['PUT $_address/$_kim/device'] = _setDevice
      ..['POST $_address/$_kim/today'] = _give;
  }

  final server = FakeServer();
  late final List<Object?> _people = _example()['people']! as List<Object?>;
  bool knowsPlace = true;
  late final sut = Children(client: server.client(), now: () => DateTime(2026, 12, 27), knowsPlace: () => knowsPlace);

  Map<String, Object?> get kim => _people.first! as Map<String, Object?>;

  Object _set(ApiRequest request) {
    final wish = request.body! as Map<String, Object?>;
    if (wish['rev'] != kim['rev']) {
      return const ApiResponse(409);
    }

    kim
      ..['minutes'] = wish['minutes']
      ..['days'] = wish['days']
      ..['rev'] = jsonEncode([wish['minutes'], wish['days']]);
    return {...kim};
  }

  Object _setDevice(ApiRequest request) {
    final wish = request.body! as Map<String, Object?>;
    if (wish['rev'] != kim['rev']) {
      return const ApiResponse(409);
    }

    kim
      ..['device'] = wish['device'] == null ? null : {'id': wish['device'], 'name': "Kim's tablet"}
      ..['rev'] = '${wish['device']}';
    return {...kim};
  }

  Object _give(ApiRequest request) {
    final today = kim['today']! as Map<String, Object?>;
    kim['today'] = {...today, 'extra': (today['extra']! as int) + ((request.body! as Map)['more'] as int) * 60};
    return {...kim};
  }

  List<Object?> get sent => [
    for (final request in server.requests.where((request) => request.method != 'GET')) request.body,
  ];

  ChildTime get shown => sut.find(_kim)!;

  /// Changes what shows now.
  Future<void> set(DayLimit limit) => sut.set(shown, limit);

  /// Somebody else does it, on another device.
  void setElsewhere(int minutes) => kim
    ..['minutes'] = minutes
    ..['rev'] = '$minutes';
}

void main() {
  test('says what the example of the plugin says', () async {
    final ctx = _Context();
    expect(ctx.sut.all.value, isNull);
    await ctx.sut.load();

    final ChildTime(:name, :limit, :today, :used, :extra) = ctx.shown;
    expect((name, limit.every), ('Kim', 120));
    expect(limit.days, {6: 180, 7: 180});
    expect((today?.whole.inMinutes, today?.left.inMinutes), (195, 123));
    expect((used.inMinutes, extra.inMinutes), (72, 15));
    final tom = ctx.sut.find(_tom)!;
    expect((tom.name, tom.limit.every, tom.today, tom.used), ('Tom', null, null, Duration.zero));
    expect(tom.limit.days, isEmpty);
    expect((ctx.shown.device?.id, ctx.shown.device?.name), ('tablet-1', "Kim's tablet"));
    expect(ctx.shown.devices!.single.seen, DateTime.utc(2026, 12, 27, 12));
    expect((tom.device, tom.devices?.length), (null, 0));
  });

  test('a plugin from before there was a choice of devices has none to offer', () async {
    final ctx = _Context();
    ctx.kim
      ..remove('device')
      ..remove('devices');
    await ctx.sut.load();

    expect((ctx.shown.device, ctx.shown.devices), (null, null));
  });

  group('the device on which they take films along', () {
    test('the last end of an earlier plan stays in sight until that device checks in', () async {
      final ctx = _Context()..kim['previousUntil'] = '2027-01-26T03:00:00Z';
      await ctx.sut.load();
      expect(ctx.shown.previousUntil, DateTime.utc(2027, 1, 26, 3));
      ctx.kim['previousUntil'] = null;
      await ctx.sut.load();
      expect(ctx.shown.previousUntil, isNull);
    });

    test('is chosen and taken back', () async {
      final ctx = _Context();
      await ctx.sut.load();
      await ctx.sut.setDevice(ctx.shown, null);
      expect(ctx.shown.device, isNull);
      await ctx.sut.setDevice(ctx.shown, ctx.shown.devices!.single);

      expect(ctx.shown.device?.id, 'tablet-1');
      expect(ctx.sent, [
        {'device': null, 'rev': '120.sun180.sat180@tablet-1'},
        {'device': 'tablet-1', 'rev': 'null'},
      ]);
    });

    test('stays when somebody else has changed something meanwhile', () async {
      final ctx = _Context();
      await ctx.sut.load();
      final seen = ctx.shown;
      ctx.setElsewhere(30);

      await expectLater(ctx.sut.setDevice(seen, null), throwsA(isA<ChangedMeanwhile>()));
      expect((ctx.shown.device?.id, ctx.shown.limit.every), ('tablet-1', 30));
    });
  });

  test('something else at that address is nobody', () async {
    final ctx = _Context();
    ctx.server.answers['GET $_address'] = {'state': 'gone'};

    await expectLater(ctx.sut.load(), throwsFormatException);
  });

  group('a limit', () {
    test('has its days changed one by one', () {
      final limit = const DayLimit(every: 60).withDay(7, 0).withDay(3, 90).withEvery(120);
      expect(limit.every, 120);
      expect(limit.days, {7: 0, 3: 90});
      expect(limit.withDay(7, null).days, {3: 90});
    });

    test('shows at once, and is sent with what the server needs to know', () async {
      final ctx = _Context();
      await ctx.sut.load();

      final done = ctx.set(ctx.shown.limit.withDay(1, 0));
      expect(ctx.shown.limit.days, {1: 0, 6: 180, 7: 180});
      await done;

      final sent = ctx.sent.single! as Map<String, Object?>;
      expect(sent, {
        'minutes': 120,
        'days': {'mon': 0, 'sat': 180, 'sun': 180},
        'rev': '120.sun180.sat180@tablet-1',
        'offsets': hasLength(12),
      });
      expect((sent['offsets']! as List).first, DateTime.utc(2026, 1, 1, 12).toLocal().timeZoneOffset.inMinutes);
    });

    test('says nothing of the place when this device does not know it', () async {
      final ctx = _Context()..knowsPlace = false;
      await ctx.sut.load();
      await ctx.set(const DayLimit());

      expect((ctx.sent.single! as Map).containsKey('offsets'), isFalse);
    });

    test('that is changed again and again goes out one after another, without those in between', () async {
      final ctx = _Context();
      await ctx.sut.load();
      final seen = <int?>[];
      ctx.sut.all.listen((_) => seen.add(ctx.shown.limit.every));

      await [
        for (final minutes in [30, 45, 60]) ctx.set(DayLimit(every: minutes)),
      ].wait;

      expect([for (final wish in ctx.sent) (wish! as Map)['minutes']], [60]);
      expect(seen.toSet(), {30, 45, 60});
      expect((seen.last, ctx.kim['minutes']), (60, 60));
    });

    test('that somebody else has changed meanwhile stays, and shows', () async {
      final ctx = _Context();
      await ctx.sut.load();
      ctx.setElsewhere(15);

      final first = ctx.set(const DayLimit(every: 60));
      final second = ctx.set(const DayLimit(every: 90));
      await expectLater(second, throwsA(isA<ChangedMeanwhile>()));
      await first;
      expect((ctx.shown.limit.every, ctx.kim['minutes']), (15, 15));

      await ctx.set(const DayLimit(every: 60));
      expect(ctx.kim['minutes'], 60);
    });

    for (final (how, learn) in [
      ('a list', (_Context ctx) => ctx.sut.load()),
      ('a gift', (_Context ctx) => ctx.sut.give(_kim, 15)),
    ]) {
      test('that somebody else has changed since it was opened stays as well, when $how has brought it', () async {
        final ctx = _Context();
        await ctx.sut.load();
        final opened = ctx.shown;
        ctx.setElsewhere(15);
        await learn(ctx);

        await expectLater(ctx.sut.set(opened, opened.limit.withDay(1, 0)), throwsA(isA<ChangedMeanwhile>()));
        expect((ctx.kim['minutes'], ctx.shown.limit.every, ctx.shown.limit.days[1]), (15, 15, null));

        await ctx.set(ctx.shown.limit.withDay(1, 0));
        expect((ctx.kim['minutes'], ctx.shown.limit.days[1]), (15, 0));
      });
    }

    test('that somebody else has changed while it waits for a gift stays, too', () async {
      final ctx = _Context();
      await ctx.sut.load();
      final gift = Completer<Object?>();
      ctx.server.answers['POST $_address/$_kim/today'] = gift;
      final giving = ctx.sut.give(_kim, 15);
      final setting = ctx.set(const DayLimit(every: 60));
      ctx.setElsewhere(15);
      gift.complete({...ctx.kim});
      await giving;

      await expectLater(setting, throwsA(isA<ChangedMeanwhile>()));
      expect((ctx.kim['minutes'], ctx.shown.limit.every), (15, 15));
    });

    test('takes what was changed here before along, on the way or not', () async {
      final ctx = _Context();
      await ctx.sut.load();
      final opened = ctx.shown;
      final first = Completer<Object?>();
      final set = ctx.server.answers['PUT $_address/$_kim'];
      ctx.server.answers['PUT $_address/$_kim'] = first;
      final changing = ctx.set(opened.limit.withDay(1, 0));
      await pumpEventQueue();
      final next = ctx.set(ctx.shown.limit.withDay(2, 30));
      ctx.server.answers['PUT $_address/$_kim'] = set;
      ctx.kim.addAll({
        'days': {'mon': 0, 'sat': 180, 'sun': 180},
        'rev': 'first',
      });
      first.complete({...ctx.kim});
      await changing;
      await next;

      expect(ctx.kim['days'], {'mon': 0, 'tue': 30, 'sat': 180, 'sun': 180});
    });

    test('that was set here is not taken for that of somebody else when a list has it first', () async {
      final ctx = _Context();
      await ctx.sut.load();
      final set = ctx.server.answers['PUT $_address/$_kim']! as Object Function(ApiRequest);
      final answer = Completer<Object?>();
      ctx.server.answers['PUT $_address/$_kim'] = (ApiRequest request) {
        ctx.server.answers['PUT $_address/$_kim'] = set;
        set(request);
        return answer.future;
      };
      final first = ctx.set(ctx.shown.limit.withDay(1, 0));
      await pumpEventQueue();
      final second = ctx.set(ctx.shown.limit.withDay(2, 30));
      await ctx.sut.load();
      answer.complete({...ctx.kim});
      await first;
      await second;

      expect(ctx.kim['days'], {'mon': 0, 'tue': 30, 'sat': 180, 'sun': 180});
    });

    test('goes back when the server does not take it', () async {
      for (final answer in [const ServerUnreachable('away'), 424]) {
        final ctx = _Context();
        await ctx.sut.load();
        ctx.server.answers['PUT $_address/$_kim'] = answer;

        await expectLater(ctx.set(const DayLimit()), throwsA(isA<ApiException>()));
        expect(ctx.shown.limit.every, 120);
      }
    });
  });

  group('more time', () {
    test('is given for today, each under a name of its own', () async {
      final ctx = _Context();
      await ctx.sut.load();
      await ctx.sut.give(_kim, 15);
      await ctx.sut.give(_kim, 15);
      await ctx.sut.give(_kim, -15);

      expect(ctx.shown.extra, const Duration(minutes: 30));
      expect([for (final gift in ctx.sent) (gift! as Map)['more']], [15, 15, -15]);
      final orders = {for (final gift in ctx.sent) (gift! as Map)['order']};
      expect(orders, hasLength(3));
      expect(orders, everyElement(matches(r'^[A-Za-z0-9-]{1,64}$')));
    });

    test('stays when an older question is answered after it', () async {
      final ctx = _Context();
      await ctx.sut.load();
      final slow = Completer<Object?>();
      final before = {'people': (_example()['people'])};
      ctx.server.answers['GET $_address'] = slow;
      final loading = ctx.sut.load();
      await ctx.sut.give(_kim, 15);
      slow.complete(before);
      await loading;

      expect(ctx.shown.extra, const Duration(minutes: 30));
    });

    test('is not there when the server does not answer', () async {
      final ctx = _Context();
      await ctx.sut.load();
      ctx.server.answers['POST $_address/$_kim/today'] = const ServerUnreachable('away');

      await expectLater(ctx.sut.give(_kim, 15), throwsA(isA<ServerUnreachable>()));
      expect(ctx.shown.extra, const Duration(minutes: 15));
    });
  });
}
