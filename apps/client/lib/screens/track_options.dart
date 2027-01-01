import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/option_menu.dart';
import '../scope.dart';
import '../track_words.dart';

/// Audio tracks or subtitles to choose from. The languages of this person and the one that is [selected] come first.
/// Says which ones the server has to convert, unless [isElsewhere] and nobody knows what that device plays. See
/// [listTracks] for [among].
List<Option<int>> trackOptions(
  Session session,
  List<MediaStream> tracks, {
  required int? selected,
  List<MediaStream>? among,
  bool isElsewhere = false,
}) => [
  for (final (:index, :label, :detail) in listTracks(
    tracks,
    languages: trackLanguages(session.profile, session.preferences, tracks, selected: selected),
    among: among,
    isConverted: isElsewhere ? null : session.player.playback.isConverted,
  ))
    Option(value: index, label: label, detail: detail),
];
