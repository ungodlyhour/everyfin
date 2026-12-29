import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fakes.dart';

const _about = 'GET /everyfin/api/about';
const _key = 's1/u1/plugin';
const _echo = PluginFeature('echo');

Object? _example(String name) => jsonDecode(readFile('../../plugin/examples/about/$name.json'));

Map<String, Object?> _saying(Map<String, Object?> features) => {'plugin': '0.5.0', 'features': features};

class _Context {
  _Context(Object? answer, {String? kept, this.isKnown = true})
    : server = FakeServer({
        _about: answer,
        'GET /Users/Me': {'Id': 'u1'},
      }),
      store = MemoryStore({_key: ?kept});

  final FakeServer server;
  final MemoryStore store;
  final bool isKnown;
  final line = FakeLine();
  late final sut = _open();

  ServerPlugin _open() {
    final client = server.client();
    return ServerPlugin(
      client: client,
      events: line.events(client),
      store: store,
      accountId: 's1/u1',
      isKnown: () => isKnown,
      logger: MemoryLogger(),
    );
  }

  int get asked => server.to('/everyfin/api/about').length;
}

void main() {
  final hello = _example('with-a-feature');

  test('says what the examples of the plugin say', () async {
    final ctx = _Context(hello);
    await ctx.sut.ask();

    expect(ctx.sut.answer.value?.version, '0.5.0');
    expect(ctx.sut.answer.value?.isOn(_echo), isTrue);
    final (:version, :values) = ctx.sut.offer(_echo).value!;
    expect((version, values['word']), (1, 'Hello'));

    ctx.server.answers[_about] = _example('without-features');
    await ctx.sut.ask();

    expect(ctx.sut.answer.value?.version, '0.5.0');
    expect(ctx.sut.answer.value?.isOn(_echo), isNull);
    expect(ctx.sut.offer(_echo).value, isNull);
  });

  test('knows the features that the plugin has by itself', () async {
    for (final (example, feature) in [
      ('with-subtitles', PluginFeature.subtitles),
      ('with-requests', PluginFeature.requests),
      ('with-watching', PluginFeature.watching),
    ]) {
      final ctx = _Context(_example(example));
      await ctx.sut.ask();

      expect(ctx.sut.offer(feature).value?.version, 1, reason: example);
    }
  });

  test('knows who looks after others and who has help with their own home page', () async {
    final ctx = _Context(_example('with-care'));
    final care = ctx.sut.offer(PluginFeature.care);
    for (final (example, administrator, looksAfter, hasHelpers) in [
      ('with-care', false, true, false),
      ('with-helpers', false, false, true),
      ('with-care-for-all', true, true, false),
    ]) {
      ctx.server.answers[_about] = _example(example);
      await ctx.sut.ask();
      final (:version, :values) = care.value!;
      expect(
        (version, values['administrator'], values['looksAfter'], values['hasHelpers']),
        (1, administrator, looksAfter, hasHelpers),
      );
    }

    ctx.server.answers[_about] = _example('without-care');
    await ctx.sut.ask();
    expect(care.value, isNull);
    expect(ctx.server.requests.map((request) => request.uri.path), everyElement('/everyfin/api/about'));
  });

  group('a feature', () {
    for (final (what, said, isOn, version) in [
      (
        'is off',
        {
          'v': [1],
          'on': false,
        },
        false,
        null,
      ),
      (
        'speaks a later version only',
        {
          'v': [3],
          'on': true,
        },
        true,
        null,
      ),
      (
        'speaks several',
        {
          'v': [1, 2, 3],
          'on': true,
        },
        true,
        2,
      ),
      (
        'names versions that are none',
        {
          'v': ['2', null, 1],
          'on': true,
        },
        true,
        1,
      ),
      ('has no versions', {'on': true}, true, null),
      (
        'does not say whether it is on',
        {
          'v': [1],
        },
        null,
        null,
      ),
      ('is nothing that this app knows', 'on', null, null),
    ]) {
      test('that $what', () async {
        const echo = PluginFeature('echo', versions: {1, 2});
        final ctx = _Context(_saying({'echo': said, 'other': 5}));
        await ctx.sut.ask();

        expect(ctx.sut.answer.value?.isOn(echo), isOn);
        expect(ctx.sut.offer(echo).value?.version, version);
      });
    }

    test('tells whoever uses it only of what is new about it', () async {
      final ctx = _Context(hello);
      final heard = <Object?>[];
      ctx.sut.offer(_echo).listen((offer) => heard.add(offer?.values['word']));
      expect(ctx.sut.offer(_echo), same(ctx.sut.offer(_echo)));

      await ctx.sut.ask();
      await ctx.sut.ask();
      ctx.server.answers[_about] = {..._example('with-a-feature')! as Map<String, Object?>, 'plugin': '0.6.0'};
      await ctx.sut.ask();
      expect(ctx.sut.answer.value?.version, '0.6.0');
      expect(heard, ['Hello']);

      ctx.server.answers[_about] = _saying({
        'echo': {
          'v': [1],
          'on': true,
          'word': 'Moin',
        },
      });
      await ctx.sut.ask();
      ctx.server.answers[_about] = 404;
      await ctx.sut.ask();
      expect(heard, ['Hello', 'Moin', null]);
    });
  });

  test('a broken answer leaves the plan alone and a plugin without it ends it', () async {
    final ctx = _Context(const FormatException(), kept: jsonEncode(_example('with-a-limit-away')));
    final limits = ctx.sut.offer(PluginFeature.limits);
    await ctx.sut.ask();
    expect(limits.value?.values['away'], isTrue);

    ctx.server.answers[_about] = _saying({});
    await ctx.sut.ask();
    expect(limits.value, isNull);
  });

  group('There is no plugin when the server', () {
    for (final (what, answer) in [
      ('knows no such address', 404),
      ('is behind something that lets nobody there', 403),
      ('answers with a page', const ApiResponse(200, null, null, {}, 'text/html')),
      ('has something else there', {'version': '1'}),
      ('has something of another shape there', {'plugin': '1', 'features': <Object?>[]}),
      ('answers with half of something', const FormatException()),
    ]) {
      test(what, () async {
        final ctx = _Context(answer, kept: jsonEncode(hello));
        expect(ctx.sut.answer.value, isNotNull);

        await ctx.sut.ask();

        expect(ctx.sut.answer.value, isNull);
        expect(ctx.store.values, isEmpty);
      });
    }
  });

  group('What it said last stays when', () {
    for (final (what, answer) in [
      ('nobody answers', const ServerUnreachable('gone')),
      ('the server is in trouble', 500),
      ('nobody is signed in there any more', 401),
    ]) {
      test(what, () async {
        final ctx = _Context(answer, kept: jsonEncode(hello));

        await ctx.sut.ask();

        expect(ctx.sut.offer(_echo).value?.values['word'], 'Hello');
        expect(ctx.store.values[_key], jsonEncode(hello));
      });
    }
  });

  group('What it said last', () {
    test('is there at the next start, before anybody asks', () async {
      final ctx = _Context(hello);
      await ctx.sut.ask();

      final next = _Context(404, kept: ctx.store.values[_key]);

      expect(next.sut.offer(_echo).value?.values['word'], 'Hello');
      expect(next.asked, 0);
    });

    test('is not there for somebody else on this device', () async {
      final ctx = _Context(hello);
      ctx.store.values['s1/u2/plugin'] = jsonEncode(hello);

      expect(ctx.sut.answer.value, isNull);
    });

    test('is not kept of somebody who has left', () async {
      final ctx = _Context(hello, isKnown: false);

      await ctx.sut.ask();

      expect(ctx.store.values, isEmpty);
    });

    for (final kept in ['{', '[]', 'null']) {
      test('is nothing when "$kept" is all there is of it', () {
        expect(_Context(null, kept: kept).sut.answer.value, isNull);
      });
    }
  });

  group('Before giving up a saved place', () {
    test('a choice before startup asks once and waits with the first page', () async {
      final later = Completer<Object?>();
      final ctx = _Context(later, kept: jsonEncode(_example('without-features')));
      final confirmed = ctx.sut.confirms(_echo);
      expect(ctx.asked, 1);
      ctx.sut.start();
      later.complete(hello);
      expect(await confirmed, isTrue);
      expect(ctx.asked, 1);
    });

    for (final refusal in [
      404,
      _saying({}),
      _saying({
        'echo': {'on': false},
      }),
    ]) {
      test('a definite answer is enough ($refusal)', () async {
        final ctx = _Context(refusal, kept: jsonEncode(hello));
        await ctx.sut.ask();
        expect(await ctx.sut.confirms(_echo), isFalse);
        expect(ctx.asked, 1);
      });
    }

    for (final unknown in [
      403,
      500,
      const FormatException(),
      {'plugin': '0.1'},
      _saying({
        'echo': {
          'on': true,
          'v': [99],
        },
      }),
    ]) {
      test('an uncertain answer keeps the place ($unknown)', () async {
        final ctx = _Context(unknown);
        await expectLater(ctx.sut.confirms(_echo), throwsA(isA<Exception>()));
      });
    }

    test('the newest answer is the one that counts while waiting', () async {
      final old = Completer<Object?>();
      final ctx = _Context(old);
      final waiting = ctx.sut.confirms(_echo);
      ctx.server.answers[_about] = hello;
      await ctx.sut.ask();
      old.complete(_saying({}));
      expect(await waiting, isTrue);
    });
  });

  group('It is asked', () {
    test('once, and again after the line was cut', () async {
      final ctx = _Context(hello)..sut;
      ctx.line.open();
      await pumpEventQueue();
      expect(ctx.asked, 0);

      ctx.sut.start();
      await pumpEventQueue();
      expect(ctx.asked, 1);

      ctx.line
        ..drop()
        ..open();
      await pumpEventQueue();
      expect(ctx.asked, 2);
    });

    test('not again because the first line comes later', () async {
      final ctx = _Context(hello)..sut.start();
      await pumpEventQueue();

      ctx.line.open();
      await pumpEventQueue();

      expect(ctx.asked, 1);
    });

    test('again with the first line when nobody answered before', () async {
      final ctx = _Context(const ServerUnreachable('not yet'))..sut.start();
      await pumpEventQueue();
      ctx.server.answers[_about] = hello;

      ctx.line.open();
      await pumpEventQueue();

      expect((ctx.asked, ctx.sut.answer.value?.version), (2, '0.5.0'));
    });

    test('not before the first page is up, whatever the line does', () async {
      final ctx = _Context(hello)..sut;
      ctx.line.open();
      await pumpEventQueue();
      ctx.line
        ..drop()
        ..open();
      await pumpEventQueue();

      expect(ctx.asked, 0);
    });

    test('and an answer from before never replaces a later one', () async {
      final first = Completer<Object?>();
      final ctx = _Context(first);
      final before = ctx.sut.ask();
      ctx.server.answers[_about] = 404;
      await ctx.sut.ask();

      first.complete(hello);
      await before;

      expect(ctx.sut.answer.value, isNull);
    });
  });
}
