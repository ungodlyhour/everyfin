import 'dart:async';

import 'package:client/components/tabbed_view.dart';
import 'package:client/i18n.dart';
import 'package:client/screens/live_tv/recordings_view.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'live_tv_server.dart';

/// Live TV for somebody who may watch it, but not record.
void main() {
  LiveTvServer newServer(WidgetTester tester, {Map<String, Object?> answers = const {}}) =>
      LiveTvServer(tester, canRecord: false, answers: answers);

  List<String> tabsOf(WidgetTester tester) => [
    for (final tab in tester.widget<TabbedView>(find.byType(TabbedView)).tabs) tab.label,
  ];

  const everybodys = ['Guide', 'Programmes', 'Channels'];

  for (final (screen, phone, tabs) in const [
    ('a TV', null, everybodys),
    ('a tablet', Size(820, 1180), everybodys),
    ('a phone', Size(390, 844), ['Channels', 'Guide', 'Programmes']),
  ]) {
    testWidgets('has no empty part about recordings on $screen', (tester) async {
      final ctx = await newServer(tester).open(phone: phone);

      expect(tabsOf(tester), tabs);
      await ctx.finish();
    });
  }

  testWidgets('has the recordings that are there, and says so where there are none any more', (tester) async {
    final server = newServer(tester)..record();
    final ctx = await server.open(tab: LiveTvTab.recordings);
    expect(tabsOf(tester), [...everybodys, t('recordings')]);
    expect(find.descendant(of: find.byType(RecordingsView), matching: find.text('Film 1')), findsWidgets);

    ctx.server.answers['GET /LiveTv/Recordings'] = newPage(const []);
    await server.say(SessionMessageType.timerCancelled);

    expect(find.text('No recordings yet.'), findsOneWidget);
    expect(tabsOf(tester), contains(t('recordings')));
    await ctx.finish();
  });

  testWidgets('has what is recorded for others, without a word of how to record', (tester) async {
    final server = newServer(tester);
    server.context.server.answers['GET $timersPath'] = (ApiRequest request) =>
        newPage([if (request.uri.queryParameters['isScheduled'] == 'true') newTimer(server, '2-2')]);
    final ctx = await server.open(tab: LiveTvTab.schedule);
    expect(tabsOf(tester), [...everybodys, t('schedule')]);
    expect(highlighted(tester), 'Show 2-2');

    ctx.server.answers['GET $timersPath'] = newPage(const []);
    await server.say(SessionMessageType.timerCancelled);

    expect(find.text('Nothing will be recorded.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('leaves the remote where it is when a part comes in later', (tester) async {
    final slow = Completer<Object?>();
    final server = newServer(tester, answers: {'GET /LiveTv/SeriesTimers': slow});
    final ctx = await server.open();
    await ctx.press([up, up, right]);
    expect(ctx.isHighlighted(t('programmes')), isTrue);

    slow.complete(
      newPage(const [
        {'Id': 's1', 'Name': 'Night Boat'},
      ]),
    );
    await ctx.settle();

    expect(tabsOf(tester), [...everybodys, t('recording_series')]);
    expect(ctx.isHighlighted(t('programmes')), isTrue);
    await ctx.press([right, right, down]);
    expect(highlighted(tester), 'Night Boat');
    await ctx.finish();
  });

  testWidgets('has a part that comes in later after all others, and the remote gets where it was going', (
    tester,
  ) async {
    final server = newServer(tester);
    server.context.server.answers['GET $timersPath'] = newPage([newTimer(server, '2-2')]);
    final ctx = await server.open(tab: LiveTvTab.channels);
    expect(tabsOf(tester), [...everybodys, t('schedule')]);
    final slow = ctx.server.answers['GET /LiveTv/Recordings'] = Completer<Object?>();
    await server.say(SessionMessageType.timerCreated);
    await ctx.press([up, up]);

    await tester.sendKeyEvent(right);
    slow.complete(newPage([newFilm(1)]));
    await ctx.settle();

    expect(tabsOf(tester), [...everybodys, t('schedule'), t('recordings')]);
    expect(ctx.isHighlighted(t('schedule')), isTrue);
    await ctx.press([down]);
    expect(highlighted(tester), 'Show 2-2');
    await ctx.finish();
  });

  group('opened again', () {
    const series = 'GET /LiveTv/SeriesTimers';
    final rules = newPage(const [
      {'Id': 's1', 'Name': 'Night Boat'},
    ]);

    for (final (screen, phone) in const [('a TV', null), ('a phone', Size(390, 844))]) {
      testWidgets('on $screen has no part that has emptied since', (tester) async {
        final server = newServer(tester, answers: {series: rules});
        final ctx = await server.open(phone: phone);
        expect(tabsOf(tester), contains(t('recording_series')));
        await ctx.openPlace('Home');
        ctx.server.answers[series] = newPage(const []);
        await server.say(SessionMessageType.seriesTimerCancelled);

        await ctx.openPlace('Live TV');

        expect(tabsOf(tester), isNot(contains(t('recording_series'))));
        await ctx.finish();
      });
    }

    testWidgets('leaves a part to whoever is on it by the time that it turns out to be empty', (tester) async {
      final server = newServer(tester, answers: {series: rules});
      final ctx = await server.open();
      await ctx.openPlace('Home');
      final slow = ctx.server.answers[series] = Completer<Object?>();
      await ctx.openPlace('Live TV');
      await ctx.press([up, up, right, right, right, down]);

      slow.complete(newPage(const []));
      await ctx.settle();

      expect(find.text(t('rules_none')), findsOneWidget);
      expect(tabsOf(tester), contains(t('recording_series')));
      await ctx.finish();
    });

    testWidgets('has a part whose content the server does not say', (tester) async {
      final server = newServer(tester, answers: {series: rules});
      final ctx = await server.open();
      await ctx.openPlace('Home');
      ctx.server.answers[series] = 500;

      await ctx.openPlace('Live TV');

      expect(tabsOf(tester), contains(t('recording_series')));
      await ctx.finish();
    });
  });

  testWidgets('begins on the recordings for whoever wants that, also while there are none', (tester) async {
    final server = newServer(
      tester,
      answers: const {
        'GET /DisplayPreferences/usersettings': {
          'CustomPrefs': {'landing-livetv': 'recordings'},
        },
      },
    );
    final ctx = await server.open();

    expect(find.text('No recordings yet.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('has all parts as soon as recording is allowed', (tester) async {
    final server = newServer(tester);
    final ctx = await server.open();
    ctx.server.answers['GET /Users/Me'] = const {
      'Id': 'u1',
      'Name': 'Zed',
      'Policy': {'EnableLiveTvAccess': true, 'EnableLiveTvManagement': true, 'EnableMediaPlayback': true},
    };

    await ctx.session.profile.reload();
    await ctx.settle();

    expect(tabsOf(tester), hasLength(LiveTvTab.values.length));
    await ctx.finish();
  });
}
