import 'dart:async';
import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../books/reading_facts.dart';
import '../constants.dart';
import '../library/item_facts.dart';
import '../music/music_facts.dart';
import '../observable.dart';
import '../playback/connection.dart';
import '../playback/night_wish.dart';
import '../playback/quality.dart';
import '../playback/quality_forecast.dart';
import '../playback/stream_facts.dart';
import '../playback/title_copy.dart';
import '../portions.dart';
import '../ports.dart';
import 'download_wish.dart';
import 'night_orders.dart';
import 'person_downloads.dart';
import 'title_files.dart';

/// Videos and music have qualities of their own.
enum OfferPart {
  videos,
  music;

  /// Null for a book, which only comes as it is.
  static OfferPart? of(BaseItemDto item) => switch (item) {
    _ when item.isBook => null,
    _ => item.isMusic ? music : videos,
  };
}

/// Where something else comes than somebody chose, and the file that shows it.
typedef OfferGap = ({QualityGap gap, TitleFile file});

/// What somebody wants on this device and has not said yes to yet: in which quality, which version, and with what sound.
class OfferDraft {
  OfferDraft({
    required PersonDownloads here,
    required this.items,
    required bool Function(BaseItemDto item) canShrink,
    required Logger logger,
    Quality videos = Quality.best,
    Quality music = Quality.best,
    int readyCount = nextEpisodeCount,
    this.removesWatched,
    this.replacing = const [],
  }) : _here = here,
       _canShrink = canShrink,
       _logger = logger,
       _qualities = {OfferPart.videos: videos, OfferPart.music: music},
       _readyCount = items.any((item) => item.type == BaseItemKind.series) ? readyCount : 0,
       _version = replacing.length == 1 ? replacing.single.mediaSources.first.id : null;

  /// Each of them is taken by itself.
  final List<BaseItemDto> items;

  /// See [DownloadWish.removesWatched].
  bool? removesWatched;

  /// The copies in whose place these come, see [PersonDownloads.replace]. Without any they are chosen anew.
  final List<BaseItemDto> replacing;
  final PersonDownloads _here;
  final bool Function(BaseItemDto item) _canShrink;
  final Logger _logger;
  final Map<OfferPart, Quality> _qualities;
  int _readyCount;

  /// What the server has said, by the qualities of videos and of music that it was asked with, and by [readyCount].
  final _answers = <(Quality, Quality, int), Future<List<DownloadOffer>>>{};

  /// Those of them that have come.
  final _said = <(Quality, Quality, int), List<DownloadOffer>>{};
  Set<String>? _switchedOff;

  /// What it has said about making titles while nobody watches, by what it would be told.
  final _foretold = <String, NightOrder>{};

  /// What it is asked about that, or was.
  final _foretelling = <String>{};

  /// The copies of files with the sound that somebody chose, as far as the server has said what comes of them.
  final _heard = <(TitleFile, int), TitleCopy?>{};
  final _hearing = <(TitleFile, int), Future<void>>{};

  /// Whether it does nothing of the kind any more.
  bool _isNightOver = false;

  /// What it is asked now.
  Future<List<DownloadOffer>>? _asked;

  /// One for each of [_wanted].
  var _offers = const <DownloadOffer>[];

  /// The same with each title once: the next episodes may be among those of a season.
  var _distinct = const <DownloadOffer>[];
  String? _version;
  int? _audioIndex;

  /// Changes with everything here.
  final revision = Observable(0);

  /// All of them as one, as the server has last said it. Null until it has.
  DownloadOffer? offer;

  /// Why it says nothing.
  Exception? error;

  bool get isAsking => _asked != null;

  /// Whether what the server has said last is about what is chosen now.
  bool get _isAnswered => !isAsking && error == null;

  /// The series of an episode or a season by itself, whose next episodes can be kept ready as well. Null where they are
  /// already, and for everything else.
  late final BaseItemDto? _series = switch (items) {
    [final only] when only.seriesId != null && replacing.isEmpty && !(_here.findNextOf(only)?.isMovingOn ?? false) =>
      only.seriesCard,
    _ => null,
  };

  /// Whether somebody may choose here how many episodes are to be ready.
  bool get hasReadyCount => isNextOptional || (items.length == 1 && items.single.type == BaseItemKind.series);

  /// Whether that may be none, because something else is taken along.
  bool get isNextOptional => _series != null;

  /// See [DownloadWish.readyCount]. None where nobody has said so.
  int get readyCount => _readyCount;

