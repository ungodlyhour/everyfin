import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fake_line.dart';
import 'fake_time.dart';
import 'fakes.dart';

/// Somebody is at home while the server talks about what happens there.
class _Context {
  _Context() {
    library.revision.listen((_) => changes.add(library.change));
  }

  final time = FakeTime();
  final line = FakeLine();
  final client = FakeServer({'GET /Users/Me': <String, Object?>{}}).client();
  final changes = <LibraryChange>[];
  bool isBusy = false;
  bool isEcho = false;
  int contents = 0;
  late final events = line.events(client);
  late final library = Library(client: client, logger: MemoryLogger());
  late final sut = LibraryNews(
    events: events,
    library: library,
    isBusy: () => isBusy,
    isOwnEcho: (_) => isEcho,
    onContent: () => contents++,
  );

  Future<void> run(Future<void> Function() body) => time.run(() async {
    sut.start();
    events.open();
    await time.settle();
    await body();
    sut.stop();
    await events.close();
  });

  void tellWatched(String id) => line.emit(SessionMessageType.userDataChanged, {
    'UserDataList': [
      {'ItemId': id, 'Key': id},
    ],
  });

  void tellAdded() => line.emit(SessionMessageType.libraryChanged, {
    'CollectionFolders': ['films'],
  });
}

BaseItemDto _newFilm(String id) => BaseItemDto({'Id': id, 'Type': 'Movie'});

void main() {
  late _Context ctx;

  setUp(() => ctx = _Context());

  test(
    'what comes in a burst is told once, when it is over',
    () => ctx.run(() async {
      ctx.tellWatched('a');
      await ctx.time.pass(refreshDelay ~/ 2);
      ctx.tellWatched('b');
      await ctx.time.pass(refreshDelay ~/ 2);
      expect(ctx.changes, isEmpty);

      await ctx.time.pass(refreshDelay);

      final change = ctx.changes.single;
      expect(
        [
          for (final id in ['a', 'b', 'c']) change.isAbout([_newFilm(id)]),
        ],
        [true, true, false],
      );
      expect(ctx.contents, 0);
    }),
  );

  test(
    'what a library gains is content',
    () => ctx.run(() async {
      ctx.tellAdded();
      await ctx.time.pass(refreshDelay);

      expect(ctx.changes.single.isIn(const BaseItemDto({'Id': 'films'})), isTrue);
      expect(ctx.contents, 1);
    }),
  );

  test(
    'what was heard here is no news',
    () => ctx.run(() async {
      ctx.isEcho = true;
      ctx.tellWatched('a');
      await ctx.time.pass(refreshDelay);

      expect(ctx.changes, isEmpty);
    }),
  );

  test(
    'nothing is told behind a video until somebody asks for it',
    () => ctx.run(() async {
      ctx.isBusy = true;
      ctx.tellWatched('a');
      await ctx.time.pass(refreshDelay);
      expect(ctx.changes, isEmpty);

      ctx.isBusy = false;
      ctx.sut.tellSoon();
      await ctx.time.pass(refreshDelay);

      expect(ctx.changes, hasLength(1));
    }),
  );

  test(
    'a new line to the server means that anything can have happened',
    () => ctx.run(() async {
      await ctx.events.close();
      ctx.events.open();
      await ctx.time.settle();

      expect(ctx.changes.single.isAnything, isTrue);
      expect(ctx.contents, 1);
    }),
  );

  test(
    'nothing is told any more once it has stopped',
    () => ctx.run(() async {
      ctx.tellWatched('a');
      ctx.sut.stop();
      await ctx.time.pass(refreshDelay);

      expect(ctx.changes, isEmpty);
    }),
  );
}
