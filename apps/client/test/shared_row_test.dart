import 'dart:io';

import 'package:client/components/shelf_row.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/open_item.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'simple_pictures.dart';

final _films = [
  for (final item in (simpleLibrary['items']! as List<Object?>).cast<Map<String, Object?>>())
    if (item['Type'] == 'Movie')
      {
        ...item,
        'BackdropImageTags': ['b'],
        'ImageTags': const {'Primary': 'p'},
      },
];

Map<String, Object?> _filmNamed(String name) => _films.firstWhere((film) => film['Name'] == name);

/// Has two genres, a studio that made nothing else here, and a tag.
final _subject = {
  ..._filmNamed('Sintel'),
  'GenreItems': const [
    {'Id': 'fantasy', 'Name': 'Fantasy'},
    {'Id': 'adventure', 'Name': 'Adventure'},
  ],
  'Studios': const [
    {'Id': 'small', 'Name': 'Small Studio'},
  ],
  'Tags': const ['based on a very old story that nobody wrote down', 'dragon'],
  'People': const [
    {'Id': 'p1', 'Name': 'Ada Moorcroft', 'Type': 'Actor', 'Role': 'The keeper'},
  ],
};

Object? _list(ApiRequest request) => switch (request.uri.queryParameters) {
  {'genreIds': 'fantasy'} => newPage([_subject, _filmNamed('Spring')], total: 14),
  {'genreIds': 'adventure'} => newPage([_filmNamed('Singularity')], total: 31),
  {'studioIds': 'small'} => newPage([_subject]),
  {'tags': 'dragon'} => newPage([_filmNamed('Cosmos Laundromat')], total: 2),
  {'tags': _} => newPage([_filmNamed('Wing It!')], total: 6),
  _ => newPage(const []),
};

Future<TestContext> _open(
  WidgetTester tester, {
  Size? phone,
  Object? list = _list,
  Map<String, Object?>? subject,
  double textScale = 1,
}) async {
  final item = subject ?? _subject;
  final ctx = TestContext(tester, {'GET /Items/${item['Id']}': item, 'GET /Items': list});
  if (Platform.environment.containsKey('SHOTS')) {
    simplePictures(ctx, _films);
  }
  await ctx.start(phone: phone, textScale: textScale);
  openItem(tester.element(find.byType(HomeShell)), BaseItemDto(item));
  await ctx.settle();
  return ctx;
}

Iterable<ApiRequest> _asked(TestContext ctx) => ctx.server
    .to('/Items')
    .where((request) => const ['genreIds', 'studioIds', 'tags'].any(request.uri.queryParameters.containsKey));

void main() {
  testWidgets('what others have in common has a picture, its name and how much there is', (tester) async {
    final ctx = await _open(tester);
    expect(_asked(ctx), isEmpty, reason: 'Nobody has gone down the page');

    await ctx.press([down]);
    expect(_asked(ctx), hasLength(5));
    await ctx.press([down]);

    expect(tester.widgetList<ShelfTitle>(find.byType(ShelfTitle)).last.title, 'Find more');
    expect(find.text('Fantasy'), findsWidgets);
    expect(find.text('Genre · 14 titles'), findsOneWidget);
    expect(find.text('Small Studio'), findsNothing, reason: 'It made nothing else here');
    await simpleShot(ctx, 'find-more');

    await ctx.press([right, select]);
    expect(_asked(ctx).last.uri.queryParameters['genreIds'], 'adventure');
    expect(find.text('Adventure'), findsWidgets);
    await ctx.finish();
  });

  testWidgets('a page that shows all it has at once does not wait for anyone to go down', (tester) async {
    final ctx = await _open(tester, phone: const Size(390, 844));

    expect(find.text('Genre · 14 titles'), findsOneWidget);
    await simpleShot(ctx, 'find-more-phone');
    await ctx.finish();
  });

  testWidgets('a page with no other row waits as well where large texts leave a way down', (tester) async {
    final bare = {..._subject, 'People': const <Object?>[]};
    final ctx = await _open(tester, phone: const Size(390, 420), subject: bare, textScale: 2);
    expect(_asked(ctx), isEmpty);

    await ctx.fingers.pull(const Offset(200, 380), const Offset(200, 180));
    await ctx.settle();

    expect(_asked(ctx), hasLength(5));
    await ctx.finish();
  });

  testWidgets('keys reach it there, where the last button is all there is to go down to', (tester) async {
    final bare = {..._subject, 'People': const <Object?>[]};
    final ctx = await _open(tester, phone: const Size(390, 420), subject: bare, textScale: 2);

    await ctx.press([down, down]);
    expect(_asked(ctx), hasLength(5));

    await ctx.press([down, down, down, select]);
    expect(_asked(ctx).last.uri.queryParameters['genreIds'], 'fantasy');
    await ctx.finish();
  });

  testWidgets('a page does without it when the server does not say', (tester) async {
    final ctx = await _open(tester, list: const ServerUnreachable('silent'));

    await ctx.press([down]);

    expect(find.text('Find more'), findsNothing);
    await ctx.finish();
  });

  testWidgets('a page asks again for what it did without once its title comes anew', (tester) async {
    final ctx = await _open(tester, phone: const Size(390, 844), list: const ServerUnreachable('silent'));
    expect(find.text('Find more'), findsNothing);

    ctx.server.answers
      ..['GET /Items'] = _list
      ..['GET /Items/${_subject['Id']}'] = {..._subject};
    ctx.session.library.markChanged();
    await ctx.settle();

    expect(find.text('Find more'), findsOneWidget);
    await ctx.finish();
  });
}
