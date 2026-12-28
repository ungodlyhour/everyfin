import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

/// A video that a browser is asked about.
typedef VideoQuestion = ({String type, int width, int height, int rate, bool isHdr});

/// What a browser says yes to: [videos] and [types] as whole files, and [pieces] where a script hands them over. Whether it
/// [convertsHdr] to ordinary colours by itself only matters when the screen has no other. Not every one lets a page choose
/// among the sounds of a file ([picksSound]).
typedef BrowserAnswers = ({
  Set<VideoQuestion> videos,
  Set<String> types,
  Set<String> pieces,
  bool hasHdrScreen,
  bool convertsHdr,
  bool picksSound,
});

/// One size of a codec, by its names with 8 and with 10 bits a colour.
typedef _Step = ({String? plain, String? deep, int width, int height, int rate, int? level});

class _Codec {
  const _Codec(this.name, {required this.steps, this.container = 'mp4', this.otherTag, this.otherName});

  final String name;
  final String container;

  /// The largest last.
  final List<_Step> steps;

  /// What the same video is called in some files, and that name asked for as a whole.
  final String? otherTag;
  final String? otherName;

  String typeOf(String codec) => 'video/$container; codecs="$codec"';
}

/// The simplest first, because a server converts to the first that is there.
const _codecs = [
  _Codec(
    'h264',
    steps: [
      (plain: 'avc1.64002A', deep: 'avc1.6E002A', width: 1920, height: 1080, rate: 60, level: 42),
      (plain: 'avc1.640033', deep: 'avc1.6E0033', width: 3840, height: 2160, rate: 30, level: 51),
      (plain: 'avc1.640034', deep: 'avc1.6E0034', width: 3840, height: 2160, rate: 60, level: 52),
    ],
  ),
  _Codec(
    'hevc',
    steps: [
      (plain: 'hvc1.1.6.L123.B0', deep: 'hvc1.2.4.L123.B0', width: 1920, height: 1080, rate: 60, level: 123),
      (plain: 'hvc1.1.6.L153.B0', deep: 'hvc1.2.4.L153.B0', width: 3840, height: 2160, rate: 60, level: 153),
    ],
    otherTag: 'hev1',
    otherName: 'hev1.1.6.L123.B0',
  ),
  _Codec(
    'av1',
    steps: [
      (plain: 'av01.0.09M.08', deep: 'av01.0.09M.10', width: 1920, height: 1080, rate: 60, level: null),
      (plain: 'av01.0.13M.08', deep: 'av01.0.13M.10', width: 3840, height: 2160, rate: 60, level: null),
    ],
  ),
  _Codec(
    'vp9',
    steps: [
      (plain: 'vp09.00.41.08', deep: 'vp09.02.41.10', width: 1920, height: 1080, rate: 60, level: null),
      (plain: 'vp09.00.51.08', deep: 'vp09.02.51.10', width: 3840, height: 2160, rate: 60, level: null),
    ],
  ),
  _Codec(
    'vp8',
    container: 'webm',
    steps: [(plain: 'vp8', deep: null, width: 1920, height: 1080, rate: 60, level: null)],
  ),
];

/// The server's names for sound, and what a browser calls it, also by itself in a file for videos.
const _sounds = {
  'aac': 'audio/mp4; codecs="mp4a.40.2"',
  'mp3': 'audio/mpeg',
  'ac3': 'audio/mp4; codecs="ac-3"',
  'eac3': 'audio/mp4; codecs="ec-3"',
  'opus': 'audio/mp4; codecs="opus"',
  'flac': 'audio/mp4; codecs="flac"',
  'alac': 'audio/mp4; codecs="alac"',
  'vorbis': 'audio/webm; codecs="vorbis"',
  'pcm_s16le': 'audio/wav; codecs="1"',
};
const _soundNames = {
  'aac': 'mp4a.40.2',
  'mp3': 'mp3',
  'ac3': 'ac-3',
  'eac3': 'ec-3',
  'opus': 'opus',
  'flac': 'flac',
  'alac': 'alac',
  'vorbis': 'vorbis',
  'pcm_s16le': '1',
};

/// Kinds of file for videos and for songs.
const _files = {
  'mp4': 'video/mp4',
  'm4v': 'video/mp4',
  'mov': 'video/quicktime',
  'webm': 'video/webm',
  'mkv': 'video/x-matroska',
};
const _songs = {
  'mp3': 'audio/mpeg',
  'm4a': 'audio/mp4',
  'm4b': 'audio/mp4',
  'aac': 'audio/aac',
  'flac': 'audio/flac',
  'ogg': 'audio/ogg; codecs="vorbis"',
  'oga': 'audio/ogg; codecs="vorbis"',
  'opus': 'audio/ogg; codecs="opus"',
  'webma': 'audio/webm; codecs="opus"',
  'wav': 'audio/wav; codecs="1"',
};

/// Those that take nothing but codecs without fees.
const _freeFiles = ['webm'];

String _inFile(String file, String codec) => '${_files[file]}; codecs="$codec"';
const _speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
const _hdr = [VideoRangeType.hdr10, VideoRangeType.hdr10Plus, VideoRangeType.hlg];

