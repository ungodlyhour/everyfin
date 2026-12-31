import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'queue_player_test.dart' show newItem;
import 'simple_context.dart';

const _pause = Duration(milliseconds: 5);
const _request = '0123456789abcdef0123456789abcdef';
const _ready = '/everyfin/api/simple/1/ready/$_request';

class _Stage implements SimpleStage {
  _Stage(this.onShow, this.onHide);

  final void Function() onShow;
  final void Function() onHide;
  final pages = <bool>[];
  final opened = <SimplePlace>[];
  int renewals = 0;
  bool hasPages = true;
  bool isDisposed = false;

  @override
  bool isInSight = true;
  @override
  Object? viewer = 'rose';
  @override
  bool isBusy = false;

  @override
  void changePage({required bool isSimple}) => pages.add(isSimple);

  @override
  void renew() => renewals++;

  @override
  bool canOpen(SimplePlace place) => hasPages;

  @override
  Future<void> open(SimplePlace place) async => opened.add(place);

  @override
  void dispose() => isDisposed = true;
}

class _Context extends SimpleContext {
  _Context({super.isOffered}) {
    server.answers['POST $_ready'] = example('simple/ready');
    server.answers['GET /everyfin/api/simple/1/start/$later'] = {'title': later, 'start': later, 'version': null};
  }

  int players = 0;
  _Stage? stage;
  late final sut = SimpleFollower(
    home: home,
    plugin: plugin,
    events: events,
    findPlayer: () {
      players++;
      return playing.sut;
    },
    profile: profile,
    pause: _pause,
  );

  Future<void> start() async {
    sut.start(({required onShow, required onHide}) => stage = _Stage(onShow, onHide));
    line.open();
    await pumpEventQueue();
  }

  Future<void> say(String what) async {
    line.emit(SessionMessageType.generalCommand, {
      'Name': 'DisplayMessage',
      'Arguments': {'Everyfin': what, 'Request': _request},
    });
    await pumpEventQueue();
  }

  Future<void> rest() async {
    await Future<void>.delayed(_pause * 3);
    await pumpEventQueue();
  }
}

void main() {
  test('nothing listens and no player is made as long as the plugin offers nothing', () async {
    final ctx = _Context(isOffered: false);
    await ctx.start();
    expect((ctx.stage, ctx.players, ctx.sut.isSimple.value), (null, 0, false));
    ctx.line.drop();
  });

  test('a switch from afar changes the page once nothing plays and nobody presses', () async {
    final ctx = _Context();
    await ctx.start();
    final stage = ctx.stage!;
    expect(ctx.sut.isSimple.value, isTrue);
    await ctx.playing.sut.play(BaseItemDto(newItem('e1')));
    await ctx.turn(isOn: false);
    await ctx.rest();
    expect(stage.pages, isEmpty);
    stage.isBusy = true;
    await ctx.playing.sut.stop();
    await ctx.rest();
    expect(stage.pages, isEmpty);
    stage.isBusy = false;
    await ctx.rest();
    expect(stage.pages, [false]);
    expect(ctx.sut.isSimple.value, isFalse);
    ctx.sut.stop();
    ctx.line.drop();
  });

  test('a switch waits for a screen that is out of sight', () async {
    final ctx = _Context();
    await ctx.start();
    final stage = ctx.stage!..isInSight = false;
    await ctx.turn(isOn: false);
    await ctx.rest();
    expect(stage.pages, isEmpty);
    stage
      ..isInSight = true
      ..onShow();
    expect(stage.pages, [false]);
    ctx.sut.stop();
    ctx.line.drop();
  });

  test('a page that somebody has changed is read again, and what they ask for starts', () async {
    final ctx = _Context();
    await ctx.start();
    await ctx.say('simple');
    expect(ctx.stage!.renewals, 1);
    await ctx.say('simple-ready');
    expect(ctx.stage!.opened.single.title?.id, later);
    expect(ctx.sut.isAsked, isFalse);
    ctx.sut.stop();
    ctx.line.drop();
  });

  test('pictures take the place of a film only where there is a page for them', () async {
    for (final hasPages in [true, false]) {
      final ctx = _Context();
      await ctx.start();
      final stage = ctx.stage!..hasPages = hasPages;
      final player = ctx.playing.sut;
      await player.play(BaseItemDto(newItem('e1')));
      ctx.server.answers['GET /Items'] = {
        'Items': [
          {'Id': later, 'Name': 'Holidays', 'Type': 'PhotoAlbum'},
        ],
      };
      await ctx.say('simple-ready');
      expect(stage.opened.single.action, SimpleAction.photos);
      expect(player.isIdle, hasPages);
      ctx.sut.stop();
      ctx.line.drop();
    }
  });

  test('a request is over once the person hides the app, asks for something else or leaves', () async {
    for (final (name, change) in <(String, FutureOr<void> Function(_Context))>[
      ('hidden', (ctx) => ctx.stage!.onHide()),
      ('another person', (ctx) => ctx.stage!.viewer = 'sam'),
      ('something else', (ctx) => ctx.playing.sut.ask()),
      ('stopped', (ctx) => ctx.sut.stop()),
      (
        'not allowed to play',
        (ctx) {
          ctx.profile.user.value = const UserDto({
            'Policy': {'EnableMediaPlayback': false},
          });
        },
      ),
    ]) {
      final ctx = _Context();
      await ctx.start();
      final stage = ctx.stage!;
      final held = Completer<Object?>();
      ctx.server.answers['POST $_ready'] = held;
      await ctx.say('simple-ready');
      expect(ctx.sut.isAsked, isTrue, reason: name);
      await change(ctx);
      held.complete(example('simple/ready'));
      await pumpEventQueue();
      expect(stage.opened, isEmpty, reason: name);
      ctx.sut.stop();
      ctx.line.drop();
    }
  });

  test('without the plugin any more the ordinary page comes back and nothing listens', () async {
    final ctx = _Context();
    await ctx.start();
    final stage = ctx.stage!;
    ctx.server.answers['GET /everyfin/api/about'] = 404;
    await ctx.plugin.ask();
    await ctx.rest();
    expect(stage.pages, [false]);
    expect((stage.isDisposed, ctx.sut.isSimple.value), (true, false));
    ctx.sut.stop();
    ctx.line.drop();
  });
}
