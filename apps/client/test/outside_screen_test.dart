import 'dart:async';

import 'package:client/components/button_row.dart';
import 'package:client/components/button_tiles.dart';
import 'package:client/components/item_card.dart';
import 'package:client/constants.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/details/person_screen.dart';
import 'package:client/screens/requests/outside_screen.dart';
import 'package:client/screens/settings/requests_page.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'fingers.dart';
import 'harness.dart';
import 'outside.dart';
import 'outside_server.dart';
import 'seerr_server.dart';

void main() {
  final ours = {
    ...newFilm(1),
    'Name': 'Low Tide',
    'ProviderIds': {'Tmdb': '11'},
  };
  final used = {
    'movie': {'limit': 2, 'used': 2},
    'tv': {'limit': 5, 'used': 5},
  };

  const has4k = {'movie4kEnabled': true, 'series4kEnabled': true};
  const with4k = 32 | 1024;

  group('says how it stands and offers what helps', () {
    final cases = [
      ('free', OutsideServer(), 'Not in your library.', ['Request']),
      (
        'free, with a limit',
        OutsideServer(
          quota: const {
            'movie': {'limit': 5, 'used': 2, 'days': 7},
          },
        ),
        'Not in your library. 3 of 5 film requests left.',
        ['Request'],
      ),
      ('free, with the limit used up', OutsideServer(quota: used), "You've used your 2 film requests.", null),
      ('free, for someone who may not ask', OutsideServer(permissions: 0), 'Not in your library.', null),
      (
        'waiting for a yes',
        OutsideServer(film: newMedia(2, requests: [newRequestAnswer(1)])),
        "Requested today. It's waiting for approval.",
        ['Take back'],
      ),
      (
        'asked for by someone else',
        OutsideServer(film: newMedia(2, requests: [newRequestAnswer(1, askerId: 2)])),
        "Someone else has already requested this. It's waiting for approval.",
        null,
      ),
      (
        'asked for by someone else, for whoever decides',
        OutsideServer(
          permissions: 16 | 32,
          film: newMedia(2, requests: [newRequestAnswer(1, askerId: 2)]),
        ),
        'Requested by Ann, today.',
        ['Approve', 'Decline'],
      ),
      (
        'asked for in 4K by someone else, for whoever decides',
        OutsideServer(
          permissions: 16 | 32,
          film: newMedia(1, status4k: 2, requests: [newRequestAnswer(1, askerId: 2, is4k: true)]),
        ),
        'Not in your library. The 4K version is requested.',
        ['Approve · In 4K', 'Decline · In 4K', 'Request'],
      ),
      (
        'asked for by whoever decides',
        OutsideServer(
          permissions: 16 | 32,
          film: newMedia(2, requests: [newRequestAnswer(1)]),
        ),
        "Requested today. It's waiting for approval.",
        ['Take back', 'Approve'],
      ),
      (
        'waiting for a yes, with 4K to be had',
        OutsideServer(
          permissions: with4k,
          settings: has4k,
          film: newMedia(2, requests: [newRequestAnswer(1)]),
        ),
        "Requested today. It's waiting for approval.",
        ['Take back', 'Request in 4K'],
      ),
      (
        'approved, with 4K to be had',
        OutsideServer(
          permissions: with4k,
          settings: has4k,
          film: newMedia(3, requests: [newRequestAnswer(2)]),
        ),
        'Approved. Whoever runs your server takes care of it.',
        ['Request in 4K'],
      ),
      (
        'free, for someone who may only ask for 4K',
        OutsideServer(permissions: 2048, settings: has4k),
        'Not in your library.',
        ['Request in 4K'],
      ),
      (
        'asked for in 4K alone',
        OutsideServer(film: newMedia(1, status4k: 2, requests: [newRequestAnswer(1, is4k: true)])),
        'Not in your library. The 4K version is requested.',
        ['Take back', 'Request'],
      ),
      (
        'approved',
        OutsideServer(film: newMedia(3, requests: [newRequestAnswer(2)])),
        'Approved. Whoever runs your server takes care of it.',
        null,
      ),
      (
        'on its way',
        OutsideServer(
          film: newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]),
        ),
        'On its way: 40%. It should be here about 00:15.',
        null,
      ),
      (
        'declined',
        OutsideServer(film: newMedia(1, requests: [newRequestAnswer(3)])),
        'Declined today.',
        ['Request again'],
      ),
      (
        'not passed on',
        OutsideServer(film: newMedia(3, requests: [newRequestAnswer(4)])),
        "Approved, but it couldn't be passed on. Whoever runs your server can try again.",
        null,
      ),
      (
        'not passed on, for whoever decides',
        OutsideServer(permissions: 2, film: newMedia(3, requests: [newRequestAnswer(4)])),
        "Approved, but it couldn't be passed on.",
        ['Try again'],
      ),
      ('blocked', OutsideServer(film: newMedia(6)), "This can't be requested on your server.", null),
      (
        'arrived a moment ago',
        OutsideServer(film: newMedia(5)),
        "It has arrived. It'll be in your library in a few minutes.",
        null,
      ),
      (
        'arrived a moment ago, for someone with tags',
        OutsideServer(film: newMedia(5), policy: withTags),
        "It has arrived. If it's shared with you, it'll be in your library in a few minutes.",
        null,
      ),
      (
        'kept from someone with tags',
        OutsideServer(
          film: newMedia(5, serverId: 'kept', requests: [newRequestAnswer(5, askerId: 2)]),
          policy: withTags,
        ),
        "It's on your server, but not shared with you.",
        null,
      ),
      (
        'in a library this person cannot see',
        OutsideServer(
          film: newMedia(5, serverId: 'kept'),
          policy: const {'EnableAllFolders': false},
        ),
        "It's on your server, but not shared with you.",
        null,
      ),
      (
        'kept from someone with tags, and there in 4K only',
        OutsideServer(
          film: newMedia(1, status4k: 5, serverId: 'kept'),
          policy: withTags,
        ),
        "It's on your server in 4K, but not shared with you.",
        ['Request'],
      ),
      (
        'gone from the server',
        OutsideServer(film: newMedia(5, serverId: 'gone')),
        "It was on your server, but isn't there any more.",
        null,
      ),
    ];
    for (final (name, server, sentence, buttons) in cases) {
      testWidgets(name, (tester) async {
        final ctx = await openOutside(tester, server);

        expect(find.text(sentence), findsOneWidget);
        // Without anything else to press there is still a place for the highlight.
        expect(ctx.buttons, buttons ?? ['More about this']);
        expect(ctx.isHighlighted(ctx.buttons.first), isTrue);
        await ctx.finish();
      });
    }

    testWidgets('a series that some of is to be had', (tester) async {
      final ctx = await openOutside(
        tester,
        OutsideServer(
          series: newMedia(
            2,
            requests: [
              newRequestAnswer(1, seasons: [1, 2]),
            ],
          ),
        ),
        item: newOutsideSeries(),
      );

      expect(find.text('Seasons 1–2 requested today. Waiting for approval.'), findsOneWidget);
      expect(ctx.buttons, ['Take back', 'Request…']);
      await ctx.finish();
    });

    testWidgets('the seasons that are missing of a series that is kept from someone', (tester) async {
      final server = OutsideServer(
        series: newMedia(4, serverId: 'kept', seasons: {1: 5, 2: 4}),
        policy: withTags,
      );
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      expect(find.text("It's on your server, but not shared with you."), findsOneWidget);
      expect(ctx.buttons, ['Request…']);
      await ctx.press([down, select]);
      expect(find.text("Season 1 is on your server, but not shared with you"), findsOneWidget);
      expect(find.text('Not shared with you'), findsOneWidget);
      expect(find.text('In your library'), findsNothing);
      await ctx.shoot('kept-seasons');
      await ctx.back();

      server.series = newMedia(
        4,
        serverId: 'kept',
        seasons: {1: 5, 2: 4},
        requests: [
          newRequestAnswer(1, seasons: [3]),
        ],
      );
      await ctx.back();
      await ctx.openPage(newOutsideSeries());
      expect(
        find.text("It's on your server, but not shared with you. Season 3 requested today. Waiting for approval."),
        findsOneWidget,
      );
      expect(ctx.buttons, ['Take back']);
      await ctx.finish();
    });

    testWidgets('seasons that someone else would like, for whoever decides', (tester) async {
      final ctx = await openOutside(
        tester,
        OutsideServer(
          permissions: 16 | 32,
          series: newMedia(
            2,
            requests: [
              newRequestAnswer(1, askerId: 2, seasons: [1, 2]),
            ],
          ),
        ),
        item: newOutsideSeries(),
      );

      expect(find.text('Seasons 1–2 requested by Ann, today.'), findsOneWidget);
      expect(ctx.buttons, ['Approve · Seasons 1–2', 'Decline · Seasons 1–2', 'Request…']);
      await ctx.finish();
    });
  });

  for (final (where, phone) in [
    ('a TV', null),
    ('a phone', const Size(390, 844)),
    ('a small one', const Size(320, 640)),
  ]) {
    testWidgets('all that it says about the seasons can be read on $where', (tester) async {
      final series = newMedia(
        3,
        requests: [
          newRequestAnswer(1, seasons: [1, 2]),
          newRequestAnswer(2, askerId: 2, seasons: [3]),
        ],
        downloads: [
          for (final (number, timeLeft) in [(1, '01:31:00'), (2, '02:44:00')])
            {
              ...halfThere,
              'downloadId': '$number',
              'timeLeft': timeLeft,
              'episode': {'seasonNumber': 3, 'episodeNumber': number},
            },
        ],
      );
      final ctx = await openOutside(
        tester,
        OutsideServer(series: series),
        item: newOutsideSeries(),
        phone: phone,
      );

      final sentence = find.textContaining('Seasons 1–2 requested today.');
      expect(find.textContaining('The first should be here about 01:45, the last about 03:00.'), findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(sentence).didExceedMaxLines, isFalse);
      final (line, buttons) = (find.byType(ProgressLine).first, find.byType(ButtonRow).first);
      expect(tester.getTopLeft(line).dy, greaterThan(tester.getBottomLeft(sentence).dy));
      expect(tester.getTopLeft(buttons).dy - tester.getBottomLeft(line).dy, greaterThan(8));
      await ctx.shoot('seasons-stand ${phone?.width.round() ?? 'tv'}');
      await ctx.finish();
    });
  }

  testWidgets('a film is asked for with one press and taken back in the same place', (tester) async {
    final server = OutsideServer();
    final ctx = await openOutside(tester, server);

    await ctx.press([select]);

    expect(server.sent, [
      {'mediaType': 'movie', 'mediaId': 11, 'is4k': false},
    ]);
    expect(find.text('Requested. It has to be approved first'), findsOneWidget);
    expect(find.text("Requested today. It's waiting for approval."), findsOneWidget);
    expect(ctx.isHighlighted('Take back'), isTrue);

    await ctx.press([select]);
    expect(find.text('Take back your request for Low Tide?'), findsOneWidget);
    expect(ctx.isHighlighted('Keep'), isTrue);
    await ctx.press([right, select]);

    expect(ctx.askedSeerr, contains('DELETE /request/7'));
    expect(find.text('Taken back'), findsOneWidget);
    expect(find.text('Not in your library.'), findsOneWidget);
    expect(ctx.isHighlighted('Request'), isTrue);
    await ctx.finish();
  });

  group('on a phone', () {
    const phone = Size(390, 844);
    BroadButton? main(WidgetTester tester) => tester.widgetList<BroadButton>(find.byType(BroadButton)).firstOrNull;

    testWidgets('has asking for it as the one white button', (tester) async {
      final server = OutsideServer();
      final ctx = await openOutside(tester, server, phone: phone);
      ctx.services.hands!.useFinger();
      await ctx.settle();
      expect((main(tester)!.label, main(tester)!.isFocused), ('Request', true));
      expect(ctx.placeOf(find.byType(BroadButton)).width, phone.width - 32);
      expectTargets(tester);

      await ctx.fingers.tap(tester.getCenter(find.text('Request')));
      await ctx.settle();

      expect(server.sent, hasLength(1));
      expect(main(tester), isNull, reason: 'nobody opens the page to take it back');
      expect(find.text('Take back'), findsOneWidget);
      await ctx.finish();
    });

    testWidgets('has a yes to it as that button for whoever decides', (tester) async {
      final server = OutsideServer(
        permissions: 16 | 32,
        film: newMedia(2, requests: [newRequestAnswer(1, askerId: 2)]),
      );
      final ctx = await openOutside(tester, server, phone: phone);

      expect(main(tester)!.label, 'Approve');
      expect(find.text('Decline'), findsOneWidget);
      await ctx.finish();
    });
  });

  testWidgets('pressing twice asks once, and Back ends only the wait', (tester) async {
    final ctx = await openOutside(tester, OutsideServer());
    final answer = Completer<Object?>();
    ctx.server.answers['POST /api/v1/request'] = answer;

    await ctx.press([select, select]);
    await ctx.back();
    expect(ctx.isHighlighted('Request'), isTrue);
    answer.complete(newRequestAnswer(1));
    await ctx.settle();

    expect(ctx.server.to('/api/v1/request'), hasLength(1));
    expect(find.text('Requested. It has to be approved first'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('an answer from before the request does not stay', (tester) async {
    const path = 'GET /api/v1/tv/12';
    const moment = Duration(seconds: 5);
    Map<String, Object?> asked(List<int> seasons) => newMedia(2, requests: [newRequestAnswer(1, seasons: seasons)]);
    final server = OutsideServer(series: asked([1]));
    final ctx = await openOutside(tester, server, item: newOutsideSeries());
    final request = Completer<Object?>();
    ctx.server.answers['PUT /api/v1/request/7'] = request;
    await ctx.settle(titleRefresh - moment);
    await ctx.press([right, select, select, right, select]);
    await ctx.back();
    final page = ctx.server.answers[path]! as Object? Function(ApiRequest);
    final before = page(ctx.server.requests.first);
    final answer = Completer<Object?>();
    ctx.server.answers[path] = answer;

    // The page asks how it stands while the request is still on its way.
    await ctx.settle(moment);
    expect(ctx.askedSeerr.last, 'GET /tv/12');
    server.series = asked([1, 2, 3]);
    ctx.server.answers[path] = page;
    request.complete(newRequestAnswer(1, seasons: [1, 2, 3]));
    await ctx.settle();
    answer.complete(before);
    await ctx.settle();

    expect(find.text('Seasons 1–3 requested today. Waiting for approval.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('what nobody has to approve is asked about first', (tester) async {
    final server = OutsideServer(permissions: 32 | 256);
    final ctx = await openOutside(tester, server);

    await ctx.press([select]);
    expect(find.text('Request Low Tide?'), findsOneWidget);
    expect(find.text("It goes through right away. Nobody has to approve it."), findsOneWidget);
    expect(server.sent, isEmpty);
    await ctx.press([right, select]);
    expect(server.sent, isEmpty);

    await ctx.press([select, select]);
    expect(server.sent, hasLength(1));
    expect(find.text("Requested and approved"), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('4K is a choice where the server and the person can have it', (tester) async {
    final server = OutsideServer(permissions: 32 | 2048, settings: const {'movie4kEnabled': true});
    final ctx = await openOutside(tester, server);

    await ctx.press([select]);
    expect(find.text('It has to be approved first.'), findsOneWidget);
    await ctx.press([right]);
    expect(ctx.isHighlighted('Request in 4K'), isTrue);
    await ctx.press([select]);

    expect(server.sent, [
      {'mediaType': 'movie', 'mediaId': 11, 'is4k': true},
    ]);
    await ctx.finish();
  });

  testWidgets('someone who may only ask for 4K asks for that', (tester) async {
    final server = OutsideServer(permissions: 2048, settings: has4k);
    final ctx = await openOutside(tester, server);

    await ctx.press([select]);

    expect(server.sent, [
      {'mediaType': 'movie', 'mediaId': 11, 'is4k': true},
    ]);
    expect(find.text('Not in your library. The 4K version is requested.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('what was declined is asked about before it is asked for again', (tester) async {
    final server = OutsideServer(film: newMedia(1, requests: [newRequestAnswer(3)]));
    final ctx = await openOutside(tester, server);

    await ctx.press([select]);
    expect(find.text('Low Tide was declined. Request it again?'), findsOneWidget);
    await ctx.press([select]);

    expect(server.sent, hasLength(1));
    await ctx.finish();
  });

  testWidgets('after a no it says why, and looks how it stands now', (tester) async {
    final server = OutsideServer();
    final ctx = await openOutside(tester, server);
    server
      ..refusal = const ApiResponse(403, {'message': 'This media is blocklisted.'})
      ..film = newMedia(6);

    await ctx.press([select]);

    // In passing, and on the page.
    expect(find.text("This can't be requested on your server"), findsOneWidget);
    expect(find.text("This can't be requested on your server."), findsOneWidget);
    expect(ctx.buttons, ['More about this']);
    expect(ctx.isHighlighted('More about this'), isTrue);
    await ctx.finish();
  });

  testWidgets('what could not be passed on can be tried again by whoever decides', (tester) async {
    final server = OutsideServer(permissions: 2, film: newMedia(3, requests: [newRequestAnswer(4)]));
    final ctx = await openOutside(tester, server);

    await ctx.press([select]);

    expect(ctx.askedSeerr, contains('POST /request/7/retry'));
    expect(find.text('Approved. Whoever runs your server takes care of it.'), findsOneWidget);
    await ctx.finish();
  });

  group('seasons', () {
    testWidgets('are chosen in a window when there are several', (tester) async {
      final server = OutsideServer();
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      await ctx.press([select]);
      expect(find.text('Which seasons?'), findsOneWidget);
      await ctx.press([select, right, select]);

      expect(server.sent, [
        {
          'mediaType': 'tv',
          'mediaId': 12,
          'is4k': false,
          'seasons': [1, 2, 3],
        },
      ]);
      expect(find.text('Seasons 1–3 requested today. Waiting for approval.'), findsOneWidget);
      expect(ctx.isHighlighted('Take back'), isTrue);

      await ctx.press([select]);
      expect(find.text('Seasons 1–3'), findsOneWidget);
      await ctx.finish();
    });

    for (final (name, permissions, series) in [
      (
        'are chosen in 4K once all are requested',
        with4k,
        newMedia(
          3,
          requests: [
            newRequestAnswer(2, askerId: 2, seasons: [1, 2, 3]),
          ],
        ),
      ),
      ('are chosen in 4K by someone who may ask for nothing else', 4096, null),
    ]) {
      testWidgets(name, (tester) async {
        final server = OutsideServer(permissions: permissions, settings: has4k, series: series);
        final ctx = await openOutside(tester, server, item: newOutsideSeries());
        expect(ctx.buttons, ['Request in 4K…']);

        await ctx.press([select]);
        expect(find.text('Which seasons in 4K?'), findsOneWidget);
        expect(find.text('In 4K'), findsNothing);
        await ctx.press([select, right, select]);

        expect(server.sent, [
          {
            'mediaType': 'tv',
            'mediaId': 12,
            'is4k': true,
            'seasons': [1, 2, 3],
          },
        ]);
        await ctx.finish();
      });
    }

    testWidgets('start with the one that was pressed', (tester) async {
      final server = OutsideServer();
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      await ctx.press([down, right, select]);
      expect(find.text('Which seasons?'), findsOneWidget);
      await ctx.press([select]);

      expect(server.sent, [
        {
          'mediaType': 'tv',
          'mediaId': 12,
          'is4k': false,
          'seasons': [2],
        },
      ]);
      await ctx.finish();
    });

    testWidgets('have their number before a name of their own', (tester) async {
      final server = OutsideServer(seasonNames: const {3: 'Africa'});
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      expect(find.text('Season 3 · Africa'), findsOneWidget);
      await ctx.press([down, right, right, select]);
      expect(find.text('Season 3 · Africa'), findsNWidgets(2));
      await ctx.finish();
    });

    testWidgets('come to those that wait already, also when Back ended the wait for the answer', (tester) async {
      final server = OutsideServer(
        series: newMedia(
          2,
          requests: [
            newRequestAnswer(1, seasons: [1]),
          ],
        ),
      );
      final ctx = await openOutside(tester, server, item: newOutsideSeries());
      final answer = Completer<Object?>();
      ctx.server.answers['PUT /api/v1/request/7'] = answer;

      await ctx.press([right, select, select, right, select]);
      await ctx.back();
      expect(find.text('Season 1 requested today. Waiting for approval.'), findsOneWidget);
      final asked = newRequestAnswer(1, seasons: [1, 2, 3]);
      server.series = newMedia(2, requests: [asked]);
      answer.complete(asked);
      await ctx.settle();

      expect(find.text('Seasons 1–3 requested today. Waiting for approval.'), findsOneWidget);
      expect(ctx.buttons, ['Take back']);
      await ctx.finish();
    });

    testWidgets('are a question when there is only one', (tester) async {
      final server = OutsideServer(seasonCount: 1);
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      await ctx.press([select]);
      expect(find.text('Request Season 1 of Harbour Lights?'), findsOneWidget);
      await ctx.press([select]);

      expect(server.sent, hasLength(1));
      await ctx.finish();
    });

    testWidgets('are all or nothing on a server that takes only whole series', (tester) async {
      final server = OutsideServer(settings: const {'partialRequestsEnabled': false});
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      await ctx.press([select]);
      expect(find.text('Request Seasons 1–3 of Harbour Lights?'), findsOneWidget);
      expect(find.text('Your server only takes whole series.'), findsOneWidget);
      await ctx.press([select]);

      expect((server.sent.single! as Map<String, Object?>)['seasons'], [1, 2, 3]);
      await ctx.finish();
    });

    testWidgets('are not asked for when a whole series is more than someone may', (tester) async {
      final server = OutsideServer(
        settings: const {'partialRequestsEnabled': false},
        quota: const {
          'tv': {'limit': 5, 'used': 3},
        },
      );
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      await ctx.press([select]);
      expect(find.text("That's 3 seasons, and you have 2 left."), findsOneWidget);
      expect(ctx.isHighlighted('Cancel'), isTrue);
      await ctx.press([select]);

      expect(server.sent, isEmpty);
      await ctx.finish();
    });

    testWidgets('are preceded by which series it is, when only a person can tell', (tester) async {
      final server = OutsideServer(number: null);
      final ctx = await openOutside(tester, server, item: newOutsideSeries());

      await ctx.press([select]);
      expect(find.text('Which series is it?'), findsOneWidget);
      expect(find.text('2010 · A ferry never arrives.'), findsOneWidget);
      await ctx.shoot('series-match');
      await ctx.back();
      expect(find.text('Which seasons?'), findsNothing);

      await ctx.press([select]);
      await ctx.press([down, select]);
      expect(find.text('Which seasons?'), findsOneWidget);
      await ctx.press([select, right, select]);
      expect(server.sent.single, containsPair('tvdbId', 113));
      await ctx.finish();
    });

    final obstacles = [
      ('someone who may not ask', OutsideServer(permissions: 0), "Your account isn't allowed to do that"),
      (
        'a whole series that is kept from someone',
        OutsideServer(
          series: newMedia(5, serverId: 'kept', seasons: {1: 5, 2: 5, 3: 5}),
          policy: withTags,
        ),
        "It's on your server, but not shared with you.",
      ),
    ];
    for (final (name, server, reason) in obstacles) {
      testWidgets('say why not, for $name', (tester) async {
        final ctx = await openOutside(tester, server, item: newOutsideSeries());

        await ctx.press([down, select]);

        expect(find.text('Which seasons?'), findsNothing);
        expect(find.text(reason), findsWidgets);
        await ctx.finish();
      });
    }
  });

  group('while it is under way', () {
    int asked(TestContext ctx) => ctx.askedSeerr.where((path) => path == 'GET /movie/11').length;

    testWidgets('the page asks from time to time, as long as it is in front', (tester) async {
      final server = OutsideServer(
        film: newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]),
      );
      final ctx = await openOutside(tester, server);
      final first = asked(ctx);
      expect(tester.widget<ProgressLine>(find.byType(ProgressLine)).progress, closeTo(0.4, 0.001));

      server.film = newMedia(3, requests: [newRequestAnswer(2)]);
      await ctx.settle(titleRefresh);
      expect(asked(ctx), first + 1);
      expect(
        find.text("The download has ended. If all went well, it'll be in your library in a few minutes."),
        findsOneWidget,
      );
      await ctx.settle(titleRefresh);
      expect(find.textContaining('The download has ended.'), findsOneWidget);

      await ctx.press([select]);
      final before = asked(ctx);
      await ctx.settle(titleRefresh * 2);
      expect(asked(ctx), before);
      await ctx.finish();
    });

    testWidgets('the page asks nothing while nobody sees the app, and once they are back', (tester) async {
      final ctx = await openOutside(tester, OutsideServer(film: newMedia(3, requests: [newRequestAnswer(2)])));
      final first = asked(ctx);

      hideApp(tester);
      await ctx.settle(titleRefresh * 3);
      expect(asked(ctx), first);
      showApp(tester);
      await ctx.settle();

      expect(asked(ctx), first + 1);
      await ctx.finish();
    });

    testWidgets('a download that has ended is believed for half an hour', (tester) async {
      final server = OutsideServer(
        film: newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]),
      );
      final ctx = await openOutside(tester, server, phone: const Size(390, 844));
      server.film = newMedia(3, requests: [newRequestAnswer(2)]);

      await ctx.settle(importLimit - titleRefresh);
      expect(find.textContaining('The download has ended.'), findsOneWidget);
      await ctx.settle(titleRefresh * 3);

      expect(find.byType(OutsideScreen), findsOneWidget);
      expect(find.textContaining('The download has ended.'), findsNothing);
      await ctx.finish();
    });

    for (final (name, change) in [
      ('in the middle of it', {'timeLeft': '09:00:00'}),
      ('while it is paused', {'status': 'paused'}),
    ]) {
      testWidgets('a download that goes $name has not ended', (tester) async {
        final server = OutsideServer(
          film: newMedia(
            3,
            requests: [newRequestAnswer(2)],
            downloads: [
              {...halfThere, ...change},
            ],
          ),
        );
        final ctx = await openOutside(tester, server);

        server.film = newMedia(3, requests: [newRequestAnswer(2)]);
        await ctx.settle(titleRefresh);

        expect(find.textContaining('The download has ended.'), findsNothing);
        expect(find.byType(ProgressLine), findsNothing);
        await ctx.finish();
      });
    }

    testWidgets('an answer that comes after someone has left changes nothing', (tester) async {
      const path = 'GET /api/v1/movie/11';
      final server = OutsideServer(
        film: newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]),
      );
      final ctx = await openOutside(tester, server);
      final page = ctx.server.answers[path]! as Object? Function(ApiRequest);
      final answer = Completer<Object?>();
      ctx.server.answers[path] = answer;
      await ctx.settle(titleRefresh);
      await ctx.back();
      expect(find.byType(OutsideScreen), findsNothing);

      server.film = newMedia(3, requests: [newRequestAnswer(2)]);
      answer.complete(page(ctx.server.requests.first));
      await ctx.settle();

      expect(tester.takeException(), isNull);
      await ctx.finish();
    });

    testWidgets('nothing is asked about what is not', (tester) async {
      final ctx = await openOutside(tester, OutsideServer());
      final first = asked(ctx);

      await ctx.settle(titleRefresh * 2);

      expect(asked(ctx), first);
      await ctx.finish();
    });

    testWidgets('what arrives is offered, and not opened under the hand', (tester) async {
      final server = OutsideServer(
        film: newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]),
      );
      final ctx = await openOutside(tester, server);

      server
        ..film = newMedia(5, serverId: 'm1')
        ..library = [ours];
      await ctx.settle(titleRefresh);
      expect(find.text("It's in your library now."), findsOneWidget);
      expect(ctx.buttons, ['Open']);
      await ctx.press([select]);

      expect(find.byType(OutsideScreen), findsNothing);
      expect(tester.widget<DetailsScreen>(find.byType(DetailsScreen)).itemId, 'm1');
      await ctx.back();
      expect(find.byType(DetailsScreen), findsNothing);
      await ctx.finish();
    });

    testWidgets('what arrives while the service is away is offered as well, and asked about once', (tester) async {
      final server = OutsideServer(
        film: newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]),
      );
      final ctx = await openOutside(tester, server);
      final first = asked(ctx);

      ctx.server.answers['GET /api/v1/movie/11'] = const ServerUnreachable('away');
      server.library = [ours];
      await ctx.settle(titleRefresh);

      expect(asked(ctx), first + 1);
      expect(find.text("It's in your library now."), findsOneWidget);
      expect(find.text('Ida Berg'), findsOneWidget);
      expect(ctx.buttons, ['Open']);
      await ctx.finish();
    });
  });

  group('an age limit that comes meanwhile closes', () {
    for (final (name, server, item, keys, text) in [
      ('the page', OutsideServer(), newOutsideFilm(), const <LogicalKeyboardKey>[], 'Low Tide'),
      ('its story', OutsideServer(), newOutsideFilm(), [up, select], 'The sea goes out and does not come back.'),
      (
        'the story of someone in it',
        OutsideServer(),
        BaseItemDto.of(id: outsideId(OutsideKind.person, 21), type: BaseItemKind.person, name: 'Ida Berg'),
        [select],
        'She lives by the sea.',
      ),
      (
        'the question about a film',
        OutsideServer(settings: has4k, permissions: with4k),
        newOutsideFilm(),
        [select],
        'Request Low Tide?',
      ),
      ('the choice of seasons', OutsideServer(), newOutsideSeries(), [select], 'Which seasons?'),
      (
        'the question about a series that is only taken as a whole',
        OutsideServer(settings: const {'partialRequestsEnabled': false}),
        newOutsideSeries(),
        [select],
        'Request Seasons 1–3 of Harbour Lights?',
      ),
      ('which series it is', OutsideServer(number: null), newOutsideSeries(), [select], 'Which series is it?'),
      (
        'taking something back',
        OutsideServer(film: newMedia(2, requests: [newRequestAnswer(1)])),
        newOutsideFilm(),
        [select],
        'Take back your request for Low Tide?',
      ),
    ]) {
      testWidgets(name, (tester) async {
        final ctx = await openOutside(tester, server, item: item);
        await ctx.press(keys);
        expect(find.text(text), findsWidgets);

        ctx.limit();
        await ctx.settle();

        expect(find.text(text, skipOffstage: false), findsNothing);
        expect(find.byType(OutsideScreen, skipOffstage: false), findsNothing);
        await ctx.finish();
      });
    }
  });

  testWidgets('what is in the library has its own page', (tester) async {
    final ctx = await openOutside(tester, OutsideServer()..library = [ours]);

    expect(find.byType(OutsideScreen), findsNothing);
    expect(tester.widget<DetailsScreen>(find.byType(DetailsScreen)).itemId, 'm1');
    await ctx.back();
    expect(find.byType(OutsideScreen, skipOffstage: false), findsNothing);
    await ctx.finish();
  });

  testWidgets('without the service the page says so, and tries again', (tester) async {
    final server = OutsideServer();
    final ctx = await openOutside(tester, server, answers: {'GET /api/v1/movie/11': const ServerUnreachable('away')});
    expect(ctx.buttons, ['Try again']);

    ctx.server.answers['GET /api/v1/movie/11'] = server.answers['GET /api/v1/movie/11'];
    await ctx.settle(retryDelay * 2);

    expect(find.text('Not in your library.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('someone signed out can sign in again from here', (tester) async {
    final ctx = await openOutside(
      tester,
      OutsideServer(),
      answers: {
        'GET /QuickConnect/Enabled': false,
        'GET /api/v1/auth/me': const ApiResponse(403, {'status': 403, 'error': 'You do not have permission'}),
      },
    );
    expect(find.text('The service for requests wants you to sign in again'), findsOneWidget);

    expect(ctx.buttons, ['Try again', 'Sign in again']);
    await ctx.press([right, select]);

    expect(find.byType(RequestsPage), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a long name goes around who is watching on a phone that lies', (tester) async {
    final name = List.filled(60, 'Sea').join(' ');
    final ctx = await openOutside(
      tester,
      OutsideServer(),
      phone: const Size(844, 390),
      answers: {
        'GET /api/v1/movie/11': {'id': 11, 'title': name},
      },
    );

    final corner = tester.getRect(find.byKey(const ValueKey('corner')).last);
    expect(tester.getRect(find.text(name)).overlaps(corner), isFalse);
    await ctx.finish();
  });

  testWidgets('a title of which only the name is known has a page as well, with a way out', (tester) async {
    final ctx = await openOutside(
      tester,
      OutsideServer(),
      answers: {
        'GET /api/v1/movie/11': {'id': 11, 'title': 'Low Tide', 'mediaInfo': newMedia(6)},
      },
    );
    expect(ctx.buttons, ['Back']);

    await ctx.press([select]);

    expect(find.byType(OutsideScreen), findsNothing);
    await ctx.finish();
  });

  testWidgets('someone in it leads to what else they were in', (tester) async {
    final ctx = await openOutside(tester, OutsideServer());

    await ctx.press([down, select]);
    expect(find.text('Born 3 February 1980, 34 years old'), findsOneWidget);
    expect(ctx.buttons, ['More about this']);
    expect(ctx.isHighlighted('More about this'), isTrue);
    await ctx.press([select]);
    expect(find.text('She lives by the sea.'), findsOneWidget);
    await ctx.back();

    await ctx.press([down]);
    expect(find.text('High Water'), findsWidgets);
    await ctx.finish();
  });

  testWidgets('someone the library knows has their own page', (tester) async {
    final keeper = {
      'Id': 'p1',
      'Name': 'Ida Berg',
      'Type': 'Person',
      'ProviderIds': {'Tmdb': '21'},
    };
    final server = OutsideServer();
    final ctx = await openOutside(tester, server, answers: {'GET /Items/p1': keeper});
    server.library = [keeper];

    await ctx.press([down, select]);

    expect(tester.widget<PersonScreen>(find.byType(PersonScreen)).card.id, 'p1');
    await ctx.finish();
  });

  testWidgets('play starts the trailer, and never asks for anything', (tester) async {
    final server = OutsideServer();
    final ctx = TestContext(tester, server.answers);
    ctx.platform.otherApps = FakeApps();
    await ctx.connectSeerr();
    await ctx.start();
    await ctx.openPage(newOutsideFilm());
    expect(ctx.buttons, ['Request', 'Trailer']);

    await ctx.press([LogicalKeyboardKey.mediaPlayPause]);

    expect(ctx.platform.otherApps!.opened, [Uri.parse('https://www.youtube.com/watch?v=abc')]);
    expect(server.sent, isEmpty);
    await ctx.finish();
  });

  testWidgets('has no trailer once it is on a screen that lets no other app open', (tester) async {
    final server = OutsideServer();
    final ctx = TestContext(tester, server.answers);
    ctx.platform
      ..otherApps = FakeApps()
      ..car = FakeCar(CarState.away);
    await ctx.connectSeerr();
    await ctx.start();
    await ctx.openPage(newOutsideFilm());
    expect(ctx.buttons, ['Request', 'Trailer']);

    ctx.platform
      ..otherApps = null
      ..car!.state.value = CarState.moving;
    await ctx.settle();

    expect(ctx.buttons, ['Request']);
    await ctx.finish();
  });

  testWidgets('someone who may not play anything has no trailer either', (tester) async {
    final server = OutsideServer();
    final ctx = TestContext(tester, {
      ...server.answers,
      ...newSeerrAnswers(policy: const {'EnableMediaPlayback': false}),
    });
    ctx.platform.otherApps = FakeApps();
    await ctx.connectSeerr();
    await ctx.start();
    await ctx.openPage(newOutsideFilm());
    expect(ctx.buttons, ['Request']);

    await ctx.press([LogicalKeyboardKey.mediaPlayPause]);

    expect(ctx.platform.otherApps!.opened, isEmpty);
    await ctx.finish();
  });

  testWidgets('what a title is asked for from elsewhere shows on its page', (tester) async {
    final server = OutsideServer();
    final ctx = await openOutside(tester, server);
    server.film = newMedia(2, requests: [newRequestAnswer(1)]);

    await ctx.session.requests.getTitle(newOutsideFilm());
    await ctx.settle();

    expect(ctx.buttons, ['Take back']);
    await ctx.finish();
  });
}
