import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'words.dart';

String greet(String name, DateTime now) => switch (now.hour) {
  < 12 => t('simple_morning', {'name': name}),
  < 18 => t('simple_afternoon', {'name': name}),
  _ => t('simple_evening', {'name': name}),
};

String placeName(SimplePlace place, {bool choosing = false, bool helper = false}) {
  if (place.isCarryOn && (helper || choosing || place.title == null)) return t('simple_carry');
  return place.name ?? (helper ? t('care_empty') : t('simple_choose'));
}

String timeLeft(Duration left) => plural('simple_left', max(1, (left.inSeconds / 60).ceil()));

String? describePlace(SimplePlace place) => switch (place.line) {
  SimpleLine.none => null,
  SimpleLine.remaining => timeLeft(place.remaining!),
  SimpleLine.watched => t('watched'),
  SimpleLine.onNow => t('simple_now', {'title': place.programme!.name}),
  SimpleLine.next => t('simple_next', {'title': place.start!.name ?? ''}),
  SimpleLine.pictures => plural('simple_pictures', place.title!.childCount!),
  SimpleLine.newFrom => t('simple_from', {'name': place.from!}),
};

String describeLibrary(SimpleLibrary library) => switch (library) {
  SimpleLibrary.films => t('films'),
  SimpleLibrary.series => t('series'),
  SimpleLibrary.channels => t('channels'),
  SimpleLibrary.music => t('music'),
  SimpleLibrary.photos => t('photos'),
  SimpleLibrary.videos => t('simple_home_videos'),
  SimpleLibrary.books => t('books'),
  SimpleLibrary.songs => t('songs'),
  SimpleLibrary.musicVideos => t('music_videos'),
  SimpleLibrary.playlists => t('playlists'),
  SimpleLibrary.collections => t('collections'),
  SimpleLibrary.folders => t('folders'),
  SimpleLibrary.trailers => t('trailer'),
};

/// Above everything that is in there.
String describeWhole(SimpleLibrary library) => switch (library) {
  SimpleLibrary.films => t('simple_all_films'),
  SimpleLibrary.series => t('simple_all_series'),
  _ => describeLibrary(library),
};

/// Below the name of one title.
String describeSimply(BaseItemDto item) => [
  if (item.runtime case final Duration length when item.type != BaseItemKind.series)
    plural('minutes', max(1, length.inMinutes)),
  ?item.productionYear?.toString(),
].join(', ');

/// Below its name among others.
String? describeCard(BaseItemDto item) => switch (item.runtime) {
  final Duration length when length > Duration.zero => plural('minutes', max(1, length.inMinutes)),
  _ => item.currentProgram?.name ?? item.albumArtist ?? item.productionYear?.toString(),
};

/// On the button that starts it.
String describeStart(BaseItemDto item) => switch (item.type) {
  BaseItemKind.book => t('read'),
  BaseItemKind.musicAlbum || BaseItemKind.playlist => t('play'),
  BaseItemKind.photoAlbum => t('photos'),
  _ => t('watch'),
};

extension CareNames on CarePerson {
  Map<String, String> get names => {
    'name': name,
    'whose': name.toLowerCase().endsWith('s') ? t('care_whose_s', {'name': name}) : t('care_whose', {'name': name}),
  };
}

String describeHomeSubtitles(SimpleSubtitles setting) => switch (setting) {
  SimpleSubtitles.off => t('off'),
  SimpleSubtitles.on => t('on'),
  SimpleSubtitles.large => t('care_large'),
};

/// What became of a change to somebody's page. The [title] is the one that was to go there. Null while it needs no word.
String? describeCare(CareAnswer answer, CareVisit visit, {BaseItemDto? title}) {
  final names = visit.person.names;
  return switch (answer) {
    CareAnswer.saved when title == null => null,
    CareAnswer.saved => visit.isMine ? t('care_saved_mine') : t('care_saved', names),
    CareAnswer.changed => t('care_changed'),
    CareAnswer.hidden when visit.isMine => t('care_you_cannot'),
    CareAnswer.hidden => title?.type == BaseItemKind.movie ? t('care_not_film', names) : t('care_not_visible', names),
    CareAnswer.lost => t('care_gone'),
    CareAnswer.sent => t('care_playing', names),
    CareAnswer.away => t('care_away', names),
  };
}