  /// The same for one of several things. A series that keeps some ready already goes on with as many.
  int _countFor(BaseItemDto item) => switch (_here.findNextOf(item)) {
    final DownloadWish wish when items.length > 1 && wish.isMovingOn => wish.readyCount,
    _ => _readyCount,
  };

  Future<void> chooseReadyCount(int count) {
    _readyCount = count;
    return ask();
  }

  void chooseRemoval({required bool isOn}) {
    removesWatched = isOn;
    revision.value++;
  }

  /// All that is taken along. The next episodes go last.
  List<BaseItemDto> get _wanted => [...items, if (_readyCount > 0) ?_series];

  /// Of what there is a quality to choose. The others come as they are.
  List<OfferPart> get parts => [
    for (final part in OfferPart.values)
      if (items.any((item) => OfferPart.of(item) == part && _canShrink(item))) part,
  ];

  /// What the server can convert videos to for this device, the simplest first.
  List<String> get codecs => _here.listCodecs();

  /// Asks the server what comes of what is chosen. What it has said once, it is not asked again.
  Future<void> ask() async {
    final asked = _asked = _find(videos: qualityOf(OfferPart.videos));
    error = null;
    revision.value++;
    try {
      final offers = await asked;
      if (identical(asked, _asked)) {
        _offers = offers;
        _distinct = _leaveOutTwice(offers);
        offer = DownloadOffer.sumUp(offers);
        _asked = null;
      }
    } on Exception catch (error, stack) {
      _logger.error('Nothing known of a download', error, stack);
      if (identical(asked, _asked)) {
        this.error = error;
        _asked = null;
      }
    }
    revision.value++;
  }

