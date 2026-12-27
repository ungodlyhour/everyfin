import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fakes.dart';
import 'memory_files.dart';
import 'names.dart';

typedef _Json = Map<String, Object?>;

_Json _newItem(int number, String name, {String type = 'Movie'}) => {'Id': idOf(number), 'Name': name, 'Type': type};

const _views = {
  'Items': [
    {'Id': 'films', 'CollectionType': 'movies'},
    {'Id': 'series', 'CollectionType': 'tvshows'},
    {'Id': 'live', 'CollectionType': 'livetv'},
    {'Id': 'home', 'CollectionType': 'homevideos'},
  ],
};

/// A server with some titles, and one person's names of them.
class _Context {
  _Context({MemoryFiles? files, this.accountId = 's1/u1', this.policy = const {}, String films = 'Heat,Alien'})
    : files = files ?? MemoryFiles() {
    items = {
      'films': [for (final (number, name) in films.split(',').indexed) _newItem(number + 1, name)],
      'series': [_newItem(101, 'Dark', type: 'Series')],
    };
    client = server.client();
    profile = Profile(client: client, logger: logger);
    sut = TitleNames(
      background: testBackground,
      client: client,
      files: this.files,
      accountId: accountId,
      profile: profile,
      isKnown: () => isKnown,
      now: () => now,
      logger: logger,
    );
  }

  final MemoryFiles files;
  final String accountId;
  _Json policy;
  late Map<String, List<_Json>> items;

  /// What the server has that is new.
  var fresh = <String, List<_Json>>{};
  final logger = MemoryLogger();
  final timers = HeldTimers();
  DateTime now = namesAt;
  bool isKnown = true;
  bool isBusy = false;

  /// Whether a video begins while the server is asked for titles.
  bool hasVideoSoon = false;

  late final server = FakeServer({
    'GET /Users/Me': () => {'Id': 'u1', 'Name': 'Someone', 'Policy': policy},
    'GET /DisplayPreferences/usersettings': <String, Object?>{},
    'GET /UserViews': _views,
    'GET /LiveTv/Channels': {
      'Items': [_newItem(201, 'Kanal 5', type: 'TvChannel')],
    },
    'GET /Items': (ApiRequest request) {
      isBusy = isBusy || hasVideoSoon;
      final query = request.uri.queryParameters;
      final from = query.containsKey('minDateLastSaved') ? fresh : items;
      final found = from[query['parentId']] ?? const [];
      return {
        'Items': [...found.skip(int.parse(query['startIndex']!)).take(int.parse(query['limit']!))],
      };
    },
  });
  late final JellyfinClient client;
  late final Profile profile;
  late final TitleNames sut;

  Iterable<Map<String, String>> get asked => server.to('/Items').map((request) => request.uri.queryParameters);

  Future<void> start() => timers.run(() {
    sut.start(isBusy: () => isBusy);
    return profile.load();
  });

  Future<void> want() async {
    timers.run(sut.want);
    await pass(Duration.zero);
  }

  Future<void> begin() async {
    await start();
    await pass(namesDelay);
  }

