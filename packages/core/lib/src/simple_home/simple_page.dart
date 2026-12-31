import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../language/language_codes.dart';
import '../library/artwork.dart';
import '../library/item_facts.dart';
import '../live_tv/programme.dart';
import '../photos/photos.dart';

enum SimpleSubtitles {
  off,
  on,
  large;

  /// The one in the [chosen] language, or in the [local] one while nobody has chosen any. The server has no words for
  /// that then, or an empty one.
  int track(MediaSourceInfo source, {required String? chosen, required String local}) {
    if (this == off) return noSubtitles;
    final language = shortLanguage(chosen) ?? shortLanguage(local);
    final tracks = source.subtitleStreams.where((one) => shortLanguage(one.language) == language);
    return (tracks.where((one) => one.isForced != true).firstOrNull ?? tracks.firstOrNull)?.index ?? noSubtitles;
  }
}

enum SimpleAction { everythingElse, play, live, music, photos, book }

enum SimpleLine { none, newFrom, remaining, next, onNow, pictures, watched }

class SimplePage {
  SimplePage({
    required this.owner,
    required this.on,
    required this.rev,
    required this.subtitles,
    required List<SimplePlace> places,
    required this.conflict,
    this.isConfirmed = true,
  }) : places = List.unmodifiable(places);

  final String owner;
  final bool on;
  final int rev;
  final SimpleSubtitles subtitles;
  final List<SimplePlace> places;

  /// Somebody changed it first. This is their page, without the change we asked for.
  final bool conflict;

  /// Until Jellyfin has answered, a kept title may neither be shown nor replaced.
  final bool isConfirmed;

  SimplePlace place(int number) => places[number - 1];

  /// Zero always opens Everything else.
  SimpleAction action(int number) => number == 0 ? SimpleAction.everythingElse : place(number).action;
}

class SimplePlace {
  const SimplePlace({
    required this.number,
    required DateTime Function() now,
    this.title,
    BaseItemDto? showing,
    this.start,
    this.isCarryOn = false,
    this.isPending = false,
    this.stamp,
    this.at,
    this.from,
    this.words,
    this.opened = false,
  }) : _showing = showing,
       _now = now;

  final int number;
  final BaseItemDto? _showing;
  final DateTime Function() _now;

  /// What is pictured, and what OK starts. For a series the second is an episode.
  /// A helper gets no start, and for Carry on no title either.
  final BaseItemDto? title;
  final BaseItemDto? start;
  final bool isCarryOn;
  final int? stamp;
  final DateTime? at;
  final String? from;
  final String? words;
  final bool opened;

  final bool isPending;
  bool get isEmpty => !isPending && title == null && !isCarryOn;

  /// Carry on can show this film today and a different one tomorrow.
  bool makesRoomFor(BaseItemDto item) => !isEmpty && !isPending && (isCarryOn || title?.id != item.id);

  bool get isNew => from != null && !opened;
  String? get name => title?.name;
  Artwork? get picture => title?.channelLogo ?? title?.wide ?? title?.poster;

  SimpleAction get action => switch (start?.type) {
    BaseItemKind.tvChannel || BaseItemKind.liveTvChannel => SimpleAction.live,
    BaseItemKind.musicAlbum || BaseItemKind.playlist => SimpleAction.music,
    BaseItemKind.photoAlbum || BaseItemKind.folder => SimpleAction.photos,
    BaseItemKind.book => SimpleAction.book,
    _ => start?.isPlayable == true ? SimpleAction.play : SimpleAction.everythingElse,
  };

  Duration get position => start == null || start!.isPlayed ? Duration.zero : start!.resumePosition;
  Duration? get remaining => start?.leftFrom(position);

  Programme? get programme {
    final current = _showing ?? title?.currentProgram;
    final showing = current == null ? null : Programme.of(current);
    return showing != null && showing.isOnAt(_now()) ? showing : null;
  }

  SimpleLine get line {
    if (isNew) return SimpleLine.newFrom;
    if (start == null) return SimpleLine.none;
    if (action == SimpleAction.live && programme != null) return SimpleLine.onNow;
    if (title?.isPhotoFolder == true && title?.childCount != null) return SimpleLine.pictures;
    if (title?.type == BaseItemKind.series) return SimpleLine.next;
    if (start!.isPlayed && action == SimpleAction.play) return SimpleLine.watched;
    if (remaining != null) return SimpleLine.remaining;
    return SimpleLine.none;
  }
}
