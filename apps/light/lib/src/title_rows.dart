part of 'pages.dart';

/// Above the cards of a row, for one that has a name.
void _addRowTitle(web.Element row, Titles titles) {
  if (titles.name.isEmpty) return;
  final title = add(row, 'row-title type-heading', titles.name);
  if (titles.note case final note?) add(title, 'row-note type-small', '   $note', 'span');
}

/// The sign in the place of a picture of [item]: iconOf in the client.
String _signOf(BaseItemDto item) => switch (item.collectionType) {
  CollectionType.movies => 'movie',
  CollectionType.tvshows || CollectionType.livetv => 'liveTv',
  CollectionType.boxsets => 'collection',
  CollectionType.playlists => 'queue',
  CollectionType.music || CollectionType.musicvideos => 'music',
  CollectionType.homevideos || CollectionType.photos => 'photo',
  CollectionType.books => 'book',
  _ => switch (item.type) {
    BaseItemKind.collectionFolder || BaseItemKind.userView || BaseItemKind.folder => 'folder',
    BaseItemKind.boxSet => 'collection',
    BaseItemKind.playlist => 'queue',
    BaseItemKind.person || BaseItemKind.musicArtist => 'person',
    BaseItemKind.musicAlbum => 'album',
    BaseItemKind.audio => 'music',
    BaseItemKind.photo || BaseItemKind.photoAlbum => 'photo',
    BaseItemKind.book || BaseItemKind.audioBook => 'book',
    BaseItemKind.tvChannel || BaseItemKind.program || BaseItemKind.recording => 'liveTv',
    _ => 'movie',
  },
};

/// Shows [art] in [place], or else what it [lacks]: also where the server has nothing under that address.
web.HTMLImageElement? _pictureOr(
  web.Element place,
  Session session,
  Artwork? art,
  int width,
  int height,
  Action lacks,
) {
  if (art == null) {
    lacks();
    return null;
  }
  return picture(place, art, session, pixels(width), pixels(height))
    ..addEventListener('error', ((web.Event _) => lacks()).toJS);
}

/// What is to be said of [item] on its picture: ItemPicture in the client. Of what [isLatest] it is how much came,
/// and of an episode that is [coming] how far that is. Returns what says how far it is, if anything does.
web.HTMLElement? _addMarks(
  web.Element picture,
  BaseItemDto item,
  Session session, {
  bool isLatest = false,
  Download? coming,
}) {
  if (coming != null) {
    add(picture, 'sign glyph ${signIcon(TitleSign.onItsWay)}');
  } else if (item.isMissing) {
    add(picture, 'tag type-tag', item.isUnaired(session.platform.clock.now()) ? t('unaired') : t('missing'));
  }
  if (item.timerId != null || item.seriesTimerId != null || item.isRecordingNow) {
    _planMark(picture as web.HTMLElement, RecordingPlan.single);
  } else if (isLatest) {
    if (item.childCount case final count? when count > 1) _addCount(picture, count, 'new');
  } else if (!item.isMusic) {
    if (item.isPlayed) {
      add(picture, 'badge glyph watched');
    } else if (item.unplayedCount > 0) {
      _addCount(picture, item.unplayedCount);
    }
  }
  final isOnAir = item.isProgramme || item.isRecordingNow;
  final progress = coming?.progress ?? (isOnAir ? item.airingProgress(session.liveTv.now()) : item.progress);
  return progress == null ? null : (add(add(picture, 'progress'), 'done')..style.width = '${progress * 100}%');
}

/// A number too large to fit says no more than that there are many.
void _addCount(web.Element picture, int count, [String style = '']) =>
    add(picture, 'badge type-count $style', count > size('maxCount') ? '${size('maxCount')}+' : '$count');

extension on Titles {
  /// The row that takes its place when the page learns something new.
  String get key => seasons ? 'seasons' : id ?? name;

  /// Whether it has nothing of its own to be on.
  bool get isBlank => this.waiting || strip;

  /// Whether something else than the page itself has put it there.
  bool get isForeign => coming || shared != null || dress != null && !episodes;
}

extension _Renewal on Cards {
  /// Brings the rows to the [latest]. The highlight stays on what it was on, also when that has another place now. In a
  /// row that has just come, or is about to, it is where that begins. What something else has put there stays.
  void bring(List<Titles> latest) {
    for (var at = rows.length - 1; at >= 0; at--) {
      if (!rows[at].isForeign && latest.every((row) => row.key != rows[at].key)) removeAt(at);
    }
    if (rows.isEmpty) return append(latest);
    var next = 0;
    for (final row in latest) {
      final at = rows.indexWhere((other) => other.key == row.key);
      if (at < 0) {
        insert(next++, row);
        continue;
      }
      if (!rows[at].isLike(row)) replace(at, row, at: rows[at].isBlank || row.isBlank ? row.start : null);
      next = at + 1;
    }
  }
}