  Future<void> pass(Duration time) async {
    now = now.add(time);
    await timers.elapse(time);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// A lot of names is read somewhere else, which takes its time.
  Future<void> until(bool Function() isDone) async {
    while (!isDone()) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  /// What somebody finds with [typed].
  List<String> find(String typed) => [
    for (final hit in sut.index?.find(typed).hits ?? const <NameHit>[]) hit.title.name,
  ];
}

void main() {
  test('asks for nothing before the app has been open for a while', () async {
    final ctx = _Context();
    await ctx.start();
    await ctx.pass(namesDelay ~/ 2);

    expect(ctx.sut.index, isNull);
    expect(ctx.server.to('/UserViews'), isEmpty);
  });

  test('knows films, series and channels by name, and leaves the rest to the server', () async {
    final ctx = _Context();
    await ctx.begin();

    expect(
      [ctx.find('he'), ctx.find('da'), ctx.find(keysOf('52'))],
      [
        ['Heat'],
        ['Dark'],
        ['Kanal 5'],
      ],
    );
    expect(ctx.asked.map((query) => query['parentId']), ['films', 'series']);
    expect(ctx.logger.errors, isEmpty);
  });

  test('asks for the names alone, the most played first', () async {
    final ctx = _Context();
    await ctx.begin();

    expect(ctx.server.to('/Items').first.uri.queryParametersAll['sortBy'], ['PlayCount', 'DateCreated', 'SortName']);
    final query = ctx.asked.first;
    expect((query['enableImages'], query['enableUserData'], query['limit']), ('false', 'false', '$namesPerRequest'));
  });

  test('gets a large library in several parts', () async {
    final ctx = _Context(films: [for (var i = 0; i < namesPerRequest + 3; i++) 'Film $i'].join(','));
    await ctx.begin();

    await ctx.until(() => ctx.sut.index != null);
    expect(ctx.asked.where((query) => query['parentId'] == 'films').map((query) => query['startIndex']), [
      '0',
      '$namesPerRequest',
    ]);
    expect(ctx.find('film ${namesPerRequest + 2}'), hasLength(1));
  });

  test('finds a title by its original name', () async {
    final ctx = _Context();
    ctx.items['films'] = [
      {..._newItem(1, 'Spirited Away'), 'OriginalTitle': 'Sen to Chihiro'},
    ];
    await ctx.begin();

    expect(ctx.find('chihi'), ['Spirited Away']);
  });

  test('waits while a video plays', () async {
    final ctx = _Context()..isBusy = true;
    await ctx.begin();
    expect(ctx.server.to('/UserViews'), isEmpty);

    ctx.isBusy = false;
    await ctx.pass(namesPause);
    expect(ctx.find('heat'), ['Heat']);
  });

  test('waits no longer when somebody is about to search', () async {
    final ctx = _Context();
    await ctx.start();
    await ctx.want();

    expect(ctx.find('heat'), ['Heat']);
  });

  test('waits for a video also when somebody was about to search', () async {
    final ctx = _Context(films: [for (var i = 0; i < namesPerRequest + 3; i++) 'Film $i'].join(','));
    await ctx.start();
    ctx.hasVideoSoon = true;
    await ctx.want();
    await ctx.pass(namesPause * 3);
    expect(ctx.asked, hasLength(1));

    ctx.isBusy = ctx.hasVideoSoon = false;
    await ctx.pass(namesPause);
    await ctx.until(() => ctx.sut.index != null);
    expect(ctx.find('film ${namesPerRequest + 2}'), hasLength(1));
  });

  test('waits between two libraries when a video begins while it asks what is new', () async {
    final ctx = _Context();
    await ctx.begin();
    final asked = ctx.asked.length;
    ctx
      ..hasVideoSoon = true
      ..fresh = {
        'films': [_newItem(3, 'Hereafter')],
      };
    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay);
    await ctx.pass(namesPause);
    expect(ctx.asked, hasLength(asked + 1));

    ctx.isBusy = ctx.hasVideoSoon = false;
    await ctx.pass(namesPause);
    expect(ctx.find('here'), ['Hereafter']);
  });

  test('has the names of the last time at once, and asks only for what is new', () async {
    final before = _Context();
    await before.begin();

    final ctx = _Context(files: before.files, films: 'Something else')
      ..now = namesAt.add(const Duration(hours: 1))
      ..fresh = {
        'films': [_newItem(3, 'Hearts')],
      };
    await ctx.start();
    await ctx.want();

    expect(ctx.find('hea'), unorderedEquals(['Heat', 'Hearts']));
    expect(ctx.asked.map((query) => query['minDateLastSaved']), everyElement(isNotNull));
  });

  test('finds a new title soon after it arrived, and by its new name when it got one', () async {
    final ctx = _Context();
    await ctx.begin();

    ctx.fresh = {
      'films': [_newItem(3, 'Hereafter'), _newItem(1, 'Heat (Restored)')],
    };
    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay);

    expect(ctx.find('he'), unorderedEquals(['Hereafter', 'Heat (Restored)']));
    expect(NameIndex.read(ctx.files.files.values.single)!.length, ctx.sut.index!.length);
  });

