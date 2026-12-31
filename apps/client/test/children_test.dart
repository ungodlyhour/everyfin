import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:client/components/toasts.dart';
import 'package:client/format.dart';
import 'package:client/screens/limits/children_page.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'limited.dart';
import 'settings_in_hand.dart';

const _phone = Size(390, 844);
const _people = '/everyfin/api/limits/1/people';
const _kim = '7a1d3c526f0e4b7b9d5e0c1f2a3b4c5d';

/// A server on which Zed sets the time of others. Kim is the first of the plugin's example, and Tom the second.
class _Family {
  _Family(WidgetTester tester, {bool isAdministrator = true, bool isOn = true})
    : ctx = TestContext(tester, {
        'GET /Users/Me': {
          'Id': 'u1',
          'Name': 'Zed',
          'Policy': {'IsAdministrator': isAdministrator},
        },
      }) {
    ctx.server.answers
      ..['GET /everyfin/api/about'] = {
        'plugin': '0.5.0',
        'features': {
          'limits': {
            'v': [1],
            'on': isOn,
            'minutes': null,
            'people': isAdministrator ? (isOn ? 1 : 0) : null,
          },
        },
      }
      ..['GET $_people'] = ((ApiRequest _) => {'people': people})
      ..['PUT $_people/$_kim'] = _set
      ..['PUT $_people/$_kim/device'] = _setDevice
      ..['POST $_people/$_kim/today'] = _give;
  }

  final TestContext ctx;
  final people =
      (jsonDecode(File('../../plugin/examples/limits/people.json').readAsStringSync()) as Map)['people'] as List;

  Map<String, Object?> get kim => people.first as Map<String, Object?>;

  Map<String, Object?> get _today => kim['today']! as Map<String, Object?>;

  Object _set(ApiRequest request) {
    final wish = request.body! as Map<String, Object?>;
    kim
      ..['minutes'] = wish['minutes']
      ..['days'] = wish['days'];
    return {...kim};
  }

  Object _setDevice(ApiRequest request) {
    final id = (request.body! as Map)['device'];
    if (kim['device'] != null) {
      kim['previousUntil'] = '2027-01-26T03:00:00Z';
    }
    kim['device'] = devices.where((device) => device['id'] == id).firstOrNull;
    return {...kim};
  }

  List<Map<String, Object?>> get devices => (kim['devices']! as List).cast();

  Object _give(ApiRequest request) {
    final seconds = ((request.body! as Map)['more'] as int) * 60;
    kim['today'] = {
      ..._today,
      'left': (_today['left']! as int) + seconds,
      'extra': (_today['extra']! as int) + seconds,
    };
    return {...kim};
  }

  Object? get lastSent => ctx.server.requests.lastWhere((request) => request.method != 'GET').body;

  /// With the keys of a remote.
  Future<void> openOnTv() async {
    await ctx.start();
    await ctx.openPlace('Switch person');
    await ctx.choose('Screen time for children');
  }

  Future<void> openOnPhone() async {
    await ctx.start(phone: _phone, edges: phoneEdges);
    await ctx.fingers.tap(ctx.tester.getCenter(find.text('Zed').last));
    await ctx.settleMessages();
    await ctx.settle();
    await ctx.tapRow('Screen time for children');
  }
}

