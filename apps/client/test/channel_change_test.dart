import 'package:client/constants.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'live_tv_server.dart';

const channelUp = LogicalKeyboardKey.channelUp;
const _notYet = 'Nothing is coming from this channel yet. Trying again';

void main() {
  /// A server that has the channel watched last in the first place.
  LiveTvServer newRecentServer(WidgetTester tester) {
    final watched = <int>[];
    late final LiveTvServer server;
    return server = LiveTvServer(
      tester,
      answers: {
        'GET /DisplayPreferences/usersettings': {
          'CustomPrefs': {'livetv-channelorder': 'DatePlayed'},
        },
        'GET /LiveTv/Channels': (ApiRequest _) => newPage([
          for (final number in {...watched.reversed, for (var i = 1; i <= server.channels; i++) i}) newChannel(number),
        ]),
        'POST /Sessions/Playing': (ApiRequest request) {
          watched.add(int.parse('${(request.body! as Map<String, Object?>)['ItemId']}'.substring(1)));
        },
      },
    );
  }

  testWidgets('the channel keys get past the first two in the order of what was watched last', (tester) async {
    final ctx = await newRecentServer(tester).open();
    await ctx.press([select]);
    await ctx.settle(controlsTimeout);
    final loads = ctx.server.to('/LiveTv/Channels').length;

    for (final expected in ['c2', 'c3', 'c4']) {
      await ctx.press([channelUp]);
      await ctx.settle(const Duration(seconds: 2));
      expect(ctx.session.watch.channel.value!.id, expected);
    }

    expect(ctx.server.to('/LiveTv/Channels'), hasLength(loads));
    await ctx.finish();
  });

  testWidgets('a channel from which nothing comes says so while it is asked again, and at the end', (tester) async {
    final ctx = LiveTvServer(tester).context;
    ctx.platform.player.refusals = 4;
    await ctx.start();
    await ctx.play(newChannel(2));
    await ctx.settle(refusedChannelRest);
    expect(find.text(_notYet), findsOneWidget);
    for (var seconds = 0; seconds < 8; seconds++) {
      expect(find.text('Your server is converting this video'), findsNothing);
      await ctx.settle(const Duration(seconds: 1));
    }

    expect(find.text('Nothing is coming from this channel right now. It may be back later.'), findsOneWidget);
    expect(find.text(_notYet), findsNothing);
    expect(find.text('Play it another way'), findsNothing);
    expect(find.text('Send a report'), findsNothing);
    await ctx.press([select]);
    await ctx.settle(const Duration(seconds: 2));
    expect(ctx.platform.player.sessions, hasLength(1), reason: 'Try again is what the highlight is on');
    await ctx.finish();
  });

  for (final (way, leave) in [
    ('the next channel', (TestContext ctx) => ctx.press([channelUp])),
    ('the page before', (TestContext ctx) => ctx.back()),
  ]) {
    testWidgets('that nothing comes from a channel is not said over $way', (tester) async {
      final ctx = await LiveTvServer(tester).open();
      ctx.platform.player.refusals = 2;
      await ctx.press([select]);
      await ctx.settle(refusedChannelRest + const Duration(milliseconds: 200));
      expect(find.text(_notYet), findsOneWidget);

      await leave(ctx);
      await ctx.settle(const Duration(milliseconds: 800));

      expect(find.text(_notYet), findsNothing);
      await ctx.finish();
    });
  }

  testWidgets('the list has the last one on top after leaving the video', (tester) async {
    final server = newRecentServer(tester);
    final ctx = await server.open();
    await ctx.press([down, down, select]);
    await ctx.settle(controlsTimeout * 1.5);

    server.context.socket.emit(SessionMessageType.userDataChanged, {
      'UserDataList': [
        {'ItemId': 'c3'},
      ],
    });
    await ctx.back();
    await ctx.settle(const Duration(seconds: 3));

    expect(ctx.session.guide.channels.value[0]!.id, 'c3');
    await ctx.finish();
  });
}
