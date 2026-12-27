import 'dart:async';

import 'package:client/components/item_card.dart';
import 'package:client/screens/details/person_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

const _person = <String, Object?>{
  'Id': 'p1',
  'Name': 'Ada Moor',
  'Type': 'Person',
  'Overview': 'Grew up by the sea.',
  'PremiereDate': '1950-03-05T00:00:00Z',
  'EndDate': '2001-03-04T00:00:00Z',
  'ProductionLocations': ['Bergen'],
};

const _nothing = 'There is nothing of theirs on this server';

final _songs = [
  for (var i = 1; i <= 3; i++)
    {'Id': 'a$i', 'Name': 'Song $i', 'Type': 'Audio', 'MediaType': 'Audio', 'AlbumId': 'album$i'},
];

/// Opens a film with this person in it, and then their page. They have [others] of other kinds too.
Future<TestContext> _open(
  WidgetTester tester, {
  int films = 2,
  bool canPlay = true,
  Map<String, List<Map<String, Object?>>> others = const {},
}) async {
  final ctx = await TestContext.onPageOf(
    tester,
    newFilm(
      1,
      extra: const {
        'People': [
          {'Id': 'p1', 'Name': 'Ada Moor', 'Type': 'Actor', 'Role': 'The keeper'},
          {'Id': 'p1', 'Name': 'Ada Moor', 'Type': 'Director'},
        ],
      },
    ),
    {
      'GET /Users/Me': {
        'Id': 'u1',
        'Policy': {'EnableMediaPlayback': canPlay},
      },
      'GET /Items/p1': _person,
      'GET /Items': (ApiRequest request) {
        final query = request.uri.queryParameters;
        return switch (query['includeItemTypes']) {
          _ when query['personIds'] != 'p1' => newPage(const []),
          'Movie' => newPage([for (var i = 1; i <= films && i <= 20; i++) newFilm(i)], total: films),
          final kind => newPage(others[kind] ?? const []),
        };
      },
    },
  );
  // The choice of audio is in between for those who can play it.
  await ctx.press([down, if (canPlay) down]);
  return ctx;
}

