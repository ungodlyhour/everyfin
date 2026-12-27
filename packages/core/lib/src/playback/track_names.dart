import 'package:jellyfin_api/jellyfin_api.dart';

import '../language/language_codes.dart';

/// What tells a track from the others of its kind in a file: the language first, and of the rest only what makes a
/// difference to whoever listens or reads. The words for it are the app's.
class TrackName {
  const TrackName({
    this.language,
    this.title,
    this.layout,
    this.channels,
    this.isForced = false,
    this.isForHardOfHearing = false,
    this.isLanguageMissing = false,
    this.number,
  });

  /// Such as `English`, in the words of the server. Null where nobody knows, and where the [title] says it.
  final String? language;

  /// What whoever made the file wrote, such as `Commentary`. Null where that says no more than all the rest.
  final String? title;

  /// The two of them as they are read. A server may give one track a language and leave the next with its title, and both
  /// say `German`.
  String get called => [?language, ?title].join(', ');

  /// Such as `5.1` or `stereo`. Only sound has one, and null where only the [channels] are known.
  final String? layout;
  final int? channels;

  /// Only for what is said in another language than the rest of the film.
  final bool isForced;
  final bool isForHardOfHearing;

  /// Whether that is worth a word, because there is nothing else to say or others in the file have one.
  final bool isLanguageMissing;

  /// Which one it is of those that would be called the same. Null for one that has its name for itself.
  final int? number;

  TrackName _numbered(int number) => TrackName(
    language: language,
    title: title,
    layout: layout,
    channels: channels,
    isForced: isForced,
    isForHardOfHearing: isForHardOfHearing,
    isLanguageMissing: isLanguageMissing,
    number: number,
  );

  Object get _key => (called.toLowerCase(), layout ?? channels, isForced, isForHardOfHearing);
}

/// Of two tracks, the one that is listed first: what is in the file comes before what lies beside it, then what is forced,
/// then what the file starts with.
int compareTracks(MediaStream a, MediaStream b) {
  int rank(MediaStream track) => [
    track.isExternal ?? false,
    !(track.isForced ?? false),
    !(track.isDefault ?? false),
  ].fold(0, (rank, isLater) => rank * 2 + (isLater ? 1 : 0));
  final byRank = rank(a).compareTo(rank(b));
  return byRank == 0 ? (a.index ?? 0).compareTo(b.index ?? 0) : byRank;
}

/// Names for all sounds or all subtitles of a file, by their number in it. They depend on each other, so [tracks] are all
/// of them, also where only some can be chosen.
Map<int, TrackName> nameTracks(Iterable<MediaStream> tracks) {
  final inOrder = [...tracks.where((track) => track.index != null)]..sort(compareTracks);
  final languages = [for (final track in inOrder) nameLanguage(track)];
  final isAnyKnown = languages.nonNulls.isNotEmpty;
  final names = {
    for (final (place, track) in inOrder.indexed)
      track.index!: _nameTrack(track, languages[place], isAnyKnown: isAnyKnown),
  };

  final twins = <Object, List<int>>{};
  for (final MapEntry(key: index, value: name) in names.entries) {
    (twins[name._key] ??= []).add(index);
  }
  for (final same in twins.values.where((same) => same.length > 1)) {
    for (final (place, index) in same.indexed) {
      names[index] = names[index]!._numbered(place + 1);
    }
  }
  return names;
}

TrackName _nameTrack(MediaStream track, String? language, {required bool isAnyKnown}) {
  final isSound = track.type == MediaStreamType.audio;
  final written = track.title?.trim() ?? '';
  final words = _wordsOf(written);
  final title = words.isNotEmpty && _isTelling(words, track, language) ? written : null;
  final saysForced = words.contains('forced');
  final saysHardOfHearing = words.any(_hardOfHearing.contains);
  return TrackName(
    language: title != null && _contains(title, language) ? null : language,
    title: title,
    layout: isSound ? findLayout(track) : null,
    channels: isSound ? track.channels : null,
    // A title that is shown has said so already.
    isForced: saysForced ? title == null : track.isForced ?? false,
    isForHardOfHearing: saysHardOfHearing ? title == null : track.isHearingImpaired ?? false,
    isLanguageMissing: language == null && title == null && (isAnyKnown || !isSound),
  );
}

