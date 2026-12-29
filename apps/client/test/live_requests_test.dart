import 'dart:async';

import 'package:client/components/button_row.dart';
import 'package:client/screens/open_item.dart';
import 'package:client/screens/requests/outside_screen.dart';
import 'package:client/screens/screensaver.dart';
import 'package:core/core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'outside.dart';
import 'outside_server.dart';
import 'seerr_server.dart';

const _turn = Duration(seconds: 15);
const _film = 'GET /api/v1/movie/11';

Map<String, Object?> _here(bool series) => {
  'Id': 'ours',
  'Name': series ? 'Harbour Lights' : 'Low Tide',
  'Type': series ? 'Series' : 'Movie',
  'ProviderIds': {'Tmdb': series ? '12' : '11'},
};

void main() {
  for (final plugin in [false, true]) {
    for (final auto in [false, true]) {
      for (final series in [false, true]) {
        final what = series ? 'a season' : 'a film';
        final how = plugin ? 'through the plugin' : 'directly';
        final approval = auto ? 'without' : 'with';
        testWidgets('after asking for $what $how $approval approval the remote can lie still', (tester) async {
          final server = OutsideServer(permissions: auto ? 32 | 128 : 32, seasonCount: 1);
          final path = '${plugin ? throughServer : ''}/api/v1';
          final title = '$path/${series ? 'tv/12' : 'movie/11'}';
          Map<String, Object?> request(int status) => {
            ...newRequestAnswer(status, seasons: [if (series) 1]),
            if (plugin) 'requestedBy': {'id': 1},
          };
          void show(int status, {int? done}) {
            final media = {
              ...newMedia(
                status,
                requests: [request(status == 2 ? 1 : 2)],
                downloads: [
                  if (done != null)
                    {
                      ...halfThere,
                      'sizeLeft': 100 - done,
                      'timeLeft': done < 60 ? '00:02:00' : '00:01:00',
                      if (series) 'episode': {'seasonNumber': 1, 'episodeNumber': 1},
                    },
                ],
              ),
              if (plugin) 'seerrStatus': status,
            };
            if (series) {
              server.series = media;
            } else {
              server.film = media;
            }
          }

          final ctx = TestContext(tester, {
            if (plugin) ...newServerAnswers(permissions: server.permissions),
            for (final entry in server.answers.entries) entry.key.replaceFirst('/api/v1', path): entry.value,
            'POST $path/request': (ApiRequest sent) {
              expect((sent.body! as Map)['seasons'], series ? [1] : null);
              show(auto ? 3 : 2);
              return ApiResponse(201, request(auto ? 2 : 1));
            },
          });
          if (!plugin) {
            await ctx.connectSeerr();
          }
          await ctx.start();
          await ctx.openPage(series ? newOutsideSeries() : newOutsideFilm());
          await ctx.press([select, if (auto || series) select]);
          expect(ctx.server.to('$path/request'), hasLength(1));

          int asked() => ctx.server.to(title).length;
          Future<void> oneSlowTurn() async {
            final before = asked();
            await ctx.settle(_turn);
            expect(asked(), before);
            await ctx.settle(_turn);
            expect(asked(), before + 1);
          }

          if (!auto) {
            expect(ctx.isHighlighted('Take back'), isTrue);
            show(3);
            await oneSlowTurn();
          }
          expect(find.textContaining(series ? 'Season 1 is approved' : 'Approved.'), findsOneWidget);
          final place = tester.getTopLeft(find.byType(ButtonRow).first);
          for (final done in [0, 23, 60, 100]) {
            show(3, done: done);
            if (done == 0) {
              await oneSlowTurn();
            } else {
              await ctx.settle(_turn);
            }
            expect(find.textContaining(done == 100 ? 'Getting ready' : '$done%'), findsWidgets);
            expect(tester.getTopLeft(find.byType(ButtonRow).first), place);
          }
          server.library = [_here(series)];
          show(5);
          await ctx.settle(_turn);
          expect(ctx.isHighlighted('Open'), isTrue);
          final last = asked();
          await ctx.settle(_turn * 4);
          expect(asked(), last);
          await ctx.finish();
        });
      }
    }
  }

  for (final failure in ['fails', 'times out', 'still says it is free']) {
    testWidgets('the first look after asking $failure and the page tries again', (tester) async {
      final server = OutsideServer();
      final ctx = await openOutside(tester, server);
      final page = ctx.server.answers[_film]! as Object? Function(ApiRequest);
      ctx.server.answers[_film] = switch (failure) {
        'fails' => const ServerUnreachable('away'),
        'times out' => Completer<Object?>(),
        _ => page(ctx.server.requests.first),
      };
      await ctx.press([select]);
      ctx.server.answers[_film] = page;
      await ctx.settle(const Duration(seconds: 61));
      expect(ctx.isHighlighted('Take back'), isTrue);
      expect(server.sent, hasLength(1));
      await ctx.finish();
    });
  }

  for (final (name, old) in [('free', null), ('declined', 6), ('declined before the change', 7)]) {
    testWidgets('a new request outlasts repeated answers saying $name', (tester) async {
      final previous = newMedia(
        1,
        requests: [
          if (old != null) {...newRequestAnswer(3), 'id': old, 'updatedAt': DateTime(2014).toUtc().toIso8601String()},
        ],
      );
      final server = OutsideServer(film: previous);
      final ctx = await openOutside(tester, server);
      final page = ctx.server.answers[_film]! as Object? Function(ApiRequest);
      ctx.server.answers[_film] = page(ctx.server.requests.first);
      await ctx.press([select, if (old != null) select]);
      expect(server.sent, hasLength(1));
      await ctx.settle(requestRefresh * 3);

      ctx.server.answers[_film] = page;
      server.film = newMedia(3, downloads: [halfThere]);
      await ctx.settle(requestRefresh);
      expect(find.textContaining('On its way: 40%'), findsOneWidget);
      await ctx.finish();
    });
  }

  testWidgets('a decline of the new request ends the wait', (tester) async {
    final server = OutsideServer();
    final ctx = await openOutside(tester, server);
    server.refusal = ApiResponse(201, newRequestAnswer(1));
    await ctx.press([select]);
    server.film = newMedia(1, requests: [newRequestAnswer(3)]);
    await ctx.settle(requestRefresh);
    expect(find.text('Request again'), findsOneWidget);
    final asked = ctx.server.to('/api/v1/movie/11').length;
    await ctx.settle(requestRefresh * 3);
    expect(ctx.server.to('/api/v1/movie/11'), hasLength(asked));
    await ctx.finish();
  });

  testWidgets('an earlier season on the server does not end the wait for season three', (tester) async {
    final server = OutsideServer(
      series: newMedia(4, serverId: 'kept', seasons: {1: 5}),
      policy: withTags,
    );
    final ctx = await openOutside(tester, server, item: newOutsideSeries());
    final sent = newRequestAnswer(1, seasons: [3]);
    server.refusal = ApiResponse(201, sent);
    await ctx.press([down, right, right, select, select]);
    expect((server.sent.single! as Map)['seasons'], [3]);
    int reads() => ctx.server.to('/api/v1/tv/12').length;
    final before = reads();
    await ctx.settle(requestRefresh);
    expect(reads(), before + 1);
    await ctx.settle(requestRefresh);
    expect(reads(), before + 2);
    server.series = newMedia(4, serverId: 'kept', seasons: {1: 5}, requests: [sent]);
    await ctx.settle(requestRefresh);
    expect(reads(), before + 3);
    expect(ctx.buttons, contains('Take back'));
    await ctx.press([up]);
    expect(find.textContaining('Season 3 requested today.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('using and returning the last request changes the previous film without asking for it', (tester) async {
    final quota = {'limit': 2, 'used': 1};
    final server = OutsideServer(quota: {'movie': quota});
    final other = BaseItemDto.of(id: outsideId(OutsideKind.film, 13), type: BaseItemKind.movie, name: 'High Water');
    final ctx = await openOutside(
      tester,
      server,
      answers: {
        'GET /api/v1/movie/13': (ApiRequest _) => {'id': 13, 'title': other.name, 'mediaInfo': server.film},
      },
    );
    Future<void> openOther() async {
      openItem(tester.element(find.byType(OutsideScreen)), other);
      await ctx.settle();
    }

    final reads = ctx.server.to('/api/v1/movie/11').length;
    expect(find.textContaining('1 of 2 film requests left'), findsOneWidget);
    await openOther();
    final before = ctx.server.to('/api/v1/user/1/quota').length;
    quota['used'] = 2;
    await ctx.press([select]);
    expect(ctx.server.to('/api/v1/user/1/quota'), hasLength(before + 1));
    await ctx.back();
    expect(find.text("You've used your 2 film requests."), findsOneWidget);
    expect(ctx.buttons, isNot(contains('Request')));

    await openOther();
    quota['used'] = 1;
    await ctx.press([select, right, select]);
    await ctx.back();
    expect(find.textContaining('1 of 2 film requests left'), findsOneWidget);
    expect(ctx.buttons, contains('Request'));
    await ctx.settle(requestRefresh * 2);
    expect(ctx.server.to('/api/v1/movie/11'), hasLength(reads));
    await ctx.finish();
  });

  testWidgets('pulling down on a request asks for the title again', (tester) async {
    final server = OutsideServer(film: newMedia(2));
    final ctx = await openOutside(tester, server, phone: const Size(390, 844));
    server.film = newMedia(3, downloads: [halfThere]);
    await ctx.fingers.pull(const Offset(200, 400), const Offset(200, 620));
    await ctx.settle();
    expect(find.textContaining('On its way: 40%'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('asking for a season does not start checking a free film', (tester) async {
    final ctx = await openOutside(tester, OutsideServer());
    final asked = ctx.server.to('/api/v1/movie/11').length;
    await ctx.session.requests.ask(OutsideTitle(item: newOutsideSeries()), is4k: false, seasons: [1]);
    await ctx.settle(requestRefresh * 3);
    expect(ctx.server.to('/api/v1/movie/11'), hasLength(asked));
    await ctx.finish();
  });

  testWidgets('two slow searches for one film give one answer and Open', (tester) async {
    final server = OutsideServer(film: newMedia(3, downloads: [halfThere]));
    final ctx = await openOutside(tester, server);
    final page = ctx.server.answers[_film]! as Map<String, Object?> Function(ApiRequest);
    ctx.server.answers[_film] = {...page(ctx.server.requests.first), 'originalTitle': 'La mer'};
    final names = <String?>[];
    ctx.server.answers['GET /Items'] = (ApiRequest request) async {
      final name = request.uri.queryParameters['searchTerm'];
      if (name == null) {
        return newPage([]);
      }
      names.add(name);
      await Future<void>.delayed(const Duration(seconds: 25));
      return newPage([if (name == 'La mer') _here(false)]);
    };
    final asked = ctx.server.to('/api/v1/movie/11').length;
    await ctx.settle(_turn + const Duration(seconds: 55));
    expect(names, ['Low Tide', 'La mer']);
    expect(ctx.server.to('/api/v1/movie/11'), hasLength(asked + 1));
    expect(ctx.isHighlighted('Open'), isTrue);
    await ctx.finish();
  });

  testWidgets('a queued file with an estimate disappears without getting ready', (tester) async {
    final server = OutsideServer(
      film: newMedia(
        3,
        downloads: [
          {...halfThere, 'sizeLeft': 100, 'status': 'queued'},
        ],
      ),
    );
    final ctx = await openOutside(tester, server);
    server.film = newMedia(3, requests: [newRequestAnswer(2)]);
    await ctx.settle(_turn);
    expect(find.textContaining('Getting ready'), findsNothing);
    expect(find.textContaining('Approved.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a 4K import keeps its time and pace when the file leaves the queue', (tester) async {
    final server = OutsideServer(
      film: newMedia(
        1,
        status4k: 3,
        downloads4k: [
          {...halfThere, 'sizeLeft': 0},
        ],
      ),
    );
    final ctx = await openOutside(tester, server);
    expect(find.textContaining('In 4K · Getting ready. You can watch it in about 2 minutes'), findsOneWidget);
    await ctx.settle(_turn * 4);
    server.film = newMedia(1, status4k: 3, requests: [newRequestAnswer(2, is4k: true)]);
    await ctx.settle(_turn);
    expect(find.textContaining('In 4K · Getting ready. You can watch it in about a minute'), findsOneWidget);
    final asked = ctx.server.to('/api/v1/movie/11').length;
    await ctx.settle(_turn * 3);
    expect(ctx.server.to('/api/v1/movie/11'), hasLength(asked + 3));
    expect(find.textContaining('In 4K · Getting ready.'), findsOneWidget);
    expect(find.textContaining('You can watch'), findsNothing);
    await ctx.finish();
  });

  testWidgets('the library can catch up after Seerr says it has arrived', (tester) async {
    final server = OutsideServer(film: newMedia(3, downloads: [halfThere]));
    final ctx = await openOutside(tester, server);
    server.film = newMedia(5);
    await ctx.settle(_turn * 4);
    expect(find.textContaining('It has arrived.'), findsOneWidget);
    server.library = [_here(false)];
    await ctx.settle(_turn * 4);
    expect(ctx.isHighlighted('Open'), isTrue);
    await ctx.finish();
  });

  testWidgets('an old approval waits a minute, then a download only fifteen seconds', (tester) async {
    final server = OutsideServer(
      film: newMedia(
        3,
        requests: [
          {...newRequestAnswer(2), 'updatedAt': DateTime(2014).toUtc().toIso8601String()},
        ],
      ),
    );
    final ctx = await openOutside(tester, server);
    int asked() => ctx.server.to('/api/v1/movie/11').length;
    final before = asked();
    server.film = newMedia(3, downloads: [halfThere]);
    await ctx.settle(_turn * 3);
    expect(asked(), before);
    await ctx.settle(_turn);
    expect(asked(), before + 1);
    await ctx.settle(_turn);
    expect(asked(), before + 2);
    await ctx.finish();
  });

  testWidgets('a slow series holds up no countdown and is only asked for once', (tester) async {
    final server = OutsideServer(
      series: newMedia(
        3,
        downloads: [
          {
            ...halfThere,
            'timeLeft': '00:01:20',
            'episode': {'seasonNumber': 1, 'episodeNumber': 1},
          },
        ],
      ),
    );
    final ctx = await openOutside(tester, server, item: newOutsideSeries());
    final before = ctx.server.to('/api/v1/user/1/quota').length;
    final page = ctx.server.answers['GET /api/v1/tv/12'];
    ctx.server.answers['GET /api/v1/tv/12'] = Completer<Object?>();
    expect(find.textContaining('in about 4 minutes, at'), findsOneWidget);
    await ctx.settle(const Duration(seconds: 32));
    expect(find.textContaining('in about 3 minutes, at'), findsOneWidget);
    expect(ctx.server.to('/api/v1/user/1/quota'), hasLength(before + 1));
    ctx.server.answers['GET /api/v1/tv/12'] = page;
    server.library = [_here(true)];
    await ctx.settle(const Duration(seconds: 31));
    expect(ctx.isHighlighted('Open'), isTrue);
    await ctx.finish();
  });

  testWidgets('the progress changes at once but a screen reader hears it at most once a minute', (tester) async {
    final server = OutsideServer(film: newMedia(3, downloads: [halfThere]));
    final ctx = await openOutside(tester, server);
    String heard() => tester.getSemantics(find.textContaining('On its way:')).label;
    expect(heard(), contains('40%'));
    server.film = newMedia(
      3,
      downloads: [
        {...halfThere, 'sizeLeft': 40},
      ],
    );
    await ctx.settle(_turn);
    expect(find.textContaining('60%'), findsOneWidget);
    expect(heard(), contains('40%'));
    await ctx.settle(_turn * 3);
    expect(heard(), contains('60%'));
    expect(heard(), contains('in about 7 minutes'));
    await ctx.finish();
  });

  testWidgets('a screen reader hears at once that it was approved, and that it is on its way', (tester) async {
    final server = OutsideServer(film: newMedia(2, requests: [newRequestAnswer(1)]));
    final ctx = await openOutside(tester, server);
    String heard(String text) => tester.getSemantics(find.textContaining(text)).label;
    expect(heard('waiting for approval'), contains('waiting for approval'));
    server.film = newMedia(3, requests: [newRequestAnswer(2)]);
    await ctx.settle(requestRefresh);
    expect(heard('Approved'), contains('Approved'));
    server.film = newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]);
    await ctx.settle(requestRefresh);
    expect(heard('On its way:'), contains('40%'));
    await ctx.finish();
  });

  testWidgets('a decision and a download can both come while a question covers the page', (tester) async {
    final server = OutsideServer(film: newMedia(2, requests: [newRequestAnswer(1)]));
    final ctx = await openOutside(tester, server);
    await ctx.press([select]);
    expect(ctx.isHighlighted('Keep'), isTrue);
    int asked() => ctx.server.to('/api/v1/movie/11').length;
    final before = asked();
    server.film = newMedia(3, requests: [newRequestAnswer(2)], downloads: [halfThere]);
    await ctx.settle(_turn * 5);
    expect(asked(), before);
    await ctx.press([select]);
    expect(asked(), before + 1);
    expect(find.textContaining('On its way: 40%'), findsOneWidget);
    await ctx.settle(_turn);
    expect(asked(), before + 2);
    await ctx.finish();
  });

  testWidgets('a gap between approval and finding the file does not end the wait', (tester) async {
    final server = OutsideServer(film: newMedia(3, requests: [newRequestAnswer(2)]));
    final ctx = await openOutside(tester, server);
    server.film = newMedia(1);
    await ctx.settle(_turn * 2);
    server.film = newMedia(3, downloads: [halfThere]);
    await ctx.settle(_turn * 2);
    expect(find.textContaining('On its way: 40%'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the file leaving the queue does not restart the two minutes', (tester) async {
    final server = OutsideServer(
      film: newMedia(
        3,
        downloads: [
          {...halfThere, 'sizeLeft': 0},
        ],
      ),
    );
    final ctx = await openOutside(tester, server);
    expect(find.textContaining('Getting ready. You can watch it in about 2 minutes'), findsOneWidget);
    await ctx.settle(_turn * 4);
    server.film = newMedia(3, requests: [newRequestAnswer(2)]);
    await ctx.settle(_turn);
    expect(find.textContaining('Getting ready. You can watch it in about a minute'), findsOneWidget);
    await ctx.settle(_turn * 3);
    expect(find.text('Getting ready.'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Open does not replace a button under a finger', (tester) async {
    final server = OutsideServer(film: newMedia(3, downloads: [halfThere]));
    final ctx = await openOutside(tester, server, phone: const Size(390, 844));
    final button = find.text('More about this');
    final place = tester.getCenter(button);
    final finger = await ctx.fingers.touch(place);
    server.library = [_here(false)];
    await ctx.settle(_turn);
    expect(find.text('Open'), findsNothing);
    expect(tester.getCenter(button), place);
    await finger.cancel();
    await ctx.settle();
    expect(find.text('Open'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the first and last episode and the seasons that wait fit above the buttons', (tester) async {
    final server = OutsideServer(
      series: newMedia(
        3,
        requests: [
          newRequestAnswer(1, seasons: [1, 2]),
          newRequestAnswer(2, askerId: 2, seasons: [3]),
        ],
        downloads: [
          for (final number in [1, 2])
            {
              ...halfThere,
              'downloadId': '$number',
              'timeLeft': '00:0$number:00',
              'episode': {'seasonNumber': 3, 'episodeNumber': number},
            },
        ],
      ),
    );
    final ctx = await openOutside(tester, server, item: newOutsideSeries());
    final sentence = find.textContaining('Seasons 1–2 requested today.');
    expect(find.textContaining('in about 3 minutes'), findsWidgets);
    expect(find.textContaining('in about 4 minutes'), findsWidgets);
    expect(tester.renderObject<RenderParagraph>(sentence).didExceedMaxLines, isFalse);
    await ctx.finish();
  });

  testWidgets('the screensaver covers the page and waking it catches up once', (tester) async {
    final server = OutsideServer(film: newMedia(3, downloads: [halfThere]));
    final ctx = await openOutside(tester, server);
    int asked() => ctx.server.to('/api/v1/movie/11').length;
    final first = asked();
    await ctx.settle(const Duration(minutes: 5, seconds: 5));
    expect(find.byType(Screensaver), findsOneWidget);
    expect(asked(), greaterThan(first));
    final before = asked();
    server.library = [_here(false)];
    await ctx.settle(const Duration(minutes: 2));
    expect(asked(), before);
    await ctx.press([select]);
    expect(asked(), before + 1);
    expect(ctx.isHighlighted('Open'), isTrue);
    await ctx.finish();
  });
}
