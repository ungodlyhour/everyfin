import 'dart:async';

import 'package:client/components/desk_field.dart';
import 'package:client/components/item_grid.dart';
import 'package:client/screens/item_menu.dart';
import 'package:client/screens/live_tv/live_tv_actions.dart';
import 'package:client/screens/settings/settings_page.dart';
import 'package:client/screens/simple_home/care/care_page.dart';
import 'package:client/screens/simple_home/care/places.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'settings_in_hand.dart';
import 'simple_pictures.dart';

const _api = '/everyfin/api/simple/1';
const _people = '/everyfin/api/care/1/people';
const _me = '/everyfin/api/care/1/me';
const _rose = '$_api/rose';
const _way = 'People I look after';
const _more = "Put on somebody's home page";
const _put = 'Put something there';
const _play = 'Start something on their TV now';
const _save = "Put it on Rose's home page";
const _changed = 'Someone changed the page. Here it is now. Check your choice and try again.';

typedef _Json = Map<String, Object?>;

_Json _place(String title, [int stamp = 1]) => {
  'title': title,
  'stamp': stamp,
  'words': null,
  'at': '2026-12-27T12:00:00Z',
};
final _titles = [
  for (final (i, name) in [
    'Wing It!',
    'Northlight',
    'Harbour One',
    'The Daily Dweebs',
    'Caminandes',
    'Family photos',
  ].indexed)
    newFilm(
      i + 1,
      extra: {
        'Name': name,
        'Type': ['Movie', 'TvChannel', 'TvChannel', 'Movie', 'Series', 'PhotoAlbum'][i],
        'ImageTags': {'Primary': 'image$i'},
      },
    ),
];

class _Family {
  _Family(
    WidgetTester tester, {
    this.admin = false,
    bool helped = false,
    bool helper = true,
    bool own = false,
    bool several = false,
  }) : ctx = TestContext(tester, {}) {
    simplePictures(ctx, _titles);
    ctx.server.answers
      ..['GET /everyfin/api/about'] = {
        'plugin': '1',
        'features': {
          'simple': {
            'v': [1],
            'on': true,
            'enabled': own,
          },
          'care': {
            'v': [1],
            'on': helper || helped,
            'hasHelpers': helped,
            'looksAfter': helper,
            'administrator': admin,
          },
        },
      }
      ..['GET $_me'] = {
        'helpers': [
          if (helped) ...['Anna', 'James'],
        ],
        'people': [
          {'id': 'rose', 'name': 'Rose'},
          if (several) {'id': 'james', 'name': 'James'},
        ],
      }
      ..['GET $_people'] = {
        'people': [
          {
            'name': 'Rose',
            'id': 'rose',
            'helpers': ['james'],
            'rev': 'james',
          },
          {'name': 'James', 'id': 'james', 'helpers': <String>[], 'rev': ''},
          {'name': 'Zed', 'id': 'u1', 'helpers': <String>[], 'rev': ''},
        ],
      }
      ..['GET $_rose'] = page
      ..['GET $_api/james'] = page
      ..['GET $_api/u1'] = {...page, 'places': List<Object?>.filled(6, null)}
      ..['GET /Items'] = newPage(_titles)
      ..['PUT $_rose'] = save
      ..['PUT $_api/u1'] = save
      ..['POST $_rose/play'] = {'state': 'sent'};
  }

  final TestContext ctx;
  final bool admin;
  final _Json page = {
    'on': true,
    'subtitles': 'large',
    'rev': 6,
    'places': <_Json?>[
      for (final id in ['carry', 'm2', 'm3', 'm4', 'm5', 'm6']) _place(id),
    ],
  };
  _Json? sent;
  bool conflict = false;

  Object save(ApiRequest request) {
    sent = request.body! as _Json;
    final rev = (page['rev']! as int) + 1;
    page['rev'] = rev;
    final places = page['places']! as List<_Json?>;
    if (conflict) {
      conflict = false;
      places[3] = _place('m3', rev);
      return ApiResponse(409, page);
    }
    if (sent case {'number': final int n, 'title': final String id}) {
      places[n - 1] = id == 'empty' ? null : _place(id, rev);
    }
    for (final key in ['on', 'subtitles']) {
      if (sent!.containsKey(key)) page[key] = sent![key];
    }
    return page;
  }

