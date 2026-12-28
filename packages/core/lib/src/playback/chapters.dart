import 'package:jellyfin_api/jellyfin_api.dart';

import '../library/artwork.dart';
import '../constants.dart';
import '../library/item_facts.dart';
import 'offers.dart';

/// A named place in a video.
class Chapter {
  const Chapter({required this.name, required this.start, this.picture});

  final String name;
  final Duration start;
  final Artwork? picture;
}

/// The chapters of a video, each with its picture where the server has made one.
List<Chapter> mapChapters(BaseItemDto video) => [
  for (final (index, chapter) in video.chapters.indexed)
    Chapter(
      name: chapter.name ?? '${index + 1}',
      start: (chapter.startPositionTicks ?? 0).ticks,
      picture: chapter.imageTag == null
          ? null
          : Artwork(itemId: video.id!, type: ImageType.chapter, tag: chapter.imageTag!, index: index),
    ),
];

/// In films only the whole, unambiguous names count.
const _names = [
  (MediaSegmentType.intro, {'opening credits', 'opening titles', 'main titles', 'title sequence'}, films: true),
  (MediaSegmentType.outro, {'credits', 'end credits', 'closing credits'}, films: true),
  (MediaSegmentType.intro, {'intro', 'introduction', 'opening', 'main title', 'opening title', 'OP'}, films: false),
  (MediaSegmentType.outro, {'outro', 'ending', 'end titles', 'closing titles', 'ED'}, films: false),
  (MediaSegmentType.intro, {'opening theme', 'opening song', 'opening sequence', 'theme song'}, films: false),
  (MediaSegmentType.intro, {'intro sequence', 'intro theme', 'intro song'}, films: false),
  (MediaSegmentType.outro, {'ending theme', 'ending song', 'ending sequence', 'closing theme'}, films: false),
  (MediaSegmentType.outro, {'outro sequence', 'outro theme', 'outro song'}, films: false),
  (MediaSegmentType.intro, {'vorspann', 'générique de début', 'sigla iniziale', 'заставка', 'опенинг'}, films: false),
  (MediaSegmentType.outro, {'abspann', 'générique de fin', 'sigla finale', 'титры', 'эндинг'}, films: false),
  (MediaSegmentType.intro, {'introducción', 'créditos iniciales', 'abertura', 'créditos iniciais'}, films: false),
  (MediaSegmentType.outro, {'créditos', 'créditos finales', 'encerramento', 'créditos finais'}, films: false),
  (MediaSegmentType.intro, {'オープニング', '片头', '片頭', '片头曲', '片頭曲'}, films: false),
  (MediaSegmentType.outro, {'エンディング', '片尾', '片尾曲'}, films: false),
  (MediaSegmentType.recap, {'recap', 'previously', 'previously on'}, films: false),
  (MediaSegmentType.preview, {'preview', 'next time', 'next episode', '次回予告'}, films: false),
];

/// Numbers as well, as in `OP1`.
final _between = RegExp(r'[^\p{L}\p{M}]+', unicode: true);

/// The intro, the credits and so on, as far as the chapters are named after them. For servers that find none.
List<Segment> findNamedParts(List<Chapter> chapters, {required Duration duration, required bool isEpisode}) => [
  for (final (index, chapter) in chapters.indexed)
    if (_findType(chapter.name, isEpisode: isEpisode) case final type?)
      if (index + 1 < chapters.length ? chapters[index + 1].start : duration case final end
          when _isLikely(type, chapter.start, end, duration))
        Segment(type: type, start: chapter.start, end: end, isGuessed: true),
];

/// Only the credits of a film take long, and then nothing follows them.
bool _isLikely(MediaSegmentType type, Duration start, Duration end, Duration duration) =>
    end > start &&
    (end - start <= longestNamedPart || (type == MediaSegmentType.outro && end >= duration - closingMargin));

MediaSegmentType? _findType(String name, {required bool isEpisode}) {
  final words = [
    for (final word in name.split(_between))
      if (word.isNotEmpty) word == 'OP' || word == 'ED' ? word : word.toLowerCase(),
  ];
  if (isEpisode && (words.firstOrNull == 'part' || words.firstOrNull == 'chapter')) {
    words.removeAt(0);
  }
  if (words.isEmpty || words.skip(1).any(const {'end', 'ends', 'stop'}.contains)) {
    return null;
  }

  final label = words.join(' ');
  // A song or series name may follow "OP" or "Opening Theme". "Opening" alone could be "Opening Night".
  final lead = switch (words) {
    ['OP' || 'ED', ...] || [_, 'start', ...] => words.first,
    _ => words.take(2).join(' '),
  };
  for (final (type, names, :films) in _names) {
    if (isEpisode ? names.contains(label) || names.contains(lead) : films && names.contains(label)) {
      return type;
    }
  }
  return null;
}

extension ChapterSearch on List<Chapter> {
  /// The chapter a position belongs to. Negative before the first.
  int indexAt(Duration position) => lastIndexWhere((chapter) => chapter.start <= position);
}
