import 'package:client/components/places_bar.dart';
import 'package:client/components/toasts.dart';
import 'package:client/screens/downloads/take_along.dart';
import 'package:client/screens/limits/time_over.dart';
import 'package:client/screens/player/hand_controls.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/time_words.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'episodes.dart';
import 'harness.dart';
import 'limited.dart';

const _phone = Size(390, 844);
const _unnoted = "Don't note what I watch";

/// What somebody sees who may only watch for so long each day.
void main() {
  Finder notice(String text) => find.widgetWithText(Notice, text);

  group('how much is left', () {
    testWidgets('stands at the top of the first screen, and follows', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      expect(find.text('48 min left today'), findsOneWidget);
      await kim.ctx.shoot('home-tv');

      kim.stand(state: 'over');
      for (var i = 0; i < 2; i++) {
        await kim.ctx.settle(const Duration(minutes: 3));
        await kim.ctx.press([right]);
      }
      expect(find.text('No time left today'), findsOneWidget);
      await kim.ctx.finish();
    });

    for (final (left, words, short) in [
      (const Duration(minutes: 9, seconds: 59), '10 min left today', '10 min left'),
      (const Duration(seconds: 58), '1 min left today', '1 min left'),
      (const Duration(minutes: 72), '1h 12m left today', '1h 12m left'),
    ]) {
      test('counts the minute that has begun: $words', () {
        final today = TimeToday.read({'state': 'on', 'minutes': 120, 'left': left.inSeconds, 'next': null});

        expect((describeToday(today), describeTodayShort(today)), (words, short));
      });
    }

    testWidgets('stands below their face on a phone', (tester) async {
      final kim = Limited(tester, left: const Duration(minutes: 72));
      await kim.ctx.start(phone: _phone);
      final face = tester.widget<PlacesBar>(find.byType(PlacesBar)).places.last;

      expect((face.label, face.caption), ('Zed', '1h 12m left'));
      await kim.ctx.shoot('home-phone');
      await kim.ctx.finish();
    });

    testWidgets('is said to nobody without a limit', (tester) async {
      for (final about in [newAbout(minutes: null), newAbout(minutes: null, isOn: false), 404]) {
        final kim = Limited(tester, answers: {'GET /everyfin/api/about': about});
        await kim.ctx.start();
        await kim.ctx.press([down, select]);

        expect(find.textContaining('left today'), findsNothing);
        expect(kim.ctx.server.to('/everyfin/api/limits/1/me'), isEmpty);
        await kim.ctx.finish();
      }
    });

    testWidgets('is said to nobody who may watch all day', (tester) async {
      final kim = Limited(tester)..stand(left: const Duration(hours: 23), minutes: 1440);
      await kim.ctx.start(phone: _phone);

      expect(tester.widget<PlacesBar>(find.byType(PlacesBar)).places.last.caption, isNull);
      await kim.ctx.finish();
    });

    testWidgets('is asked for once everything else is there', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      final paths = [for (final request in kim.ctx.server.requests) request.uri.path];

      expect(paths.indexOf('/everyfin/api/limits/1/me'), greaterThan(paths.lastIndexOf('/Items/Latest')));
      expect(paths.where((path) => path.startsWith('/everyfin')), hasLength(2));
      await kim.ctx.finish();
    });
  });

  group('beside a title', () {
    for (final (what, item, left, state, words) in [
      ('a film that is too long', newFilm(1), 48, 'on', 'This takes 1h 30m. You have 48 min left today.'),
      ('one that fits', newFilm(1), 91, 'on', null),
      ('an episode that may finish', newEpisode(1), 21, 'on', null),
      ('one that may not', newEpisode(1), 19, 'on', 'This takes 30 min. You have 19 min left today.'),
      ('any video when it is over', newEpisode(1), 0, 'over', "That's it for today. There's more tomorrow."),
      (
        'any while the last one plays elsewhere',
        newFilm(1),
        0,
        'finishing',
        "That's it for today. There's more tomorrow.",
      ),
      ('a series', {'Id': 's', 'Type': 'Series', 'RunTimeTicks': const Duration(hours: 9).inTicks}, 5, 'on', null),
      ('a song', {'Id': 's', 'Type': 'Audio', 'MediaType': 'Audio'}, 0, 'over', null),
    ]) {
      test('it is known of $what', () {
        final today = TimeToday.read({
          'state': state,
          'minutes': 120,
          'left': left * 60,
          'next': DateTime(2015, 1, 2, 4).toUtc().toIso8601String(),
        });

        expect(
          describeTimeFor(BaseItemDto(item), today, position: Duration.zero, now: DateTime(2015, 1, 1, 18)),
          words,
        );
      });
    }

    testWidgets('it stands on the page, from where somebody goes on', (tester) async {
      final film = newFilm(
        1,
        extra: {
          'UserData': {'PlaybackPositionTicks': const Duration(minutes: 30).inTicks},
        },
      );
      final kim = Limited(
        tester,
        answers: {
          'GET /Items/Latest': [film],
          'GET /Items/m1': film,
        },
      );
      await kim.ctx.start();
      await kim.ctx.press([down, select]);

      expect(find.text('This takes 1h 0m. You have 48 min left today.'), findsOneWidget);
      await kim.ctx.shoot('title-tv');

      kim.stand(state: 'over');
      await kim.ctx.session.time.ask();
      await kim.ctx.settle();
      expect(find.text("That's it for today. There's more tomorrow."), findsOneWidget);
      await kim.ctx.finish();
    });
  });

  group('the next time', () {
    for (final (now, next, words) in [
      (DateTime(2026, 12, 28, 18), DateTime(2026, 12, 29, 4), "There's more tomorrow."),
      (DateTime(2026, 12, 29, 1), DateTime(2026, 12, 29, 4), "There's more at 4:00 am."),
      (DateTime(2026, 12, 28, 18), DateTime(2027, 1, 2, 4), "There's more on Saturday."),
      (DateTime(2026, 12, 29, 5), DateTime(2026, 12, 29, 4), null),
      (DateTime(2026, 12, 29, 5), null, null),
    ]) {
      testWidgets('is ${words ?? 'not known'} on $now', (tester) async {
        await tester.runAsync(TestContext.loadRealText);
        final today = TimeToday(state: TimeState.over, whole: Duration.zero, left: Duration.zero, next: next?.toUtc());

        expect(describeNextTime(today, now: now), words);
      });
    }
  });

  group('while a film plays', () {
    testWidgets('it is told when little is left, in words of our own', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      await kim.ctx.play(newFilm(1));

      kim.stand(left: const Duration(minutes: 10));
      await kim.hear();
      expect(notice('10 min left today'), findsOneWidget);
      expect(find.text('Theirs'), findsNothing);
      expect(kim.ctx.platform.player.sessions.single.log, isNot(contains('pause')));
      await kim.ctx.shoot('notice-tv');

      kim.stand(state: 'finishing');
      await kim.hear();
      expect(notice('This is the last one for today.'), findsOneWidget);
      await kim.ctx.finish();
    });

    testWidgets('the controls say so near the end alone', (tester) async {
      final kim = Limited(tester, left: const Duration(minutes: 16));
      await kim.ctx.start();
      await kim.ctx.play(newFilm(1));
      await kim.ctx.press([down]);
      expect(find.text('16 min left today'), findsNothing);

      kim.stand(left: const Duration(minutes: 14));
      await kim.ctx.session.time.ask();
      await kim.ctx.press([down]);
      expect(find.text('14 min left today'), findsOneWidget);
      await kim.ctx.shoot('controls-tv');
      await kim.ctx.finish();
    });

    testWidgets('and so do those for a finger', (tester) async {
      for (final size in [_phone, _phone.flipped]) {
        final kim = Limited(tester, left: const Duration(minutes: 9));
        await kim.ctx.start(phone: size);
        await kim.ctx.play(newFilm(1));
        if (find.byType(HandControls).evaluate().isEmpty) {
          await kim.ctx.fingers.tap(const Offset(200, 120));
          await kim.ctx.settle();
        }

        expect(find.text('9 min left today').hitTestable(), findsOneWidget, reason: '$size');
        await kim.ctx.shoot('controls-${size.width > size.height ? 'flat' : 'phone'}');
        await kim.ctx.finish();
      }
    });
  });

  group('when the time is over', () {
    testWidgets('a page of its own says so, and goes on from there with one press', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      await kim.ctx.play(newFilm(1), from: const Duration(minutes: 20));
      await kim.end();

      expect(find.text("That's it for today, Zed"), findsOneWidget);
      expect(find.text("There's more tomorrow. It waits where you stopped."), findsOneWidget);
      expect(find.byType(Notice), findsNothing);
      expect(kim.ctx.isHighlighted('Back'), isTrue);
      expect(find.text('Keep watching'), findsNothing);
      await kim.ctx.shoot('over-tv');

      kim.stand(left: const Duration(minutes: 15));
      kim.ctx.server.answers['POST /Items/m1/PlaybackInfo'] = defaultAnswers['POST /Items/m1/PlaybackInfo'];
      await kim.hear();
      expect(find.text('You have more time, Zed'), findsOneWidget);
      expect(find.text('15 min left today'), findsOneWidget);
      expect(find.byType(Notice), findsNothing);
      expect(kim.ctx.isHighlighted('Keep watching'), isTrue);
      await kim.ctx.shoot('more-tv');

      await kim.ctx.press([select]);
      expect(find.byType(TimeOver), findsNothing);
      expect(kim.ctx.session.player.playback.position.value, const Duration(minutes: 20));
      await kim.ctx.finish();
    });

    testWidgets('back leads to where they were', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      await kim.ctx.play(newFilm(1));
      await kim.end();
      await kim.ctx.press([select]);

      expect(find.byType(PlayerScreen), findsNothing);
      expect(kim.ctx.session.player.isIdle, isTrue);
      await kim.ctx.finish();
    });

    testWidgets('it begins again by itself with the next day', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      await kim.ctx.play(newFilm(1));
      await kim.end();

      kim.stand(left: const Duration(hours: 2));
      await kim.ctx.settle(const Duration(minutes: 2));
      expect(kim.ctx.isHighlighted('Keep watching'), isTrue);
      await kim.ctx.finish();
    });

    testWidgets('nothing begins, and nobody reads that their account may not', (tester) async {
      final kim = Limited(
        tester,
        state: 'over',
        left: Duration.zero,
        answers: {'POST /Items/m1/PlaybackInfo': Limited.refusal},
      );
      await kim.ctx.start(phone: _phone);
      await kim.ctx.play(newFilm(1));

      expect(find.text("That's it for today, Zed"), findsOneWidget);
      expect(find.text("There's more tomorrow."), findsOneWidget);
      expect(find.textContaining('allowed'), findsNothing);
      await kim.ctx.shoot('over-phone');
      await kim.ctx.finish();
    });

    testWidgets('a refusal with time left is for another reason', (tester) async {
      final kim = Limited(tester, answers: {'POST /Items/m1/PlaybackInfo': Limited.refusal});
      await kim.ctx.start();
      await kim.ctx.play(newFilm(1));

      expect(find.byType(TimeOver), findsNothing);
      expect(find.textContaining("isn't allowed to play this"), findsOneWidget);
      await kim.ctx.finish();
    });

    testWidgets('the next episode waits, and is not announced', (tester) async {
      final kim = Limited(
        tester,
        answers: {
          for (var i = 1; i <= 2; i++) 'GET /Items/e$i': newEpisode(i),
          for (var i = 1; i <= 2; i++)
            'POST /Items/e$i/PlaybackInfo': {'PlaySessionId': 'p$i', 'MediaSources': newEpisode(i)['MediaSources']},
          'GET /Shows/series/Episodes': newPage([newEpisode(1), newEpisode(2)]),
        },
      );
      await kim.ctx.start();
      await kim.ctx.play(newEpisode(1));
      kim.stand(state: 'finishing');
      await kim.hear();
      final session = kim.ctx.platform.player.sessions.single..position = episodeLength;
      await kim.ctx.settle();
      session.sink.add(const PlayerEnded());
      await kim.ctx.settle();

      expect(find.byType(TimeOver), findsOneWidget);
      expect(find.textContaining('Episode 2'), findsOneWidget);
      expect(find.textContaining('Up next'), findsNothing);
      await kim.ctx.settle(const Duration(minutes: 1));
      expect(kim.ctx.platform.player.sessions, hasLength(1));
      await kim.ctx.finish();
    });
  });

  group('what somebody with a limit does not find', () {
    testWidgets('is the way to leave nothing noted', (tester) async {
      final kim = Limited(tester);
      await kim.ctx.start();
      expect(kim.ctx.session.canGoUnnoted, isFalse);

      await kim.ctx.press([up, left, left, select]);
      expect(kim.ctx.choices, isNot(contains(_unnoted)));
      await kim.ctx.finish();
    });

    testWidgets('is what they left unnoted before there was one', (tester) async {
      final kim = Limited(tester, answers: {'GET /everyfin/api/about': 404});
      await kim.ctx.start();
      kim.ctx.session.player.isUnnoted.value = true;

      kim.ctx.server.answers['GET /everyfin/api/about'] = newAbout();
      await kim.hear();
      expect(kim.ctx.session.player.isUnnoted.value, isFalse);
      expect(notice('48 min left today'), findsOneWidget);
      await kim.ctx.finish();
    });

    testWidgets('is a download of a video, but not one of music and books', (tester) async {
      final kim = Limited(tester);
      kim.ctx.platform.titles = FakeTitles();
      await kim.ctx.start(phone: _phone);
      bool may(String type, [String media = 'Video']) =>
          mayTakeAlong(kim.ctx.session, BaseItemDto({'Id': 'x', 'Type': type, 'MediaType': media}));

      expect([
        for (final type in ['Movie', 'Episode', 'Season', 'Series', 'Playlist']) may(type),
      ], everyElement(isFalse));
      expect([
        may('Audio', 'Audio'),
        may('MusicAlbum'),
        may('Playlist', 'Audio'),
        may('Book', 'Book'),
      ], everyElement(isTrue));

      kim.ctx.server.answers['GET /everyfin/api/about'] = newAbout(minutes: null, isOn: false);
      await kim.ctx.session.plugin.ask();
      expect(may('Movie'), isTrue);
      await kim.ctx.finish();
    });
  });
}
