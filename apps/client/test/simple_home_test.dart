import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:client/components/item_grid.dart';
import 'package:client/constants.dart';
import 'package:client/input/gamepad.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/books/text_reader.dart';
import 'package:client/screens/find_server.dart';
import 'package:client/screens/home_view.dart';
import 'package:client/screens/live_tv/guide_view.dart';
import 'package:client/screens/music/music_sign.dart';
import 'package:client/screens/music/music_strip.dart';
import 'package:client/screens/people_screen.dart';
import 'package:client/screens/person_sheet.dart';
import 'package:client/screens/pin_screen.dart';
import 'package:client/screens/photos/photo_viewer.dart';
import 'package:client/screens/player_controls.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/screens/search_view.dart';
import 'package:client/screens/settings/settings_view.dart';
import 'package:client/screens/simple_home/controls.dart';
import 'package:client/screens/simple_home/everything.dart';
import 'package:client/screens/simple_home/large_buttons.dart';
import 'package:client/screens/simple_home/places.dart';
import 'package:client/screens/simple_home/title.dart';
import 'package:core/core.dart';
import 'package:core/words.dart' show reading;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/archives.dart';
import '../../../packages/core/test/fake_launchers.dart';
import '../../../packages/core/test/fake_releases.dart';
import 'books_test.dart' show newBook;
import 'downloads_home.dart';
import 'episodes.dart';
import 'harness.dart';
import 'live_tv_server.dart';
import 'music_server.dart' show newAlbum, newSong;
import 'photos_test.dart' show newPhoto;
import 'simple_pictures.dart';
import 'test_mouse.dart';

const _api = '/everyfin/api/simple/1/u1';
const _simple = '/everyfin/api/simple/1';
const _request = '00000000000000000000000000000001';
const _ready = '$_simple/ready/$_request';
const _about = 'GET /everyfin/api/about';
const _offer = 's1/u1/plugin';
const _zero = LogicalKeyboardKey.digit0;
const _phone = Size(390, 844);

typedef _Json = Map<String, Object?>;
List<_Json> _of(String kind) =>
    (simpleLibrary['items']! as List<Object?>).cast<_Json>().where((one) => one['Type'] == kind).toList();

_Json _plugin(bool on) => {
  'plugin': '0.5.0',
  'features': {
    'simple': {
      'v': [1],
      'on': true,
      'enabled': on,
    },
  },
};

_Json _place(String id, {String? start, String? by, String? words, String? programme, int stamp = 1}) => {
  'title': id,
  'start': start ?? id,
  'words': words,
  'stamp': stamp,
  'at': '2026-12-27T12:00:00Z',
  'opened': by == null,
  'from': by,
  'programme': programme,
};

class _Screen extends Fake implements PlaybackDirector {
  _Screen(this.accepts);
  final bool accepts;
  String? title;

  @override
  Future<bool> play(
    List<BaseItemDto> items, {
    required int start,
    required Duration from,
    required TrackChoice tracks,
    required bool isShuffled,
  }) async {
    title = items[start].id;
    return accepts;
  }
}

class _Home {
  _Home(WidgetTester tester, {bool enabled = true}) : on = enabled {
    final server = LiveTvServer(tester, ahead: const Duration(hours: 10, minutes: 24));
    ctx = server.context;
    final now = server.start;
    final channels = (simpleLibrary['channels']! as List<Object?>).cast<_Json>();
    final series = _of('Series').single;
    final episodes = [
      for (final (i, item) in _of('Episode').indexed)
        {...newEpisode(i + 1), ...item, 'Id': 'e${i + 1}', 'SeriesId': 'series'},
    ];
    titles = [
      for (final (i, item) in _of('Movie').indexed)
        {
          ...newFilm(i),
          ...item,
          'Id': 'm$i',
          'RunTimeTicks': Duration(minutes: [10, 4, 3, 12, 4, 11, 4, 5, 3, 15, 30, 10, 8, 5][i]).inTicks,
          if (item['Name'] == 'Spring') 'UserData': {'PlaybackPositionTicks': const Duration(minutes: 6).inTicks},
        },
      {...series, 'Id': 'series'},
      ...episodes,
      newAlbum(1),
      newSong(1),
      newPhoto(7),
      newBook('b1'),
      for (final (i, name) in ['Northlight', 'Harbour One'].indexed)
        {...channels.firstWhere((one) => one['Name'] == name), 'Id': 'c${i + 1}'},
      for (final (i, name) in ['Garden Rescue', 'The Morning News'].indexed)
        newProgramme('p$i', start: now, end: now.add(const Duration(hours: 1)), extra: {'Name': name}),
      {
        'Id': 'album',
        'Type': 'PhotoAlbum',
        'Name': 'Family photos',
        'ChildCount': 18,
        'ImageTags': {'Primary': 'art'},
      },
    ];
    final spring = titles.singleWhere((item) => item['Name'] == 'Spring');
    ((spring['MediaSources']! as List<Object?>).first! as _Json)['RunTimeTicks'] = spring['RunTimeTicks'];
    ctx.platform.store.values[_offer] = jsonEncode(_plugin(on));
    ctx.server.answers.addAll({
      _about: (ApiRequest _) => _plugin(on),
      'GET /Users/Me': {
        'Id': 'u1',
        'Name': 'Rose',
        'Configuration': {'SubtitleLanguagePreference': 'dan'},
        'Policy': {'EnableMediaPlayback': true, 'EnableLiveTvAccess': true},
      },
      'GET /UserViews': newPage((simpleLibrary['views']! as List<Object?>).cast<_Json>()),
      'GET $_api': (ApiRequest _) => page,
      'POST $_api/opened': (ApiRequest request) {
        final n = (request.body! as _Json)['number']! as int;
        places[n - 1]!['opened'] = true;
        return page;
      },
      'PUT $_api': (ApiRequest request) {
        final change = request.body! as _Json;
        if (change case {'on': final bool enabled}) {
          on = enabled;
          if (rev == 0 && on) places[0] = {..._place('carry'), 'start': null};
        }
        if (change case {'title': final String title, 'number': final int n})
          places[n - 1] = _place(title, stamp: rev + 1);
        rev++;
        return page;
      },
      'GET /Items': (ApiRequest request) {
        final query = request.uri.queryParametersAll;
        final ids = query['ids'];
        return newPage([
          for (final title in titles)
            if (ids?.contains(title['Id']) ?? (query['includeItemTypes']?.contains(title['Type']) ?? false)) title,
        ]);
      },
      for (final item in titles) 'GET /Items/${item['Id']}': item,
      for (final item in titles.where((one) => one['MediaSources'] != null))
        'POST /Items/${item['Id']}/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': item['MediaSources']},
      'GET /Videos/e2/e2/Subtitles/3/0/Stream.js': newSubtitleLines('Goddag'),
      'GET /Shows/series/Seasons': newPage(_of('Season')),
      'GET /Shows/series/Episodes': newPage(episodes),
    });
  }

  late final TestContext ctx;
  late final List<_Json> titles;
  bool on;
  int rev = 1;
  String subtitles = 'off';
  List<_Json?> places = [
    _place('carry', start: 'm10'),
    _place('c1', programme: 'p0'),
    _place('c2', programme: 'p1'),
    _place('m13', by: 'Anna', words: 'For Sunday'),
    _place('series', start: 'e2'),
    _place('album'),
  ];
  _Json get page => {'rev': rev, 'on': on, 'places': places, 'subtitles': subtitles};

  void keep() {
    ctx.platform.store.values['s1/u1/simple'] = jsonEncode({
      'account': 's1/u1/simple',
      'limit': const UserPolicy({'EnableMediaPlayback': true, 'EnableLiveTvAccess': true}).limit,
      'page': page,
      'titles': titles,
    });
  }

  Future<void> askFor(String title, {String? start, Object? reply, Object? claim}) async {
    ctx.server.answers['POST $_ready'] = claim ?? {'state': 'ready', 'title': title};
    ctx.server.answers['GET $_simple/start/$title'] =
        reply ?? {'title': title, 'start': start ?? title, 'version': null};
    ctx.socket.emit(SessionMessageType.generalCommand, {
      'Name': 'DisplayMessage',
      'Arguments': {'Everyfin': 'simple-ready', 'Request': _request},
    });
    await ctx.settle();
  }

  void change([String what = 'simple']) => ctx.socket.emit(SessionMessageType.generalCommand, {
    'Name': 'DisplayMessage',
    'Arguments': {'Everyfin': what},
  });

  Future<void> start({Size? phone, Size? window, double scale = 1}) async {
    simplePictures(ctx, titles);
    await ctx.start(phone: phone, window: window, textScale: scale);
  }

  Future<void> shot(String name) => simpleShot(ctx, name);
}

