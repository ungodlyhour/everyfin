import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

/// The panel and platform can be asked about. HTML video tests a different path from AVPlay.
class AvCapabilities {
  const AvCapabilities({this.platform, this.uhd, this.hdr});

  final String? platform;
  final bool? uhd;
  final bool? hdr;

  // Samsung's 2017–2020 video specifications include HEVC Main 10 in MKV, MP4 and TS
  // even for the FHD groups. A large panel alone says nothing about a decoder.
  bool get _hasHevc => const {'3.0', '4.0', '5.0', '5.5'}.contains(platform?.split('.').take(2).join('.'));

  static const _avc = VideoSupport(
    codec: 'h264',
    profiles: ['High', 'Main', 'Baseline', 'Constrained Baseline'],
    maxWidth: 1920,
    maxHeight: 1080,
    maxLevel: 41,
    rates: [(above: 0, perSecond: 30)],
  );
  static const _sounds = ['aac', 'ac3', 'eac3'];

  PlaybackCapabilities get playback {
    final hasHdr = _hasHevc && hdr == true;
    final large = uhd == true;
    return PlaybackCapabilities(
      containers: const ['mp4', 'mkv', 'ts', 'mpegts'],
      video: [
        _avc,
        if (_hasHevc)
          VideoSupport(
            codec: 'hevc',
            maxWidth: large ? 3840 : 1920,
            maxHeight: large ? 2160 : 1080,
            maxLevel: large ? 153 : 123,
            maxBitDepth: 10,
            profiles: const ['Main', 'Main 10'],
            ranges: [VideoRangeType.sdr, if (hasHdr) VideoRangeType.hdr10],
            refusedTags: const ['dvh1', 'dvhe'],
            rates: const [(above: 0, perSecond: 30)],
          ),
      ],
      hdr: [if (hasHdr) VideoRangeType.hdr10],
      audioCodecs: _sounds,
      audioContainers: const [],
      segmentFormat: SegmentFormat.ts,
      segmentVideoCodecs: ['h264', if (_hasHevc) 'hevc'],
      segmentAudioCodecs: _sounds,
      surroundCodec: 'ac3',
      opensPieceLists: true,
      overshoots: true,
      canSeekGrowing: true,
      maxStreams: 32,
      // Cropping with setVideoRoi is for signage only.
      pictureShapes: const [PictureShape.fit, PictureShape.stretch],
    );
  }

  static const conversion = PlaybackCapabilities(
    containers: [],
    video: [_avc],
    audioCodecs: ['aac'],
    audioContainers: [],
    segmentFormat: SegmentFormat.ts,
    segmentVideoCodecs: ['h264'],
    segmentAudioCodecs: ['aac'],
    maxAudioChannels: 2,
    opensPieceLists: true,
  );

  Map<String, Object?> toJson() => {
    'platform': platform,
    'uhdPanel': uhd,
    'hdrPanel': hdr,
    'video': [
      for (final v in playback.video)
        {'codec': v.codec, 'width': v.maxWidth, 'height': v.maxHeight, 'level': v.maxLevel, 'bits': v.maxBitDepth},
    ],
    'audio': playback.audioCodecs,
    'hdr': playback.hdr.map((range) => range.value).toList(),
  };
}
