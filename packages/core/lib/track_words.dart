import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

/// `English`, `English, 5.1`, `German, forced` or `English (2)`: what a track is called wherever the app names one.
String describeTrack(TrackName name) {
  final words = [
    if (name.isLanguageMissing) t('language_unknown'),
    if (name.called.isNotEmpty) name.called,
    ?describeLayout(name.layout, name.channels),
    if (name.isForced) t('track_forced'),
    if (name.isForHardOfHearing) t('track_hard_of_hearing'),
  ].join(', ');
  final whole = words.isEmpty ? t('language_unknown') : '${words[0].toUpperCase()}${words.substring(1)}';
  return switch (name.number) {
    null || 1 => whole,
    final number => '$whole ($number)',
  };
}

/// One of several to choose from. [detail] is there where the name does not tell it from another.
typedef TrackLine = ({int index, String label, String? detail});

/// The languages of a person, and the one of the track that is [selected].
List<String?> trackLanguages(
  Profile profile,
  PersonPreferences preferences,
  List<MediaStream> tracks, {
  required int? selected,
}) => [
  profile.audioLanguage.value,
  profile.subtitleLanguage.value,
  for (final others in [preferences.otherAudioLanguages, preferences.otherSubtitleLanguages])
    ...others.map((language) => language.value),
  reading.value.language.language,
  tracks.where((track) => track.index == selected).firstOrNull?.language,
];

/// Audio tracks or subtitles to choose from. Those in one of these [languages] come first. Where only some of a file can
/// be chosen, [among] are all of its kind, so that each has the same name everywhere. [isConverted] tells which ones the
/// server has to convert, where somebody knows that.
List<TrackLine> listTracks(
  List<MediaStream> tracks, {
  required Iterable<String?> languages,
  List<MediaStream>? among,
  bool Function(MediaStream track)? isConverted,
}) {
  final names = nameTracks(among ?? tracks);
  return [
    for (final track in sortTracks(tracks, languages: languages))
      (
        index: track.index!,
        label: describeTrack(names[track.index]!),
        detail: _describeApart(
          track,
          isAlone: names[track.index]!.number == null,
          isConverted: isConverted?.call(track) ?? false,
        ),
      ),
  ];
}

/// How a track is made only stands beside it where nothing else tells it from another.
String? _describeApart(MediaStream track, {required bool isAlone, required bool isConverted}) {
  final facts = [
    if (!isAlone) ...describeMaking(track),
    if (isConverted) track.type == MediaStreamType.subtitle ? t('info_picture_converted') : t('music_converted'),
  ];
  return facts.isEmpty ? null : facts.join(' · ');
}

/// The one with this [index] of [tracks], which are all of its kind in the file. Null where there is none.
String? describeTrackAt(int? index, Iterable<MediaStream> tracks) => switch (nameTracks(tracks)[index]) {
  null => null,
  final name => describeTrack(name),
};

/// `SRT` and `In a file of its own`, or `Dolby TrueHD + Dolby Atmos`: what only some want to know of a track.
List<String> describeMaking(MediaStream track) => [
  // It says more than the codec, but for the plain kind of AAC.
  if (track.profile case final String profile when profile.isNotEmpty && profile != 'LC')
    profile
  else if (track.codec case final String codec)
    formatCodec(codec),
  if (track.isExternal ?? false) t('info_external'),
];

/// `stereo`, `5.1` or `6 channels`. Null where nobody knows.
String? describeLayout(String? layout, int? channels) => switch ((layout, channels)) {
  ('mono', _) => t('track_mono'),
  ('stereo', _) => t('track_stereo'),
  (null, final int channels) => t('info_channel_count', {'count': channels}),
  (final layout, _) => layout,
};
