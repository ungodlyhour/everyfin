import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

const _lists = {BaseItemKind.boxSet, BaseItemKind.playlist};

/// The facts under a title, leaving out whatever is unknown. While [isWaiting], [item] is what a card knows: that may be
/// older, and in a row of what is new it counts the new episodes as if they were seasons. What comes with the rest
/// follows at the end, so that nothing makes room for it. When it ends is the first to go where there is little room, see
/// [hasEnd]. How good the picture is, is left out where the file badges say it.
List<ShortFact> describeFacts(
  BaseItemDto item, {
  required DateTime now,
  BaseItemDto? version,
  bool isWaiting = false,
  bool hasRatings = true,
  bool hasEnd = true,
  bool hasPicture = true,
}) {
  final file = version ?? item;
  final video = item.isMissing || !hasPicture
      ? null
      : file.mediaStreams.where((stream) => stream.type == MediaStreamType.video).firstOrNull;
  // The server counts how far someone has read in time too, but a book takes as long as it takes.
  final hasRuntime = !item.isHolder && !item.isMissing && item.type != BaseItemKind.book;
  final runtime = hasRuntime ? file.runtime : null;
  return [
    if (item.episodeCode case final String code) ShortFact(code),
    if (_describeAge(item) case final String age) ShortFact(age),
    if (runtime != null) ShortFact(formatRuntime(runtime)),
    if (item.officialRating case final String age when age.isNotEmpty) ShortFact(age),
    if (hasRatings) ...describeRatings(item),
    if (item.childCount case final int count when !isWaiting) ...[
      if (item.type == BaseItemKind.series) ShortFact(plural('season_count', count)),
      if (_lists.contains(item.type)) ShortFact(plural('items', count)),
    ],
    if (video != null) ...[...formatPicture(video), if (file.video3DFormat != null) const ShortFact('3D')],
    if (item.isMissing) ShortFact(item.isUnaired(now) ? t('unaired') : t('not_on_server')),
    if (runtime != null && !item.isOutside && !isWaiting && hasEnd)
      ShortFact(t('ends_at', {'time': formatTime(now.add(runtime - file.resumePosition))})),
  ];
}

/// The day for an episode, the years for a series, and the year for anything else.
String? _describeAge(BaseItemDto item) {
  final date = item.premiereDate;
  return item.type == BaseItemKind.episode && date != null ? formatDate(date) : item.years;
}

String describeCredits(BaseItemDto item) => [
  if (item.genres.isNotEmpty) item.genres.take(3).join(', '),
  if (item.namesOf(PersonKind.director) case final List<String> names when names.isNotEmpty)
    t('directed_by', {'names': names.take(2).join(', ')}),
  if (item.authors.isNotEmpty && item.isBook) t('written_by', {'names': item.authors.take(3).join(', ')}),
].join('   ·   ');

String? describeCredit(Credit credit) {
  final all = [...credit.characters, ...credit.jobs.map(_describeJob).nonNulls];
  return all.isEmpty ? null : all.join(' / ');
}

String? _describeJob(PersonKind job) => switch (job) {
  PersonKind.director => t('job_director'),
  PersonKind.writer => t('job_writer'),
  PersonKind.producer => t('job_producer'),
  PersonKind.composer => t('job_composer'),
  PersonKind.creator => t('job_creator'),
  PersonKind.author => t('job_author'),
  PersonKind.editor => t('job_editor'),
  PersonKind.conductor => t('job_conductor'),
  PersonKind.lyricist => t('job_lyricist'),
  PersonKind.arranger => t('job_arranger'),
  PersonKind.engineer => t('job_engineer'),
  PersonKind.mixer || PersonKind.remixer => t('job_mixer'),
  PersonKind.illustrator || PersonKind.penciller || PersonKind.inker || PersonKind.coverArtist => t('job_illustrator'),
  PersonKind.colorist => t('job_colourist'),
  PersonKind.letterer => t('job_letterer'),
  PersonKind.translator => t('job_translator'),
  PersonKind.narrator => t('job_narrator'),
  _ => null,
};
