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

/// The films that are asked about, which are all still there.
Object? _seen(ApiRequest request) => newPage([
  for (final id in request.uri.queryParametersAll['ids'] ?? const <String>[]) {'Id': id, 'Type': 'Movie'},
]);

void main() {
  /// Opens the app once more, after a time when these films were begun. The server has yet to say what is in the rows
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
    return ctx;
  }

  void answer(TestContext ctx, String question, Object? body) =>
      (ctx.server.answers[question]! as Completer<Object?>).complete(body);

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
    await again.settle();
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
