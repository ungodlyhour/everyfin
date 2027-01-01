import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import 'about_words.dart';
import 'core.dart';
import 'format.dart';
import 'track_words.dart';
import 'words.dart';

/// What a title is called where nothing around it says what it belongs to.
String nameWhole(BaseItemDto item) => [?item.seriesName, ?item.episodeCode, ?item.name].join(' · ');

/// What goes with [item] when it is deleted.
String describeLoss(BaseItemDto item) => switch (item.type) {
  BaseItemKind.playlist || BaseItemKind.boxSet => t('delete_detail_list'),
  BaseItemKind.series ||
  BaseItemKind.season => plural('delete_detail_episodes', item.recursiveItemCount ?? item.childCount ?? 0),
  // The server deletes the whole folder of a film, whichever version is chosen.
  _ when item.isFolder ?? false => t('delete_detail_folder'),
  _ => plural('delete_detail_versions', max(1, item.mediaSources.length)),
};

String describeRefresh(RefreshKind kind) => switch (kind) {
  RefreshKind.newFiles => t('refresh_new_files'),
  RefreshKind.missing => t('refresh_missing'),
  RefreshKind.replaceText => t('refresh_replace_text'),
  RefreshKind.replaceAll => t('refresh_replace_all'),
};

String describeRight(PlaylistRight right) => switch (right) {
  PlaylistRight.none => t('right_none'),
  PlaylistRight.view => t('right_view'),
  PlaylistRight.edit => t('right_edit'),
};

/// What decides comes first, because the end may be cut off.
String describeFound(RemoteSubtitleInfo result) => [
  if (result.isHashMatch ?? false) t('subtitles_exact_match'),
  if (result.aiTranslated ?? false)
    t('subtitles_by_ai')
  else if (result.machineTranslated ?? false)
    t('subtitles_by_machine'),
  if (result.forced ?? false) t('info_forced'),
  if (result.hearingImpaired ?? false) t('info_hearing_impaired'),
  ?result.providerName,
  ?result.format?.toUpperCase(),
  if (result.downloadCount case final int count) plural('downloads', count),
].join('  ·  ');

/// What is in the files of [item], for when it matters which codec or bitrate they have: each file with what is known of
/// it as a whole, and then its pictures, sounds and words. Only some may know the [hasPath].
List<({String? title, List<Fact> facts})> describeMedia(BaseItemDto item, {required bool hasPath}) => [
  for (final source in item.mediaSources) ...[
    (title: source.name, facts: _describeFile(source, hasPath: hasPath)),
    for (final stream in source.mediaStreams)
      if (_describeKind(stream) case final String kind)
        (title: kind, facts: _describeStream(stream, _nameStream(stream, source))),
  ],
];

List<Fact> _facts(Map<String, String?> facts) => [
  for (final MapEntry(:key, :value) in facts.entries)
    if (value != null && value.isNotEmpty) (label: key, value: value),
];

List<Fact> _describeFile(MediaSourceInfo source, {required bool hasPath}) => _facts({
  t('info_container'): source.container,
  t('info_size'): switch (source.size) {
    final int size => formatSize(size),
    _ => null,
  },
  t('info_length'): switch (source.runTimeTicks) {
    final int ticks => formatClock(ticks.ticks),
    _ => null,
  },
  t('info_bitrate'): _describeBitrate(source.bitrate),
  if (hasPath) t('info_path'): source.path,
});

String? _describeKind(MediaStream stream) => switch (stream.type) {
  MediaStreamType.video => t('video'),
  MediaStreamType.audio => t('audio'),
  MediaStreamType.subtitle => t('subtitles'),
  MediaStreamType.lyric => t('lyrics'),
  _ => null,
};

String? _nameStream(MediaStream stream, MediaSourceInfo source) => switch (stream.type) {
  MediaStreamType.audio => describeTrackAt(stream.index, source.audioStreams),
  MediaStreamType.subtitle => describeTrackAt(stream.index, source.subtitleStreams),
  _ => stream.displayTitle ?? stream.title,
};

List<Fact> _describeStream(MediaStream stream, String? name) => _facts({
  t('info_title'): name,
  t('info_language'): stream.language,
  t('info_codec'): [if (stream.codec case final String codec) formatCodec(codec), ?stream.profile].join(' · '),
  if (stream.type == MediaStreamType.video) ..._describePicture(stream),
  if (stream.type == MediaStreamType.audio) ..._describeSound(stream),
  t('info_bitrate'): _describeBitrate(stream.bitRate),
  t('info_flags'): [
    if (stream.isDefault ?? false) t('info_default'),
    if (stream.isForced ?? false) t('info_forced'),
    if (stream.isExternal ?? false) t('info_external'),
    if (stream.isHearingImpaired ?? false) t('info_hearing_impaired'),
  ].join(', '),
});

Map<String, String?> _describePicture(MediaStream stream) => {
  t('info_level'): switch (stream.level) {
    final double level when level > 0 => '${level.round()}',
    _ => null,
  },
  t('info_resolution'): stream.width == null || stream.height == null ? null : '${stream.width} × ${stream.height}',
  t('info_aspect_ratio'): [?stream.aspectRatio, if (stream.isAnamorphic ?? false) t('info_anamorphic')].join(' · '),
  t('info_frame_rate'): switch (stream.averageFrameRate ?? stream.realFrameRate) {
    final double rate => _shorten(rate),
    _ => null,
  },
  t('info_interlaced'): (stream.isInterlaced ?? false) ? t('yes') : null,
  t('info_range'): stream.videoDoViTitle ?? formatRange(stream.videoRangeType) ?? stream.videoRange?.value,
  t('info_colours'): {?stream.colorSpace, ?stream.colorTransfer, ?stream.colorPrimaries}.join(', '),
  t('info_bit_depth'): _describeBits(stream.bitDepth),
  t('info_pixel_format'): stream.pixelFormat,
};

Map<String, String?> _describeSound(MediaStream stream) => {
  t('info_channels'): stream.channelLayout ?? stream.channels?.toString(),
  t('info_sample_rate'): switch (stream.sampleRate) {
    final int rate => '${_shorten(rate / 1000)} kHz',
    _ => null,
  },
  t('info_bit_depth'): _describeBits(stream.bitDepth),
};

String? _describeBits(int? depth) => depth == null || depth == 0 ? null : t('info_bits', {'count': depth});

String? _describeBitrate(int? rate) => rate == null || rate == 0 ? null : formatBitrate(rate);

/// `23.976`, `25`.
String _shorten(double value) => value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
