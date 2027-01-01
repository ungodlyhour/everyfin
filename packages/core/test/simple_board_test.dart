import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'simple_context.dart';

const _pause = Duration(milliseconds: 5);

class _Context extends SimpleContext {
  bool isWanted = true;
  bool isPressing = false;
  bool isInFront = true;
  int changes = 0;

  late final sut = SimpleBoard(
    home: home,
    plugin: plugin,
    profile: profile,
    isWanted: () => isWanted,
    isPressing: () => isPressing,
    pause: _pause,
  );

  Future<void> open() async {
    sut
      ..open(isInFront: () => isInFront, onChange: () => changes++)
      ..renew();
    await pumpEventQueue();
  }
}

void main() {
  test('nothing is there at first, then the six places, and they stay for the next time', () async {
    final ctx = _Context();
    final opening = ctx.open();
    expect((ctx.sut.shown, ctx.sut.isAnswered), (null, false));
    await opening;
    expect((ctx.sut.shown?.place(1).name, ctx.sut.isAnswered, ctx.sut.isFresh), ('Spring', true, true));
    ctx.sut
      ..close()
      ..open(isInFront: () => true, onChange: () {});
    expect(ctx.sut.shown?.place(1).name, 'Spring');
    expect(ctx.reads, 1);
  });

  test('a page that goes after the next one has come leaves them to that', () async {
    final ctx = _Context();
    final close = ctx.sut.open(isInFront: () => true, onChange: () {});
    await ctx.open();
    close();
    final before = (reads: ctx.reads, changes: ctx.changes);
    ctx.sut.renew();
    await pumpEventQueue();
    expect((ctx.reads, ctx.changes), (before.reads + 1, before.changes + 1));
  });

  test('a server that does not answer is a failure until it does', () async {
    final ctx = _Context()..server.answers['GET $page'] = const ServerUnreachable('down');
    await ctx.open();
    expect(ctx.sut.failure, isA<ServerUnreachable>());
    expect((ctx.sut.isAnswered, ctx.sut.isFresh), (true, false));
    ctx.server.answers['GET $page'] = {...example('simple/owner'), 'on': true};
    ctx.sut.renew();
    await pumpEventQueue();
    expect((ctx.sut.failure, ctx.sut.isFresh), (null, true));
  });

  test('a failure is over once the places are opened again', () async {
    final ctx = _Context()..server.answers['GET $page'] = 404;
    await ctx.open();
    expect(ctx.sut.failure, isNotNull);
    ctx.sut
      ..close()
      ..open(isInFront: () => true, onChange: () {});
    expect(ctx.sut.failure, isNull);
  });

  test('nothing is asked for behind something else, and a change is there once they are in front again', () async {
    final ctx = _Context();
    await ctx.open();
    ctx.isInFront = false;
    ctx.sut.renew();
    await pumpEventQueue();
    expect(ctx.reads, 1);
    ctx.isInFront = true;
    ctx.sut.comeBack();
    await pumpEventQueue();
    expect(ctx.reads, 2);
  });

  test('a change does not get in the way of a press', () async {
    final ctx = _Context();
    await ctx.open();
    ctx.isPressing = true;
    ctx.sut.renew();
    await pumpEventQueue();
    expect(ctx.reads, 1);
    ctx.isPressing = false;
    await Future<void>.delayed(_pause * 3);
    await pumpEventQueue();
    expect(ctx.reads, 2);
  });

  test('an answer for somebody who has left, or after they closed, changes nothing', () async {
    for (final leave in <void Function(_Context)>[(ctx) => ctx.isWanted = false, (ctx) => ctx.sut.close()]) {
      final ctx = _Context();
      final held = Completer<Object?>();
      ctx.server.answers['GET $page'] = held;
      await ctx.open();
      leave(ctx);
      held.complete({...example('simple/owner'), 'on': true});
      await pumpEventQueue();
      expect(ctx.sut.shown, isNull);
    }
  });

  test('a page that somebody has turned off asks the plugin and leaves the places as they are', () async {
    final ctx = _Context()..server.answers['GET $page'] = example('simple/owner');
    await ctx.open();
    expect(ctx.sut.shown, isNull);
    expect(ctx.server.to('/everyfin/api/about'), hasLength(1));
  });

  test('a place is no longer new once it was opened, and its words go when the places come back', () async {
    final ctx = _Context();
    await ctx.open();
    final shown = ctx.sut.shown!;
    final after = {...example('simple/owner'), 'on': true};
    ((after['places']! as List<Object?>).first! as Map<String, Object?>)['opened'] = true;
    ctx.server.answers.addAll({'POST $page/opened': after, 'GET $page': after});
    ctx.isInFront = false;
    await Future.wait([ctx.sut.noteOpened(shown, 1), ctx.sut.noteOpened(shown, 1)]);
    expect(ctx.sut.shown, same(shown));
    expect(ctx.sut.page?.place(1).isNew, isFalse);
    expect(ctx.server.to('$page/opened'), hasLength(1));
    ctx.isInFront = true;
    ctx.sut.comeBack();
    expect(ctx.sut.shown?.place(1).isNew, isFalse);
  });

  test('another age limit for this person asks again', () async {
    final ctx = _Context();
    await ctx.open();
    final reads = ctx.reads;
    ctx.profile.user.value = const UserDto({'Policy': <String, Object?>{}, 'Name': 'Rose'});
    await pumpEventQueue();
    expect(ctx.reads, reads);
    ctx.profile.user.value = const UserDto({
      'Policy': {'MaxParentalRating': 6},
    });
    await pumpEventQueue();
    expect(ctx.reads, greaterThan(reads));
  });
}
