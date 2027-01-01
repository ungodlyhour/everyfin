import 'package:jellyfin_api/jellyfin_api.dart';

import 'captions.dart';
import 'core.dart';
import 'format.dart';
import 'words.dart';

/// What the button says that opens a book where it was left.
String describeReading(BaseItemDto item) => item.isStarted ? t('read_on') : t('read');

/// Of a book there is nothing to watch.
String describePlayed(BaseItemDto item) => item.isBook ? t('finished') : t('watched');

/// For a menu, what changes that.
String describeMark(BaseItemDto item) => switch (item) {
  _ when item.isBook => item.isPlayed ? t('mark_unfinished') : t('mark_finished'),
  _ => item.isPlayed ? t('mark_unwatched') : t('mark_watched'),
};

/// An issue of a comic or a file of an audiobook, among the others of the same whole.
Caption captionVolume(BaseItemDto volume) => (
  title: volume.name ?? '',
  detail: switch (volume.runtime) {
    final Duration runtime when volume.isPlayable => formatRuntime(runtime),
    _ => volume.years,
  },
);

/// Why a book cannot be opened. Null when trying again may help.
String? explainBook(Object error) => switch (error) {
  BookException(problem: BookProblem.damaged) => t('book_damaged'),
  BookException(problem: BookProblem.protected) => t('book_protected'),
  BookException(problem: BookProblem.unsupported) => t('book_unsupported'),
  FileTooLarge() => t('book_too_large'),
  _ => null,
};

String describeTextSize(TextSize size) => switch (size) {
  TextSize.small => t('text_size_small'),
  TextSize.medium => t('text_size_medium'),
  TextSize.large => t('text_size_large'),
  TextSize.larger => t('text_size_larger'),
  TextSize.largest => t('text_size_largest'),
};

String describePageColours(PageColours colours) => switch (colours) {
  PageColours.dark => t('page_colours_dark'),
  PageColours.sepia => t('page_colours_sepia'),
  PageColours.light => t('page_colours_light'),
};

String describeComicView(ComicView view) => switch (view) {
  ComicView.page => t('comic_pages_page'),
  ComicView.spread => t('comic_pages_spread'),
  ComicView.width => t('comic_pages_width'),
};

String describeReadingDirection(ReadingDirection direction) => switch (direction) {
  ReadingDirection.leftToRight => t('reading_direction_left_to_right'),
  ReadingDirection.rightToLeft => t('reading_direction_right_to_left'),
};

/// How much of a book comes before a place, from 0 to 1.
String describeReadShare(double progress) => t('percent', {'number': (progress * 100).floor()});

/// The same with the chapter it is in.
String describeTextPlace(double progress, ContentsEntry? heading) =>
    [describeReadShare(progress), ?heading?.label].join('  ·  ');

/// Which of [total] pages of a comic, counted from 0.
String describeComicPlace(int page, int total) =>
    t('page_of', {'number': formatNumber(page + 1), 'total': formatNumber(total)});
