import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'playback_test.dart' show TestContext;

const _words = 'GET /Videos/item1/source1/Subtitles/3/0/Stream.js';
const _others = [
  {'Name': 'TMDb', 'Id': 'b8715ed16c4745289ad3f72deb539cd4', 'Status': 'Active'},
];
const _plugin = {'Name': 'Subtitle Extract', 'Id': 'cd893c24b59e406087b2184070e1bf68'};
const _ours = {'Name': 'Everyfin', 'Id': '8bb281054e1b44b2b182183a628b20bf'};

void main() {
  late TestContext ctx;
  late SubtitleAdvice sut;

  Future<void> begin({bool isAdministrator = true, Object? plugins = _others}) async {
    ctx = TestContext();
    ctx.server.answers['GET /Plugins'] = plugins;
    final client = ctx.server.client();
    sut = SubtitleAdvice(
      client: client,
      playback: ctx.sut,
      profile: Profile(client: client, logger: ctx.logger)
        ..user.value = UserDto.of(policy: UserPolicy.of(isAdministrator: isAdministrator)),
      logger: ctx.logger,
    );
    await ctx.sut.start(ctx.item);
  }

  /// Turns on subtitles that the server does not have yet. What comes back hands them out.
  Future<Completer<Object?>> turnOn() async {
    final answer = ctx.server.answers[_words] = Completer<Object?>();
    unawaited(ctx.sut.selectSubtitle(3));
    await ctx.settle();
    return answer;
  }

  Future<void> wait(Duration duration) async {
    ctx.now = ctx.now.add(duration);
    sut.tick();
    await ctx.settle();
  }

  int countAsked() => ctx.server.to('/Plugins').length;

  test('an administrator is told of the plugin once they wait for subtitles, and until those are there', () async {
    await begin();
    await wait(subtitlePatience * 2);
    final words = await turnOn();
    await wait(subtitlePatience ~/ 2);
    expect((sut.isDue, countAsked()), (false, 0));

    await wait(subtitlePatience);
    await wait(subtitlePatience);
    expect((sut.isDue, countAsked()), (true, 1));

    words.complete(const {'TrackEvents': <Object>[]});
    await ctx.settle();
    expect(sut.isDue, isFalse);
  });

  for (final (whom, isAdministrator, plugins, count) in [
    ('whose server has it', true, [..._others, _plugin], 1),
    ('whose server has ours, which does the same', true, [..._others, _ours], 1),
    (
      'who has turned it off',
      true,
      [
        {..._plugin, 'Status': 'Disabled'},
      ],
      1,
    ),
    ('whose server does not say', true, 503, 1),
    ('who gets a page of something in between', true, const ApiResponse(200, null, null, {}, 'text/html'), 1),
    (
      'whose server has one that it does not name',
      true,
      [
        ..._others,
        const {'Name': 'Subtitle Extract'},
      ],
      1,
    ),
    ('who could not install it', false, _others, 0),
  ]) {
    test('nothing is said to somebody $whom', () async {
      await begin(isAdministrator: isAdministrator, plugins: plugins);
      await turnOn();

      await wait(subtitlePatience);

      expect((sut.isDue, countAsked()), (false, count));
      expect(ctx.logger.errors, isEmpty);
    });
  }

  // The one constant decides for everybody, see [isPluginPublished].
  for (final isOut in [true, false]) {
    test('ours is named once it can be had, which it can: $isOut', () async {
      await begin();
      expect(sut.namesOurs, isPluginPublished);
      sut.namesOurs = isOut;
      await turnOn();

      await wait(subtitlePatience);

      expect((sut.isDue, sut.namesOurs), (true, isOut));
    });
  }

  test('a server without any plugins does not have it either', () async {
    await begin(plugins: const <Object>[]);
    await turnOn();

    await wait(subtitlePatience);

    expect(sut.isDue, isTrue);
  });

  test('an answer is only for those who waited then, as somebody may install it meanwhile', () async {
    final late = Completer<Object?>();
    await begin(plugins: late);
    await turnOn();
    await wait(subtitlePatience);
    await ctx.sut.selectSubtitle(null);

    ctx.server.answers['GET /Plugins'] = const [_plugin];
    await turnOn();
    late.complete(_others);
    await wait(subtitlePatience);

    expect((sut.isDue, countAsked()), (false, 2));
  });

  test('nothing is said of a recording that is running, which nobody could have scanned', () async {
    await begin();
    ctx.item.mediaSources.single.json['IsInfiniteStream'] = true;
    await ctx.sut.start(ctx.item);
    await turnOn();

    await wait(subtitlePatience);

    expect((ctx.sut.subtitlesWaited, ctx.sut.state.value.isGrowing), (subtitlePatience, true));
    expect((sut.isDue, countAsked()), (false, 0));
  });
}
