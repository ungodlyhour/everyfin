import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';

const _length = Duration(hours: 1);

TitleNote _at(int minutes, {bool isPlayed = false}) => (place: Duration(minutes: minutes), isPlayed: isPlayed);

UserItemDataDto _note(String id, int minutes, {bool isPlayed = false, DateTime? day}) => UserItemDataDto({
  'ItemId': id,
  'PlaybackPositionTicks': Duration(minutes: minutes).inTicks,
  'Played': isPlayed,
  'LastPlayedDate': ?day?.toIso8601String(),
});

void main() {
  group('what became of a title', () {
    for (final (what, before, now, told, expected) in [
      ('left alone', _at(8), _at(8), 8, Elsewhere.unchanged),
      ('further on', _at(8), _at(14), 8, Elsewhere.moved),
      ('further back', _at(8), _at(3), 8, Elsewhere.moved),
      ('where the server had heard of it before', _at(10), _at(8), 8, Elsewhere.unchanged),
      ('begun elsewhere after only its first minute here', _at(0), _at(14), 1, Elsewhere.moved),
      ('seen', _at(8), _at(0, isPlayed: true), 8, Elsewhere.over),
      ('seen once more', _at(8, isPlayed: true), _at(0, isPlayed: true), 8, Elsewhere.over),
      ('seen, and told of its old place since', _at(8), _at(8, isPlayed: true), 8, Elsewhere.over),
      ('seen, and begun anew since', _at(8), _at(3, isPlayed: true), 8, Elsewhere.moved),
      ('seen after only its first minute here', _at(0), _at(0, isPlayed: true), 1, Elsewhere.over),
      ('seen before already', _at(0, isPlayed: true), _at(0, isPlayed: true), 1, Elsewhere.unchanged),
      ('watched again', _at(8, isPlayed: true), _at(8, isPlayed: true), 8, Elsewhere.unchanged),
      ('taken out of what to go on with', _at(8), _at(0), 8, Elsewhere.forgotten),
      ('marked as not seen', _at(0, isPlayed: true), _at(0), 1, Elsewhere.unchanged),
    ]) {
      test('$what: ${expected.name}', () {
        expect(
          judgeElsewhere(
            before: before,
            now: now,
            told: Duration(minutes: told),
          ),
          expected,
        );
      });
    }

    test('goes by what the server had where nobody has told it anything', () {
      expect(judgeElsewhere(before: _at(8), now: _at(8)), Elsewhere.unchanged);
      expect(judgeElsewhere(before: _at(8), now: _at(9)), Elsewhere.moved);
    });
  });

  group('what the server makes of a place', () {
    final video = BaseItemDto(const {'Type': 'Movie'});
    final sound = video.asSound;
    final book = BaseItemDto(const {'Type': 'AudioBook'});
    for (final (what, item, minutes, expected) in [
      ('the first minutes of a video', video, 2, _at(0)),
      ('somewhere in a video', video, 30, _at(30)),
      ('the credits of a video', video, 55, _at(0, isPlayed: true)),
      ('the credits of a video that is only listened to', sound, 54, _at(0, isPlayed: true)),
      ('the first minutes of a book', book, 4, _at(0)),
      ('close to the end of a book', book, 54, _at(54)),
      ('the end of a book', book, 56, _at(0, isPlayed: true)),
    ]) {
      test(what, () {
        final note = expectNote(item, Duration(minutes: minutes), length: _length, isPlayed: false);
        expect(note, expected);
      });
    }

    test('of a short one it only says that it was seen', () {
      const place = Duration(minutes: 2);
      expect(expectNote(video, place, length: const Duration(minutes: 4), isPlayed: false), _at(0, isPlayed: true));
    });
  });

  group('the note that counts', () {
    final day = DateTime.utc(2027);
    UserItemDataDto? pick(UserItemDataDto? film, UserItemDataDto? version) =>
        pickNote({'film': ?film, 'version': ?version}, itemId: 'film', versionId: 'version');

    test('is that of the version, also where the film has an older place', () {
      final version = _note('version', 0, isPlayed: true, day: day);
      expect(pick(_note('film', 30, day: day.subtract(const Duration(days: 1))), version), version);
      expect(pick(_note('film', 30, isPlayed: true, day: day.add(const Duration(seconds: 1))), version), version);
    });

    test('is that of the film where that was played since', () {
      final film = _note('film', 14, day: day);
      expect(pick(film, _note('version', 0, isPlayed: true, day: day.subtract(const Duration(days: 1)))), film);
      expect(pick(film, _note('version', 0)), film);
    });

    test('is the only one there is', () {
      final film = _note('film', 14);
      expect(pick(film, null), film);
      expect(pickNote({'film': film}, itemId: 'film'), film);
      expect(pick(null, null), isNull);
    });
  });

  group('a question', () {
    const limit = Duration(seconds: 5);

    test('is asked once for everybody who waits', () async {
      final answer = Completer<void>();
      var asked = 0;
      late final OpenQuestion sut;
      sut = OpenQuestion(() async {
        asked++;
        final number = sut.number;
        await answer.future;
        sut.settle(number);
      }, limit: limit)..raise();

      final waiting = [sut.ask(), sut.ask()].wait;
      expect((sut.isAwaited, sut.isOpen), (true, true));
      answer.complete();
      await waiting;

      expect((asked, sut.isAwaited, sut.isOpen), (1, false, false));
    });

    test('has nobody wait for longer than its limit after the first has asked', () async {
      final timers = HeldTimers();
      await timers.run(() async {
        final sut = OpenQuestion(() => Completer<void>().future, limit: limit)..raise();
        var first = false, second = false;
        unawaited(sut.ask().then((_) => first = true));
        await timers.elapse(const Duration(seconds: 3));
        unawaited(sut.ask().then((_) => second = true));

        await timers.elapse(const Duration(seconds: 1));
        expect((first, second), (false, false));
        await timers.elapse(const Duration(seconds: 1));

        expect((first, second, sut.isOpen), (true, true, true));
      });
    });

    test('stays open for what came up while it was asked', () async {
      final answer = Completer<void>();
      late final OpenQuestion sut;
      sut = OpenQuestion(() async {
        final number = sut.number;
        await answer.future;
        sut.settle(number);
      }, limit: limit)..raise();
      final asked = sut.ask();

      sut.raise();
      answer.complete();
      await asked;

      expect(sut.isOpen, isTrue);
    });

    test('begins anew once it was dropped, and lets go of those who waited', () async {
      final answers = [Completer<void>(), Completer<void>()];
      var asked = 0;
      final sut = OpenQuestion(() => answers[asked++].future, limit: limit)..raise();
      final old = sut.ask();

      sut.drop();
      await old;
      var isOver = false;
      unawaited(sut.ask().then((_) => isOver = true));
      answers.first.complete();
      await pumpEventQueue();
      expect((asked, isOver, sut.isAwaited), (2, false, true));
      answers.last.complete();
      await pumpEventQueue();

      expect(isOver, isTrue);
    });
  });
}
