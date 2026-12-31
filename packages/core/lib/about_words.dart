import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

typedef Fact = ({String label, String value});

/// Whether there is more to say about an [item] than its page does.
bool hasAbout(BaseItemDto item) =>
    [item.taglines.firstOrNull, item.overview].any((text) => text != null && text.isNotEmpty) ||
    describeAbout(item).isNotEmpty;

/// Everything the server knows about an [item] that its page does not say.
List<Fact> describeAbout(BaseItemDto item) {
  String? names(PersonKind kind) => item.namesOf(kind).join(', ');
  final facts = {
    t('about_original_title'): item.originalTitle == item.name ? null : item.originalTitle,
    t('about_released'): switch (item.premiereDate) {
      final DateTime date => formatDate(date),
      _ => null,
    },
    t('about_airs'): _describeAiring(item),
    t('about_directors'): names(PersonKind.director),
    t('about_writers'): names(PersonKind.writer),
    t('about_creators'): names(PersonKind.creator),
    t('about_composers'): names(PersonKind.composer),
    t('about_genres'): item.genres.join(', '),
    t('about_studios'): item.studios.map((studio) => studio.name).nonNulls.join(', '),
    t('about_countries'): item.productionLocations.join(', '),
    t('about_tags'): item.tags.join(', '),
    t('about_trailer'): _describeTrailer(item),
  };
  return [
    for (final MapEntry(:key, :value) in facts.entries)
      if (value != null && value.isNotEmpty) (label: key, value: value),
  ];
}

const _weekdays = [
  DayOfWeek.monday,
  DayOfWeek.tuesday,
  DayOfWeek.wednesday,
  DayOfWeek.thursday,
  DayOfWeek.friday,
  DayOfWeek.saturday,
  DayOfWeek.sunday,
];

String? _describeAiring(BaseItemDto item) {
  if (item.status != 'Continuing' || item.airDays.isEmpty) {
    return null;
  }

  final days = item.airDays.map((day) => t('weekday_${_weekdays.indexOf(day) + 1}')).join(', ');
  return [days, ?item.airTime].join(' · ');
}

/// Trailers elsewhere are pages of YouTube, which open in a browser and not in a player.
String? _describeTrailer(BaseItemDto item) {
  final link = item.remoteTrailers.map((trailer) => trailer.url).nonNulls.firstOrNull;
  if (link == null || item.hasTrailer) {
    return null;
  }

  final address = item.youTubeTrailer?.shortAddress ?? link.replaceFirst(RegExp(r'^https?://(www\.)?'), '');
  return t('about_trailer_elsewhere', {'address': address});
}

/// `Born 5 March 1971 in Bergen, 55 years old`, and when they died.
List<String> describeLife(BaseItemDto person, DateTime now) {
  final birth = person.premiereDate;
  final death = person.endDate;
  final place = person.productionLocations.firstOrNull;
  return [
    if (birth != null)
      [
        t('born_on', {'date': formatDate(birth)}),
        if (death == null) plural('years_old', yearsBetween(birth, now)),
      ].join(', '),
    if (place != null && place.isNotEmpty) t('born_in', {'place': place}),
    if (death != null)
      [
        t('died_on', {'date': formatDate(death)}),
        if (birth != null) t('aged', {'count': yearsBetween(birth, death)}),
      ].join(', '),
  ];
}
