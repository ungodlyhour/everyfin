import 'dart:async';

import 'package:client/components/item_card.dart';
import 'package:client/constants.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

const _about = 'GET /everyfin/api/about';
const _plugin = {
  'plugin': '0.5.0',
  'features': {
    'watching': {
      'on': true,
      'v': [1],
    },
  },
};
const _remove = 'Remove from Continue watching';
const _series = 'Remove the whole series';
final _begun = newFilm(
  1,
  extra: {
    'UserData': {'PlaybackPositionTicks': 18000000000},
  },
);
const _done = 'Removed. Your place is saved.';
const _address = '/everyfin/api/watching/1/removed';
const _removed = {'state': 'removed', 'changed': true};

Map<String, Object?> _episode(int number, String series) => {
  ...newFilm(number),
  'Type': 'Episode',
  'SeriesName': series,
  'SeriesId': series,
  'IndexNumber': number,
  'ParentIndexNumber': 1,
};

String? _highlight(WidgetTester tester) =>
    tester.widgetList<ItemCard>(find.byType(ItemCard)).where((card) => card.isFocused).singleOrNull?.item.id;

void main() {
  for (final early in [false, true]) {
    testWidgets(
      'a menu opened before discovery keeps the place when the answer comes ${early ? "before" : "after"} choosing',
      (tester) async {
        final about = Completer<Object?>();
        final ctx = TestContext(tester, {
          _about: about,
          'GET /Items/m1': _begun,
          'PUT $_address/m1': _removed,
          'POST /UserItems/m1/UserData': <String, Object?>{},
        });
        await ctx.start();
        await ctx.hold(select);
        if (early) {
          about.complete(_plugin);
          await ctx.settle();
        }
        await ctx.choose(_remove);
        if (!early) {
          expect(ctx.server.changes, isEmpty);
          about.complete(_plugin);
          await ctx.settle();
        }
        expect(ctx.server.changes, ['PUT $_address/m1']);
        expect(ctx.server.to('/everyfin/api/about'), hasLength(1));
        await ctx.finish();
      },
    );
  }

  testWidgets('a failed discovery cannot forget the place and a later choice tries again', (tester) async {
    final ctx = TestContext(tester, {
      _about: 500,
      'GET /Items/m1': _begun,
      'POST /UserItems/m1/UserData': <String, Object?>{},
      'PUT $_address/m1': _removed,
    });
    await ctx.start();
    await ctx.hold(select);
    await ctx.choose(_remove);
    expect(ctx.server.changes, isEmpty);
    ctx.server.answers[_about] = _plugin;
    await ctx.hold(select);
    await ctx.choose(_remove);
    expect(ctx.server.changes, ['PUT $_address/m1']);
    await ctx.finish();
  });

  testWidgets('a phone offers no Undo when somebody has already taken the film out', (tester) async {
    final ctx = TestContext(tester, {
      _about: _plugin,
      'PUT $_address/m1': {'state': 'removed', 'changed': false},
      'GET /Items/Latest': [newFilm(2)],
    });
    await ctx.start(phone: const Size(390, 844));
    ctx.server.answers['GET /UserItems/Resume'] = newPage(const []);
    await ctx.fingers.hold(tester.getCenter(find.text('Film 1').first));
    await ctx.settle();
    await ctx.fingers.tap(tester.getCenter(find.text(_remove)));
    await ctx.settle();
    expect(find.text('Film 1'), findsNothing);
    expect(find.text('Undo'), findsNothing);
    await ctx.finish();
  });

  testWidgets('another eligible episode can come before the new highlight without taking it', (tester) async {
    final first = _episode(1, 'harbour');
    final next = _episode(2, 'harbour');
    final ctx = TestContext(tester, {
      _about: _plugin,
      'GET /UserItems/Resume': newPage([first, next, newFilm(3)]),
      'GET /Items/m1': first,
      'PUT $_address/m1': _removed,
    });
    await ctx.start();
    ctx.session.preferences.isNextUpMerged.value = true;
    await ctx.settle();
    expect(_highlight(tester), 'm1');
    final again = ctx.server.answers['GET /UserItems/Resume'] = Completer<Object?>();
    await ctx.hold(select);
    await ctx.choose(_remove);
    expect(_highlight(tester), 'm3');
    again.complete(newPage([next, newFilm(3)]));
    await ctx.settle();
    expect(_highlight(tester), 'm3');
    await ctx.press([left]);
    expect(_highlight(tester), 'm2');
    await ctx.finish();
  });

  testWidgets('a film goes at once and the next card in the same row has the highlight', (tester) async {
    final ctx = TestContext(tester, {
      _about: _plugin,
      'GET /UserItems/Resume': newPage([newFilm(1), newFilm(2), newFilm(3)]),
      'PUT $_address/m2': _removed,
    });
    await ctx.start();
    await ctx.press([right]);
    expect(_highlight(tester), 'm2');
    await ctx.hold(select);
    expect(ctx.choices, isNot(contains(_series)));
    ctx.server.answers['GET /UserItems/Resume'] = newPage([newFilm(1), newFilm(3)]);
    await ctx.choose(_remove);

    expect(ctx.server.changes, ['PUT $_address/m2']);
    expect(ctx.server.to('/UserItems/Resume'), hasLength(2));
    expect(_highlight(tester), 'm3');
    expect(find.text(_done), findsOneWidget);
    await ctx.press([left]);
    expect(_highlight(tester), 'm1');
    await ctx.finish();
  });

  for (final merged in [false, true]) {
    testWidgets('an episode only in Next up can go alone with the rows ${merged ? "together" : "apart"}', (
      tester,
    ) async {
      final episode = _episode(8, 'harbour');
      final ctx = TestContext(tester, {
        _about: _plugin,
        'GET /UserItems/Resume': newPage(const []),
        'GET /Shows/NextUp': newPage([episode, _episode(9, 'hills')]),
        'GET /Items/m8': episode,
        'PUT $_address/m8': _removed,
      });
      await ctx.start();
      ctx.session.preferences.isNextUpMerged.value = merged;
      await ctx.settle();
      expect(_highlight(tester), 'm8');
      await ctx.hold(select);
      expect(ctx.choices, containsAll([_remove, _series]));
      ctx.server.answers['GET /Shows/NextUp'] = newPage([_episode(9, 'hills')]);
      await ctx.choose(_remove);

      expect(ctx.server.changes, ['PUT $_address/m8']);
      expect(_highlight(tester), 'm9');
      await ctx.finish();
    });
  }

  testWidgets('taking out the whole series empties both rows and the highlight stays on the page', (tester) async {
    final first = _episode(1, 'harbour');
    final ctx = TestContext(tester, {
      _about: _plugin,
      'GET /UserItems/Resume': newPage([first]),
      'GET /Items/m1': first,
      'GET /Shows/NextUp': newPage([_episode(2, 'harbour')]),
      'PUT $_address/harbour': _removed,
    });
    await ctx.start();
    await ctx.hold(select);
    ctx.server.answers['GET /UserItems/Resume'] = newPage(const []);
    ctx.server.answers['GET /Shows/NextUp'] = newPage(const []);
    await ctx.choose(_series);

    expect(ctx.server.changes, ['PUT $_address/harbour']);
    expect(ctx.session.home.shelves.visible.value!.single.kind, ShelfKind.latest);
    expect(_highlight(tester), 'm1');
    await ctx.finish();
  });

  testWidgets('an older plugin offers no removal for an episode that has yet to start', (tester) async {
    final episode = _episode(8, 'harbour');
    final ctx = TestContext(tester, {
      _about: {'plugin': '0.4.0', 'features': <String, Object?>{}},
      'GET /Shows/NextUp': newPage([episode]),
      'GET /Items/m8': episode,
    });
    await ctx.start();
    await ctx.press([down]);
    await ctx.hold(select);
    expect(ctx.choices, isNot(contains(_remove)));
    expect(ctx.choices, isNot(contains(_series)));
    await ctx.finish();
  });

  testWidgets('a menu that promised to keep the place cannot forget it if the plugin goes away', (tester) async {
    final ctx = TestContext(tester, {_about: _plugin, 'GET /Items/m1': _begun});
    await ctx.start();
    await ctx.hold(select);
    ctx.server.answers[_about] = 404;
    await ctx.session.plugin.ask();
    await ctx.choose(_remove);
    expect(ctx.server.changes, isEmpty);
    expect(_highlight(tester), 'm1');
    await ctx.finish();
  });

  testWidgets('when the plugin refuses the place stays and the title still has the highlight', (tester) async {
    final ctx = TestContext(tester, {_about: _plugin, 'PUT $_address/m1': 403});
    await ctx.start();
    await ctx.hold(select);
    await ctx.choose(_remove);

    expect(ctx.server.changes, ['PUT $_address/m1']);
    expect(_highlight(tester), 'm1');
    expect(find.text("Your account isn't allowed to do that"), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a film only in a library row goes from there too', (tester) async {
    final ctx = TestContext(tester, {
      _about: _plugin,
      'GET /DisplayPreferences/usersettings': {
        'CustomPrefs': {'landing-films': 'suggestions'},
      },
      'PUT $_address/m7': _removed,
    });
    await ctx.start();
    ctx.server.answers['GET /UserItems/Resume'] = newPage([newFilm(7), newFilm(8)]);
    await ctx.press([up, right, select]);
    expect(_highlight(tester), 'm7');
    ctx.server.answers['GET /UserItems/Resume'] = newPage([newFilm(8)]);
    await ctx.hold(select);
    await ctx.choose(_remove);
    expect(ctx.server.changes, ['PUT $_address/m7']);
    expect(_highlight(tester), 'm8');
    await ctx.finish();
  });

  testWidgets('whoever comes next sees nothing of the removal', (tester) async {
    final answer = Completer<Object?>();
    final ctx = TestContext(tester, {_about: _plugin, 'PUT $_address/m1': answer});
    await ctx.start();
    await ctx.hold(select);
    await ctx.choose(_remove);
    expect(ctx.server.changes, ['PUT $_address/m1']);
    await ctx.services.accounts.activate(null);
    await ctx.settle();
    answer.complete(_removed);
    await ctx.settle();
    expect(find.text(_done), findsNothing);
    await ctx.finish();
  });

  for (final undo in [true, false]) {
    testWidgets('a phone offers to undo what went from the head ${undo ? "until taken back" : "for a while"}', (
      tester,
    ) async {
      if (undo) {
        tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          accessibleNavigation: true,
        );
        addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      final ctx = TestContext(tester, {
        _about: _plugin,
        'PUT $_address/m1': _removed,
        'DELETE $_address/m1': {'state': 'restored', 'changed': true},
        'GET /Items/Latest': [newFilm(2)],
      });
      await ctx.start(phone: const Size(390, 844));
      ctx.server.answers['GET /UserItems/Resume'] = newPage(const []);
      await ctx.fingers.hold(tester.getCenter(find.text('Film 1').first));
      await ctx.settle();
      await ctx.fingers.tap(tester.getCenter(find.text(_remove)));
      await ctx.settle();

      expect(find.text('Film 1'), findsNothing);
      expect(find.text(_done), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      if (undo) {
        ctx.server.answers['GET /UserItems/Resume'] = newPage([_begun]);
        await ctx.settle(undoDuration * 2);
        await ctx.fingers.tap(tester.getCenter(find.text('Undo')));
        await ctx.settle();
        expect(find.text('Film 1'), findsOneWidget);
        expect(find.text('It is as it was before'), findsOneWidget);
      } else {
        await ctx.settle(undoDuration);
        expect(find.text('Film 1'), findsNothing);
      }
      expect(find.text('Undo'), findsNothing);
      expect(ctx.server.changes, ['PUT $_address/m1', if (undo) 'DELETE $_address/m1']);
      await ctx.finish();
    });
  }
}