  Future<void> settings([Size? phone = phoneSize]) async {
    await ctx.start(phone: phone, edges: phone == null ? EdgeInsets.zero : phoneEdges);
    ctx.session.places.add(Place.settings);
    await ctx.settle();
    if (phone == null) return ctx.choose('Home');
    ctx.services.hands!.useFinger();
    await ctx.settle();
    await ctx.tapRow('Home');
  }

  Future<void> tap(String label) async {
    final text = find.text(label).last;
    await ctx.tester.ensureVisible(text);
    await ctx.settle();
    await ctx.fingers.tap(ctx.tester.getCenter(text));
    await ctx.settle();
  }

  Future<void> pickFilm() async {
    await ctx.tapRow('Films');
    expect(find.byType(ItemGrid), findsOneWidget);
    await tap('Wing It!');
  }
}

void main() {
  testWidgets('Settings follows helpers arriving and leaving, and asks for their names once somebody wants those', (
    tester,
  ) async {
    final f = _Family(tester, helper: false, helped: true);
    final ctx = f.ctx;
    const row = 'Who looks after my home page';
    const about = 'GET /everyfin/api/about';
    final offer = ctx.server.answers[about];
    ctx.server.answers[about] = 404;
    await f.settings();
    expect(ctx.rows, isNot(contains(row)));

    ctx.server.answers[about] = offer;
    await ctx.session.plugin.ask();
    await ctx.settle();
    expect(ctx.rows, contains(row));
    expect(ctx.rows, isNot(contains(_way)));
    expect(ctx.server.to(_me), isEmpty);
    await ctx.tapRow(row);
    expect(ctx.server.to(_me), hasLength(1));
    expect(ctx.server.to(_people), isEmpty);
    expect(find.text('Anna\nJames'), findsOneWidget);
    await ctx.back();

    ctx.server.answers[about] = 404;
    await ctx.session.plugin.ask();
    await ctx.settle();
    expect(ctx.rows, isNot(contains(row)));
    await ctx.finish();
  });

  testWidgets('the two simple home page rows stand together, each with an explanation', (tester) async {
    final f = _Family(tester);
    await f.settings();
    final rows = f.ctx.rows.toList();
    expect(rows.indexOf(_way), rows.indexOf('Simple home page') + 1);
    expect(find.text('What is on their simple home page'), findsOneWidget);
    await f.ctx.finish();
  });

  testWidgets('without a page or anyone to look after there is no way in and no question', (tester) async {
    final f = _Family(tester, helper: false);
    await f.settings();
    expect(f.ctx.rows, isNot(contains(_way)));
    final context = tester.element(find.byType(SettingsPage));
    expect(putOnHomePage(context, BaseItemDto(newFilm(1))), isNull);
    expect(f.ctx.server.requests.where((r) => r.uri.path.startsWith(_api) || r.uri.path.startsWith(_me)), isEmpty);
    await f.ctx.finish();
  });

  testWidgets('one person opens straight away, with the six places and private Carry on', (tester) async {
    final f = _Family(tester);
    await f.settings();
    expect(f.ctx.server.to(_me), isEmpty);
    await f.ctx.tapRow(_way);
    expect(find.text("Rose's home page"), findsOneWidget);
    expect(find.text('Carry on'), findsOneWidget);
    expect(find.text('Who looks after this page'), findsNothing);
    await simpleShot(f.ctx, 'phone-page');
    await f.tap('Northlight');
    await f.ctx.tapRow('Carry on');
    expect(f.sent, {'number': 2, 'rev': 6, 'title': 'carry'});
    await f.tap('Harbour One');
    await f.ctx.tapRow('Empty this place');
    expect(f.sent, {'number': 3, 'rev': 7, 'title': 'empty'});
    await f.tap('Simple home page');
    expect(f.sent, {'rev': 8, 'on': false});
    await f.tap('Subtitles');
    await f.ctx.tapRow('Off');
    expect(f.sent, {'rev': 9, 'subtitles': 'off'});
    await f.ctx.finish();
  });

  testWidgets('leaving words with the same film makes no title give way', (tester) async {
    final f = _Family(tester);
    (f.page['places']! as List<_Json?>)[3] = _place('m1');
    await f.settings();
    await f.ctx.tapRow(_way);
    await f.tap(_put);
    await f.pickFilm();
    await f.tap('Wing It!');
    expect(find.text('Wing It! makes room for it.'), findsNothing);
    await tester.enterText(find.byType(DeskField), 'For Sunday');
    await f.ctx.settle();
    await f.tap(_save);
    expect(f.sent, {'number': 4, 'rev': 6, 'title': 'm1', 'words': 'For Sunday'});
    await f.ctx.finish();
  });

  testWidgets('a film from the library makes room in a place, with the same words after a conflict', (tester) async {
    final f = _Family(tester)..conflict = true;
    await f.settings();
    await f.ctx.tapRow(_way);
    await f.tap(_put);
    await f.pickFilm();
    await f.tap('The Daily Dweebs');
    expect(find.text('The Daily Dweebs makes room for it.'), findsOneWidget);
    await tester.enterText(find.byType(DeskField), 'The cat is just like Milo!');
    await f.ctx.settle();
    await simpleShot(f.ctx, 'phone-put');
    await f.tap(_save);
    expect(find.text(_changed), findsWidgets);
    expect(find.text('Harbour One makes room for it.'), findsOneWidget);
    expect(find.text('Wing It!'), findsNWidgets(2));
    await f.tap(_save);
    expect(f.sent, {'number': 4, 'rev': 7, 'title': 'm1', 'words': 'The cat is just like Milo!'});
    expect(find.text("Rose's home page"), findsOneWidget);
    expect(find.text("On Rose's home page now."), findsWidgets);
    await f.ctx.finish();
  });

  testWidgets('an administrator on a tablet sees everybody else and can change who helps', (tester) async {
    final f = _Family(tester, admin: true);
    await f.settings(tabletSize);
    await f.ctx.tapRow(_way);
    expect(f.ctx.rows, containsAll(['James', 'Rose']));
    await f.ctx.tapRow('James');
    expect(find.text("James' home page"), findsOneWidget);
    expect(tester.getSize(find.byType(SixPlaces)).width, greaterThan(700));
    await simpleShot(f.ctx, 'tablet-page');
    await f.tap('Harbour One');
    await f.ctx.tapRow(_put);
    await f.pickFilm();
    expect(find.text("Put it on James' home page").hitTestable(), findsOneWidget);
    await simpleShot(f.ctx, 'tablet-put');
    await f.ctx.back();
    f.ctx.server.answers['PUT $_people/james'] = {
      'id': 'james',
      'name': 'James',
      'helpers': ['rose'],
      'rev': 'rose',
    };
    await f.tap('Who looks after this page');
    expect(f.ctx.rows, isNot(contains('James')));
    await f.ctx.tapRow('Rose');
    expect(f.ctx.server.to('$_people/james').single.body, {
      'helpers': ['rose'],
      'rev': '',
    });
    await f.ctx.back();
    expect(find.text('Rose'), findsWidgets);
    await f.ctx.finish();
  });

  testWidgets('an administrator can take a helper off after another has changed the list', (tester) async {
    final f = _Family(tester, admin: true);
    await f.settings(tabletSize);
    await f.ctx.tapRow(_way);
    await f.ctx.tapRow('Rose');
    await f.tap('Who looks after this page');
    final updated = {
      'id': 'rose',
      'name': 'Rose',
      'helpers': ['james', 'u1'],
      'rev': 'james.u1',
    };
    final people = f.ctx.server.answers['GET $_people']! as _Json;
    (people['people']! as List<Object?>)[0] = updated;
    f.ctx.server.answers['PUT $_people/rose'] = 409;
    await f.ctx.tapRow('James');
    expect(find.text(_changed), findsWidgets);
    f.ctx.server.answers['PUT $_people/rose'] = {
      ...updated,
      'helpers': ['u1'],
      'rev': 'u1',
    };
    await f.ctx.tapRow('James');
    expect(f.ctx.server.to('$_people/rose').last.body, {
      'rev': 'james.u1',
      'helpers': ['u1'],
    });
    await f.ctx.back();
    expect(find.text('Zed'), findsWidgets);
    await f.ctx.finish();
  });

  testWidgets('pressing again while the libraries are on their way opens one list', (tester) async {
    final f = _Family(tester);
    await f.settings();
    await f.ctx.tapRow(_way);
    final views = Completer<Object?>();
    f.ctx.server.answers['GET /UserViews'] = views;
    final before = f.ctx.server.to('/UserViews').length;
    await f.tap(_put);
    await f.tap(_put);
    await f.tap(_play);
    expect(f.ctx.server.to('/UserViews'), hasLength(before + 1));
    views.complete(
      newPage([
        {'Id': 'a', 'Name': 'Films', 'CollectionType': 'movies'},
      ]),
    );
    await f.ctx.settle();
    expect(find.text('Films'), findsOneWidget);
    await f.ctx.back();
    expect(find.text('Films'), findsNothing);
    await f.tap(_put);
    expect(find.text('Films'), findsOneWidget);
    await f.ctx.finish();
  });

  testWidgets('with the remote a place can be chosen across a row and down', (tester) async {
    final f = _Family(tester);
    await f.settings(null);
    await f.ctx.choose(_way);
    expect(tester.getSize(find.byType(SixPlaces)).width, greaterThan(600));
    expect(tester.getRect(find.byType(SixPlaces)).right, lessThan(tester.getRect(find.text(_put)).left));
    expect(tester.getSize(find.text('Northlight')).height, greaterThanOrEqualTo(21));
    await simpleShot(f.ctx, 'tv-page');
    await f.ctx.press([right, down, select]);
    await f.ctx.choose('Carry on');
    expect(f.sent, {'number': 5, 'rev': 6, 'title': 'carry'});
    await f.ctx.press([right, right]);
    await f.ctx.choose(_put);
    await f.ctx.choose('Films');
    await f.ctx.press([select]);
    expect(find.byType(SixPlaces), findsOneWidget);
    await f.ctx.press([down, select]);
    expect(find.text('The Daily Dweebs makes room for it.'), findsOneWidget);
    expect(tester.getSize(find.byType(SixPlaces)).width, greaterThan(600));
    await simpleShot(f.ctx, 'tv-put');
    await f.ctx.press([down, down, select]);
    expect(f.sent, {'number': 4, 'rev': 7, 'title': 'm1'});
    await f.ctx.finish();
  });
  for (final (state, message) in [
    ('away', "Rose's TV is off or showing something else."),
    ('sent', "On its way to Rose's TV."),
    ('not_visible', 'Rose cannot see this film.'),
  ]) {
    testWidgets('starting a film on their TV says only "$message"', (tester) async {
      final f = _Family(tester);
      f.ctx.server.answers['POST $_rose/play'] = {'state': state};
      await f.settings();
      await f.ctx.tapRow(_way);
      await f.tap(_play);
      await f.pickFilm();
      expect(f.ctx.server.to('$_rose/play').single.body, {'title': 'm1'});
      expect(find.text(message), findsWidgets);
      expect(find.byType(CarePage), findsOneWidget);
      await f.ctx.finish();
    });
  }

  testWidgets("a live channel can be started from the helper's libraries", (tester) async {
    final f = _Family(tester);
    await f.settings();
    await f.ctx.tapRow(_way);
    f.ctx.server.answers['GET /UserViews'] = newPage([
      {'Id': 'tv', 'Name': 'Channels', 'Type': 'CollectionFolder', 'CollectionType': 'livetv'},
    ]);
    f.ctx.server.answers['GET /LiveTv/Channels'] = newPage([
      {'Id': 'north', 'Name': 'North TV', 'Type': 'TvChannel'},
    ]);
    await f.tap(_play);
    await f.ctx.tapRow('Channels');
    await f.tap('North TV');
    expect(f.ctx.server.to('$_rose/play').single.body, {'title': 'north'});
    expect(find.text("On its way to Rose's TV."), findsWidgets);
    await f.ctx.finish();
  });

  testWidgets('a search from one place comes back there and a refusal keeps the note', (tester) async {
    final f = _Family(tester);
    await f.settings();
    await f.ctx.tapRow(_way);
    await f.tap('Northlight');
    await f.ctx.tapRow(_put);
    await f.ctx.tapRow('Search');
    await tester.enterText(find.byType(DeskField), 'Wing');
    await f.ctx.settle();
    await f.tap('Done');
    expect(f.ctx.server.to('/Items').last.uri.queryParameters['searchTerm'], 'Wing');
    await f.tap('Wing It!');
    expect(find.text('Northlight makes room for it.'), findsOneWidget);
    await tester.enterText(find.byType(DeskField), 'a' * 201);
    await f.tap(_save);
    expect(find.textContaining('200 characters'), findsWidgets);
    expect(f.sent, isNull);
    await tester.enterText(find.byType(DeskField), 'Keep this');
    f.ctx.server.answers['PUT $_rose'] = {'state': 'not_visible'};
    await f.tap(_save);
    expect(find.text('Rose cannot see this film.'), findsWidgets);
    expect(find.text('Keep this'), findsOneWidget);
    f.ctx.server.answers['PUT $_rose'] = 404;
    await f.tap(_save);
    expect(find.text('You can no longer look after this home page.'), findsWidgets);
    expect(find.byType(CarePage), findsNothing);
    expect(f.ctx.rows, contains(_way));
    await f.ctx.finish();
  });

  testWidgets('the helper can put each kind on a page, including a channel with its own menu', (tester) async {
    final f = _Family(tester);
    await f.settings();
    final context = tester.element(find.byType(SettingsPage));
    for (final kind in [
      'Movie',
      'Series',
      'MusicAlbum',
      'Playlist',
      'PhotoAlbum',
      'Folder',
      'Book',
      'TvChannel',
      'Season',
      'Audio',
    ]) {
      final item = BaseItemDto({'Id': 'm1', 'Name': 'Test', 'Type': kind});
      final menu = kind == 'TvChannel' ? channelActions(context, item) : itemActions(context, item);
      expect(menu.any((entry) => entry.label == _more), !['Season', 'Audio'].contains(kind), reason: kind);
    }
    expect(f.ctx.server.to(_me), isEmpty);
    await f.ctx.finish();
  });

  testWidgets('More allows a choice of people and returns to the film after saving', (tester) async {
    final f = _Family(tester, several: true, own: true);
    await f.ctx.start();
    await f.ctx.press([LogicalKeyboardKey.digit0]);
    await f.ctx.press([down]);
    await f.ctx.hold(select);
    await f.ctx.choose(_more);
    expect(f.ctx.rows, containsAll(['My home page', 'Rose', 'James']));
    await f.ctx.choose('Rose');
    await f.ctx.press([select, down, down, down, down, select]);
    expect(f.sent, {'rev': 6, 'number': 1, 'title': 'm1'});
    expect(find.byType(CarePage), findsNothing);
    await f.ctx.finish();
  });

  testWidgets('a simple page of my own needs no list of other people', (tester) async {
    final f = _Family(tester, helper: false, own: true);
    await f.settings();
    expect(f.ctx.rows, isNot(contains(_way)));
    final context = tester.element(find.byType(SettingsPage));
    final action = putOnHomePage(context, BaseItemDto(newFilm(1)))!;
    action.onSelect();
    await f.ctx.settle();
    expect(f.ctx.server.to(_me), isEmpty);
    expect(find.text('A few words with it'), findsNothing);
    await f.tap('Put it on my home page');
    expect(find.text('Choose a place'), findsWidgets);
    await f.tap('Empty');
    await f.tap('Put it on my home page');
    expect(f.ctx.server.to('$_api/u1').last.body, {'rev': 6, 'number': 6, 'title': 'm1'});
    await f.ctx.finish();
  });

  testWidgets('an open page closes if a helper loses this person but still looks after others', (tester) async {
    final f = _Family(tester, several: true);
    await f.settings();
    await f.ctx.tapRow(_way);
    await f.ctx.tapRow('Rose');
    expect(f.ctx.server.to('$_people/rose'), isEmpty);
    f.ctx.server.answers['GET $_people/rose'] = 404;
    await tester.pump(const Duration(minutes: 1));
    await f.ctx.settle();
    expect(find.text('You can no longer look after this home page.'), findsWidgets);
    expect(find.byType(CarePage), findsNothing);
    await f.ctx.finish();
  });

  testWidgets('a switch that clashes can be tried again with one press', (tester) async {
    final f = _Family(tester)..conflict = true;
    await f.settings();
    await f.ctx.tapRow(_way);
    await f.tap('Simple home page');
    expect(find.text(_changed), findsWidgets);
    await f.tap('Try again');
    expect(f.sent, {'rev': 7, 'on': false});
    await f.tap('Subtitles');
    await f.ctx.tapRow('On');
    expect(f.sent, {'rev': 8, 'subtitles': 'on'});
    await f.tap('Subtitles');
    await f.ctx.tapRow('On, large');
    expect(f.sent, {'rev': 9, 'subtitles': 'large'});
    await f.ctx.finish();
  });
}
