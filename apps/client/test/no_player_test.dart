import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'music_server.dart';

void main() {
  for (final (missing, reason) in [
    (
      const PlayerMissing(),
      "Nothing can play, because the player of Everyfin didn't start. Installing Everyfin again may help",
    ),
    (
      const PlayerKept('no plane'),
      "Nothing can play, because this TV keeps its player from Everyfin. Some LG TVs of 2019 do that with every app that isn't from LG's store",
    ),
    (
      const SystemTooOld('no NDL_MediaInitWithWindowId'),
      'Nothing can play on this TV yet. Everyfin needs webOS 26, version 11.2 or later, which may come as an update of the TV',
    ),
  ]) {
    group('$missing', () {
      testWidgets('a film says so, and Back leaves it', (tester) async {
        final film = newFilm(1);
        final ctx = TestContext(tester, {
          'GET /Items/m1': film,
          'POST /Items/m1/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': film['MediaSources']},
        });
        ctx.platform.player.missing = missing;
        await ctx.start();

        await ctx.play(film);
        await ctx.settle();
        expect(find.text(reason), findsOneWidget);
        expect(find.text('Play another way'), findsNothing);
        await ctx.shoot('no_player_${missing.runtimeType}');

        await ctx.back();
        await ctx.settle();
        expect(find.text(reason), findsNothing);
        await ctx.finish();
      });

      testWidgets('a song says so too, and stays', (tester) async {
        final ctx = TestContext(tester, MusicServer(songs: 3, answers: const {}).all());
        ctx.platform.player.missing = missing;
        await ctx.start();

        await ctx.playSongs(3);
        await ctx.settle();

        expect(find.text(reason), findsOneWidget);
        expect(find.text('Song 1'), findsOneWidget);
        await ctx.finish();
      });
    });
  }
}
