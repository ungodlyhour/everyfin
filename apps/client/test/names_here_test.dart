import 'package:client/platform/platform.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _file = 's1-u1';

const _film = {'Id': '0123456789abcdef0123456789abcdef', 'Name': 'The Ferry', 'Type': 'Movie', 'MediaType': 'Video'};

/// What the search has to know titles by name before the server is asked.
void main() {
  TestContext newContext(WidgetTester tester) => TestContext(tester, {
    'GET /Users/Me': {'Id': 'u1', 'Name': 'Someone', 'Policy': <String, Object?>{}},
    'GET /Items': newPage([_film]),
    'GET /Items/${_film['Id']}': _film,
  });

  testWidgets('come some time after the start, and go when somebody signs out', (tester) async {
    final ctx = newContext(tester);
    await ctx.start();
    expect(ctx.platform.spare.files, isEmpty);

    await ctx.settle(namesDelay);
    await ctx.settle();
    expect(ctx.session.names.index!.find('fer').hits.single.title.name, 'The Ferry');
    expect(ctx.platform.spare.files.keys, contains(_file));

    await ctx.session.signOut();
    await ctx.settle();
    expect(ctx.platform.spare.files, isEmpty);
    await ctx.finish();
  });

  testWidgets('wait until a video is over', (tester) async {
    final ctx = newContext(tester);
    await ctx.start();
    await ctx.play(_film);
    await ctx.settle(namesDelay * 2);
    expect(ctx.session.names.index, isNull);

    await ctx.back();
    await ctx.settle(namesPause);
    await ctx.settle();
    expect(ctx.session.names.index, isNotNull);
    await ctx.finish();
  });

  testWidgets('wait until somebody sees the app', (tester) async {
    final ctx = newContext(tester);
    ctx.platform.whileHidden = WhileHidden.music;
    await ctx.start();
    hideApp(tester);
    await ctx.settle(namesDelay * 2);
    expect(ctx.session.names.index, isNull);

    showApp(tester);
    await ctx.settle(namesPause);
    await ctx.settle();
    expect(ctx.session.names.index, isNotNull);
    await ctx.finish();
  });

  testWidgets('hear of what is new on the server', (tester) async {
    final ctx = newContext(tester);
    await ctx.start();
    await ctx.settle(namesDelay);
    await ctx.settle();

    ctx.server.answers['GET /Items'] = newPage([
      {..._film, 'Id': 'f' * 32, 'Name': 'The Lighthouse'},
    ]);
    ctx.session.changes.add(const LibraryChange.anything());
    await ctx.settle();
    await ctx.settle(namesDelay);
    await ctx.settle();
    expect(ctx.session.names.index!.find('light').hits, hasLength(1));
    expect(ctx.session.names.index!.length, 2);
    await ctx.finish();
  });
}