void main() {
  testWidgets('the screen reader keeps the keys with the four buttons until Home', (tester) async {
    final semantics = tester.ensureSemantics();
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start(window: const Size(1280, 720));
    await ctx.press([right, left, select]);
    await ctx.press([select]);
    // Chromium sends the old full-screen target a focus action after Carry on has appeared.
    final picture = find.semantics.byLabel(RegExp(r'^Spring\n'));
    tester.semantics.performAction(picture, ui.SemanticsAction.focus, checkForAction: false);
    await ctx.settle();
    expect(tester.widget<SimpleControls>(find.byType(SimpleControls)).buttons.hasPrimaryFocus, isTrue);
    await ctx.press([right, right, right, select]);
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
    semantics.dispose();
  });

  testWidgets('only the libraries of this person appear and the first opens', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final before = ctx.server.to('/UserViews').length;
    ctx.server.answers['GET /UserViews'] = newPage([
      {'Id': 'a', 'Name': 'One', 'CollectionType': 'tvshows'},
      {'Id': 'b', 'Name': 'Two', 'CollectionType': 'tvshows'},
    ]);
    await ctx.press([_zero]);
    expect(ctx.server.to('/UserViews'), hasLength(before + 1));
    expect(find.text('Series'), findsOneWidget);
    for (final absent in ['Films', 'Channels', 'Music']) {
      expect(find.text(absent), findsNothing);
    }
    expect(ctx.server.to('/Items').last.uri.queryParameters['includeItemTypes'], 'Series');
    await ctx.press([down, select]);
    expect(find.text('Episodes'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Search and Settings stay when there are no libraries', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.server.answers['GET /UserViews'] = newPage([]);
    await home.start();
    expect(find.text('Your libraries, Search and Settings'), findsOneWidget);
    await ctx.press([_zero]);
    expect(find.byType(ItemGrid), findsNothing);
    expect(tester.widget<LargeButtons>(find.byType(LargeButtons)).actions.map((a) => a.label), ['Search', 'Settings']);
    await ctx.press([select]);
    expect(find.byType(SearchView), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the libraries arrive without moving the button under a finger', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start(phone: _phone);
    final answer = Completer<Object?>();
    ctx.server.answers['GET /UserViews'] = answer;
    await ctx.press([_zero]);
    final search = find.text('Search');
    final at = tester.getCenter(search);
    final finger = await tester.startGesture(at);
    answer.complete(
      newPage([
        {'Id': 'a', 'Name': 'Films', 'CollectionType': 'movies'},
      ]),
    );
    await ctx.settle();
    expect(tester.getCenter(search), at);
    await finger.up();
    await ctx.settle();
    expect(find.byType(SearchView), findsOneWidget);
    await ctx.back();
    expect(find.text('Films'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the highlighted action still answers after the libraries arrive', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final answer = Completer<Object?>();
    ctx.server.answers['GET /UserViews'] = answer;
    await ctx.press([_zero, right]);
    final search = find.ancestor(of: find.text('Search'), matching: find.byType(LargeFocus));
    expect(tester.widget<LargeFocus>(search).on, isTrue);
    answer.complete(
      newPage([
        {'Id': 'channels', 'Name': 'Channels', 'CollectionType': 'livetv'},
      ]),
    );
    await ctx.settle();
    expect(tester.widget<LargeFocus>(search).on, isTrue);
    expect(ctx.server.to('/LiveTv/Channels'), isNotEmpty);
    await ctx.press([select]);
    expect(find.byType(SearchView), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a failed list of libraries leaves Search and Settings beside Try again', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    ctx.server.answers['GET /UserViews'] = const ServerUnreachable('away');
    await ctx.press([_zero]);
    expect(find.text('Search'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await ctx.press([up, select]);
    expect(find.byType(SearchView), findsOneWidget);
    await ctx.back();
    ctx.server.answers['GET /UserViews'] = newPage([
      {'Id': 'a', 'Name': 'Films', 'CollectionType': 'movies'},
    ]);
    await ctx.press([down, select]);
    expect(find.text('Films'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Search stays highlighted when a server comes back by itself', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    ctx.server.answers['GET /UserViews'] = const ServerUnreachable('away');
    await ctx.press([_zero, up]);
    ctx.server.answers['GET /UserViews'] = newPage([
      {'Id': 'a', 'Name': 'Films', 'CollectionType': 'movies'},
    ]);
    await tester.pump(retryDelay);
    await ctx.settle();
    expect(find.text('Films'), findsOneWidget);
    await ctx.press([select]);
    expect(find.byType(SearchView), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('keeping the same film in its own place displaces nothing', (tester) async {
    final home = _Home(tester);
    home.places[1] = _place('m2');
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    await ctx.press([down, right, right, select]);
    await ctx.press([right, select]);
    await ctx.press([right]);
    expect(find.text('Coffee Run makes room for it.'), findsNothing);
    await ctx.press([select]);
    expect(find.byType(Everything), findsNothing);
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a restored server can have an earlier revision and different places', (tester) async {
    final home = _Home(tester)
      ..rev = 20
      ..keep();
    final ctx = home.ctx;
    final fresh = Completer<Object?>();
    ctx.server.answers['GET $_api'] = fresh;
    await home.start();
    expect(find.text('Northlight'), findsOneWidget);
    expect(ctx.session.board.page!.rev, 20);
    expect(ctx.platform.openings, 0);
    home.rev = 1;
    home.places[1] = _place('m2');
    fresh.complete(home.page);
    await ctx.settle();
    expect(ctx.session.board.page!.rev, 1);
    expect(ctx.platform.openings, 1);
    expect(find.text('Coffee Run'), findsOneWidget);
    await ctx.press([right, select]);
    expect(ctx.session.player.state.value.item?.id, 'm2');
    await ctx.finish();
  });

  testWidgets('keeping a film waits until we can say what makes room', (tester) async {
    final home = _Home(tester)..keep();
    final ctx = home.ctx;
    final checking = Completer<Object?>();
    final fresh = Completer<Object?>();
    final items = ctx.server.answers['GET /Items']! as Object Function(ApiRequest);
    ctx.server.answers['GET /Items'] = (ApiRequest request) =>
        request.uri.queryParameters['enableImages'] == 'false' ? checking.future : items(request);
    ctx.server.answers['GET $_api'] = fresh;
    await home.start();
    await ctx.press([_zero]);
    await ctx.press([down, select]);
    await ctx.press([right, select]);
    expect(find.byType(SixPlaces), findsNothing);
    fresh.complete(home.page);
    await ctx.settle();
    expect(find.text('Carry on makes room for it.'), findsOneWidget);
    await ctx.press([right, select]);
    expect(find.text('Northlight makes room for it.'), findsNWidgets(2));
    expect(ctx.server.to(_api).where((q) => q.method == 'PUT'), isEmpty);
    checking.complete(newPage(home.titles));
    await ctx.finish();
  });

  testWidgets('a download cannot confirm a title for the simple page', (tester) async {
    final home = DownloadsHome(tester)..have(['film1']);
    final ctx = home.ctx;
    ctx.platform.store.values[_offer] = jsonEncode(_plugin(false));
    ctx.server.answers[_about] = _plugin(false);
    await ctx.start(phone: DownloadsHome.phone);
    await ctx.settle(hereWait);
    ctx.server.answers['GET $_simple/start/film1'] = {'title': 'film1', 'start': 'film1', 'version': null};
    ctx.server.answers['GET /Items'] = const ServerUnreachable('away');
    await expectLater(ctx.session.simple.resolve('film1'), throwsA(isA<ServerUnreachable>()));
    await home.finish();
  });

  testWidgets('a delayed refresh cannot undo a replacement when we come back', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final held = Completer<Object?>();
    final old = jsonDecode(jsonEncode(home.page));
    ctx.server.answers['GET $_api'] = held;
    home.change();
    await ctx.settle();
    await ctx.press([_zero]);
    await ctx.press([down, right, right, select]);
    await ctx.press([right, select]);
    await ctx.press([right, select]);
    await ctx.press([select]);
    await ctx.settle(calmDelay * 2);
    expect(find.text('Coffee Run'), findsOneWidget);
    final next = Completer<Object?>();
    ctx.server.answers['GET $_api'] = next;
    held.complete(old);
    await ctx.settle();
    expect(find.text('Coffee Run'), findsOneWidget);
    expect(ctx.session.board.page!.rev, 2);
    next.complete(home.page);
    await ctx.finish();
  });

  testWidgets('a restored greeting with the same stamp can be opened again', (tester) async {
    final home = _Home(tester)..rev = 20;
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit4]);
    await ctx.back();
    expect(ctx.server.to('$_api/opened'), hasLength(1));
    home.rev = 1;
    home.places[3] = _place('m13', by: 'Anna', words: 'For Sunday');
    home.change();
    await ctx.settle(calmDelay * 2);
    expect(ctx.session.board.page!.rev, 1);
    expect(find.text('New from Anna'), findsOneWidget);
    await ctx.press([LogicalKeyboardKey.digit4]);
    await ctx.back();
    expect(ctx.server.to('$_api/opened'), hasLength(2));
    expect(find.text('New from Anna'), findsNothing);
    await ctx.finish();
  });

  testWidgets('refreshing cannot put the words back on a place opened at the same revision', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final held = Completer<Object?>();
    final old = jsonDecode(jsonEncode(home.page));
    ctx.server.answers['GET $_api'] = held;
    home.change();
    await ctx.settle();
    await ctx.press([LogicalKeyboardKey.digit4]);
    await ctx.back();
    await ctx.settle(calmDelay * 2);
    expect(ctx.session.board.page!.place(4).opened, isTrue);
    final next = Completer<Object?>();
    ctx.server.answers['GET $_api'] = next;
    held.complete(old);
    await ctx.settle();
    expect(ctx.session.board.page!.place(4).opened, isTrue);
    next.complete(home.page);
    await ctx.finish();
  });

  testWidgets('a page the server cannot read leaves the switch off and asks us to try again', (tester) async {
    final home = _Home(tester, enabled: false);
    final ctx = home.ctx;
    await home.start();
    ctx.server.answers['GET $_api'] = const ApiResponse(423, {'state': 'try_again'});
    await ctx.openSettings('Home');
    await ctx.choose('Simple home page');
    await ctx.settle();
    expect(find.text('Try again'), findsOneWidget);
    expect(home.on, isFalse);
    await ctx.finish();
  });

  for (final item in ['m10', 'c1', 'al1', 'intro']) {
    testWidgets('a helper opening $item continues out of sight where playback goes on', (tester) async {
      final home = _Home(tester);
      final ctx = home.ctx;
      ctx.platform.whileHidden = WhileHidden.everything;
      final window = ctx.platform.hasWindow = Observable(true);
      await home.start();
      final held = Completer<Object?>();
      final id = switch (item) {
        'al1' => 's1',
        'intro' => 'm0',
        _ => item,
      };
      final path = '/Items/$id';
      final details = ctx.server.answers['GET $path'];
      ctx.server.answers['GET $path'] = held;
      ctx.server.answers['GET /Items/m13/Intros'] = newPage([home.titles.first]);
      await home.askFor(item == 'intro' ? 'm13' : item);
      expect(ctx.session.player.state.value.phase, QueuePhase.loading);
      expect(ctx.server.to(path), isNotEmpty);
      window.value = false;
      await ctx.settle();
      held.complete(details);
      await ctx.settle();
      expect(ctx.session.player.state.value.item?.id, id);
      expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);
      expect(ctx.platform.player.sessions, hasLength(1));
      window.value = true;
      await ctx.finish();
    });
  }

  for (final mode in [WhileHidden.nothing, WhileHidden.everything]) {
    testWidgets('a helper film being prepared follows $mode when the app goes out of sight', (tester) async {
      final home = _Home(tester);
      final ctx = home.ctx;
      ctx.platform.whileHidden = mode;
      final window = ctx.platform.hasWindow = Observable(true);
      await home.start();
      const path = 'POST /Items/m10/PlaybackInfo';
      final info = ctx.server.answers[path];
      final held = Completer<Object?>();
      ctx.server.answers[path] = held;
      await home.askFor('m10');
      expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.loading);
      window.value = false;
      await ctx.settle();
      held.complete(info);
      await ctx.settle();
      expect(ctx.session.player.playback.state.value.phase == PlaybackPhase.playing, mode == WhileHidden.everything);
      window.value = true;
      await ctx.settle();
      expect(find.byType(PlayerScreen), findsOneWidget);
      await ctx.finish();
    });
  }

  testWidgets('the helper film replaces an older album that finished loading during the claim', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final songs = Completer<Object?>();
    final items = ctx.server.answers['GET /Items']! as Object Function(ApiRequest);
    ctx.server.answers['GET /Items'] = (ApiRequest request) =>
        request.uri.queryParameters['parentId'] == 'al1' ? songs.future : items(request);
    final playing = ctx.session.music.play(BaseItemDto(newAlbum(1)));
    await ctx.settle();
    final claim = Completer<Object?>();
    await home.askFor('m10', claim: claim);
    songs.complete(newPage([newSong(1)]));
    await ctx.settle();
    expect(await playing, isTrue);
    expect(ctx.session.player.state.value.item?.id, 's1');
    claim.complete({'state': 'ready', 'title': 'm10'});
    await ctx.settle();
    expect(ctx.session.player.state.value.item?.id, 'm10');
    await ctx.finish();
  });

  for (final path in ['GET /Items/c1', 'POST /Items/c1/PlaybackInfo']) {
    testWidgets('asking for the channel twice during $path tunes in once', (tester) async {
      final home = _Home(tester);
      final ctx = home.ctx;
      await home.start();
      final answer = ctx.server.answers[path];
      final held = Completer<Object?>();
      ctx.server.answers[path] = held;
      await home.askFor('c1');
      expect(ctx.server.to(path.split(' ').last), isNotEmpty);
      await home.askFor('c1');
      held.complete(answer);
      await ctx.settle();
      expect(ctx.session.player.state.value.item?.id, 'c1');
      expect(ctx.platform.player.sessions, hasLength(1));
      await ctx.finish();
    });
  }

  testWidgets('another device answering the helper leaves an album loading here alone', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final songs = Completer<Object?>();
    ctx.server.answers['GET /Items'] = songs;
    final playing = ctx.session.music.play(BaseItemDto(newAlbum(1)));
    await ctx.settle();
    await home.askFor('m10', claim: 404);
    songs.complete(newPage([newSong(1)]));
    await ctx.settle();
    expect(await playing, isTrue);
    expect(ctx.session.player.state.value.item?.id, 's1');
    await ctx.finish();
  });

  for (final accepted in [false, true]) {
    testWidgets('a new place stays new until the other screen accepts the ${accepted ? "channel" : "film"}', (
      tester,
    ) async {
      final home = _Home(tester);
      final ctx = home.ctx;
      final id = accepted ? 'c1' : 'm13';
      home.places[3] = _place(id, by: 'Anna', words: 'Sunday');
      await home.start();
      final screen = _Screen(accepted);
      ctx.session.player.director = screen;
      await ctx.press([LogicalKeyboardKey.digit4]);
      expect(screen.title, id);
      expect(ctx.server.to('$_api/opened'), hasLength(accepted ? 1 : 0));
      ctx.session.player.director = null;
      await ctx.finish();
    });
  }

  testWidgets('choosing to stay on this channel beats a film still being found', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit2]);
    final held = Completer<Object?>();
    await home.askFor('m10', reply: held);
    await ctx.session.watch.goTo(ctx.session.watch.channel.value!);
    held.complete({'title': 'm10', 'start': 'm10', 'version': null});
    await ctx.settle();
    expect(ctx.session.player.state.value.item?.id, 'c1');
    expect(ctx.platform.player.sessions, hasLength(1));
    await ctx.finish();
  });

  testWidgets('opening a book leaves an earlier playlist behind even before it plays', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.server.files['/Items/b1/File'] = newZip(newNovel());
    await home.start();
    final held = Completer<MediaPlay>();
    final playing = ctx.session.entrance.play(() => held.future);
    await home.askFor('b1');
    held.complete(MediaPlay([BaseItemDto(newFilm(1))]));
    await ctx.settle();
    await playing;
    expect(ctx.session.player.isIdle, isTrue);
    expect(find.byType(TextReader), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the helper request counts while its answer is still on the way', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final claim = Completer<Object?>();
    final player = ctx.session.player;
    final before = player.requests;
    await home.askFor('m10', claim: claim);
    final pending = player.requests;
    await ctx.press([LogicalKeyboardKey.mediaStop]);
    claim.complete({'state': 'ready', 'title': 'm10'});
    await ctx.settle();
    expect(ctx.server.to('$_simple/start/m10'), isEmpty);
    expect(player.isIdle, isTrue);
    expect(pending, greaterThan(before));
    await ctx.finish();
  });

  testWidgets('a ready answer from before the window closed cannot start a film', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    final window = ctx.platform.hasWindow = Observable(true);
    await home.start();
    final claim = Completer<Object?>();
    await home.askFor('m10', claim: claim);
    window.value = false;
    window.value = true;
    claim.complete({'state': 'ready', 'title': 'm10'});
    await ctx.settle();
    expect(ctx.server.to('$_simple/start/m10'), isEmpty);
    expect(ctx.session.player.isIdle, isTrue);
    await ctx.finish();
  });

  for (final stop in [true, false]) {
    testWidgets('local ${stop ? "stop" : "play"} wins over an earlier request from a helper', (tester) async {
      final home = _Home(tester);
      final ctx = home.ctx;
      await home.start();
      final player = ctx.session.player;
      final before = player.requests;
      final held = Completer<Object?>();
      await home.askFor('m10', reply: held);
      final pending = player.requests;
      if (stop) {
        await ctx.press([LogicalKeyboardKey.mediaStop]);
      } else {
        await ctx.press([LogicalKeyboardKey.digit2]);
      }
      held.complete({'title': 'm10', 'start': 'm10', 'version': null});
      await ctx.settle();
      expect(player.state.value.item?.id, stop ? null : 'c1');
      expect(pending, greaterThan(before));
      await ctx.finish();
    });
  }

  for (final album in [true, false]) {
    for (final stop in [true, false]) {
      testWidgets(
        '${stop ? "Stop cancels" : "Hiding allows"} an accepted ${album ? "album" : "playlist"} still loading',
        (tester) async {
          final home = _Home(tester);
          final ctx = home.ctx;
          ctx.platform.whileHidden = WhileHidden.everything;
          home.titles.add({'Id': 'p1v', 'Type': 'Playlist', 'MediaType': 'Video', 'Name': 'Sunday'});
          final window = ctx.platform.hasWindow = Observable(true);
          await home.start();
          final held = Completer<Object?>();
          final items = ctx.server.answers['GET /Items']! as Object Function(ApiRequest);
          ctx.server.answers['GET /Items'] = (ApiRequest request) =>
              request.uri.queryParameters['parentId'] == 'al1' ? held.future : items(request);
          ctx.server.answers['GET /Playlists/p1v/Items'] = held;
          await home.askFor(album ? 'al1' : 'p1v');
          expect(
            ctx.server.requests.where(
              (r) => r.uri.path == '/Playlists/p1v/Items' || r.uri.queryParameters['parentId'] == 'al1',
            ),
            isNotEmpty,
          );
          if (stop) {
            await ctx.press([LogicalKeyboardKey.mediaStop]);
          } else {
            window.value = false;
            await ctx.settle();
          }
          held.complete(newPage([album ? newSong(1) : home.titles.first]));
          await ctx.settle();
          expect(
            ctx.session.player.state.value.item?.id,
            stop
                ? null
                : album
                ? 's1'
                : 'm0',
          );
          window.value = true;
          await ctx.finish();
        },
      );
    }
  }

  testWidgets('a removed plugin leaves the usual first page to confirm the update', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.server.answers['GET $_api'] = (ApiRequest _) {
      ctx.server.answers[_about] = 404;
      return 404;
    };
    await home.start();
    await ctx.settle(calmDelay * 2);
    expect(find.byType(HomeView), findsOneWidget);
    expect(ctx.platform.openings, 1);
    await ctx.finish();
  });

  testWidgets('an unconfirmed switch leaves ordinary playback alone', (tester) async {
    final home = _Home(tester, enabled: false)..subtitles = 'large';
    final ctx = home.ctx;
    await home.start();
    ctx.server.answers[_about] = const ServerUnreachable('away');
    await ctx.openSettings('Home');
    await ctx.choose('Simple home page');
    await ctx.settle();
    expect(home.on, isTrue);
    expect(ctx.session.usesSimpleHome, isFalse);
    expect(ctx.session.board.page, isNull);
    await ctx.finish();
  });

  testWidgets('the person sheet does not answer for anyone', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start(phone: _phone);
    unawaited(openPersonMenu(tester.element(find.byType(SixPlaces))));
    await ctx.settle();
    await home.askFor('m10');
    expect(ctx.server.to(_ready), isEmpty);
    await ctx.back();
    await ctx.finish();
  });

  testWidgets('finding the server or switching person is a usable first page', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.server.answers['GET $_api'] = const ServerUnreachable('away');
    await home.start();
    expect(find.text('Find the server'), findsOneWidget);
    expect(find.text('Switch person'), findsOneWidget);
    expect(ctx.platform.openings, 1);
    await ctx.finish();
  });

  for (final empty in [true, false]) {
    testWidgets('an ${empty ? "empty" : "unconfirmed"} copy leaves a way to find the server', (tester) async {
      final home = _Home(tester);
      if (empty) home.places = List.filled(6, null);
      home.keep();
      final ctx = home.ctx;
      ctx.server.answers['GET $_api'] = const ServerUnreachable('away');
      ctx.server.answers['GET /Items'] = const ServerUnreachable('away');
      await home.start(phone: _phone);
      expect(find.byType(LargeButtons), findsOneWidget);
      expect(find.text('Switch person'), findsOneWidget);
      expect(ctx.platform.openings, 1);
      await ctx.finish();
    });
  }

  testWidgets('an intro opens the new place as soon as its queue starts', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.server.answers['GET /Items/m13/Intros'] = newPage([home.titles.first]);
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit4]);
    expect(ctx.session.player.state.value.item?.id, 'm0');
    expect(ctx.server.to('$_api/opened'), hasLength(1));
    await ctx.finish();
  });

  for (final installed in [false, true]) {
    testWidgets(
      'the usual start with ${installed ? "the switch off" : "no plugin"} has no extra request before or after the rows',
      (tester) async {
        final row = Completer<Object?>();
        final ctx = TestContext(tester, {_about: installed ? _plugin(false) : 404, 'GET /Items/Latest': row});
        if (installed) ctx.platform.store.values[_offer] = jsonEncode(_plugin(false));
        await ctx.start();
        expect(find.byType(HomeView), findsOneWidget);
        expect(ctx.server.to('/everyfin/api/about'), isEmpty);
        expect(ctx.server.requests.length, 12);
        row.complete([newFilm(1)]);
        await ctx.settle();
        await ctx.settle(const Duration(seconds: 20));
        expect(ctx.server.to('/everyfin/api/about'), hasLength(1));
        expect(ctx.server.to(_api), isEmpty);
        expect(find.byType(SixPlaces), findsNothing);
        await ctx.finish();
      },
    );
  }

  testWidgets('when more than one person is here, the greeting lets them choose', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    final store = ctx.services.accounts;
    await store.signIn(
      Account(serverId: 's1', serverName: 'Home', userId: 'u2', userName: 'Pat', token: 't2'),
      address: Uri.parse('http://server'),
    );
    ctx.services.preferences.isAskingWho.value = false;
    await home.start();
    await ctx.press([up, select]);
    expect(find.text('Pat'), findsOneWidget);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  for (final freshFirst in [false, true]) {
    testWidgets(
      'the numbers stand at once. The saved titles are checked ${freshFirst ? "after" : "before"} the new page',
      (tester) async {
        final home = _Home(tester)..keep();
        final ctx = home.ctx;
        final checking = Completer<Object?>();
        final fresh = Completer<Object?>();
        final items = ctx.server.answers['GET /Items']! as Object Function(ApiRequest);
        ctx.server.answers['GET /Items'] = (ApiRequest request) =>
            request.uri.queryParameters['enableImages'] == 'false' ? checking.future : items(request);
        ctx.server.answers['GET $_api'] = fresh;
        home.places[1] = _place('m2', stamp: 2);
        await home.start();
        expect(find.byType(SixPlaces), findsOneWidget);
        expect(find.text('Northlight'), findsNothing);
        expect(ctx.platform.openings, 0);
        await ctx.press([right]);
        final corner = tester.getCenter(find.text('2'));
        if (!freshFirst) {
          checking.complete(newPage(home.titles));
          await ctx.settle();
          expect(find.text('Northlight'), findsOneWidget);
          expect(ctx.platform.openings, 0);
        }
        fresh.complete(home.page);
        await ctx.settle();
        expect(find.text('Coffee Run'), findsOneWidget);
        expect(ctx.platform.openings, 1);
        if (freshFirst) {
          checking.complete(newPage(home.titles));
          await ctx.settle();
        }
        expect(find.text('Northlight'), findsNothing);
        expect(tester.getCenter(find.text('2')), corner);
        await ctx.press([select]);
        expect(ctx.session.player.state.value.item?.id, 'm2');
        await ctx.finish();
      },
    );
  }

  testWidgets('a failed first page keeps the old version', (tester) async {
    final home = _Home(tester);
    home.ctx.server.answers['GET $_api'] = const FormatException('broken');
    await home.start();
    expect(find.text('Try again'), findsOneWidget);
    expect(home.ctx.platform.openings, 0);
    home.ctx.server.answers['GET $_api'] = home.page;
    await home.ctx.press([select]);
    expect(find.byType(SixPlaces), findsOneWidget);
    expect(home.ctx.platform.openings, 1);
    await home.ctx.finish();
  });

  testWidgets('a helper starts the next episode from Everything else, then replaces it with live TV', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    await home.askFor('series', start: 'e2');
    expect(ctx.session.player.state.value.item?.id, 'e2');
    await home.askFor('c1');
    expect(ctx.session.watch.channel.value?.id, 'c1');
    expect(find.byType(PlayerScreen), findsOneWidget);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a helper can start a film on the ordinary page. A missing title or an absent server leaves it alone', (
    tester,
  ) async {
    final home = _Home(tester, enabled: false);
    final ctx = home.ctx;
    await home.start();
    await home.askFor(
      'm10',
      reply: {
        'title': 'm10',
        'start': 'm10',
        'version': {
          'id': 'm13',
          'positionTicks': const Duration(minutes: 2).inTicks,
          'played': false,
          'runTimeTicks': const Duration(minutes: 10).inTicks,
        },
      },
    );
    expect(ctx.session.player.state.value.item?.id, 'm13');
    expect(ctx.session.player.playback.position.value, const Duration(minutes: 2));
    await home.askFor('missing', reply: {'state': 'not_visible'});
    await home.askFor('gone', reply: const ServerUnreachable('away'));
    expect(ctx.session.player.state.value.item?.id, 'm13');
    await ctx.back();
    if (!ctx.session.player.isIdle) await ctx.back();
    expect(find.byType(HomeView), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('pictures, a book and music from a helper open in their own pages', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.server.files['/Items/b1/File'] = newZip(newNovel());
    await home.start();
    await ctx.press([select]);
    await home.askFor('album');
    expect(find.byType(PhotoViewer), findsOneWidget);
    expect(ctx.session.player.isIdle, isTrue);
    await ctx.back();
    await home.askFor('b1');
    expect(find.byType(TextReader), findsOneWidget);
    await ctx.back();
    await home.askFor('al1');
    expect(ctx.session.player.state.value.item?.id, 's1');
    await ctx.finish();
  });

  testWidgets('books and pictures need no permission to play videos', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    (ctx.server.answers['GET /Users/Me']! as _Json)['Policy'] = {'EnableMediaPlayback': false};
    ctx.server.files['/Items/b1/File'] = newZip(newNovel());
    await home.start();
    await home.askFor('b1');
    expect(find.byType(TextReader), findsOneWidget);
    await ctx.back();
    await home.askFor('album');
    expect(find.byType(PhotoViewer), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a hidden app and the pages for a PIN or another person never answer for this viewer', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    final window = ctx.platform.hasWindow = Observable(true);
    await home.start();
    final reply = Completer<Object?>();
    await home.askFor('m10', reply: reply);
    expect(ctx.server.to(_ready), hasLength(1));
    window.value = false;
    await home.askFor('m10');
    window.value = true;
    reply.complete({'title': 'm10', 'start': 'm10', 'version': null});
    await ctx.settle();
    expect(ctx.session.player.isIdle, isTrue);
    unawaited(enterPin(tester.element(find.byType(SixPlaces)), title: 'PIN'));
    await ctx.settle();
    await home.askFor('m10');
    await ctx.back();
    unawaited(managePeople(tester.element(find.byType(SixPlaces))));
    await ctx.settle();
    await home.askFor('m10');
    await ctx.back();
    unawaited(
      openSignIn(
        tester.element(find.byType(SixPlaces)),
        ServerInfo(id: 's1', name: 'Home', baseUrl: Uri.parse('http://server'), version: '12'),
      ),
    );
    await ctx.settle();
    await home.askFor('m10');
    expect(ctx.server.to(_ready), hasLength(1));
    expect(ctx.session.player.isIdle, isTrue);
    await ctx.finish();
  });

  testWidgets('a title still being found cannot start for the next person', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final pending = Completer<Object?>();
    await home.askFor('m10', reply: pending);
    final before = ctx.session;
    await ctx.services.accounts.signIn(
      Account(serverId: 's1', serverName: 'Home', userId: 'u2', userName: 'Pat', token: 't2'),
      address: Uri.parse('http://server'),
    );
    await ctx.settle();
    expect(ctx.session.account.userId, 'u2');
    pending.complete({'title': 'm10', 'start': 'm10', 'version': null});
    await ctx.settle();
    expect(before.player.isIdle, isTrue);
    expect(ctx.session.player.isIdle, isTrue);
    expect(ctx.server.to('/Items/m10/PlaybackInfo'), isEmpty);
    await ctx.finish();
  });

  testWidgets('the remote reaches search, settings and the guide without the ordinary home tabs', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    Future<void> command(String name) async {
      ctx.socket.emit(SessionMessageType.generalCommand, {'Name': name, 'Arguments': <String, String>{}});
      await ctx.settle();
    }

    await home.start();
    await command('GoToSearch');
    expect(tester.widget<SearchView>(find.byType(SearchView)).largePictures, isTrue);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await command('GoToSettings');
    expect(find.byType(SettingsView), findsOneWidget);
    await command('GoHome');
    expect(find.byType(SixPlaces), findsOneWidget);
    await command('Guide');
    expect(find.byType(GuideView), findsOneWidget);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a title address and the car note both leave a way home on a folded phone', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.platform.sibling = FakeSibling();
    ctx.services.preferences.needsCarAppNote.value = true;
    await home.start(phone: _phone);
    await ctx.settle(calmDelay * 2);
    expect(find.text('The car has an app of its own now'), findsOneWidget);
    await ctx.back();
    tester.view
      ..physicalSize = const Size(673, 841)
      ..displayFeatures = [
        const ui.DisplayFeature(
          bounds: Rect.fromLTWH(336.5, 0, 0, 841),
          type: ui.DisplayFeatureType.fold,
          state: ui.DisplayFeatureState.postureHalfOpened,
        ),
      ];
    await ctx.settle();
    expect(tester.getRect(find.text('3')).right, lessThan(336.5));
    await ctx.press([_zero]);
    expect(find.byType(Everything), findsOneWidget);
    ctx.platform.links.open!('${const TitleAddress(serverId: "s1", itemId: "m10")}');
    await ctx.settle();
    expect(find.byType(SimpleTitle), findsOneWidget);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    ctx.platform.links.open!('${const TitleAddress(serverId: "s1", itemId: "m10", isPlaying: true)}');
    await ctx.settle();
    expect(find.byType(PlayerScreen), findsOneWidget);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a helper changes the first page from elsewhere, after playback and after a held press', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    await ctx.press([down, select]);
    await ctx.press([select]);
    expect(find.byType(PlayerScreen), findsOneWidget);
    home.on = false;
    home.change('simple-switch');
    await ctx.settle();
    expect(ctx.session.usesSimpleHome, isTrue);
    await ctx.press([select]);
    expect(find.byType(SimpleControls), findsOneWidget);
    await ctx.settle(const Duration(minutes: 1));
    expect(ctx.session.usesSimpleHome, isTrue);
    await ctx.back();
    await ctx.settle();
    expect(find.byType(HomeView), findsOneWidget);
    await ctx.openSettings('Display');
    final finger = await tester.startGesture(const Offset(20, 20));
    home.on = true;
    home.change('simple-switch');
    await ctx.settle();
    expect(ctx.session.usesSimpleHome, isFalse);
    await finger.cancel();
    await ctx.settle();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the switch follows the server, including the first time it answers', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.platform.store.values.remove(_offer);
    await home.start();
    await ctx.settle();
    expect(find.byType(SixPlaces), findsOneWidget);
    home.on = false;
    home.change('simple-switch');
    await ctx.settle();
    expect(find.byType(HomeView), findsOneWidget);
    home.on = true;
    home.change('simple-switch');
    await ctx.settle();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the TV keeps every number at each zoom. A change during a film waits for Back', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    for (final zoom in [80, 90, 100, 110, 125]) {
      ctx.session.preferences.zoom.value = zoom;
      await ctx.settle();
      for (var n = 0; n <= 6; n++) {
        expect(find.text('$n').hitTestable(), findsOneWidget);
      }
    }
    await ctx.press([select]);
    final requests = ctx.server.to(_api).length;
    home.places[5] = _place('m2', stamp: 2);
    home.change();
    await ctx.settle();
    expect(ctx.server.to(_api), hasLength(requests));
    await ctx.back();
    await ctx.settle();
    expect(find.text('Coffee Run'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a phone with large text can reach the grid, title, place chooser and player', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start(phone: const Size(360, 640), scale: 2);
    await ctx.press([_zero]);
    await ctx.press([down, select]);
    await ctx.press([down, select]);
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.back();
    await ctx.press([up, select]);
    await ctx.press([select]);
    expect(find.byType(SimpleControls), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a new version is offered when the six places have been there a while', (tester) async {
    const version = '99.0.0';
    final ctx =
        TestContext(tester, {
            _about: _plugin(true),
            'GET $_api': {'rev': 1, 'on': true, 'subtitles': 'off', 'places': List<_Json?>.filled(6, null)},
          })
          ..releases = FakeReleases(newRelease(version))
          ..platform.versionWay = VersionInstalled(FakeInstaller(version: version))
          ..platform.otherApps = FakeApps()
          ..platform.store.values[_offer] = jsonEncode(_plugin(true));
    await ctx.start();
    expect(find.byType(SixPlaces), findsOneWidget);
    expect(ctx.releases!.questions, 0);
    await ctx.settle(const Duration(seconds: 20));
    expect(find.text('Everyfin $version is there'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('the offer to put the app in the menu still waits for the first page', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    ctx.platform.launchers = Launchers(FakeLauncherDevice(), ctx.platform.store);
    await home.start(window: const Size(1280, 800));
    const offer = 'Put Everyfin in your menu and in Steam?';
    expect(find.text(offer), findsNothing);
    await ctx.settle(calmDelay * 2);
    expect(find.text(offer), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a conflict shows the newer six and leaves the choice with the person', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    await ctx.press([down, select]);
    await ctx.press([right, select]);
    await ctx.press([right, select]);
    home.rev++;
    home.places[1] = _place('m2', stamp: 2);
    ctx.server.answers['PUT $_api'] = ApiResponse(409, home.page);
    await ctx.press([select]);
    expect(find.textContaining('Somebody else has changed'), findsOneWidget);
    expect(find.text('Coffee Run'), findsOneWidget);
    expect(find.text('Coffee Run makes room for it.'), findsOneWidget);
    await ctx.back();
    expect(find.byType(SimpleTitle), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('with less movement a place changes in one frame, without a fade', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    home.places[1] = _place('m2', stamp: 2);
    home.change();
    await tester.pump();
    await tester.pump();
    expect(find.text('Coffee Run'), findsOneWidget);
    expect(find.text('Northlight'), findsNothing);
    await ctx.finish();
  });

  testWidgets('the six lead straight to the photo viewer and the book reader', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    home.places[0] = _place('b1');
    ctx.server.files['/Items/b1/File'] = newZip(newNovel());
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit6]);
    expect(find.byType(PhotoViewer), findsOneWidget);
    await ctx.back();
    await ctx.press([LogicalKeyboardKey.digit1]);
    expect(find.byType(TextReader), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Channels asks in name order and opens live on the first press', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    await ctx.press([right, right, select]);
    expect(ctx.server.to('/LiveTv/Channels').any((r) => r.uri.queryParameters['sortBy'] == 'SortName'), isTrue);
    await ctx.press([down, select]);
    expect(ctx.session.watch.channel.value, isNotNull);
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('another language makes the page anew, which still follows the server', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    final before = reading.value;
    addTearDown(() => reading.value = before);
    reading.value = (
      language: const LanguageTag(language: 'da'),
      local: before.local,
      texts: before.texts,
      is24Hour: before.is24Hour,
      dates: before.dates,
    );
    await ctx.settle();
    home.places[1] = _place('m2');
    home.rev++;
    home.change();
    await ctx.settle();
    expect(find.text('Coffee Run'), findsOneWidget);
    expect(find.text('Northlight'), findsNothing);
    await ctx.finish();
  });

  testWidgets('the ordinary minute brings news with no message. Only the changed place fades', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    home.places[1] = _place('m2', stamp: 2);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    await tester.pump(reactionTime ~/ 2);
    expect(find.text('Northlight'), findsOneWidget);
    expect(find.text('Coffee Run'), findsOneWidget);
    expect(find.text('Spring'), findsOneWidget);
    await ctx.settle();
    expect(find.text('Northlight'), findsNothing);
    await ctx.finish();
  });

  testWidgets('an album starts its songs and gives the page its music strip', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    home.places[0] = _place('al1');
    await home.start(phone: _phone);
    await ctx.fingers.tap(tester.getCenter(find.text('Harbour')));
    await ctx.settle();
    expect(ctx.session.player.state.value.item?.id, 's1');
    await ctx.back();
    expect(find.byType(MusicStrip), findsOneWidget);
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('left and right jump. Start again plays from the start, Home leaves the player', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([select]);
    final session = ctx.platform.player.sessions.last;
    await ctx.press([right]);
    expect(session.log.where((change) => change.startsWith('seek ')), isNotEmpty);
    await ctx.press([left]);
    await ctx.press([select]);
    await ctx.press([right, right, select]);
    expect(session.log, contains('seek 0'));
    await ctx.press([select]);
    await ctx.press([right, right, right, select]);
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('Settings turns the simple page on with Carry on, then off again', (tester) async {
    final home = _Home(tester, enabled: false)
      ..places = List.filled(6, null)
      ..rev = 0;
    final ctx = home.ctx;
    await home.start();
    expect(ctx.server.to(_api), isEmpty);
    await ctx.openSettings('Home');
    await ctx.choose('Simple home page');
    await ctx.settle();
    expect(find.text('Carry on'), findsOneWidget);
    expect(find.text('Choose something'), findsNWidgets(5));
    await ctx.press([_zero]);
    await ctx.press([for (var i = 0; i < 16; i++) right, select]);
    await ctx.choose('Home');
    await ctx.choose('Simple home page');
    await ctx.settle();
    expect(find.byType(HomeView), findsOneWidget);
    expect(find.byType(SixPlaces), findsNothing);
    await ctx.finish();
  });

  testWidgets('the saved page stands before the server answers. A press holds a change back and the highlight stays', (
    tester,
  ) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    final wait = Completer<Object?>();
    home.keep();
    ctx.server.answers['GET $_api'] = wait;
    await home.start(window: const Size(1280, 720));
    expect(find.text('Spring'), findsOneWidget);
    wait.complete(home.page);
    await ctx.settle();
    await ctx.press([right]);
    final finger = await tester.startGesture(tester.getCenter(find.text('Northlight')));
    home.rev++;
    home.places[1] = _place('m2', stamp: 2);
    ctx.server.answers['GET $_api'] = home.page;
    home.change();
    await ctx.settle(const Duration(seconds: 2));
    expect(find.text('Northlight'), findsOneWidget);
    await finger.cancel();
    await ctx.settle(const Duration(seconds: 2));
    expect(find.text('Northlight'), findsNothing);
    expect(find.text('Coffee Run'), findsOneWidget);
    ctx.services.hands!.useKeys();
    await ctx.settle();
    expect(tester.widgetList<LargeFocus>(find.byType(LargeFocus)).where((focus) => focus.on), hasLength(1));
    await home.shot('new-from-somebody');
    await ctx.press([select]);
    expect(ctx.session.player.state.value.item?.id, 'm2');
    await ctx.finish();
  });

  testWidgets('a controller can start a place. A mouse can open Everything else and Search', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final home = _Home(tester);
    final ctx = home.ctx;
    final input = StreamController<PadReading>.broadcast(sync: true);
    ctx.platform.gamepads = input.stream;
    await home.start(window: const Size(1280, 800));
    for (final key in [PadButton.down, PadButton.south]) {
      input.add(PadReading(1, {key}));
      input.add(const PadReading(1, {}));
      await ctx.settleMessages();
      await ctx.settle();
    }
    expect(ctx.session.player.state.value.item?.id, 'm13');
    await ctx.back();
    final mouse = TestMouse(ctx);
    await mouse.click(find.text('Everything else'));
    expect(find.byType(ItemGrid), findsOneWidget);
    await mouse.click(find.text('Search'));
    expect(tester.widget<SearchView>(find.byType(SearchView)).largePictures, isTrue);
    await ctx.back();
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
    await input.close();
  });

  testWidgets('away from home the first page has the downloads as large pictures', (tester) async {
    final home = DownloadsHome(tester)..have(['film1']);
    final ctx = home.ctx;
    ctx.platform.store.values[_offer] = jsonEncode(_plugin(true));
    ctx.server.isAway = true;
    await ctx.start(phone: DownloadsHome.phone);
    await ctx.settle(hereWait);
    expect(find.byType(LargeDownloads), findsOneWidget);
    expect(ctx.platform.openings, 1);
    await ctx.press([select]);
    expect(ctx.session.player.state.value.item?.id, 'film1');
    await home.finish();
  });

  testWidgets('the page chooses Danish subtitles. Turning them off affects only this episode', (tester) async {
    final home = _Home(tester)..subtitles = 'large';
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit5]);
    final playback = ctx.session.player.playback;
    expect(playback.state.value.subtitleIndex, 3);
    await ctx.press([select]);
    await ctx.press([right, select]);
    await ctx.press([up, up, select]);
    expect(playback.state.value.subtitleIndex, isNull);
    await ctx.back();
    await ctx.press([LogicalKeyboardKey.digit5]);
    expect(playback.state.value.subtitleIndex, 3);
    await ctx.finish();
  });

  testWidgets('the TV opens the six places with two questions, and reads each as one button', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    expect(find.byType(SixPlaces), findsOneWidget);
    expect(find.byType(HomeView), findsNothing);
    expect(ctx.server.to(_api), hasLength(1));
    expect(ctx.server.to('/Items').where((r) => r.uri.queryParameters.containsKey('ids')), hasLength(1));
    expect(ctx.server.to('/Items/Latest'), isEmpty);
    expect(find.bySemanticsLabel('1, Spring, 24 minutes left'), findsOneWidget);
    expect(find.text('New from Anna'), findsOneWidget);
    expect(find.text('For Sunday'), findsOneWidget);
    expect(find.text('Next: Gran Dillama'), findsOneWidget);
    expect(find.text('On now: Garden Rescue'), findsOneWidget);
    expect(ctx.platform.store.values['s1/u1/simple'], isNotNull);
    await home.shot('six-places-tv');
    await ctx.press([down, select]);
    expect(ctx.session.player.state.value.item?.id, 'm13');
    expect(ctx.server.to('$_api/opened').single.body, {'number': 4, 'stamp': 1});
    await ctx.back();
    expect(find.text('New from Anna'), findsNothing);
    await ctx.press([LogicalKeyboardKey.digit4]);
    expect(ctx.server.to('$_api/opened'), hasLength(1));
    await ctx.finish();
  });

  testWidgets('0 leads to all films, a film asks where and says what makes room', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    expect(find.byType(Everything), findsOneWidget);
    final films = ctx.server.to('/Items').where((r) => r.uri.queryParameters['includeItemTypes'] == 'Movie').first;
    expect(films.uri.queryParameters, containsPair('sortBy', 'SortName'));
    expect(films.uri.queryParameters.containsKey('parentId'), isFalse);
    await ctx.press([down, right, right]);
    await home.shot('everything-else');
    await ctx.press([select]);
    expect(find.byType(SimpleTitle), findsOneWidget);
    expect(find.text('Coffee Run'), findsOneWidget);
    await home.shot('one-film');
    await ctx.press([right, select]);
    expect(find.text('Carry on makes room for it.'), findsOneWidget);
    await home.shot('asking-for-the-place');
    await ctx.press([right, select]);
    await ctx.press([select]);
    expect(find.byType(Everything), findsNothing);
    expect(find.text('Coffee Run'), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('seasons lead to episode pictures and OK plays. Back goes home', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([_zero]);
    await ctx.press([right, select, down]);
    await ctx.press([select]);
    expect(find.text('Episodes'), findsOneWidget);
    await home.shot('one-series');
    await ctx.press([right, select]);
    await home.shot('episodes');
    await ctx.press([down, right, select]);
    expect(ctx.session.player.state.value.item?.id, 'e2');
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('1 resumes. OK pauses, shows four buttons and carries on', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit1]);
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(find.byType(PlayerControls), findsNothing);
    expect(find.byType(SimpleControls), findsNothing);
    expect(ctx.session.player.playback.position.value, const Duration(minutes: 6));
    ctx.platform.player.sessions.last.position = const Duration(minutes: 6, seconds: 1);
    await ctx.session.player.playback.tick();
    await tester.pump();
    await ctx.press([select]);
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
    expect(find.text('Carry on'), findsOneWidget);
    expect(find.text('Start again'), findsOneWidget);
    expect(ctx.session.player.playback.state.value.isStalled, isFalse);
    await home.shot('while-it-plays');
    await ctx.press([select]);
    expect(
      ctx.session.player.playback.state.value.phase,
      PlaybackPhase.playing,
      reason: ctx.session.player.playback.state.value.problem.toString(),
    );
    await ctx.back();
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('2 starts live TV. Only subtitles and Home, and up changes channel', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    if (Platform.environment.containsKey('SHOTS')) {
      ctx.platform.videoFrame = Image.memory(picture('big-buck-bunny-behind-wide-1280'), fit: BoxFit.cover);
    }
    await ctx.press([LogicalKeyboardKey.digit2]);
    await ctx.press([select]);
    expect(find.text('Subtitles'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Start again'), findsNothing);
    ctx.platform.player.sessions.last.position += const Duration(seconds: 1);
    await ctx.session.player.playback.tick();
    await tester.pump();
    await home.shot('live-tv');
    await ctx.press([up]);
    expect(ctx.session.watch.channel.value?.id, 'c2');
    await ctx.finish();
  });

  testWidgets('a channel left for the start page of the TV can be carried on with', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit2]);
    PlaybackPhase phase() => ctx.session.player.playback.state.value.phase;
    expect(phase(), PlaybackPhase.playing);

    hideApp(tester);
    await ctx.settle();
    showApp(tester);
    await ctx.settle();
    expect(phase(), PlaybackPhase.paused);
    expect(find.text('Carry on'), findsOneWidget);
    await home.shot('live-tv-paused');
    await ctx.press([select]);

    expect(phase(), PlaybackPhase.playing);
    expect(find.byType(SimpleControls), findsNothing);
    await ctx.press([select]);
    expect(find.text('Carry on'), findsNothing);
    await ctx.finish();
  });

  testWidgets('a channel paused from another device has the remote on Carry on', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit2, select, right]);
    await ctx.session.player.pause();
    await ctx.settle();

    await ctx.press([select]);

    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);
    expect(find.byType(PlayerScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a tap on the picture carries on with a paused channel', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start(phone: _phone);
    await ctx.press([LogicalKeyboardKey.digit2]);
    await ctx.session.player.pause();
    await ctx.settle();
    expect(find.text('Carry on'), findsOneWidget);

    await tester.tapAt(const Offset(195, 300));
    await ctx.settle();

    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);
    expect(find.byType(SimpleControls), findsNothing);
    await ctx.finish();
  });

  testWidgets('left and right stop at the ends of the buttons and leave the film where it is', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    await ctx.press([LogicalKeyboardKey.digit1, select]);
    final position = ctx.session.player.playback.position;
    final start = position.value;
    await ctx.press([LogicalKeyboardKey.mediaFastForward]);
    final further = position.value;
    expect(further, greaterThan(start));

    await ctx.press([left]);
    expect(position.value, further);
    await ctx.press([right, right, right, right, right]);
    expect(position.value, further);

    await ctx.press([select]);
    expect(find.byType(SixPlaces), findsOneWidget);
    await ctx.finish();
  });

  for (final (name, size) in [
    ('phone', _phone),
    ('sideways', const Size(844, 390)),
    ('tablet', const Size(768, 1024)),
    ('window', const Size(1080, 650)),
  ]) {
    testWidgets('all six and Everything else fit on a $name at each zoom', (tester) async {
      final home = _Home(tester);
      final ctx = home.ctx;
      final window = name == 'window';
      await home.start(phone: window ? null : size, window: window ? size : null);
      if (name == 'phone') await home.shot('six-places-phone');
      for (final zoom in DisplayZoom.levels) {
        ctx.session.preferences.zoom.value = zoom;
        await ctx.settle();
        expect(find.byType(SixPlaces), findsOneWidget);
        for (final n in [0, 1, 2, 3, 4, 5, 6]) {
          expect(find.text('$n').hitTestable(), findsOneWidget);
        }
        expect(tester.getCenter(find.text('3')).dy == tester.getCenter(find.text('1')).dy, name != 'phone');
      }
      await ctx.finish();
    });
  }

  for (final (name, phone, window) in [
    ('TV', null, null),
    ('phone', _phone, null),
    ('phone on its side', const Size(844, 390), null),
    ('tablet', const Size(768, 1024), null),
    ('window', null, const Size(1080, 650)),
    ('large window', null, const Size(1440, 900)),
  ]) {
    testWidgets('the music that plays covers nothing in Everything else on a $name at each zoom', (tester) async {
      final home = _Home(tester)..places[0] = _place('al1');
      final ctx = home.ctx;
      await home.start(phone: phone, window: window);
      await ctx.press([LogicalKeyboardKey.digit1]);
      await ctx.back();
      Rect playing() =>
          tester.getRect(find.byType(MusicSign).evaluate().isEmpty ? find.byType(MusicStrip) : find.byType(MusicSign));
      for (final zoom in [80, 100, 125]) {
        ctx.session.preferences.zoom.value = zoom;
        await ctx.settle();
        await ctx.press([_zero]);
        Finder inButtons(Finder what) => find.descendant(of: find.byType(LargeButtons), matching: what);
        final buttons = inButtons(find.byType(LargeFocus));
        for (final part in [
          inButtons(find.byType(SingleChildScrollView)),
          buttons.at(buttons.evaluate().length - 2),
          buttons.last,
        ]) {
          expect(tester.getRect(part).overlaps(playing()), isFalse, reason: 'at $zoom');
        }
        await ctx.press([for (var i = 0; i < 16; i++) right]);
        await home.shot('music-$name-$zoom'.replaceAll(' ', '-'));
        await ctx.press([select]);
        expect(find.byType(SettingsView), findsOneWidget);
        await ctx.back();
        await ctx.press([left, select]);
        expect(find.byType(SearchView), findsOneWidget);
        await ctx.back();
        await ctx.back();
        expect(find.byType(SixPlaces), findsOneWidget);
      }
      await ctx.finish();
    });
  }

  testWidgets('the library under the highlight is in sight once music has taken room from the row', (tester) async {
    final home = _Home(tester);
    final ctx = home.ctx;
    await home.start();
    ctx.session.preferences.zoom.value = 125;
    await ctx.press([_zero]);
    await ctx.press([right, right, right, right]);

    unawaited(ctx.session.player.play(BaseItemDto(newSong(1))));
    await ctx.settle();
    await ctx.back();

    expect(find.byType(MusicSign), findsOneWidget);
    final row = tester.getRect(
      find.descendant(of: find.byType(LargeButtons), matching: find.byType(SingleChildScrollView)),
    );
    final lit = tester.getRect(find.byWidgetPredicate((widget) => widget is LargeFocus && widget.on));
    expect(lit.left, greaterThan(row.left));
    expect(lit.right, lessThan(row.right));
    await ctx.finish();
  });

  testWidgets('empty places open Everything else. Digits here leave the places alone', (tester) async {
    final home = _Home(tester)..places = List.filled(6, null);
    final ctx = home.ctx;
    await home.start(phone: _phone);
    await home.shot('empty-places');
    await ctx.fingers.tap(tester.getCenter(find.text('4')));
    await ctx.settle();
    expect(find.byType(Everything), findsOneWidget);
    await ctx.press([LogicalKeyboardKey.digit1]);
    expect(find.byType(PlayerScreen), findsNothing);
    await ctx.finish();
  });
}