/// How the channels of a [sound] are arranged. Null where only their number is known, and that can mean several things.
String? findLayout(MediaStream sound) => switch (sound.channelLayout) {
  null || '' => _layouts[sound.channels],
  final layout => layout,
};

/// Those that a number of channels cannot mean anything else than. Six can be 5.1 or 6.0.
const _layouts = {1: 'mono', 2: 'stereo'};

/// Whether the [words] of a title say anything that is not said without them. Many are only a language, a mark or a
/// codec.
bool _isTelling(Set<String> words, MediaStream track, String? language) {
  final code = shortLanguage(track.language);
  final said = {..._wordsOf(language ?? ''), ..._wordsOf(ownLanguageNames[code] ?? '')};
  bool isCode(String word) => code != null && word.length <= 3 && shortLanguage(word) == code;
  return words.any(
    (word) => !_marks.contains(word) && !_technical.contains(word) && !said.contains(word) && !isCode(word),
  );
}

const _hardOfHearing = {'sdh', 'cc', 'hearing'};
const _marks = {'forced', ..._hardOfHearing, 'impaired', 'hard', 'of', 'for', 'the', 'default'};

/// How a file is made: codecs, channels and rates, and the words that go with them.
const _technical = {
  ...{
    'dts',
    'hd',
    'ma',
    'hra',
    'master',
    'x',
    'es',
    'dolby',
    'digital',
    'plus',
    'atmos',
    'truehd',
    'true',
    'dd',
    'ddp',
  },
  ...{'ac', 'ac3', 'e', 'eac3', 'aac', 'he', 'pcm', 'lpcm', 'flac', 'opus', 'vorbis', 'mp2', 'mp3'},
  ...{'stereo', 'mono', 'surround', 'ch', 'channel', 'channels', 'kbps', 'kbit', 'kb', 's', 'khz', 'bit', 'bits'},
  ...{'srt', 'subrip', 'ass', 'ssa', 'pgs', 'vobsub', 'sup', 'vtt', 'webvtt'},
  ...{'audio', 'sound', 'track', 'sub', 'subs', 'subtitle', 'subtitles'},
};

/// Spaces and signs, with the numbers behind them: `5.1ch` is `ch`.
final _between = RegExp(r'(?:^|[^\p{L}\p{M}\p{N}]+)[0-9]*', unicode: true);

Set<String> _wordsOf(String text) => text.isEmpty ? const {} : (text.toLowerCase().split(_between).toSet()..remove(''));

bool _contains(String title, String? language) =>
    language != null && title.toLowerCase().contains(language.toLowerCase());

/// The language of a [track] in the words of the server, such as `English`. Null where nobody knows.
///
/// Jellyfin 10.11 says it only within the name that it puts together: after the title, in front of what else it knows,
/// and not at all where the title has it.
String? nameLanguage(MediaStream track) {
  final code = shortLanguage(track.language);
  if (code == null || code == 'mul') {
    return null;
  }

  if (track.localizedLanguage case final String name) {
    return name;
  }

  final own = ownLanguageNames[code];
  final whole = track.displayTitle;
  if (whole == null) {
    return own ?? track.language;
  }

  final title = track.title ?? '';
  final rest = title.isEmpty ? whole : whole.replaceFirst(title, '').replaceFirst(_joint, '');
  final first = rest.split(_joint).first.split(_cluttered).first.trim();
  if (title.isEmpty || first.isNotEmpty && !_listOther(track).contains(first.toLowerCase())) {
    return first;
  }

  return _contains(title, own) ? own : null;
}

const _joint = ' - ';

/// `Spanish; Castilian` has one name too many.
final _cluttered = RegExp('[;,]');

/// What the server puts behind the language.
Set<String> _listOther(MediaStream track) => {
  for (final word in [
    track.profile,
    track.codec,
    ...['dolby digital', 'dolby digital+', 'dts'],
    track.channelLayout,
    '${track.channels} ch',
    ...[track.localizedDefault, track.localizedForced, track.localizedExternal, track.localizedHearingImpaired],
    ...['default', 'forced', 'external', 'hearing impaired'],
  ])
    ?word?.toLowerCase(),
};