  /// What the server says is kept. What it did not say is asked for again the next time.
  Future<List<DownloadOffer>> _find({required Quality videos}) {
    final key = _keyOf(videos);
    return _answers[key] ??= _look({OfferPart.videos: key.$1, OfferPart.music: key.$2}).then(
      (offers) => _said[key] = offers,
      onError: (Object error, StackTrace stack) {
        _answers.remove(key);
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  (Quality, Quality, int) _keyOf(Quality videos) => (videos, qualityOf(OfferPart.music), _readyCount);

  Future<List<DownloadOffer>> _look(Map<OfferPart, Quality> qualities) async {
    Quality find(BaseItemDto item) => qualities[OfferPart.of(item)] ?? Quality.best;
    return _offers.isEmpty
        ? await _here.lookAll(_wanted, findQuality: find, findReadyCount: _countFor)
        : [
            for (final some in portionsOf([..._wanted.indexed], copiesAskedAtOnce))
              ...await Future.wait([
                for (final (index, item) in some)
                  _lookAgain(item, before: _offers.elementAtOrNull(index), quality: find(item)),
              ]),
          ];
  }

  Future<DownloadOffer> _lookAgain(BaseItemDto item, {required DownloadOffer? before, required Quality quality}) async {
    final readyCount = _countFor(item);
    final isKnown = before != null && (before.kind != DownloadKind.next || before.readyCount == readyCount);
    if (!isKnown) {
      return _here.look(item, DownloadKind.of(item), quality: quality, readyCount: readyCount);
    }

    return before.quality == quality ? before : _here.lookAgain(before, quality: quality);
  }

  Quality _findQuality(BaseItemDto item) => _qualities[OfferPart.of(item)] ?? Quality.best;

  /// Asks about the qualities of a title by itself that nobody has chosen yet as well, one after the other, for as long as
  /// that [isWanted]. Whoever chooses one then need not wait. What the server does not say stays a guess.
  Future<void> askAhead({required bool Function() isWanted}) async {
    if (files.isEmpty || !parts.contains(OfferPart.videos)) {
      return;
    }

    for (final quality in listQualitiesOf(OfferPart.videos)) {
      if (_said.containsKey(_keyOf(quality))) {
        continue;
      }

      try {
        await _find(videos: quality);
      } on Exception catch (error) {
        return _logger.debug('No more is known of other qualities: $error');
      }
      if (!isWanted()) {
        return;
      }

      revision.value++;
    }
  }

  /// Whether there are few enough videos to [foretell] what comes of them.
  bool get canForetell => _of(OfferPart.videos).fold(0, (sum, it) => sum + it.$2.titles.length) <= mostForetold;

  /// What would come of each video in a [quality] that somebody only thinks about. Throws as [PersonDownloads.lookAgain]
  /// does.
  Future<List<FileForecast>> foretell(Quality quality) async => _foresee(await _find(videos: quality));

  /// The same of all of them together, as far as the server has said it already.
  QualityForecast? forecastIn(Quality quality) => switch (_foresee(_said[_keyOf(quality)] ?? const [])) {
    [] => null,
    final all => QualityForecast.sumUp(all),
  };

  static List<DownloadOffer> _leaveOutTwice(List<DownloadOffer> offers) {
    final known = <String?>{};
    return [for (final offer in offers) offer.withTitles((title) => known.add(title.item.id))];
  }

  BaseItemDto _itemOf(int index) => index < items.length ? items[index] : _series!;

  List<FileForecast> _foresee(List<DownloadOffer> offers) => [
    for (final (index, offer) in _leaveOutTwice(offers).indexed)
      if (OfferPart.of(_itemOf(index)) == OfferPart.videos)
        for (final title in offer.titles)
          if (_findOwn(title.files) ?? chooseFile(title.files) ?? title.files.firstOrNull case TitleFile(
            :final forecast?,
            :final source,
          ))
            (forecast: forecast, file: source),
  ];

  /// See [PersonDownloads.findSwitchedOff]. Empty where there are no videos.
  Future<Set<String>> findSwitchedOff() async {
    final video = [
      for (final (_, offer) in _of(OfferPart.videos))
        for (final title in offer.titles) title.item,
    ].firstOrNull;
    return video == null ? const {} : _switchedOff ??= await _here.findSwitchedOff(video);
  }

  Quality qualityOf(OfferPart part) => _qualities[part]!;

  Future<void> chooseQuality(OfferPart part, Quality quality) {
    _qualities[part] = quality;
    return ask();
  }

  /// The files of a title by itself, where somebody may choose one.
  List<TitleFile> get files => switch (_offers) {
    [DownloadOffer(titles: [final only], known: []), ...] when items.length == 1 => only.files,
    _ => const [],
  };

  void chooseVersion(TitleFile file) {
    _version = file.source.id;
    _audioIndex = null;
    revision.value++;
  }

  /// The version that somebody chose.
  TitleFile? get _own => _findOwn(files);

  TitleFile? _findOwn(List<TitleFile> files) => files.where((file) => file.source.id == _version).firstOrNull;

  /// What comes of one of the titles.
  TitleFile? _fileOf(OfferedTitle title) => _findOwn(title.files) ?? chooseFile(title.files);

  /// What comes of a title by itself.
  TitleFile? get file => _own ?? chooseFile(files) ?? files.where((file) => file.sounds.isNotEmpty).firstOrNull;

  void chooseSound(int index) {
    _audioIndex = index;
    revision.value++;
  }

  /// The track that somebody wants a copy to have. Null for the one it has anyway, and for what comes with them all.
  int? get audioIndex => file?.sounds.contains(_audioIndex) ?? false ? _audioIndex : null;

  /// Whether there is anything to fetch as things stand.
  bool get canCome {
    final offer = this.offer;
    return offer != null &&
        error == null &&
        offer.isAllowed &&
        !isHereAlready &&
        (offer.titles.length > 1
            ? offer.unplayableCount < offer.titles.length
            : (file?.canCome ?? false) || audioIndex != null || offer.kind == DownloadKind.next);
  }

  /// Whether that is just what somebody has here, or on its way.
  bool get isHereAlready =>
      _version == null &&
      audioIndex == null &&
      _offers.isNotEmpty &&
      _isAnswered &&
      _offers.every((offer) {
        final all = offer.titles.followedBy(offer.known);
        return all.isNotEmpty &&
            all.every((title) => title.isHere) &&
            _here.wishes.any((wish) => _isMet(offer, by: wish));
      });

  /// Whether some of the next episodes stay as somebody has them, or as they come with something else, whatever is chosen here.
  bool get isSomeKnown => !isHereAlready && _distinct.any((offer) => offer.known.isNotEmpty);

  bool _isMet(DownloadOffer offer, {required DownloadWish by}) =>
      by.key == offer.key &&
      by.quality == offer.quality &&
      (offer.kind != DownloadKind.next || (by.readyCount == offer.readyCount && by.removesWatched == removesWatched));

  /// How many bytes are to come. As long as the server has not said it, that is a guess.
  int get size => sizeOf(null);

  /// Whether nobody can say for sure.
  bool get isGuess => isGuessOf(null);

  /// The [size] of one part of it, or of all.
  int sizeOf(OfferPart? part) {
    final some = _of(part);
    return _isAnswered
        ? some.fold(0, (sum, it) => sum + (_findOwnOf(it.$2)?.size ?? it.$2.size))
        : _sumUp(some, _findQuality);
  }

  /// The version that somebody chose, where [offer] is of that title.
  TitleFile? _findOwnOf(DownloadOffer offer) => switch (offer.titles) {
    [final only] => _findOwn(only.files),
    _ => null,
  };

  /// See [isGuess].
  bool isGuessOf(OfferPart? part) {
    if (!_isAnswered) {
      return (part == null ? parts : [part]).any((part) => qualityOf(part) != Quality.best);
    }
    return _of(part).any((it) => it.$2.titles.any((title) => _fileOf(title)?.copy != null));
  }

  /// About how many bytes there are of the [part] in a [quality].
  int sizeIn(OfferPart part, Quality quality) =>
      (part == OfferPart.videos ? forecastIn(quality)?.size : null) ?? _sumUp(_of(part), (_) => quality);

  int _sumUp(Iterable<(BaseItemDto, DownloadOffer)> some, Quality Function(BaseItemDto item) findQuality) => [
    for (final (item, offer) in some)
      offer.sizeUpTo(fitQuality(item, findQuality(item)).most, file: _findOwnOf(offer)?.source),
  ].fold(0, (sum, size) => sum + size);

  Iterable<(BaseItemDto, DownloadOffer)> _of(OfferPart? part) => [
    for (final (index, offer) in _distinct.indexed)
      if (part == null || OfferPart.of(_itemOf(index)) == part) (_itemOf(index), offer),
  ];

  /// How many bits a second the largest file of the [part] has. Null when nobody knows that of each of them.
  int? bitrateOf(OfferPart part) {
    final rates = [
      for (final (_, offer) in _of(part))
        for (final title in offer.titles) _fileOf(title)?.source.bitrate,
      // Those that come later are about like the ones that are here.
      for (final (_, offer) in _of(part))
        for (final title in offer.known) title.item.mediaSources.firstOrNull?.bitrate,
    ];
    return rates.isEmpty || rates.contains(null)
        ? null
        : rates.nonNulls.reduce((most, rate) => rate > most ? rate : most);
  }

  /// What there is to choose from without putting one together, best first: the files as they are, and what is less than
  /// that.
  List<Quality> listQualitiesOf(OfferPart part) {
    final inForce = markedIn(part);
    return [
      Quality.best,
      for (final step in listQualities(
        chosen: inForce.custom == null ? inForce.most : null,
        fileBitrate: bitrateOf(part),
        steps: part == OfferPart.music ? musicQualitySteps : qualitySteps,
      ))
        Quality.upTo(step),
    ];
  }

  /// The one of them that is in force. A file that is less than what was chosen comes as it is.
  Quality markedIn(OfferPart part) {
    final chosen = qualityOf(part);
    final source = offer?.kind == DownloadKind.title ? file?.source : null;
    return chosen.custom == null && source != null && chosen.isMetBy(source) ? Quality.best : chosen;
  }

  /// What the server makes of the [part], or what its files are, each once. Empty while it is asked.
  Set<StreamFacts> listFacts(OfferPart part) => {
    if (_isAnswered)
      for (final (_, offer) in _of(part))
        for (final title in offer.titles) ?_fileOf(title)?.forecast?.facts,
  };

  /// Where something else comes than somebody chose, each once.
  List<OfferGap> get gaps {
    final gaps = <QualityGap, OfferGap>{};
    for (final offer in _isAnswered ? _distinct : const <DownloadOffer>[]) {
      for (final title in offer.titles) {
        final file = _fileOf(title);
        for (final gap in file?.gaps ?? const <QualityGap>{}) {
          gaps[gap] ??= (gap: gap, file: file!);
        }
      }
    }
    return [
      for (final gap in gaps.values)
        if (_isWorthAWord(gap)) gap,
    ];
  }

  /// Whoever only says how many bits there may be has said nothing of lines.
  bool _isWorthAWord(OfferGap gap) => switch (gap.gap) {
    QualityGap.fewerLines => gap.file.quality.custom != null,
    // It is as good as it gets, which is only worth telling where somebody looks at that one file.
    QualityGap.fileIsSmaller || QualityGap.fileHasFewerBits => gap.file.quality.custom != null && files.isNotEmpty,
    _ => true,
  };

  static const _harmless = {QualityGap.fileIsSmaller, QualityGap.fileHasFewerBits};

  /// Whether there is something to choose or to know before any of it comes.
  bool get isWorthAsking {
    final offer = this.offer!;
    return !offer.isAllowed ||
        offer.unplayableCount > 0 ||
        offer.size > offer.room ||
        files.where((file) => file.canCome).length > 1 ||
        (chooseFile(files)?.sounds.length ?? 0) > 1 ||
        offer.titles.any((title) => losesPicture(chooseFile(title.files))) ||
        gaps.any((gap) => !_harmless.contains(gap.gap)) ||
        hasNext;
  }

  /// Whether something is meant that nobody has said: of a series that was chosen among others, the next episodes.
  bool get hasNext => items.length > 1 && _offers.any((offer) => offer.kind == DownloadKind.next);

  /// Whether the server converts the picture only because this device does not play it.
  static bool losesPicture(TitleFile? file) =>
      file?.copy != null && !file!.copy!.isPictureKept && file.quality == Quality.best;

  /// What the server would be told to make while nobody watches, as far as it does that and things stand.
  List<NightWish> get _nights => [
    if (_isAnswered)
      for (final offer in _distinct)
        for (final title in offer.titles)
          if (_here.findMissing(title, version: _versionOf(title), audioIndex: _soundOf(title))
              case final TitleFile file)
            ?_nightOf(file, audioIndex: _soundOf(title)),
  ];

  /// The one that [add] asks for. Whatever takes the place of a copy is made of the same.
  MediaSourceInfo? _versionOf(OfferedTitle title) => _findOwn(title.files)?.source ?? _replaced[title.item.id];

  /// The same for the track, which somebody chooses only of a title by itself.
  int? _soundOf(OfferedTitle title) => replacing.isNotEmpty || identical(title.files, files) ? audioIndex : null;

  late final _replaced = {for (final copy in replacing) copy.id: copy.mediaSources.first};

  /// What it would be told of [file]. Before it has said what comes with the sound that somebody chose, that is the same as
  /// for the other one.
  NightWish? _nightOf(TitleFile file, {required int? audioIndex}) => switch (audioIndex) {
    final int index when index != file.copy?.audioIndex =>
      _heard.containsKey((file, index)) ? _heard[(file, index)]?.night : file.copy?.night?.withSound(index),
    _ => file.copy?.night,
  };

  /// Asks what comes with the sound that somebody chose, as [add] does.
  Future<void> _hearSound() async {
    final (file, index) = (this.file, audioIndex);
    if (file == null || index == null || index == file.copy?.audioIndex || !_here.isNightOffered) {
      return;
    }

    await (_hearing[(file, index)] ??= _askSound(file, index));
  }

  Future<void> _askSound(TitleFile file, int index) async {
    try {
      _heard[(file, index)] = await _here.findCopyWith(_offers.first.titles.single.item, file, audioIndex: index);
      revision.value++;
    } on Exception catch (error) {
      _logger.debug('Nobody knows what comes with that sound: $error');
      unawaited(_hearing.remove((file, index)));
    }
  }

  /// Whether some of it can be made while nobody watches, before it is loaded.
  bool get canWait => canCome && !isNightRefused && _nights.isNotEmpty;

  /// Whether the server says no to that. As long as it has not said anything about the first of them, it goes by what our
  /// plugin does there.
  bool get isNightRefused => _isNightOver || (night?.state.isStuck ?? false);

  /// How many titles that is.
  int get nightCount => _nights.length;

  /// What the server says of the first of them. Null until it has.
  NightOrder? get night => _foretold[_keyOfNight];
  String? get _keyOfNight => switch (_nights.firstOrNull) {
    final NightWish wish => jsonEncode(wish.toJson()),
    null => null,
  };

  /// Asks when the first of them would be ready. What nobody says is left out, and nothing waits for it.
  Future<void> foretellNight() async {
    await _hearSound();
    final (wish, key) = (_nights.firstOrNull, _keyOfNight);
    if (wish == null || !_foretelling.add(key!)) {
      return;
    }

    try {
      final order = await _here.foretellNight(wish);
      order == null ? _isNightOver = true : _foretold[key] = order;
    } on Exception catch (error) {
      _foretelling.remove(key);
      return _logger.debug('Nobody knows when it would be ready: $error');
    }
    revision.value++;
  }

  /// Has all of it brought here. See [PersonDownloads.add].
  Future<void> add({bool? mayCost, DownloadTime time = DownloadTime.now}) async {
    if (replacing.isNotEmpty) {
      return _here.replace(
        replacing,
        _offers,
        file: _own?.source,
        audioIndex: audioIndex,
        mayCost: mayCost,
        time: time,
      );
    }

    for (final (index, offer) in _offers.indexed) {
      final isMeant = index < items.length;
      await _here.add(
        offer,
        file: isMeant ? _own?.source : null,
        audioIndex: isMeant ? audioIndex : null,
        mayCost: mayCost,
        removesWatched: offer.kind == DownloadKind.next ? removesWatched : null,
        time: time,
      );
    }
  }
}