/// Where administrators set how long others may watch.
void main() {
  group('Across the room', () {
    testWidgets('everybody whose time can be set is there, and how much they have watched', (tester) async {
      final family = _Family(tester);
      await family.openOnTv();

      expect(family.ctx.rows, ['Kim', 'Tom']);
      expect(family.ctx.detailOf('Kim'), '1h 12m watched today  ·  2h 3m left');
      expect(family.ctx.detailOf('Tom'), 'No limit');
      await family.ctx.shoot('children-tv');
      await family.ctx.finish();
    });

    testWidgets('one press gives more for today, and another takes it back', (tester) async {
      final family = _Family(tester);
      await family.openOnTv();
      await family.ctx.press([select]);
      expect(family.ctx.isHighlighted('15 more minutes'), isTrue);
      await family.ctx.shoot('child-tv');

      await family.ctx.press([select]);
      expect(family.ctx.detailOf('15 minutes less'), '30 min given for today');
      expect(find.textContaining('2h 18m left'), findsWidgets);

      await family.ctx.press([down, select]);
      expect(family.ctx.detailOf('15 minutes less'), '15 min given for today');
      expect((family.lastSent! as Map)['more'], -15);
      await family.ctx.finish();
    });

    testWidgets('a day has a time of its own, or is like every day', (tester) async {
      final family = _Family(tester);
      await family.openOnTv();
      await family.ctx.press([select]);
      expect(family.ctx.chosenOf('Every day'), '2h');
      expect(family.ctx.chosenOf('Monday'), 'As every day');

      await family.ctx.choose('Monday');
      expect(family.ctx.isHighlighted('As every day'), isTrue);
      await family.ctx.shoot('choice-tv');
      await family.ctx.choose('45 min');
      expect(family.ctx.chosenOf('Monday'), '45 min');
      expect((family.lastSent! as Map)['days'], {'mon': 45, 'sat': 180, 'sun': 180});

      await family.ctx.choose('Saturday');
      expect(family.ctx.isHighlighted('3h'), isTrue);
      await family.ctx.choose('As every day');
      expect((family.lastSent! as Map)['days'], {'mon': 45, 'sun': 180});

      await family.ctx.choose('Sunday');
      await family.ctx.choose('No time');
      expect(family.ctx.chosenOf('Sunday'), 'No time');
      await family.ctx.finish();
    });

    testWidgets('a time that no app has as a choice is there, and shown as chosen', (tester) async {
      final family = _Family(tester)..kim['minutes'] = 100;
      await family.openOnTv();
      await family.ctx.press([select]);

      await family.ctx.choose('Every day');
      expect(family.ctx.isHighlighted('1h 40m'), isTrue);
      await family.ctx.finish();
    });

    testWidgets('going back from the choices changes nothing, and neither does the same again', (tester) async {
      final family = _Family(tester);
      await family.openOnTv();
      await family.ctx.press([select]);

      await family.ctx.choose('Every day');
      await family.ctx.press([select]);
      await family.ctx.choose('Every day');
      await family.ctx.back();

      expect(family.ctx.server.changes, isEmpty);
      await family.ctx.finish();
    });

    testWidgets('it goes on by itself while they watch', (tester) async {
      final family = _Family(tester);
      await family.openOnTv();
      await family.ctx.press([select]);

      family._today['left'] = 60 * 60;
      await family.ctx.settle(const Duration(seconds: 61));
      expect(find.textContaining('1h 0m left'), findsOneWidget);

      family.ctx.server.answers['GET $_people'] = 503;
      await family.ctx.settle(const Duration(seconds: 61));
      expect(find.textContaining('1h 0m left'), findsOneWidget);
      await family.ctx.finish();
    });
  });

  group('In a hand', () {
    testWidgets('it is reached from their own face, and one tap gives more', (tester) async {
      final family = _Family(tester);
      await family.openOnPhone();
      expect(find.byType(ChildrenPage), findsOneWidget);
      await family.ctx.shoot('children-phone');

      await family.ctx.tapRow('Kim');
      await family.ctx.shoot('child-phone');
      await family.ctx.tapRow('15 more minutes');
      expect(family.ctx.detailOf('15 minutes less'), '30 min given for today');

      await family.ctx.tapRow('Every day');
      await family.ctx.shoot('choice-phone');
      await family.ctx.tapRow('1h 30m');
      expect(family.ctx.chosenOf('Every day'), '1h 30m');
      await family.ctx.finish();
    });

    testWidgets('somebody without a limit only has the days', (tester) async {
      final family = _Family(tester);
      await family.openOnPhone();
      await family.ctx.tapRow('Tom');

      expect(family.ctx.rows.first, 'Every day');
      expect(family.ctx.chosenOf('Every day'), 'No limit');
      await family.ctx.finish();
    });
  });

  group('Films to take along', () {
    testWidgets('one device is named for them, and what that means is said before', (tester) async {
      final family = _Family(tester);
      family.devices.add({'id': 'phone-1', 'name': "Kim's phone", 'seen': '2014-12-24T12:00:00Z'});
      await family.openOnTv();
      await family.ctx.press([select]);

      await family.ctx.choose('Downloads');
      expect(family.ctx.isHighlighted("Kim's tablet"), isTrue);
      expect(find.textContaining('both on this device and at home'), findsOneWidget);
      expect(find.text('Last used 24 December 2014'), findsOneWidget);
      await family.ctx.shoot('device-tv');

      await family.ctx.choose("Kim's phone");
      expect(family.lastSent, {'device': 'phone-1', 'rev': '120.sun180.sat180@tablet-1'});
      expect(family.ctx.detailOf('Downloads'), "Only on Kim's phone");
      final until = formatDateTime(DateTime.utc(2027, 1, 26, 3).toLocal());
      final warning = find.text('A previous device may still play films without your server until $until.');
      expect(warning, findsOneWidget);
      family.kim['previousUntil'] = null;
      await family.ctx.settle(const Duration(seconds: 61));
      expect(warning, findsNothing);

      await family.ctx.choose('Downloads');
      await family.ctx.choose('On no device');
      expect((family.lastSent! as Map)['device'], isNull);
      expect(family.ctx.detailOf('Downloads'), 'On no device');
      await family.ctx.finish();
    });

    testWidgets('it is chosen in a hand, and the same again changes nothing', (tester) async {
      final family = _Family(tester)..kim['device'] = null;
      await family.openOnPhone();
      await family.ctx.tapRow('Kim');
      await family.ctx.fingers.pull(const Offset(195, 700), const Offset(195, 100));
      expect(family.ctx.detailOf('Downloads'), 'On no device');
      await family.ctx.shoot('child-phone-end');
      await family.ctx.tapRow('Downloads');
      await family.ctx.shoot('device-phone');
      await family.ctx.tapRow('On no device');
      expect(family.ctx.server.changes, isEmpty);

      await family.ctx.tapRow('Downloads');
      await family.ctx.tapRow("Kim's tablet");
      expect(family.ctx.detailOf('Downloads'), "Only on Kim's tablet");
      await family.ctx.finish();
    });

    testWidgets('a device where they have signed out stays named until somebody takes it back', (tester) async {
      final family = _Family(tester);
      family.devices.clear();
      await family.openOnTv();
      await family.ctx.press([select]);
      await family.ctx.choose('Downloads');

      expect(find.text('Kim is no longer signed in there'), findsOneWidget);
      expect(family.ctx.isHighlighted("Kim's tablet"), isTrue);
      await family.ctx.finish();
    });

    testWidgets('before they have used the app anywhere it says what to do', (tester) async {
      final family = _Family(tester)..kim['device'] = null;
      family.devices.clear();
      await family.openOnTv();
      await family.ctx.press([select]);
      await family.ctx.choose('Downloads');

      expect(find.textContaining('Open Everyfin on a phone or tablet once, signed in as Kim'), findsOneWidget);
      await family.ctx.finish();
    });

    testWidgets('nobody without a limit has the choice, nor a server from before there was one', (tester) async {
      final family = _Family(tester);
      await family.openOnTv();
      await family.ctx.choose('Tom');
      expect(family.ctx.rows, isNot(contains('Downloads')));
      await family.ctx.back();

      family.kim
        ..remove('device')
        ..remove('devices');
      await family.ctx.settle(const Duration(seconds: 61));
      await family.ctx.choose('Kim');
      expect(family.ctx.rows, isNot(contains('Downloads')));
      expect(find.textContaining('Whoever has a limit cannot download films and episodes.'), findsOneWidget);
      await family.ctx.finish();
    });
  });

  testWidgets('what somebody else has changed meanwhile shows, and why nothing was set', (tester) async {
    final family = _Family(tester);
    await family.openOnTv();
    await family.ctx.press([select]);

    family.ctx.server.answers['PUT $_people/$_kim'] = (ApiRequest _) {
      family.kim['minutes'] = 60;
      return const ApiResponse(409);
    };
    await family.ctx.choose('Every day');
    await family.ctx.choose('45 min');

    expect(family.ctx.chosenOf('Every day'), '1h');
    expect(find.text('Somebody else has changed this just now. Look at it again.'), findsOneWidget);
    await family.ctx.finish();
  });

  testWidgets('it stays as well when that is heard of while the choices are open', (tester) async {
    final family = _Family(tester);
    await family.openOnTv();
    await family.ctx.press([select]);
    final gift = Completer<Object?>();
    family.ctx.server.answers['POST $_people/$_kim/today'] = gift;
    await family.ctx.press([select]);

    await family.ctx.choose('Every day');
    family.kim
      ..['minutes'] = 60
      ..['rev'] = '60';
    gift.complete({...family.kim});
    await family.ctx.settle();
    await family.ctx.choose('45 min');

    expect(family.ctx.server.requests.where((request) => request.method == 'PUT'), isEmpty);
    expect(family.ctx.chosenOf('Every day'), '1h');
    expect(find.text('Somebody else has changed this just now. Look at it again.'), findsOneWidget);
    await family.ctx.finish();
  });

  testWidgets('what the server does not take goes back, with a word', (tester) async {
    final family = _Family(tester);
    await family.openOnTv();
    await family.ctx.press([select]);

    family.ctx.server.answers['PUT $_people/$_kim'] = 500;
    await family.ctx.choose('Every day');
    await family.ctx.choose('45 min');

    expect(family.ctx.chosenOf('Every day'), '2h');
    expect(find.byType(Notice), findsOneWidget);
    await family.ctx.finish();
  });

  testWidgets('a server on which everybody is an administrator says so', (tester) async {
    final family = _Family(tester)..people.clear();
    await family.openOnTv();

    expect(find.text('Everybody on this server is an administrator. They have no limit.'), findsOneWidget);
    await family.ctx.finish();
  });

  testWidgets('it is reached from the page of the server as well, which counts them', (tester) async {
    final family = _Family(tester);
    await family.ctx.start();
    await family.ctx.openSettings('Server');
    expect(family.ctx.chosenOf('Screen time for children'), 'On for 1 person');

    await family.ctx.choose('Screen time for children');
    expect(find.byType(ChildrenPage), findsOneWidget);
    await family.ctx.finish();
  });

  testWidgets('and it is where the first limit is set, while it is still off', (tester) async {
    final family = _Family(tester, isOn: false);
    await family.ctx.start();
    await family.ctx.openSettings('Server');
    expect(family.ctx.chosenOf('Screen time for children'), 'Off');

    await family.ctx.choose('Screen time for children');
    await family.ctx.choose('Kim');
    await family.ctx.choose('Every day');
    family.ctx.server.answers['GET /everyfin/api/about'] = {
      'plugin': '0.5.0',
      'features': {
        'limits': {
          'v': [1],
          'on': true,
          'minutes': null,
          'people': 2,
        },
      },
    };
    await family.ctx.choose('1h');
    await family.ctx.back();
    await family.ctx.back();
    expect(family.ctx.chosenOf('Screen time for children'), 'On for 2 people');
    await family.ctx.finish();
  });

  testWidgets('nobody else finds a way there, nor anybody while it is off', (tester) async {
    for (final (isAdministrator, isOn) in [(false, true), (true, false)]) {
      final family = _Family(tester, isAdministrator: isAdministrator, isOn: isOn);
      await family.ctx.start();
      await family.ctx.openPlace('Switch person');

      expect(find.text('Screen time for children'), findsNothing);
      expect(family.ctx.server.to(_people), isEmpty);
      await family.ctx.finish();
    }
  });

  group('A parent beside the child', () {
    /// Zed's time is over. Amy, Dad and Mum have signed in on this device as well, and Amy is no administrator.
    Future<Limited> end(WidgetTester tester, {List<(String, String, String?)> others = const [], Size? phone}) async {
      final kim = Limited(tester);
      final accounts = kim.ctx.services.accounts;
      for (final (id, name, pin) in others) {
        await accounts.signIn(
          Account(serverId: 's1', serverName: 'Home', userId: id, userName: name, token: 'token-$id'),
          address: Uri.parse('http://server'),
        );
        await accounts.update(accounts.active.value!, (known) => known.copyWith(pin: () => pin));
      }
      kim.ctx.server.answers['GET /Users/Me'] = (ApiRequest request) {
        final isParent = ['token-dad', 'token-mum'].any(request.headers['Authorization']!.contains);
        return {
          'Id': 'u1',
          'Name': 'Zed',
          'Policy': {'IsAdministrator': isParent},
        };
      };
      await kim.ctx.start(phone: phone);
      await kim.ctx.play(newFilm(1), from: const Duration(minutes: 20));
      await kim.end();
      return kim;
    }

    Object give(Limited kim, ApiRequest request) {
      kim.stand(left: const Duration(minutes: 15));
      return {
        'id': 'u1',
        'name': 'Zed',
        'minutes': 120,
        'days': <String, Object?>{},
        'rev': '120',
        'today': {'state': 'on', 'minutes': 135, 'left': 900, 'next': null, 'used': 7200, 'extra': 900},
      };
    }

    const dad = ('dad', 'Dad', '1234');
    const mum = ('mum', 'Mum', '4321');
    const amy = ('amy', 'Amy', '1111');

    testWidgets('gives more with their PIN, and it goes on from there', (tester) async {
      final kim = await end(tester, others: [amy, dad]);
      kim.ctx.server.answers['POST $_people/u1/today'] = (ApiRequest request) => give(kim, request);
      expect(kim.ctx.isHighlighted('15 more minutes'), isTrue);
      await kim.ctx.shoot('ask-tv');

      await kim.ctx.press([select]);
      expect(find.text('PIN for Dad'), findsOneWidget);
      await kim.ctx.shoot('ask-pin-tv');
      await kim.ctx.type('1234');

      final request = kim.ctx.server.to('$_people/u1/today').single;
      expect(request.headers['Authorization'], contains('token-dad'));
      expect((request.body! as Map)['more'], 15);
      expect(find.text('You have more time, Zed'), findsOneWidget);
      expect(kim.ctx.isHighlighted('Keep watching'), isTrue);
      expect(kim.ctx.session.account.userId, 'u1');
      await kim.ctx.finish();
    });

    testWidgets('one of several says who they are first', (tester) async {
      final kim = await end(tester, others: [dad, mum]);
      kim.ctx.server.answers['POST $_people/u1/today'] = (ApiRequest request) => give(kim, request);

      await kim.ctx.press([select]);
      await kim.ctx.choose('Mum');
      expect(find.text('PIN for Mum'), findsOneWidget);
      await kim.ctx.type('4321');

      expect(kim.ctx.server.to('$_people/u1/today').single.headers['Authorization'], contains('token-mum'));
      await kim.ctx.finish();
    });

    testWidgets('gives nothing when they go back', (tester) async {
      final kim = await end(tester, others: [dad]);
      await kim.ctx.press([select]);
      expect(find.text('PIN for Dad'), findsOneWidget);
      await kim.ctx.back();

      expect(kim.ctx.server.to('$_people/u1/today'), isEmpty);
      expect(find.text("That's it for today, Zed"), findsOneWidget);
      await kim.ctx.finish();
    });

    testWidgets('is only offered with a PIN, and as an administrator', (tester) async {
      final kim = await end(tester, others: [amy, ('dad', 'Dad', null)]);

      expect(find.text('15 more minutes'), findsNothing);
      expect(kim.ctx.isHighlighted('Back'), isTrue);
      await kim.ctx.finish();
    });
  });
}
