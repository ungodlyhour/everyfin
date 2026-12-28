import 'package:client/components/play_picture.dart';
import 'package:client/components/row_list.dart';
import 'package:client/screens/downloads/here_view.dart';
import 'package:client/screens/downloads/take_along.dart';
import 'package:client/screens/home_shell.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/counting_server.dart';
import 'downloads_home.dart';
import 'harness.dart';
import 'limited.dart';

const _tablet = Size(1180, 820);

/// Somebody with 120 minutes a day who has films with them, on the one device that an administrator has chosen, or on
/// another one.
class _Child {
  _Child(WidgetTester tester, {bool isChosen = true, int minutesLeft = 120}) : home = DownloadsHome(tester) {
    server = CountingServer(now: () => testNow(tester))..isChosen = isChosen;
    server.elsewhere[server.dayAt()] = (120 - minutesLeft) * 60;
    home.have(['film1', 'season', 'album']);
    home.ctx.server.answers.addAll({
      'GET /everyfin/api/about': (ApiRequest _) => newAbout(isAway: server.isChosen),
      'POST ${CountingServer.address}': server.answer,
      'POST /Items/film1/PlaybackInfo': Limited.refusal,
    });
  }

  final DownloadsHome home;
  late final CountingServer server;

  TestContext get ctx => home.ctx;

  Map<String, String?> get rows => {
    for (final row in ctx.tester.widgetList<PictureRow>(find.byType(PictureRow))) row.title: row.detail,
  };

  Future<void> openPage() async {
    openHere(ctx.tester.element(find.byType(HomeShell, skipOffstage: false)));
    await ctx.settle();
  }

  Future<void> tap(Finder what) async {
    await ctx.fingers.tap(ctx.tester.getCenter(what.hitTestable().first));
    await ctx.settle();
  }

  Future<void> playFilm() =>
      tap(find.descendant(of: find.widgetWithText(PictureRow, 'The Film1'), matching: find.byType(PlayPicture)));

  Future<void> hearOfDevice() async {
    ctx.socket.emit(SessionMessageType.generalCommand, {
      'Name': 'DisplayMessage',
      'Arguments': {'Header': 'Everyfin', 'Text': 'Theirs', 'TimeoutMs': '10000', 'Everyfin': 'away'},
    });
    await ctx.settle();
  }
}

/// A child's films without the server.
void main() {
  for (final (name, size) in [('phone', DownloadsHome.phone), ('tablet', _tablet)]) {
    testWidgets('on a $name they play without the server until the time for today is over', (tester) async {
      final kim = _Child(tester, minutesLeft: 3);
      await kim.home.start(phone: size);
      await kim.openPage();
      expect(kim.rows['The Film1'], '4 MB · H.264 · 1080p');
      await kim.ctx.shoot('away-here-$name');

      kim.ctx.server.isAway = true;
      await kim.playFilm();
      expect(kim.ctx.platform.player.sessions, hasLength(1));
      await kim.ctx.shoot('away-plays-$name');

      await kim.ctx.settle(const Duration(minutes: 4));
      expect(find.text("That's it for today, Zed"), findsOneWidget);
      await kim.ctx.shoot('away-over-$name');

      await kim.ctx.back();
      await kim.playFilm();
      expect(find.text("That's it for today, Zed"), findsOneWidget);
      await kim.ctx.back();
      await kim.home.finish();
    });
  }

  testWidgets('when another device is named the open film waits for the server', (tester) async {
    final kim = _Child(tester);
    await kim.home.start();
    await kim.openPage();
    await kim.playFilm();
    await kim.ctx.settle(const Duration(seconds: 15));
    kim.server.isChosen = false;
    await kim.hearOfDevice();
    await kim.ctx.settle(const Duration(seconds: 2));
    expect(find.text('Needs your server'), findsOneWidget);
    expect(kim.ctx.session.player.hasFailed, isTrue);
    await kim.ctx.back();
    await kim.home.finish();
  });

  testWidgets('everything can be downloaded on the one device, and nothing that takes time on another one', (
    tester,
  ) async {
    final kim = _Child(tester, isChosen: false);
    await kim.home.start();
    bool may(String type) =>
        mayTakeAlong(kim.ctx.session, BaseItemDto({'Id': 'x', 'Type': type, 'MediaType': 'Video'}));
    expect(may('Movie'), isFalse);
    await kim.openPage();
    expect(kim.rows['The Film1'], startsWith('Needs your server'));

    kim.server.isChosen = true;
    await kim.hearOfDevice();
    expect(find.text('You can download films on this phone now'), findsOneWidget);
    expect(may('Movie'), isTrue);
    expect(may('Series'), isTrue);
    expect(kim.rows['The Film1'], '4 MB · H.264 · 1080p');

    kim.server.isChosen = false;
    await kim.hearOfDevice();
    expect(find.text('Films can no longer be downloaded on this phone'), findsOneWidget);
    expect(may('Movie'), isFalse);
    expect(kim.rows['The Film1'], startsWith('Needs your server'));
    await kim.home.finish();
  });
}
