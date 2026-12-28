import 'dart:async';

import 'package:client/components/desk_field.dart';
import 'package:client/components/option_menu.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'settings_in_hand.dart';

const _about = 'GET /everyfin/api/about';

/// Three that this app has words for, and one that it has none for.
const _features = {
  'limits': {
    'v': [1],
    'on': false,
  },
  'subtitles': {
    'v': [1],
    'on': true,
  },
  'watching': {
    'v': [1],
    'on': true,
  },
  'somethingNew': {
    'v': [1],
    'on': true,
  },
};

/// Of a plugin that can do nothing but answer.
const _bare = {'plugin': '0.5.0', 'features': <String, Object?>{}};

Map<String, Object?> _person({bool isAdministrator = true}) => {
  'Id': 'u1',
  'Name': 'Zed',
  'Policy': {'IsAdministrator': isAdministrator},
};

extension on TestContext {
  int get asked => server.to('/everyfin/api/about').length;

  List<String> get lines => [
    for (final option in tester.widget<OptionList<int>>(find.byType(OptionList<int>).last).options)
      '${option.label}: ${option.detail}',
  ];
}

void main() {
  testWidgets('is asked once, after everything on the home page', (tester) async {
    final row = Completer<Object?>();
    final ctx = TestContext(tester, {_about: _bare, 'GET /Items/Latest': row});
    await ctx.start();
    expect(ctx.asked, 0);

    row.complete([newFilm(1)]);
    await ctx.settle();
    await ctx.settle(const Duration(seconds: 20));

    expect(ctx.asked, 1);
    expect(ctx.session.plugin.answer.value?.version, '0.5.0');
    await ctx.finish();
  });

  testWidgets('keeps nobody waiting when it does not answer', (tester) async {
    final ctx = TestContext(tester, {_about: Completer<Object?>()});
    await ctx.start();
    expect(ctx.asked, 1);

    await ctx.openSettings('Server');

    expect(ctx.lines.last, startsWith('Add another address'));
    await ctx.finish();
  });

  testWidgets('is asked again when the line comes back, and the page follows', (tester) async {
    final ctx = TestContext(tester, {_about: 404, 'GET /Users/Me': _person()});
    await ctx.start();
    await ctx.openSettings('Server');
    final before = ctx.lines;

    ctx.server.answers[_about] = _bare;
    ctx.socket.hangUp();
    await ctx.settle(const Duration(seconds: 10));
    expect(ctx.asked, 2);
    expect(ctx.lines, [...before, 'Everyfin on this server: 0.5.0']);

    ctx.server.answers[_about] = 404;
    ctx.socket.hangUp();
    await ctx.settle(const Duration(seconds: 10));
    expect(ctx.lines, before);
    await ctx.finish();
  });

  group('On the page of the server', () {
    Future<TestContext> open(WidgetTester tester, {bool isAdministrator = true, Object? answer, Size? phone}) async {
      final ctx = TestContext(tester, {
        _about: answer ?? {'plugin': '0.5.0', 'features': _features},
        'GET /Users/Me': _person(isAdministrator: isAdministrator),
      });
      if (phone == null) {
        await ctx.start();
        await ctx.openSettings('Server');
        return ctx;
      }

      ctx.platform.otherApps = FakeApps();
      await ctx.start(phone: phone, edges: phoneEdges);
      ctx.session.places.add(Place.settings);
      await ctx.settle();
      await ctx.tapRow('Server');
      return ctx;
    }

    testWidgets('an administrator sees its version and the features that it has', (tester) async {
      final ctx = await open(tester);

      expect(ctx.lines.sublist(3), [
        'Everyfin on this server: 0.5.0  ·  Whoever runs the server changes this in the Dashboard, under Everyfin.',
        'Subtitles always ready: On',
        'Time for children: Off',
        'Remove from Continue watching: On',
      ]);
      await ctx.shoot('server_plugin');
      await ctx.finish();
    });

    for (final (from, to, words) in [
      ('01:00', '07:00', 'On  ·  from 01:00 to 07:00'),
      ('03:00', '03:00', 'On  ·  at any hour'),
      ('late', 'soon', 'On  ·  from late to soon'),
    ]) {
      testWidgets('an administrator reads when films are made: $words', (tester) async {
        final ctx = await open(
          tester,
          answer: {
            'plugin': '0.5.0',
            'features': {
              'downloads': {
                'v': [1],
                'on': true,
                'from': from,
                'to': to,
              },
            },
          },
        );
        expect(ctx.lines.last, 'Downloads made overnight: $words');
        await ctx.finish();
      });
    }

    testWidgets('nobody else hears of it', (tester) async {
      final ctx = await open(tester, isAdministrator: false);

      expect(ctx.lines, hasLength(3));
      await ctx.finish();
    });

    testWidgets('there is nothing of it on a server without it', (tester) async {
      final ctx = await open(tester, answer: 404);

      expect(ctx.lines, hasLength(3));
      await ctx.finish();
    });

    testWidgets('a TV says where it is changed', (tester) async {
      final ctx = await open(tester);

      await ctx.choose('Subtitles always ready');

      expect(find.text('Whoever runs the server changes this in the Dashboard, under Everyfin.'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('a phone opens the page where it is changed', (tester) async {
      final ctx = await open(tester, phone: phoneSize);
      await ctx.shoot('server_plugin_phone');

      await ctx.tapRow('Subtitles always ready');

      expect(ctx.platform.otherApps!.opened.map((page) => '$page'), [
        'http://server/web/#/configurationpage?name=Everyfin',
      ]);
      await ctx.finish();
    });

    testWidgets('it is found by whoever searches the settings', (tester) async {
      final ctx = await open(tester, phone: phoneSize);
      await ctx.back();
      await ctx.tester.tap(find.byType(DeskField));
      await ctx.settle();
      tester.testTextInput.enterText('children');
      await ctx.settle();

      expect(ctx.rowOf('Time for children'), findsOneWidget);
      expect(find.text('Server  ·  Off'), findsOneWidget);
      await ctx.finish();
    });
  });
}