  test('asks for all of them again when very many are new', () async {
    final ctx = _Context();
    await ctx.begin();

    ctx.items['films'] = [for (var i = 0; i < namesPerRequest + 1; i++) _newItem(1000 + i, 'Film $i')];
    ctx.fresh = {'films': ctx.items['films']!};
    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay);

    await ctx.until(() => ctx.find('heat').isEmpty);
    expect(ctx.find('film $namesPerRequest'), hasLength(1));
  });

  test('does not wait for the end of what comes one after the other', () async {
    final ctx = _Context();
    await ctx.begin();
    ctx.fresh = {
      'films': [_newItem(3, 'Hereafter')],
    };

    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay ~/ 2);
    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay ~/ 2);

    expect(ctx.find('here'), ['Hereafter']);
  });

  test('takes its time while the server reads a whole library', () async {
    final ctx = _Context();
    await ctx.begin();
    ctx.fresh = {
      'films': [for (var i = 0; i < namesPerRequest; i++) _newItem(1000 + i, 'Film $i')],
    };
    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay);
    final asked = ctx.asked.length;

    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay);
    expect(ctx.asked, hasLength(asked));

    await ctx.pass(namesInterval);
    expect(ctx.asked.length, greaterThan(asked));
  });

  test('asks for all of them again after a day, so that what is gone goes here too', () async {
    final ctx = _Context();
    await ctx.begin();

    ctx.items['films'] = [_newItem(2, 'Alien')];
    await ctx.pass(namesLife + const Duration(minutes: 1));

    expect(
      [ctx.find('heat'), ctx.find('alien')],
      [
        isEmpty,
        ['Alien'],
      ],
    );
  });

  test('forgets what the server no longer has', () async {
    final ctx = _Context();
    await ctx.begin();
    await ctx.sut.forget({idOf(1)});

    expect(
      [ctx.find('heat'), ctx.find('alien')],
      [
        isEmpty,
        ['Alien'],
      ],
    );
    expect(NameIndex.read(ctx.files.files.values.single)!.length, ctx.sut.index!.length);
  });

  group('two people', () {
    test('each find what the server lets them see', () async {
      final files = MemoryFiles();
      final parent = _Context(files: files);
      final child = _Context(files: files, accountId: 's1/u2', films: 'Paddington', policy: {'MaxParentalRating': 6});
      await parent.begin();
      await child.begin();

      expect(
        [parent.find('heat'), child.find('heat')],
        [
          ['Heat'],
          isEmpty,
        ],
      );
      expect((parent.sut.isGuarded, child.sut.isGuarded), (false, true));
      expect(files.files, hasLength(2));
    });

    for (final (policy, isGuarded) in const [
      (<String, Object?>{}, false),
      (
        {
          'BlockedTags': ['ann'],
        },
        true,
      ),
      (
        {
          'AllowedTags': ['zed'],
        },
        true,
      ),
      (
        {
          'EnableAllFolders': false,
          'EnabledFolders': ['films'],
        },
        true,
      ),
    ]) {
      test('${isGuarded ? 'wait for the server with' : 'see every name with'} $policy', () async {
        final ctx = _Context(policy: policy);
        await ctx.begin();

        expect(ctx.sut.isGuarded, isGuarded);
      });
    }

    test('leave nothing behind once they are signed out', () async {
      final ctx = _Context()..isKnown = false;
      await ctx.begin();

      expect(ctx.files.files, isEmpty);
    });
  });

  test('has no names for somebody who may see less than before, until the server has named theirs', () async {
    final before = _Context();
    await before.begin();

    final ctx = _Context(files: before.files, films: 'Paddington', policy: {'MaxParentalRating': 6})
      ..now = before.now.add(const Duration(minutes: 1));
    await ctx.start();
    expect(ctx.sut.index, isNull);

    await ctx.want();
    expect(
      [ctx.find('heat'), ctx.find('padd')],
      [
        isEmpty,
        ['Paddington'],
      ],
    );
  });

  test('hides the names at once when somebody may see less while the app is open', () async {
    final ctx = _Context();
    await ctx.begin();

    ctx
      ..policy = {'MaxParentalRating': 6}
      ..items['films'] = [];
    await ctx.timers.run(ctx.profile.reload);
    expect(ctx.sut.index, isNull);

    await ctx.pass(namesDelay);
    expect(ctx.find('heat'), isEmpty);
    expect(ctx.sut.index, isNotNull);
  });

  test('has none until the server has said who this is', () async {
    final before = _Context();
    await before.begin();

    final ctx = _Context(files: before.files);
    ctx.server.answers['GET /Users/Me'] = const RequestRejected(500, '/');
    await ctx.begin();

    expect((ctx.sut.index, ctx.sut.isGuarded), (null, true));
  });

  test('asks again who somebody is before a search after a while', () async {
    final ctx = _Context();
    await ctx.begin();

    await ctx.want();
    await ctx.pass(namesInterval + const Duration(minutes: 1));
    expect(ctx.server.to('/Users/Me'), hasLength(1));

    await ctx.want();
    expect(ctx.server.to('/Users/Me'), hasLength(2));
  });

  test('keeps what it has and tries later when the server does not answer', () async {
    final ctx = _Context();
    await ctx.begin();
    final views = ctx.server.answers['GET /UserViews'];

    ctx
      ..server.answers['GET /UserViews'] = const ServerUnreachable('offline')
      ..fresh = {
        'films': [_newItem(3, 'Hereafter')],
      };
    ctx.timers.run(ctx.sut.noteChange);
    await ctx.pass(namesDelay);
    expect(ctx.find('he'), ['Heat']);
    expect(ctx.logger.errors, hasLength(1));

    ctx.server.answers['GET /UserViews'] = views;
    await ctx.pass(namesInterval);
    expect(ctx.find('he'), contains('Hereafter'));
  });

  test('is content with an empty library', () async {
    final ctx = _Context()..items = {};
    ctx.server.answers['GET /LiveTv/Channels'] = {'Items': <Object?>[]};
    await ctx.begin();

    expect(ctx.sut.index!.length, 0);
    expect(ctx.find('a'), isEmpty);
  });

  test('says when there are other names', () async {
    final ctx = _Context();
    var changes = 0;
    ctx.sut.revision.listen((_) => changes++);
    await ctx.begin();
    final loaded = changes;
    await ctx.sut.forget({idOf(1)});

    expect([loaded, changes - loaded], [greaterThan(0), 1]);
  });

  test('does nothing more once somebody is gone', () async {
    final ctx = _Context();
    await ctx.start();
    ctx.sut.stop();
    await ctx.pass(namesDelay);

    expect(ctx.server.to('/UserViews'), isEmpty);
    expect(ctx.files.files, isEmpty);
  });
}
