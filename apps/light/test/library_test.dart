import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:light/src/library_grid.dart';
import 'package:light/src/library_session.dart';
import 'package:light/src/music_rest.dart';
import 'package:light/src/remote.dart';
import 'package:test/test.dart';

import '../../../packages/core/test/fakes.dart';
import '../../../packages/core/test/music_playback_test.dart' show MusicContext;

void main() {
  test('At either end and throughout 5,000 films the highlight fits and there are at most four rows', () {
    final grid = LibraryGrid()..total = 5000;
    for (var n = 0; n < grid.total; n++) {
      grid.jump(n);
      expect(grid.start <= n && grid.end > n, isTrue);
      expect(grid.kept.length, lessThanOrEqualTo(28));
    }
    grid.jump(4997);
    grid.move(Key.down, 4);
    expect(grid.index, 4999);
    grid.move(Key.right, 4);
    expect(grid.part, GridPart.letters);
    grid.move(Key.down, 4);
    grid.move(Key.up, 4);
    expect(LibraryGrid.alphabet[grid.letter], '#');
    grid.move(Key.left, 4);
    expect(grid.index, 4999);
    grid.jump(0);
    grid.move(Key.up, 4);
    grid.move(Key.right, 4);
    expect(grid.tool, 1);
    grid.total = 0;
    grid.move(Key.down, 4);
    expect(grid.part, GridPart.tools);
    final waiting = LibraryGrid()..move(Key.right, 4);
    expect(waiting.index, 0);
  });

  test('The chosen row goes to the top until the last screen, and the channel keys move two rows', () {
    final grid = LibraryGrid()..total = 31;
    grid.move(Key.down, 1);
    expect(grid.first, 1);
    grid.page(-1);
    expect(grid.index, 21);
    grid.page(-1);
    expect(grid.index, 30);
    expect(grid.first, 3);
    expect(grid.offset(300, 480), 1020);
    grid.page(1);
    expect(grid.index, 16);
    grid.page(1);
    grid.page(1);
    expect(grid.index, 2);
    grid.jump(6);
    grid.move(Key.right, 1, repeat: true);
    expect(grid.part, GridPart.covers);
    grid.move(Key.right, 1, letters: false);
    expect(grid.part, GridPart.covers);
    grid.move(Key.right, 1);
    grid.move(Key.up, 1);
    expect(grid.part, GridPart.tools);
  });

  test('What plays becomes small after five minutes, moves every half minute and consumes the wake-up key', () {
    final rest = MusicRest(Duration.zero);
    rest.tick(const Duration(seconds: 299));
    expect(rest.place, isNull);
    rest.tick(const Duration(seconds: 300));
    expect(rest.place, 0);
    rest.tick(const Duration(seconds: 329));
    expect(rest.place, 0);
    rest.tick(const Duration(seconds: 330));
    expect(rest.place, 1);
    expect(rest.touch(const Duration(seconds: 335)), isTrue);
    expect(rest.touch(const Duration(seconds: 336)), isFalse);
    rest.tick(const Duration(seconds: 600));
    expect(rest.place, isNull);
  });

  test('Changing person detaches device settings and waits for the player and last report', () async {
    final music = MusicContext();
    final initial = music.preferences.musicQuality.listenerCount;
    await music.music.playAll(music.songs);
    final held = music.device.current.holdClose = Completer<void>();
    final report = Completer<Object?>();
    music.server.answers['POST /Sessions/Playing/Stopped'] = report;
    expect(music.preferences.musicQuality.listenerCount, initial + 1);
    var ended = false;
    final leaving = endPlayer(music.player).then((_) => ended = true);
    await pumpEventQueue();
    expect(ended, isFalse);
    expect(music.preferences.musicQuality.listenerCount, initial);
    held.complete();
    await pumpEventQueue();
    expect(ended, isFalse);
    report.complete(null);
    await leaving;
    expect(ended, isTrue);
  });

  group('A refused request', () {
    const account = Account(serverId: 'one', serverName: 'One', userId: 'a', userName: 'Alex', token: 'token');
    final url = Uri.parse('http://server');
    late AccountStore accounts;
    late FakeServer server;
    late SignInCheck check;
    var expired = 0;
    setUp(() async {
      expired = 0;
      accounts = AccountStore(MemoryStore());
      await accounts.signIn(account, address: url);
      server = FakeServer({
        'GET /UserViews': 401,
        'GET /Users/Me': 401,
        'GET /System/Info/Public': {'Id': 'one'},
      });
      check = SignInCheck(server.client(), account, accounts, () => expired++);
    });
    Future<void> refuse() => expectLater(check.client.userView.getUserViews(), throwsA(isA<RequestRejected>()));

    test('takes one sign-in away only once, even when two rows fail together', () async {
      await Future.wait([refuse(), refuse()]);
      expect(expired, 1);
      expect(accounts.last?.isSignedOut, isTrue);
      expect(server.to('/Users/Me'), hasLength(1));
    });
    test('keeps a working sign-in and one whose server is away or has been replaced', () async {
      server.answers['GET /Users/Me'] = {'Id': 'a'};
      await refuse();
      expect(server.to('/System/Info/Public'), isEmpty);
      server.answers['GET /Users/Me'] = 401;
      server.answers['GET /System/Info/Public'] = 503;
      await refuse();
      server.answers['GET /System/Info/Public'] = {'Id': 'two'};
      await refuse();
      expect(expired, 0);
      expect(accounts.active.value?.token, account.token);
    });
    test('cannot sign out somebody who has signed in again in the meantime', () async {
      final held = Completer<Object?>();
      server.answers['GET /System/Info/Public'] = held;
      final pending = refuse();
      await pumpEventQueue();
      await accounts.signIn(account.copyWith(token: () => 'new'), address: url);
      held.complete({'Id': 'one'});
      await pending;
      expect(expired, 0);
      expect(accounts.active.value?.token, 'new');
    });
    test('cannot take over the page after the person has left', () async {
      final held = Completer<Object?>();
      server.answers['GET /System/Info/Public'] = held;
      final pending = refuse();
      await pumpEventQueue();
      check.close();
      held.complete({'Id': 'one'});
      await pending;
      await refuse();
      expect(server.to('/Users/Me'), hasLength(1));
      expect(expired, 0);
      expect(accounts.active.value?.token, account.token);
    });
  });
}
