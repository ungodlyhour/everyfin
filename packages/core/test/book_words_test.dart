import 'package:core/book_words.dart';
import 'package:core/core.dart';
import 'package:core/words.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  setUp(() {
    final previous = english;
    addTearDown(() => english = previous);
    english = {
      'read': 'Read',
      'read_on': 'Continue reading',
      'mark_finished': 'Mark as finished',
      'mark_unwatched': 'Mark as not watched',
      'book_damaged': 'Damaged',
      'book_too_large': 'Too large',
      'percent': '{number}%',
      'page_of': 'Page {number} of {total}',
    };
  });

  BaseItemDto newBook({int ticks = 0, bool isPlayed = false, BaseItemKind type = BaseItemKind.book}) => BaseItemDto.of(
    type: type,
    name: 'The Salt Road',
    productionYear: 1912,
    userData: UserItemDataDto({'PlaybackPositionTicks': ticks, 'Played': isPlayed}),
  );

  test('A book is read on where it was left, and finished rather than watched', () {
    expect([0, 5].map((ticks) => describeReading(newBook(ticks: ticks))), ['Read', 'Continue reading']);
    expect(describeMark(newBook()), 'Mark as finished');
    expect(describeMark(newBook(type: BaseItemKind.movie, isPlayed: true)), 'Mark as not watched');
  });

  test('A place in a text says how much of it was read and in which chapter that is', () {
    const heading = ContentsEntry(label: 'The Shore', depth: 0, chapter: 2);

    expect(describeTextPlace(0.429, heading), '42%  ·  The Shore');
    expect(describeTextPlace(0, null), '0%');
    expect(describeComicPlace(4, 120), 'Page 5 of 120');
  });

  test('What keeps a book from opening has a name, unless trying again may help', () {
    expect(explainBook(const BookException(BookProblem.damaged, '')), 'Damaged');
    expect(explainBook(const FileTooLarge()), 'Too large');
    expect(explainBook(const ServerUnreachable('')), isNull);
  });

  test('An issue of a comic has its year', () {
    expect(captionVolume(newBook()), (title: 'The Salt Road', detail: '1912'));
  });
}
