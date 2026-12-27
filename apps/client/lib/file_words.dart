import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'format.dart';
import 'i18n.dart';
import 'track_words.dart';

/// What a [FileBadge] tells, from what matters most to what goes first where there is little room.
enum BadgeKind { size, colours, sound, codec, threeD, subtitles, file }

/// One thing worth knowing about a file, in as few letters as possible.
class FileBadge {
  const FileBadge(this.kind, this.text, {this.isSpecial = false});

  final BadgeKind kind;
  final String text;

  /// HDR, and the kinds of sound that cinemas have. They have a colour of their own.
  final bool isSpecial;
}

/// What the file [source] is, each part of it only where the server knows it. [sound] is the track that would play.
List<FileBadge> describeFile(MediaSourceInfo source, {MediaStream? sound, bool is3D = false}) {
  final video = source.videoStream;
  if (video == null && sound != null) {
    return describeSongs([sound]);
  }

  return [
    if (video != null) ...[
      if (formatResolution(video) case final String size) FileBadge(BadgeKind.size, size),
      if (video.codec case final String codec) FileBadge(BadgeKind.codec, formatCodec(codec)),
      if (formatColours(video) case final String hdr) FileBadge(BadgeKind.colours, hdr, isSpecial: true),
    ],
    if (sound != null) ?_describeSound(sound),
    ?_describeSubtitles(source.subtitleStreams),
    ?_describeContainer(source),
    if (is3D) const FileBadge(BadgeKind.threeD, '3D'),
  ];
}

/// What all songs have in common, by the [sounds] in their files. One of which nothing is known has nothing in common with
/// the others.
List<FileBadge> describeSongs(Iterable<MediaStream?> sounds) {
  final kind = _findShared(sounds, _nameSong);
  final bits = _findShared(sounds, (sound) => _unlessZero(sound.bitDepth));
  final rate = _findShared(sounds, (sound) => _unlessZero(sound.sampleRate));
  final finesse = [if (bits != null) '$bits-bit', if (rate != null) '${formatShort(rate / 1000)} kHz'].join(' / ');
  // By the kilobit: files made for one bitrate are some bits apart, and in megabits those of FLAC are alike by chance.
  final kilobits = _findShared(sounds, (sound) => _unlessZero((sound.bitRate ?? 0) ~/ 1000));
  return [
    if (kind != null) FileBadge(BadgeKind.sound, kind, isSpecial: _isOfCinemas(sounds.first!)),
    if (finesse.isNotEmpty) FileBadge(BadgeKind.codec, finesse),
    if (kilobits != null) FileBadge(BadgeKind.file, formatBitrate(sounds.first!.bitRate!)),
  ];
}

T? _findShared<T extends Object>(Iterable<MediaStream?> sounds, T? Function(MediaStream sound) read) {
  final found = {for (final sound in sounds) sound == null ? null : read(sound)};
  return found.length == 1 ? found.single : null;
}

int? _unlessZero(int? number) => number == 0 ? null : number;

String? _formatRate(int? bitsPerSecond) => switch (_unlessZero(bitsPerSecond)) {
  null => null,
  final rate => formatBitrate(rate),
};

/// Nearly every song is in stereo, so only more channels than that are worth a word.
String? _nameSong(MediaStream sound) =>
    (sound.channels ?? 0) > 2 || _isSpatial(sound) ? _describeSound(sound)?.text : _nameSound(sound);

FileBadge? _describeSound(MediaStream sound) {
  final name = _nameSound(sound);
  final layout = describeLayout(findLayout(sound), sound.channels);
  return name == null
      ? null
      : FileBadge(
          BadgeKind.sound,
          layout == null ? name : '$name ${layout[0].toUpperCase()}${layout.substring(1)}',
          isSpecial: _isOfCinemas(sound),
        );
}

bool _isOfCinemas(MediaStream sound) =>
    const {'ac3', 'eac3', 'truehd', 'dts'}.contains(sound.codec?.toLowerCase()) || _isSpatial(sound);

bool _isSpatial(MediaStream sound) =>
    const {AudioSpatialFormat.dolbyAtmos, AudioSpatialFormat.dtsx}.contains(sound.audioSpatialFormat);

/// What people call this kind of sound. The server finds Atmos and DTS:X in the sound itself. A title that says so is only
/// what somebody has written, so it does not count.
String? _nameSound(MediaStream sound) => switch ((sound.audioSpatialFormat, sound.codec?.toLowerCase())) {
  (AudioSpatialFormat.dolbyAtmos, _) => 'Dolby Atmos',
  (AudioSpatialFormat.dtsx, _) => 'DTS:X',
  (_, 'ac3') => 'Dolby Digital',
  (_, 'eac3') => 'Dolby Digital+',
  // `DTS-HD MA`, which has all of the sound, and `DTS-HD HRA`, which has not.
  (_, 'dts') when sound.profile?.startsWith('DTS-HD') ?? false => sound.profile,
  (_, final String codec) when codec.startsWith('pcm_') => 'PCM',
  (_, final String codec) => formatCodec(codec),
  (_, null) => null,
};

FileBadge? _describeSubtitles(List<MediaStream> subtitles) {
  if (subtitles.isEmpty) {
    return null;
  }

  final language = subtitles.length == 1 ? nameLanguage(subtitles.single) : null;
  return FileBadge(
    BadgeKind.subtitles,
    language == null ? plural('subtitle_count', subtitles.length) : t('subtitles_in', {'language': language}),
  );
}

FileBadge? _describeContainer(MediaSourceInfo source) {
  final container = source.container ?? '';
  final parts = [
    if (container.isNotEmpty) _containers[container] ?? container.toUpperCase(),
    ?_formatRate(source.bitrate),
  ];
  return parts.isEmpty ? null : FileBadge(BadgeKind.file, parts.join(' · '));
}

const _containers = {'webm': 'WebM'};
