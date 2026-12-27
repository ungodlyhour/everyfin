import 'dart:async';

import 'package:client/screens/details_screen.dart';
import 'package:client/screens/player/offer_view.dart';
import 'package:client/screens/player_screen.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

const _length = Duration(minutes: 20);

/// Has one film, and answers late when it hears where that stopped.
class _Server {
  _Server({this.other});

  /// Another version of it.
  final Map<String, Object?>? other;
  var _marks = <String, Object?>{'PlaybackPositionTicks': const Duration(minutes: 16).inTicks};
  final told = Completer<void>();

  Map<String, Object?> get film => {
    ...newFilm(1),
    'RunTimeTicks': _length.inTicks,
    'Chapters': [
      {'Name': 'Beginning', 'StartPositionTicks': 0},
      {'Name': 'End credits', 'StartPositionTicks': const Duration(minutes: 17).inTicks},
    ],
    'MediaSources': [
      {'Id': 'm1', 'Name': 'Short', 'Container': 'mkv', 'RunTimeTicks': _length.inTicks, 'SupportsDirectPlay': true},
      ?other,
    ],
    'UserData': _marks,
  };

  Future<Object?> _onStopped(ApiRequest request) async {
    await told.future;
    if (request.body case {'PositionTicks': final int ticks} when ticks >= _length.inTicks) {
      _marks = {'Played': true};
    }
    return null;
  }

  late final Map<String, Object?> answers = {
    'GET /Items/m1': (ApiRequest _) => film,
    'POST /Items/m1/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': film['MediaSources']},
    'POST /Sessions/Playing/Stopped': _onStopped,
  };
}

void main() {
  testWidgets('a film whose credits were skipped is nothing to go on with, also before the server has heard of it', (
    tester,
  ) async {
    final server = _Server();
    final ctx = await TestContext.onPageOf(tester, server.film, server.answers);
    final resume = find.textContaining('Resume');
    expect(resume, findsWidgets);
    unawaited(ctx.session.player.play(BaseItemDto(server.film)));
    await ctx.settle();
    ctx.platform.player.sessions.last.position = const Duration(minutes: 17, seconds: 5);
    await ctx.settle();
    expect(find.byType(OfferView), findsOneWidget);

    await ctx.press([up, select]);
    await ctx.settle();

    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(DetailsScreen), findsOneWidget);
    expect(resume, findsNothing);
    final asked = ctx.server.to('/Items/m1').length;
    ctx.session.library.markChanged();
    await ctx.settle();
    expect(ctx.server.to('/Items/m1').length, greaterThan(asked));
    expect(resume, findsNothing);

    server.told.complete();
    await ctx.settle();
    expect(resume, findsNothing);
    expect(ctx.session.player.playback.isOver('m1'), isFalse, reason: 'the server knows more from here on');
    await ctx.finish();
  });

  testWidgets('another version of it keeps its place, also before the server has heard of the end', (tester) async {
    final server = _Server(other: {'Id': 'long', 'Name': 'Long', 'RunTimeTicks': _length.inTicks});
    final ctx = await TestContext.onPageOf(tester, server.film, {
      ...server.answers,
      'GET /Items/long': {
        ...server.film,
        'Id': 'long',
        'UserData': {'PlaybackPositionTicks': const Duration(minutes: 5).inTicks},
      },
    });
    unawaited(ctx.session.player.play(BaseItemDto(server.film), tracks: const TrackChoice(sourceId: 'm1')));
    await ctx.settle();
    ctx.platform.player.sessions.last.position = const Duration(minutes: 17, seconds: 5);
    await ctx.settle();
    await ctx.press([up, select]);
    await ctx.settle();
    expect(find.text('Version: Short'), findsOneWidget);
    expect(find.textContaining('Resume'), findsNothing);

    await ctx.press([down, select, down, select]);

    expect(find.text('Version: Long'), findsOneWidget);
    expect(find.text('Resume from 5:00'), findsOneWidget);
    server.told.complete();
    await ctx.finish();
  });
}
