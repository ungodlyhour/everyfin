import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'format.dart';
import 'i18n.dart';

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
