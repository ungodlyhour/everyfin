import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/fake.dart';
import 'package:test/test.dart';

import 'fake_time.dart';
import 'fakes.dart';

class _Playback extends Fake implements Playback {
  @override
  final state = Observable(const PlaybackState());
}

class _Player extends Fake implements QueuePlayer {
  @override
  final state = Observable(const QueuePlayerState());
  @override
  final _Playback playback = _Playback();
  @override
  PlaybackDirector? get director => null;
  @override
  Duration getResumePoint(BaseItemDto item, Duration place) => place;
  @override
  Future<void> stop() async => end(PlaybackPhase.stopped);

  void end(PlaybackPhase phase) {
    playback.state.value = PlaybackState(phase: phase);
    state.value = const QueuePlayerState();
  }
}

/// Four pictures, or some of them videos.
class _Context {
  _Context({this.kinds = 'pppp', this.isRunning = false, int start = 0}) {
    sut = PhotoShow(
      load: () async => PhotoReel(
        PagedList.of([
          for (final (i, kind) in kinds.split('').indexed)
            BaseItemDto({'Id': '$kind$i', 'Type': kind == 'v' ? 'Video' : 'Photo'}),
        ]),
        start: start,
      ),
      isRunning: isRunning,
      photos: Photos(client: server.client(), library: library, preferences: preferences),
      library: library,
      player: player,
      profile: Profile(client: server.client(), logger: logger),
      logger: logger,
      restDelay: const Duration(milliseconds: 250),
      loadPicture: (item) async {
        loaded.add(item.id!);
        await arrival;
        return problems[item.id];
      },
      keepOnly: (items) => kept = [for (final item in items) item.id!],
      isInFront: () => isInFront,
      play: (item, {required from}) {
        played.add(item.id!);
        player.state.value = QueuePlayerState(phase: QueuePhase.open, item: item);
      },
      onMove: (steps) => moved = steps,
    );
  }

  final String kinds;
  final bool isRunning;
  final server = FakeServer();
  final logger = MemoryLogger();
  final player = _Player();
  final preferences = PhotoPreferences(MemoryStore(), 'a');
  late final library = Library(client: server.client(), logger: logger);
  late final PhotoShow sut;
  final problems = <String, PictureProblem>{};
  final loaded = <String>[];
  final played = <String>[];
  List<String> kept = [];

  /// What each picture waits for before it is there.
  Future<void>? arrival;
  bool isInFront = true;
  int moved = 0;
}

void main() {
  late FakeTime time;

  setUp(() => time = FakeTime());

  void check(String what, Future<void> Function() body) => test(what, () => time.run(body));

  check('keeps the picture shown and those beside it, and says how far somebody went', () async {
    final ctx = _Context();
    await ctx.sut.find();
    ctx.sut
      ..move(1)
      ..move(1);
    await time.settle();

    expect((ctx.sut.item?.id, ctx.moved), ('p2', 2));
    expect(ctx.kept, ['p2', 'p3', 'p1']);
  });

  check('gives up what somebody passes before it has come', () async {
    final ctx = _Context(kinds: 'pppppp');
    await ctx.sut.find();
    ctx.arrival = Completer<void>().future;

    for (var i = 0; i < 4; i++) {
      ctx.sut.move(1);
      await time.settle();
    }

    expect(ctx.loaded.last, 'p4');
    expect(ctx.kept, ['p4', 'p5', 'p3']);
  });

  check('says that there is nothing further', () async {
    final ctx = _Context();
    await ctx.sut.find();

    expect(ctx.sut.move(-1), PhotoTurn.atEnd);
    expect(ctx.sut.move(1), PhotoTurn.turned);
  });

  check('loads nothing until a held key is let go', () async {
    final ctx = _Context();
    await ctx.sut.find();
    ctx.loaded.clear();

    expect(ctx.sut.move(1, isRepeat: true), PhotoTurn.passing);
    ctx.sut.move(1, isRepeat: true);
    await time.settle();
    expect(ctx.sut.isPassing, isTrue);
    expect(ctx.loaded, isEmpty);

    await time.pass(const Duration(milliseconds: 250));
    expect((ctx.sut.isPassing, ctx.loaded.first), (false, 'p2'));
  });

  group('slideshow', () {
    check('shows each picture for as long as was chosen, but not to nobody', () async {
      final ctx = _Context(isRunning: true)..preferences.slideSeconds.value = 3;
      await ctx.sut.find();
      await time.pass(const Duration(seconds: 3));
      expect(ctx.sut.item?.id, 'p1');

      ctx.isInFront = false;
      await time.pass(const Duration(seconds: 9));
      expect(ctx.sut.item?.id, 'p1');

      ctx.isInFront = true;
      await time.pass(const Duration(seconds: 3));
      expect(ctx.sut.item?.id, 'p2');
    });

    check('goes on after a video once that is over', () async {
      final ctx = _Context(kinds: 'vpp', isRunning: true);
      await ctx.sut.find();
      expect(ctx.played, ['v0']);
      await time.pass(const Duration(minutes: 1));
      expect(ctx.sut.item?.id, 'v0');

      ctx.player.end(PlaybackPhase.ended);
      await time.settle();
      expect(ctx.sut.item?.id, 'p1');
    });

    check('ends when somebody leaves a video in the middle', () async {
      final ctx = _Context(kinds: 'vpp', isRunning: true);
      await ctx.sut.find();

      ctx.player.end(PlaybackPhase.stopped);
      await time.pass(const Duration(minutes: 1));

      expect((ctx.sut.isRunning.value, ctx.sut.item?.id), (false, 'v0'));
    });

    check('passes over what cannot be shown, and ends when nothing can', () async {
      final ctx = _Context(kinds: 'vv', isRunning: true);
      await ctx.sut.find();
      ctx.player.playback.state.value = const PlaybackState(phase: PlaybackPhase.failed);
      await time.pass(const Duration(seconds: 1));
      expect(ctx.played, ['v0', 'v1']);

      ctx.player.playback.state.value = const PlaybackState(phase: PlaybackPhase.failed);
      await time.pass(const Duration(seconds: 9));
      expect(ctx.played, ['v0', 'v1']);
      expect(ctx.sut.isRunning.value, isFalse);
    });

    check('stays with a picture while the server is away', () async {
      final ctx = _Context(isRunning: true)..problems['p1'] = PictureProblem.serverAway;
      await ctx.sut.find();
      await time.pass(const Duration(seconds: 11));
      expect((ctx.sut.item?.id, ctx.sut.isMoving), ('p0', false));

      ctx.problems.clear();
      await time.pass(retryDelay);
      expect((ctx.sut.item?.id, ctx.sut.isMoving), ('p1', true));
    });

    check('stands still where there is one picture', () async {
      final ctx = _Context(kinds: 'p', isRunning: true);
      await ctx.sut.find();

      expect((ctx.sut.isRunning.value, ctx.sut.isMoving), (true, false));
    });
  });

  check('takes back a mark that the server refuses', () async {
    final ctx = _Context();
    ctx.server.answers['POST /UserFavoriteItems/p0'] = 500;
    await ctx.sut.find();

    final request = ctx.sut.toggleFavorite();
    expect(ctx.sut.isFavorite(ctx.sut.item!), isTrue);
    await request;

    expect(ctx.sut.isFavorite(ctx.sut.item!), isFalse);
  });

  check('does nothing after it was closed', () async {
    final ctx = _Context(isRunning: true);
    await ctx.sut.find();
    ctx.sut.close();
    ctx.loaded.clear();

    await time.pass(const Duration(minutes: 1));

    expect(ctx.loaded, isEmpty);
  });
}
