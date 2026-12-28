import 'dart:async';

import 'package:client/components/item_card.dart';
import 'package:client/components/shelf_row.dart';
import 'package:client/screens/details_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'home_view_test.dart' show highlighted, titles;
import 'music_server.dart';

const _resume = 'GET /UserItems/Resume';
const _latest = 'GET /Items/Latest';
const _file = 'home-s1-u1';

/// The names on the cards of a row, from the first one in sight.
List<String?> cardsOf(WidgetTester tester, String row) => [
  for (final card in tester.widgetList<ItemCard>(
    find.descendant(
      of: find.ancestor(of: find.text(row), matching: find.byType(CardShelf)),
      matching: find.byType(ItemCard),
    ),
  ))
    card.item.name,
];

Finder cardOf(String name) => find.byWidgetPredicate((widget) => widget is ItemCard && widget.item.name == name);

/// The films that are asked about, which are all still there.
Object? _seen(ApiRequest request) => newPage([
  for (final id in request.uri.queryParametersAll['ids'] ?? const <String>[]) {'Id': id, 'Type': 'Movie'},
]);

void main() {
  /// Opens the app once more, after a time when these films were begun. The server takes long to say what is in the rows
  /// now.
  Future<TestContext> open(
    WidgetTester tester, {
    List<int> begun = const [21, 22, 23],
    Size? window,
    Size? phone,
  }) async {
    final ctx = TestContext(tester, {
      'GET /Users/Me': {'Id': 'u1', 'Name': 'Zed', 'Policy': <String, Object?>{}},
      'GET /Items': _seen,
      _resume: newPage([...begun.map(newFilm)]),
      _latest: [for (var i = 1; i <= 12; i++) newFilm(i)],
    });
    await ctx.start(window: window, phone: phone);
    await ctx.settle(keptRowsDelay);
    await ctx.settle();
    await ctx.finish();
    ctx.server.answers[_resume] = Completer<Object?>();
    ctx.server.answers[_latest] = Completer<Object?>();
    await ctx.start(window: window, phone: phone);
    await ctx.settle(keptRowsPatience);
    return ctx;
  }

  void answer(TestContext ctx, String question, Object? body) =>
      (ctx.server.answers[question]! as Completer<Object?>).complete(body);

  for (final recalling in [true, false]) {
    testWidgets(
      'a removal stays out of the header and the saved row ${recalling ? "during recall" : "on a quick restart"}',
      (tester) async {
        final ctx = TestContext(tester, {
          'GET /Users/Me': {'Id': 'u1', 'Name': 'Zed', 'Policy': <String, Object?>{}},
          'GET /Items': _seen,
          _resume: newPage([newFilm(1), newFilm(2)]),
          _latest: [newFilm(1), newFilm(3)],
          'PUT /everyfin/api/watching/1/removed/m1': {'state': 'removed', 'changed': true},
        });
        await ctx.start();
        await ctx.settle(keptRowsDelay);
        await ctx.settle();
        expect(ctx.platform.spare.files[_file], isNotNull);
        ctx.server.answers[_resume] = Completer<Object?>();
        ctx.server.answers[_latest] = Completer<Object?>();
        if (recalling) {
          await ctx.finish();
          final seen = ctx.server.answers['GET /Items'] = Completer<Object?>();
          await ctx.start();
          await ctx.settle(keptRowsPatience);
          expect(ctx.session.home.shelves.lead.value, isNull);
          final change = ctx.session.watching.remove('m1');
          await ctx.settle();
          await change;
          seen.complete(newPage([newFilm(1), newFilm(2), newFilm(3)]));
        } else {
          final change = ctx.session.watching.remove('m1');
          await ctx.settle();
          await change;
          await ctx.finish();
          await ctx.start();
        }
        await ctx.settle(keptRowsPatience);
        expect(ctx.session.home.shelves.lead.value?.item?.id, 'm2');
        expect(cardsOf(tester, 'Continue watching'), ['Film 2']);
        expect(cardsOf(tester, 'New in Films'), contains('Film 1'));
        await ctx.finish();
      },
    );
  }

  testWidgets('are there before the server has said what is in them, and can be used', (tester) async {
    final ctx = await open(tester);

    expect(titles(tester), ['Continue watching', 'New in Films']);
    expect(highlighted(tester), 'Film 21');
    await ctx.press([right, select]);
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(find.text('Film 22'), findsWidgets);
    await ctx.finish();
  });

  testWidgets('leave the highlight on its title when others come before it, and let go of those that have left', (
    tester,
  ) async {
    final ctx = await open(tester);
    await ctx.press([right]);
    expect(highlighted(tester), 'Film 22');

    answer(ctx, _resume, newPage([newFilm(30), newFilm(31), newFilm(22), newFilm(23)]));
    await ctx.settle();

    expect(highlighted(tester), 'Film 22');
    expect(cardsOf(tester, 'Continue watching'), isNot(contains('Film 21')));
    await ctx.press([left]);
    expect(highlighted(tester), 'Film 31');
    await ctx.finish();
  });

  group('A press right after they have changed', () {
    void expectOpen(String name) {
      expect(find.byType(DetailsScreen), findsOneWidget);
      expect(find.text(name), findsWidgets);
    }

    Future<void> change(TestContext ctx, List<int> begun) async {
      answer(ctx, _resume, newPage([...begun.map(newFilm)]));
      await ctx.tester.pump();
      await ctx.tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('opens the title that had the highlight, though it has left', (tester) async {
      final ctx = await open(tester);
      await change(ctx, const [22, 23]);
      expect(highlighted(tester), 'Film 22');

      await ctx.press([select]);

      expectOpen('Film 21');
      await ctx.finish();
    });

    testWidgets('opens what was beside that one, for whoever goes there first', (tester) async {
      final ctx = await open(tester);
      await change(ctx, const [23, 24]);

      await tester.sendKeyEvent(right);
      await ctx.press([select]);

      expectOpen('Film 22');
      await ctx.finish();
    });

    testWidgets('opens what the key went down on', (tester) async {
      final ctx = await open(tester);
      await tester.sendKeyDownEvent(select);
      await change(ctx, const [22, 23]);
      await tester.sendKeyUpEvent(select);
      await ctx.settle();

      expectOpen('Film 21');
      await ctx.finish();
    });

    testWidgets('opens the title that had the highlight, though its row has left', (tester) async {
      final ctx = await open(tester);
      await change(ctx, const []);
      expect(titles(tester), ['New in Films']);

      await ctx.press([select]);

      expectOpen('Film 21');
      await ctx.finish();
    });

    testWidgets('opens the card that was under the mouse or the finger', (tester) async {
      final ctx = await open(tester, window: const Size(1280, 800));
      final place = tester.getCenter(cardOf('Film 22'));
      await change(ctx, const [30, 21, 22, 23]);
      expect(tester.getCenter(cardOf('Film 22')), isNot(place));

      await tester.tapAt(place);
      await ctx.settle();

      expectOpen('Film 22');
      await ctx.finish();
    });

    testWidgets('does nothing where another row has come under the finger', (tester) async {
      final ctx = await open(tester, begun: const [21], phone: const Size(390, 844));
      final place = tester.getCenter(cardOf('Film 1'));
      await change(ctx, const [21, 22, 23]);
      expect(tester.getRect(cardOf('Film 22')).contains(place), isTrue);

      await tester.tapAt(place);
      await ctx.settle();
      expect(ctx.platform.player.sessions, isEmpty);

      await tester.tapAt(place);
      await ctx.settle();
      expect(ctx.platform.player.sessions, isNotEmpty);
      await ctx.finish();
    });

    testWidgets('and a little later is for what is there now', (tester) async {
      final ctx = await open(tester);
      await change(ctx, const [22, 23]);
      await ctx.settle();

      await ctx.press([select]);

      expectOpen('Film 22');
      await ctx.finish();
    });
  });

  group('A song in the row of a playlist', () {
    const playlist = <String, Object?>{'Id': 'list', 'Name': 'Sunday', 'Type': 'Playlist'};

    /// Opens the app once more, after a time when the playlist had the first three songs. It has the songs [since] now,
    /// but its row has yet to hear that.
    Future<TestContext> open(WidgetTester tester, {required List<int> since}) async {
      var songs = const [1, 2, 3];
      final ctx = TestContext(tester, {
        ...MusicServer().all(),
        'GET /Users/Me': {'Id': 'u1', 'Name': 'Zed', 'Policy': <String, Object?>{}},
        'GET /Items': _seen,
        _latest: const <Object?>[],
        'GET /Items/list': playlist,
        'GET /Playlists/list/Items': (ApiRequest _) => newPage([...songs.map(newSong)]),
      });
      await ctx.start();
      ctx.session.home.rows.pin(const BaseItemDto(playlist));
      await ctx.settle();
      await ctx.settle(keptRowsDelay);
      await ctx.settle();
      await ctx.finish();
      songs = since;
      ctx.server.answers['GET /Items/list'] = Completer<Object?>();
      await ctx.start();
      await ctx.settle(keptRowsPatience);
      expect(cardsOf(tester, 'Sunday'), ['Song 1', 'Song 2', 'Song 3']);
      return ctx;
    }

    void expectQueue(TestContext ctx, List<String> songs, {required String playing}) {
      final QueueState(:entries, :current) = ctx.session.player.queue.state.value;
      expect([for (final entry in entries) entry.item.id], songs);
      expect(current?.item.id, playing);
    }

    testWidgets('starts the playlist there, though others have come before it', (tester) async {
      final ctx = await open(tester, since: const [4, 5, 1, 2, 3]);

      await ctx.press([right, select]);

      expectQueue(ctx, ['s4', 's5', 's1', 's2', 's3'], playing: 's2');
      await ctx.finish();
    });

    testWidgets('plays by itself when it has left the playlist', (tester) async {
      final ctx = await open(tester, since: const [1, 3]);

      await ctx.press([right, select]);

      expectQueue(ctx, ['s2'], playing: 's2');
      await ctx.finish();
    });

    testWidgets('starts the playlist there as well when the row changes under the press', (tester) async {
      final ctx = await open(tester, since: const [2, 3, 5]);
      answer(ctx, 'GET /Items/list', playlist);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(highlighted(tester), 'Song 2');

      await tester.sendKeyEvent(right);
      await ctx.press([select]);

      expectQueue(ctx, ['s2', 's3', 's5'], playing: 's2');
      await ctx.finish();
    });
  });

  testWidgets('are not read before somebody has given their PIN', (tester) async {
    final ctx = await open(tester);
    await ctx.finish();
    final accounts = ctx.services.accounts;
    await accounts.update(accounts.active.value!, (known) => known.copyWith(pin: () => '1234', isPinAlwaysAsked: true));
    ctx.services.preferences.isAskingWho.value = true;
    ctx.platform.spare.reads.clear();
    ctx.server.requests.clear();

    final again = TestContext(tester, ctx.server.answers);
    ctx.platform.store.values.forEach((key, value) => again.platform.store.values[key] = value);
    again.platform.spare.files.addAll(ctx.platform.spare.files);
    await again.start(isSignedIn: false);
    await again.press([select]);
    expect(find.byType(HomeShell), findsNothing);
    expect(again.platform.spare.reads, isEmpty);
    expect(again.server.to('/Items'), isEmpty);

    await again.type('1234');
    await again.settle(keptRowsPatience);
    expect(again.platform.spare.reads, [_file]);
    expect(titles(tester), ['Continue watching', 'New in Films']);
    await again.finish();
  });

  testWidgets('go with whoever signs out or is removed, and those of others stay', (tester) async {
    final ctx = await open(tester);
    final spare = ctx.platform.spare;
    final accounts = ctx.services.accounts;
    final other = Account(serverId: 's1', serverName: 'Home', userId: 'u2', userName: 'Amy', token: 't2');
    spare.files['home-s1-u2'] = spare.files[_file]!;
    await accounts.signIn(other, address: Uri.parse('http://server'));
    await ctx.settle();
    expect(spare.files.keys, unorderedEquals([_file, 'home-s1-u2']));

    await accounts.remove(accounts.find('s1/u1')!);
    await ctx.settle();
    expect(spare.files.keys, ['home-s1-u2']);

    await ctx.session.signOut();
    await ctx.settle();
    expect(spare.files, isEmpty);
    await ctx.finish();
  });
}