Iterable<VideoQuestion> _askAbout(_Codec codec, _Step step) => [
  if (step.plain case final String name) _ask(codec, step, name),
  if (step.deep case final String name)
    for (final isHdr in [false, true]) _ask(codec, step, name, isHdr: isHdr),
];

VideoQuestion _ask(_Codec codec, _Step step, String name, {bool isHdr = false}) =>
    (type: codec.typeOf(name), width: step.width, height: step.height, rate: step.rate, isHdr: isHdr);

/// All that a browser is asked before anything plays.
final videoQuestions = [
  for (final codec in _codecs)
    for (final step in codec.steps) ..._askAbout(codec, step),
];
final typeQuestions = {
  ..._sounds.values,
  ..._files.values,
  for (final file in _files.keys)
    for (final name in _soundNames.values) _inFile(file, name),
  for (final file in _freeFiles)
    for (final codec in _codecs) _inFile(file, codec.steps.first.plain!),
  ..._songs.values,
  for (final codec in _codecs)
    if (codec.otherName case final String name) codec.typeOf(name),
};
final pieceQuestions = {
  for (final codec in _codecs)
    if (codec.container == 'mp4') codec.typeOf(codec.steps.first.plain!),
  for (final name in _pieceSounds) _sounds[name]!,
};

/// Apple's rules for videos in pieces know these, and MP3 only outside of MP4.
const _pieceSounds = ['aac', 'ac3', 'eac3', 'opus', 'flac', 'alac'];

/// What hls.js finds in MPEG, where channels have theirs.
const _channelSounds = ['aac', 'ac3'];

/// What the browser plays by its own [answers].
PlaybackCapabilities readBrowser(BrowserAnswers answers) {
  final video = [for (final codec in _codecs) ?_readVideo(codec, answers)];
  final sounds = [
    for (final MapEntry(key: name, value: type) in _sounds.entries)
      if (answers.types.contains(type)) name,
  ];
  bool comesInPieces(String type) => answers.pieces.contains(type);
  final inPieces = [
    for (final name in _pieceSounds)
      if (sounds.contains(name) && comesInPieces(_sounds[name]!)) name,
  ];

  final files = _listFiles(_files, answers);
  return PlaybackCapabilities(
    containers: [...files.where((file) => !_freeFiles.contains(file))],
    codecsIn: {
      for (final file in files.where(_freeFiles.contains))
        file: [
          for (final codec in _codecs)
            if (answers.types.contains(_inFile(file, codec.steps.first.plain!))) codec.name,
        ],
    },
    soundsIn: {
      for (final file in files)
        if (sounds.any((name) => !answers.types.contains(_inFile(file, _soundNames[name]!))))
          file: [...sounds.where((name) => answers.types.contains(_inFile(file, _soundNames[name]!)))],
    },
    video: video,
    audioCodecs: sounds,
    segmentFormat: SegmentFormat.fmp4,
    segmentVideoCodecs: [
      for (final codec in _codecs)
        if (video.any((support) => support.codec == codec.name) &&
            comesInPieces(codec.typeOf(codec.steps.first.plain!)))
          codec.name,
    ],
    segmentAudioCodecs: inPieces,
    channelAudioCodecs: [..._channelSounds.where(inPieces.contains)],
    channelPieceSeconds: 2,
    audioContainers: _listFiles(_songs, answers),
    isGapless: true,
    canSeekGrowing: true,
    opensPieceLists: true,
    goesByPieces: true,
    landsExactly: true,
    picksSound: answers.picksSound,
    speeds: _speeds,
    pictureShapes: PictureShape.values,
    hdr: answers.hasHdrScreen ? _hdr : const [],
    isReported: true,
  );
}

List<String> _listFiles(Map<String, String> kinds, BrowserAnswers answers) => [
  for (final MapEntry(key: name, value: type) in kinds.entries)
    if (answers.types.contains(type)) name,
];

/// Null when it plays none of it.
VideoSupport? _readVideo(_Codec codec, BrowserAnswers answers) {
  bool plays(_Step step, String? name, {bool isHdr = false}) =>
      name != null && answers.videos.contains(_ask(codec, step, name, isHdr: isHdr));

  final step = codec.steps.where((step) => plays(step, step.plain)).lastOrNull;
  if (step == null) {
    return null;
  }

  // Some say yes to HDR whatever the screen is, and then show it in faint colours.
  final isHdrRight = answers.hasHdrScreen
      ? plays(step, step.deep, isHdr: true)
      : answers.convertsHdr && plays(step, step.deep);
  return VideoSupport(
    codec: codec.name,
    maxWidth: step.width,
    maxHeight: step.height,
    isUprightShown: true,
    maxBitDepth: plays(step, step.deep) ? 10 : 8,
    maxLevel: step.level,
    ranges: [VideoRangeType.sdr, if (isHdrRight) ..._hdr],
    refusedTags: [
      if (codec.otherName case final String name when !answers.types.contains(codec.typeOf(name))) codec.otherTag!,
    ],
    // Browsers show both halves at once.
    isInterlacedShown: false,
  );
}
