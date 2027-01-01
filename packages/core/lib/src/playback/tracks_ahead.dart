import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../library/item_facts.dart';
import 'playback.dart';
import 'queue_player.dart';
import 'track_memory.dart';

/// What somebody chose on the page of a title before it plays, and what would be heard and shown with that.
class TracksAhead {
  TracksAhead(this._player);

  final QueuePlayer _player;

  /// Null leaves it to what was chosen for the series, or else to the server, which knows this person's languages.
  int? _audio;
  int? _subtitle;

  void chooseAudio(int index) => _audio = index;

  void chooseSubtitle(int index) => _subtitle = index;

  /// The choice for a file that the server has read [before], in what it knows of it [after]. Another file has other
  /// tracks.
  void follow({required MediaSourceInfo? before, required MediaSourceInfo? after}) {
    int? find(int? index) {
      if (before == null || after == null || before.id != after.id) {
        return null;
      }

      return index == noSubtitles ? index : findRenumbered(index, before: before, after: after);
    }

    _audio = find(_audio);
    _subtitle = find(_subtitle);
  }

  /// The number of the sound that would play. Null where the server does not say which.
  int? findHeard(BaseItemDto item, MediaSourceInfo source) =>
      _audio ??
      _player.recallTracks(item, source).audioIndex ??
      _player.findSound(item, source) ??
      source.defaultAudioStreamIndex;

  MediaStream? findSound(BaseItemDto item, MediaSourceInfo source) {
    final heard = findHeard(item, source);
    final sounds = source.audioStreams;
    return sounds.where((sound) => sound.index == heard).firstOrNull ?? sounds.singleOrNull;
  }

  /// The number of the subtitles that would be shown, or [noSubtitles].
  int findShown(BaseItemDto item, MediaSourceInfo source) =>
      _subtitle ??
      _player.recallTracks(item, source).subtitleIndex ??
      _player.findSubtitles(item, source, heard: findHeard(item, source)) ??
      source.defaultSubtitleStreamIndex ??
      noSubtitles;

  /// For the version with this [sourceId], where there are several.
  TrackChoice choiceOf(String? sourceId) =>
      TrackChoice(sourceId: sourceId, audioIndex: _audio, subtitleIndex: _subtitle);
}
