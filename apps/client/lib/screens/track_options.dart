import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/option_menu.dart';
import '../i18n.dart';
import '../scope.dart';
import '../track_words.dart';

/// Audio tracks or subtitles to choose from. The languages of this person and the one that is [selected] come first.
/// Says which ones the server has to convert, unless [isElsewhere] and nobody knows what that device plays. Where only
/// some of a file can be chosen, [among] are all of its kind, so that each has the same name everywhere.
List<Option<int>> trackOptions(
  Session session,
  List<MediaStream> tracks, {
  required int? selected,
  List<MediaStream>? among,
  bool isElsewhere = false,
}) {
  final names = nameTracks(among ?? tracks);
  final sorted = sortTracks(
    tracks,
    languages: [
      session.profile.audioLanguage.value,
      session.profile.subtitleLanguage.value,
      for (final others in [session.preferences.otherAudioLanguages, session.preferences.otherSubtitleLanguages])
        ...others.map((language) => language.value),
      reading.value.language.language,
      tracks.where((track) => track.index == selected).firstOrNull?.language,
    ],
  );
  return [
    for (final track in sorted)
      Option(
        value: track.index!,
        label: describeTrack(names[track.index]!),
        detail: _describe(
          track,
          isAlone: names[track.index]!.number == null,
          isConverted: !isElsewhere && session.player.playback.isConverted(track),
        ),
      ),
  ];
}

/// How a track is made only stands beside it where nothing else tells it from another.
String? _describe(MediaStream track, {required bool isAlone, required bool isConverted}) {
  final facts = [
    if (!isAlone) ...describeMaking(track),
    if (isConverted) t(track.type == MediaStreamType.subtitle ? 'info_picture_converted' : 'music_converted'),
  ];
  return facts.isEmpty ? null : facts.join(' · ');
}
