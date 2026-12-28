import 'dart:io';

import 'package:client/constants.dart';
import 'package:client/platform/android/android_titles.dart';
import 'package:client/platform/platform.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/fake_folder.dart';
import 'harness.dart';

/// What of a [file] of the app for Android a [pattern] finds.
Set<String?> _findWords(String file, String pattern) => {
  for (final match in RegExp(
    pattern,
  ).allMatches(File('android/app/src/main/kotlin/org/everyfin/$file').readAsStringSync()))
    match[1],
};

/// What Android is told of downloads. What it does with that is tested in `TitlesTest.kt` and `NightsTest.kt`.
void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('client/titles');

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> hold({bool unasked = true, bool unseen = true}) async {
    final held = {'unasked': unasked, 'unseen': unseen};
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall('hold', held)),
      (_) {},
    );
    await pumpEventQueue();
    expect(_findWords('Titles.kt', r'"(\w+)" to \('), held.keys.toSet());
  }

  test('what comes by itself waits until Android has time for it, and whenever that is over', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    FetchOrder newOrder(String name, {bool isAsked = false}) => FetchOrder(
      name: name,
      uri: Uri.parse('http://server/$name'),
      authorization: 'me',
      lane: FetchLane.videos,
      isAsked: isAsked,
    );

    final sut = AndroidTitles(MemoryLogger(), isLineCostly: () => false);
    final fetcher = sut.openFetcher(MemoryFolder(), now: () => DateTime(2026));
    final begun = <String>[];
    fetcher.reports.where((report) => report.phase == FetchPhase.running).listen((report) => begun.add(report.name));

    await fetcher.want([newOrder('film', isAsked: true), newOrder('episode')]);
    await pumpEventQueue();
    expect(begun, ['film']);

    await hold(unasked: false);
    expect(begun, ['film', 'episode']);

    await hold();
    await fetcher.want([newOrder('other')]);
    await pumpEventQueue();
    expect(begun, ['film', 'episode']);
  });

  test('what came of a night waits until Android has begun the app for that', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    final sut = AndroidTitles(MemoryLogger(), isLineCostly: () => false);
    expect(sut.mayLoadUnseen.value, isFalse);
    await hold(unasked: false);
    expect(sut.mayLoadUnseen.value, isFalse);
    await hold(unseen: false);
    expect(sut.mayLoadUnseen.value, isTrue);
    await hold();
    expect(sut.mayLoadUnseen.value, isFalse);
  });

  test('Android hears what somebody pressed for apart from what comes by itself, in words that it knows', () async {
    final told = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'tell') {
        told.add(call.arguments);
      }
      return null;
    });
    const film = DownloadNews(title: 'A film', kind: 'Downloads', isRunning: true, mayCost: false, pause: 'Pause');
    const written = {
      'title': 'A film',
      'detail': null,
      'kind': 'Downloads',
      'share': null,
      'isRunning': true,
      'mayCost': false,
      'pause': 'Pause',
    };
    final sut = AndroidTitles(MemoryLogger(), isLineCostly: () => false);

    await sut.tell(asked: film, unasked: null);
    await sut.tell(asked: null, unasked: film);

    expect(told, [
      {'asked': written, 'unasked': null},
      {'asked': null, 'unasked': written},
    ]);
    expect(_findWords('Titles.kt', r'said\["(\w+)"\]'), {'asked', 'unasked', ...written.keys});
  });

  test(
    'Android hears when to begin the app for the night, and what to say in the morning, in words that it knows',
    () async {
      final told = <(String, Object?)>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        told.add((call.method, call.arguments));
        return null;
      });
      final sut = AndroidTitles(MemoryLogger(), isLineCostly: () => false);
      await pumpEventQueue();
      told.clear();

      final next = DateTime.utc(2026, 1, 1, 4);
      await sut.tellNight(NightNews(next: next, isLoading: true, isRunning: false, mayCost: true));
      await sut.tellNight(null);
      await sut.tellArrived((title: 'A film', detail: 'Ready', kind: 'Downloads', at: next));
      await sut.tellArrived(null);

      final at = next.millisecondsSinceEpoch;
      final (night, arrived) = (
        {'next': at, 'isLoading': true, 'isRunning': false, 'mayCost': true},
        {'title': 'A film', 'detail': 'Ready', 'kind': 'Downloads', 'at': at},
      );
      expect(told.map((call) => call.$1), ['night', 'night', 'arrived', 'arrived']);
      expect(told.map((call) => call.$2), [night, null, arrived, null]);
      expect(_findWords('Nights.kt', r'said\["(\w+)"\]'), {...night.keys});
      expect(_findWords('Nights.kt', r'"(title|detail|kind|at)"'), {...arrived.keys});
      expect(_findWords('Titles.kt', r'"(\w+)" ->'), containsAll(['night', 'arrived']));
      expect(_findWords('Nights.kt', r'MORNING_HOUR = (\d+)'), {'$arrivalHour'});
    },
  );
}