void main() {
  testWidgets('shows who someone is, and what they are in', (tester) async {
    final ctx = await _open(tester);
    expect(find.text('The keeper / Director'), findsOneWidget);

    await ctx.press([select]);

    expect(find.byType(PersonScreen), findsOneWidget);
    expect(find.text('Born 5 March 1950'), findsOneWidget);
    expect(find.text('From Bergen'), findsOneWidget);
    expect(find.text('Died 4 March 2001, aged 50'), findsOneWidget);
    expect(find.text('Films'), findsOneWidget);
    expect(find.text('Series'), findsNothing);
    await ctx.press([down, right]);
    final focused = tester.widgetList<ItemCard>(find.byType(ItemCard)).singleWhere((card) => card.isFocused);
    expect(focused.item.id, 'm2');
    await ctx.finish();
  });

  testWidgets('says why their films did not come, and tries again', (tester) async {
    final ctx = await _open(tester);
    final works = ctx.server.answers['GET /Items'];
    ctx.server.answers['GET /Items'] = 500;
    await ctx.press([select]);
    expect(find.text('Born 5 March 1950'), findsOneWidget);
    expect(find.text('Something went wrong'), findsOneWidget);

    ctx.server.answers['GET /Items'] = works;
    await ctx.press([down, select]);

    expect(find.text('Something went wrong'), findsNothing);
    expect(find.text('Films'), findsOneWidget);
    await ctx.press([down]);
    final focused = tester.widgetList<ItemCard>(find.byType(ItemCard)).singleWhere((card) => card.isFocused);
    expect(focused.item.id, 'm1');
    await ctx.finish();
  });

  testWidgets('keeps the remote in the place of their films while it tries again', (tester) async {
    final ctx = await _open(tester);
    ctx.server.answers['GET /Items'] = 500;
    await ctx.press([select]);
    await ctx.press([down]);
    Future<Completer<Object?>> tryAgain() async {
      final slow = ctx.server.answers['GET /Items'] = Completer<Object?>();
      await ctx.press([select]);
      expect(find.text('Try again'), findsNothing);
      return slow;
    }

    (await tryAgain()).completeError(const RequestRejected(500, ''));
    await ctx.settle();
    expect(ctx.isHighlighted('Try again'), isTrue);
    (await tryAgain()).complete(newPage([newFilm(1)]));
    await ctx.settle();

    final focused = tester.widgetList<ItemCard>(find.byType(ItemCard)).where((card) => card.isFocused);
    expect(focused.single.item.id, 'm1');
    await ctx.finish();
  });

  testWidgets('is there at once, and stays on the button when their films are found', (tester) async {
    final ctx = await _open(tester);
    final slow = ctx.server.answers['GET /Items'] = Completer<Object?>();
    await ctx.press([select]);
    expect(find.text('Born 5 March 1950'), findsOneWidget);
    expect(find.text('Shuffle'), findsNothing);

    slow.complete(newPage([newFilm(2)]));
    await ctx.settle();
    expect(find.text('Films'), findsOneWidget);
    expect(find.text('Shuffle'), findsOneWidget);
    ctx.server.answers['POST /UserFavoriteItems/p1'] = <String, Object?>{};
    await ctx.press([select]);

    expect(ctx.server.changes, ['POST /UserFavoriteItems/p1']);
    await ctx.finish();
  });

  testWidgets('has no menu when there would be nothing in it', (tester) async {
    final ctx = await _open(tester, canPlay: false);

    await ctx.press([select]);

    expect(find.text('Favourite'), findsOneWidget);
    expect(find.text('More'), findsNothing);
    await ctx.finish();
  });

  testWidgets('becomes a favourite', (tester) async {
    final ctx = await _open(tester);
    ctx.server.answers['POST /UserFavoriteItems/p1'] = <String, Object?>{};

    await ctx.press([select]);
    await ctx.press([select]);

    expect(ctx.server.changes, ['POST /UserFavoriteItems/p1']);
    await ctx.finish();
  });

  group('of someone who only made music', () {
    Future<TestContext> open(WidgetTester tester) async {
      final ctx = await _open(tester, films: 0, others: {'Audio': _songs});
      await ctx.press([select]);
      return ctx;
    }

    testWidgets('has their songs, and starts a mix from the one chosen', (tester) async {
      final ctx = await open(tester);
      expect(find.text('Songs'), findsOneWidget);
      expect(find.text(_nothing), findsNothing);
      expect(tester.widget<ItemCard>(find.byType(ItemCard).first).shape, CardShape.square);

      await ctx.press([down, right, select]);

      expect(ctx.server.to('/Items/a2/InstantMix'), hasLength(1));
      await ctx.finish();
    });

    testWidgets('mixes them', (tester) async {
      final ctx = await open(tester);

      await ctx.press([right, select]);

      final asked = ctx.server.to('/Items').last.uri.queryParameters;
      expect((asked['personIds'], asked['includeItemTypes'], asked['sortBy']), ('p1', 'Audio', 'Random'));
      expect(find.text('There is nothing to play here'), findsNothing);
      await ctx.finish();
    });
  });

  testWidgets('has nothing to mix for someone who only wrote books', (tester) async {
    final ctx = await _open(
      tester,
      films: 0,
      others: const {
        'Book': [
          {'Id': 'b1', 'Name': 'The Sea Wall', 'Type': 'Book'},
        ],
      },
    );

    await ctx.press([select]);

    expect(find.text('Books'), findsOneWidget);
    expect(find.text('Shuffle'), findsNothing);
    await ctx.finish();
  });

  testWidgets('says that there is nothing of theirs, once that is known', (tester) async {
    final ctx = await _open(tester, films: 0);
    final slow = ctx.server.answers['GET /Items'] = Completer<Object?>();
    await ctx.press([select]);
    expect(find.text('Favourite'), findsOneWidget);
    expect(find.text(_nothing), findsNothing);

    slow.complete(newPage(const []));
    await ctx.settle();

    expect(find.text(_nothing), findsOneWidget);
    expect(find.text('Shuffle'), findsNothing);
    await ctx.press([down]);
    expect(ctx.isHighlighted('Favourite'), isTrue);
    await ctx.finish();
  });

  testWidgets('leads to everything they are in when that is a lot', (tester) async {
    final ctx = await _open(tester, films: 80);
    await ctx.press([select]);

    await ctx.press([down, for (var i = 0; i < 20; i++) right, select]);

    expect(find.text('Ada Moor · Films'), findsOneWidget);
    await ctx.finish();
  });
}
