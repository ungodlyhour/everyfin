import 'dart:io';

import 'package:client/platform/ios/ios_titles.dart';
import 'package:client/platform/platform.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';

const _channel = MethodChannel('client/titles');

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late Directory home;
  late List<MethodCall> calls;
  late List<Map<String, Object?>> known;

  Future<void> say(Map<String, Object?> report) => messenger.handlePlatformMessage(
    _channel.name,
    _channel.codec.encodeMethodCall(MethodCall('load', report)),
    (_) {},
  );

  setUp(() {
    home = Directory.systemTemp.createTempSync('titles');
    Directory('${home.path}/loads').createSync();
    calls = [];
    known = [];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'place' => {
          'titles': '${home.path}/titles',
          'loads': '${home.path}/loads',
          'free': 5 * roomToKeep,
          'total': 64 * roomToKeep,
        },
        'recall' => known,
        'drop' => File('${home.path}/loads/${call.arguments}').delete().then((_) => null, onError: (_) => null),
        _ => null,
      };
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    home.deleteSync(recursive: true);
  });

  IosTitles newTitles({bool hasPower = true}) =>
      IosTitles(MemoryLogger(), hasPower: hasPower, isLineCostly: () => false);

  FetchOrder newOrder({int? size, bool mayCost = false}) => FetchOrder(
    name: 'song.mp3',
    uri: Uri.parse('http://server/song'),
    authorization: 'me',
    lane: FetchLane.songs,
    size: size,
    mayCost: mayCost,
  );

  test('the program around the app answers all that it is asked, and loads as many at once as the app expects', () {
    final dart = File('lib/platform/ios/ios_titles.dart').readAsStringSync();
    final swift = File('ios/Runner/Titles.swift').readAsStringSync();
    Set<String?> find(String pattern, String text) => {for (final match in RegExp(pattern).allMatches(text)) match[1]};

    expect(find(r'invokeMethod\("(\w+)"', swift), {'wake', 'power', 'load'});
    expect(find(r'case \("(\w+)"', swift), find(r"_channel\s*\.invoke\w+(?:<.+>)?\('(\w+)'", dart));
    expect(find(r'"phase": "(\w+)"', swift), {for (final phase in LoadPhase.values) phase.name});
    expect(find(r'wish\["(\w+)"\]', swift), {'id', 'facts', 'lane', 'uri', 'authorization', 'range', 'mayCost'});
    for (final lane in FetchLane.values) {
      expect(swift, contains('"${lane.name}": ${lane.atOnce}'));
    }
  });

  test('a file that iOS has loaded is put into the folder with the others', () async {
    final titles = newTitles();
    final folder = titles.openFolder(findChosen: () => '');
    final sut = titles.openFetcher(folder, now: () => DateTime(2026));
    final done = sut.reports.firstWhere((report) => report.phase == FetchPhase.done);
    await folder.list();

    await sut.want([newOrder(size: 5, mayCost: true)]);
    await pumpEventQueue();
    final wish = calls.singleWhere((call) => call.method == 'begin').arguments as Map;
    expect((wish['uri'], wish['authorization'], wish['lane']), ('http://server/song', 'me', 'songs'));
    expect((wish['mayCost'], wish.containsKey('range')), (true, false));

    File('${home.path}/loads/${wish['id']}').writeAsBytesSync([1, 2, 3, 4, 5]);
    await say({'id': wish['id'], 'phase': 'over', 'statusCode': 200, 'received': 5, 'total': 5});

    expect((await done).received, 5);
    expect(File('${home.path}/titles/song.mp3').readAsBytesSync(), [1, 2, 3, 4, 5]);
    expect(Directory('${home.path}/loads').listSync(), isEmpty);
  });

  test('asks for a part from its first to its last byte', () async {
    await IosLoader(MemoryLogger()).begin(
      SystemLoad(
        id: 'film.9.4',
        uri: Uri.parse('http://server/film'),
        authorization: 'me',
        lane: FetchLane.videos,
        mayCost: false,
        part: (start: 4, end: 9),
      ),
    );

    expect((calls.single.arguments as Map)['range'], 'bytes=4-8');
  });

  test('knows what iOS did while the app was ended', () async {
    known = [
      {'id': 'a', 'phase': 'running', 'facts': 'false me http://server/a', 'received': 7},
      {'id': 'b', 'phase': 'over', 'statusCode': 206, 'received': 9, 'total': 20},
    ];

    final [a, b] = await IosLoader(MemoryLogger()).recall();

    expect((a.isUnderWay, a.facts, a.received, a.statusCode), (true, 'false me http://server/a', 7, null));
    expect((b.isWhole, b.received, b.total), (true, 9, 20));
  });

  test('says so when iOS has given up, or when what it had is gone', () async {
    final logger = MemoryLogger();
    final sut = IosLoader(logger);
    final report = sut.reports.first;

    sut.hear({'id': 'a', 'phase': 'lost', 'reason': 'No server'});

    expect((await report).phase, LoadPhase.lost);
    expect(sut.read('a', start: 0), emitsError(isA<ServerUnreachable>()));
  });

  test('iOS gives the app time only while something is on its way', () async {
    const news = DownloadNews(title: 'A film', kind: 'Downloads', isRunning: true, mayCost: false, pause: 'Pause');
    final titles = newTitles();

    await titles.tell(asked: news, unasked: null);
    await titles.tell(asked: null, unasked: news);
    await titles.tell(asked: null, unasked: null);

    expect(calls.map((call) => call.arguments), [true, true, false]);
  });

  test('iOS hears when to begin the app for the night, and gives it time for what comes of that', () async {
    final titles = newTitles();
    final next = DateTime.utc(2026, 1, 1, 4);

    await titles.tellNight(NightNews(next: next, isLoading: false, isRunning: false, mayCost: false));
    await titles.tellNight(const NightNews(next: null, isLoading: true, isRunning: true, mayCost: false));
    await titles.tell(asked: null, unasked: null);
    await titles.tellNight(null);
    // It never asks people whether it may say anything.
    await titles.tellArrived((title: 'A film', detail: 'Ready', kind: 'Downloads', at: next));

    expect(calls.map((call) => (call.method, call.arguments)), [
      ('night', next.millisecondsSinceEpoch),
      ('busy', false),
      ('night', 0),
      ('busy', true),
      ('busy', true),
      ('night', null),
      ('busy', false),
    ]);
  });

  test('every job of iOS is known by the name that the app says it has', () {
    final names = RegExp(
      '<string>(org[.]everyfin[.][a-z-]+)</string>',
    ).allMatches(File('ios/Runner/Info.plist').readAsStringSync()).map((match) => match[1]);
    final swift = File('ios/Runner/Refresh.swift').readAsStringSync();

    expect(names, ['org.everyfin.tell-servers', 'org.everyfin.overnight']);
    for (var i = 0; i < names.length; i++) {
      expect(swift, contains('names[$i]'));
    }
    expect('forTaskWithIdentifier: '.allMatches(swift), hasLength(names.length));
  });

  test('iOS is asked for some time while a server waits, and says when the app has it', () async {
    final titles = newTitles();
    final wakes = expectLater(titles.wakes, emits(null));

    await titles.tellWaiting(isWaiting: true);
    await titles.tellWaiting(isWaiting: false);
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('wake')),
      (_) {},
    );

    expect(calls.map((call) => (call.method, call.arguments)), [('waiting', true), ('waiting', false)]);
    await wakes;
  });

  test('iOS says whether there is power for what came of a night, from the start on', () async {
    expect(newTitles(hasPower: false).mayLoadUnseen.value, isFalse);
    final sut = newTitles();
    expect(sut.mayLoadUnseen.value, isTrue);
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('power', false)),
      (_) {},
    );
    expect(sut.mayLoadUnseen.value, isFalse);
  });

  test('has one place, which has room', () async {
    final folder = newTitles().openFolder(findChosen: () => '');
    await folder.list();

    expect(await folder.getRoom(), 5 * roomToKeep);
    expect((await newTitles().findPlaces()).single.isCard, isFalse);
  });
}
