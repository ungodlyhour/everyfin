import 'dart:async';
import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../accounts/profile.dart';
import '../books/reading_facts.dart';
import '../constants.dart';
import '../library/item_abilities.dart';
import '../library/item_facts.dart';
import '../library/item_source.dart';
import '../library/library.dart';
import '../library/library_change.dart';
import '../limits/away_time.dart';
import '../music/media_tree.dart';
import '../music/music_facts.dart';
import '../playback/capabilities.dart';
import '../playback/custom_quality.dart';
import '../playback/device_profile.dart';
import '../playback/night_wish.dart';
import '../playback/quality.dart';
import '../playback/size_guess.dart';
import '../playback/quality_forecast.dart';
import '../playback/title_copy.dart';
import '../playback/titles_here.dart';
import '../playback/track_memory.dart';
import '../plugin/server_plugin.dart';
import '../portions.dart';
import '../ports.dart';
import '../same_json.dart';
import 'copy_maker.dart';
import 'download_wish.dart';
import 'downloads.dart';
import 'night_orders.dart';
import 'note_teller.dart';
import 'title_files.dart';
import 'title_finder.dart';
import 'watch_note.dart';

/// A title that could be taken along, with all the files there are of it.
typedef OfferedTitle = ({BaseItemDto item, List<TitleFile> files, bool isHere});

/// What taking something along would mean, to be shown before it is done.
class DownloadOffer {
  const DownloadOffer({
    required this.kind,
    required this.titles,
    required this.room,
    this.known = const [],
    this.holder,
    this.parents = const [],
    this.quality = Quality.best,
    this.readyCount = nextEpisodeCount,
    this.round = 0,
  });

  /// Several, to be shown as one before each is added by itself. A title that is in two of them counts once.
  /// All are meant to be in the same quality.
  factory DownloadOffer.sumUp(List<DownloadOffer> offers) => switch (offers) {
    [final only] => only,
    _ => DownloadOffer(
      kind: DownloadKind.whole,
      titles: _listOnce(offers.expand((offer) => offer.titles)),
      known: _listOnce(offers.expand((offer) => offer.known)),
      room: offers.map((offer) => offer.room).reduce(min),
      quality: offers.first.quality,
    ),
  };

  static List<OfferedTitle> _listOnce(Iterable<OfferedTitle> titles) => [
    ...{for (final title in titles) title.item.id: title}.values,
  ];

  final DownloadKind kind;
  final List<OfferedTitle> titles;

  /// Those of the next episodes that somebody has already, or that come with something else, such as their season. In
  /// whatever quality that is, they do not come a second time, so nothing is said here of their files.
  final List<OfferedTitle> known;

  /// The same with only those that [isMeant].
  DownloadOffer withTitles(bool Function(OfferedTitle title) isMeant) => DownloadOffer(
    kind: kind,
    titles: [...titles.where(isMeant)],
    room: room,
    known: [...known.where(isMeant)],
    holder: holder,
    parents: parents,
    quality: quality,
    readyCount: readyCount,
    round: round,
  );

  /// How many bytes may still be put on this device.
  final int room;
  final BaseItemDto? holder;
  final List<BaseItemDto> parents;

  /// What somebody chose. What comes of it is a matter of each file, see [TitleFile.forecast].
  final Quality quality;

  /// See [DownloadWish.readyCount].
  final int readyCount;

  /// How much news of the server [PersonDownloads] had counted when this was asked for. Someone may take a while to choose.
  final int round;

  /// See [DownloadWish.key]. Null when there is nothing.
  String? get key => switch (holder ?? titles.firstOrNull?.item) {
    final BaseItemDto item => DownloadWish.keyOf(kind, item),
    null => null,
  };

  /// Whether the server lets this person have any of it.
  bool get isAllowed => titles.isEmpty || titles.any((title) => title.item.canDownload ?? true);

  /// How many titles have no file that this device plays, and none that the server makes a copy of. They are left out.
  int get unplayableCount => titles.where((title) => chooseFile(title.files) == null).length;

  /// Why some are left out. Whoever may not have copies made hears of that before anything else.
  CopyRefusal? get refusal {
    final refusals = {
      for (final title in titles)
        if (chooseFile(title.files) == null) ...title.files.map((file) => file.refusal),
    };
    return CopyRefusal.values.where(refusals.contains).firstOrNull;
  }

  /// Where what comes is not what somebody chose, for any of the titles that can come.
  Set<QualityGap> get gaps => {for (final title in titles) ...?chooseFile(title.files)?.gaps};

  /// All that the server has told of for it: the titles, and what they belong to.
  Iterable<BaseItemDto> get _items => [for (final title in titles.followedBy(known)) title.item, ?holder, ...parents];

  /// How many titles come as a copy that the server makes for this device. Then [size] is only a guess.
  int get copyCount => titles.where((title) => chooseFile(title.files)?.copy != null).length;

  /// How many bytes are still to come, with the files that are taken unless someone chooses others.
  int get size => [
    for (final title in titles)
      if (!title.isHere) chooseFile(title.files)?.size ?? 0,
  ].fold(0, (sum, size) => sum + size);

  /// About so many bytes would come with [most] bits a second, for someone who has not asked the server for that yet. Null
  /// is for the files as they are. [file] is the version that somebody chose.
  int sizeUpTo(int? most, {MediaSourceInfo? file}) => [
    for (final OfferedTitle(:item, :files) in titles)
      if (file ?? chooseFile(files)?.source case final MediaSourceInfo source)
        _sizeUpTo(most, source, length: (source.runTimeTicks ?? item.runTimeTicks ?? 0).ticks),
  ].fold(0, (sum, size) => sum + size);

  static int _sizeUpTo(int? most, MediaSourceInfo file, {required Duration length}) {
    final size = file.size ?? 0;
    return most == null || length == Duration.zero
        ? size
        : min(
            size,
            guessSize(
              file,
              length: length,
              isPictureKept: false,
              pictureRate: most,
              soundRate: file.videoStream == null ? most : null,
            ),
          );
  }
}

/// How far something is that someone wants: titles that are here, and bytes.
typedef DownloadProgress = ({int here, int count, int received, int total, FetchPhase phase, FetchProblem? problem});

/// How it stands with those of several titles that the server has still to make before they can be loaded: how many these are,
/// how the next of them stands, and when all are about ready. With the [trouble] of the first one that comes to nothing,
/// where others still come.
typedef NightProgress = ({int count, NightState state, int percent, DateTime? readyAt, NightState? trouble});

/// Titles as they are meant to come, those of which there are files here, what they belong to, and the IDs of those that are
/// known of each series, season or playlist, by their IDs.
typedef _Known = ({
  Map<String, BaseItemDto> titles,
  Map<String, List<BaseItemDto>> here,
  Map<String, BaseItemDto> others,
  Map<String, Set<String>> parts,
});

/// The order of episodes.
int byNumber(BaseItemDto a, BaseItemDto b) {
  final seasons = (a.parentIndexNumber ?? 0).compareTo(b.parentIndexNumber ?? 0);
  return seasons == 0 ? (a.indexNumber ?? 0).compareTo(b.indexNumber ?? 0) : seasons;
}

/// What one person has on this device, or wants to have.
class PersonDownloads implements MediaOnDevice, TitlesHere {
  PersonDownloads({
    required Account account,
    required Downloads downloads,
    required JellyfinClient? Function() newClient,
    required FileReader files,
    required PlaybackCapabilities Function() findCapabilities,
    required ConversionChoices Function() findChoices,
    required int? Function(BaseItemDto item, MediaSourceInfo file) findSound,
    required bool Function() isTimeLimited,
    required KeyValueStore store,
    required bool Function() isKnown,
    required bool Function() isSignedIn,
    required Logger logger,
    required DateTime Function() now,
    required DeviceClock clock,
  }) : _account = account,
       _downloads = downloads,
       _newClient = newClient,
       _files = files,
       _findCapabilities = findCapabilities,
       _findChoices = findChoices,
       _findSound = findSound,
       _isTimeLimited = isTimeLimited,
       _store = store,
       _isKnown = isKnown,
       _isSignedIn = isSignedIn,
       _logger = logger,
       _now = now,
       _clock = clock,
       _notes = WatchNotes(store: store, accountId: account.id, isKnown: isKnown, now: now),
       _nights = NightOrders(store: store, accountId: account.id, isKnown: isKnown, newClient: newClient);

  final DeviceClock _clock;
  final Account _account;
  final Downloads _downloads;
  final JellyfinClient? Function() _newClient;
  final FileReader _files;
  final PlaybackCapabilities Function() _findCapabilities;
  final ConversionChoices Function() _findChoices;

  /// The track that the player would begin with. Null for what the server decides.
  final int? Function(BaseItemDto item, MediaSourceInfo file) _findSound;
  final bool Function() _isTimeLimited;
  final KeyValueStore _store;
  final bool Function() _isKnown;
  final bool Function() _isSignedIn;
  final Logger _logger;
  final DateTime Function() _now;
  final WatchNotes _notes;

  /// What they watch on the device that can count by itself.
  late final away =
      AwayTime(store: _store, accountId: _account.id, clock: _clock, isKnown: _isSignedIn, logger: _logger)
        ..onTold = ({required isOther}) {
          _downloads.recountUntold();
          if (isOther) {
            _downloads.revision.value++;
          }
        };

  /// What the server is to make for them while nobody watches.
  final NightOrders _nights;
  final _nightsEnd = StreamController<void>.broadcast(sync: true);
  Future<void>? _askingNights;

  /// Whether to ask once more after that, and for what the server has refused as well.
  bool _isNightDue = false;
  bool _isAskedAgain = false;

  /// When the server was last asked for that in this run of the app, or for what comes before it, and whether it answered.
  ({DateTime at, bool isHeard})? _lastNight;
  final _changes = StreamController<LibraryChange>.broadcast(sync: true);
  Future<bool>? _telling;
  Future<bool>? _comparing;
  Future<void>? _refreshingNext;

  /// How often the server has said how it stands with what is here, or has heard that something was watched.
  int _round = 0;

  /// One word of the server is written down at a time, because each says how many more were watched since the last one.
  Future<void> _marking = Future.value();

  /// Everything known by its ID, for as long as [Downloads.revision] stays the same.
  ({int revision, _Known known})? _index;

  /// What the server knows better since it was asked or told, for lists to load again.
  Stream<LibraryChange> get changes => _changes.stream;

  /// The server makes nothing any more while nobody watches.
  Stream<void> get nightsEnd => _nightsEnd.stream;

  /// Oldest first.
  List<DownloadWish> get wishes => _downloads.wishesOf(_account.id);

  bool get hasAny => wishes.isNotEmpty;

  /// How many bytes all of it has so far.
  int get size => {
    for (final wish in wishes)
      for (final title in [...wish.replaced, ...wish.titles]) _nameOf(title): reportOf(title).received,
  }.values.fold(0, (sum, size) => sum + size);

  _Known get _known {
    final revision = _downloads.revision.value;
    if (_index case final index? when index.revision == revision) {
      return index.known;
    }

    final titles = <String, BaseItemDto>{};
    final here = <String, List<BaseItemDto>>{};
    final others = <String, BaseItemDto>{};
    final parts = <String, Set<String>>{};
    for (final wish in wishes) {
      for (final title in [...wish.replaced, ...wish.titles]) {
        for (final id in {?title.seriesId, ?title.seasonId, ?wish.holder?.id}) {
          (parts[id] ??= {}).add(title.id!);
        }
        // The same one may be wanted twice, once with a file that is not here yet.
        final isHere = _isHere(title);
        if (!titles.containsKey(title.id) || isHere) {
          titles[title.id!] = title;
        }
        if (isHere) {
          (here[title.id!] ??= []).add(title);
        }
      }
      for (final other in [?wish.holder, ...wish.parents]) {
        others[other.id!] = other;
      }
    }
    final known = (titles: titles, here: here, others: others, parts: parts);
    _index = (revision: revision, known: known);
    return known;
  }

  String _nameOf(BaseItemDto title) => nameOfFile(title, serverId: _account.serverId);

  bool _isHere(BaseItemDto title) => _downloads.isHere(_nameOf(title)) && !_isRefused(title);

  /// Whether the server no longer lets this person have [title], which it was to make for them beforehand. They only still
  /// have it in their list then, also when the same file is here for somebody else.
  bool _isRefused(BaseItemDto title) =>
      !_nights.isEmpty &&
      TitleCopy.of(title.mediaSources.first)?.night != null &&
      !(_nights[_nameOf(title)]?.state.hasWayOut ?? true);

  BaseItemDto _withNote(BaseItemDto title) => switch (_notes[title.id!]) {
    final WatchNote note => BaseItemDto({
      ...title.json,
      'UserData': note.applyTo(title.userData, runtime: title.runTimeTicks).json,
    }),
    null => title,
  };

  /// Whether [title] does not play from here although it is here, and may not be taken along either. Whoever may only watch for
  /// so long each day has films on the one device that counts by itself, and only for as long as the server lets it. Anywhere
  /// else they come from the server, until there is no limit any more.
  bool isHeld(BaseItemDto title) => title.takesTime && _isHeld;

  bool get _isHeld => _isTimeLimited() && !(away.isAllowed && _isSignedIn());

  /// Everything that is here, with what has happened to it here.
  List<BaseItemDto> get titles => [..._known.titles.values.where(_isHere).map(_withNote)];

  /// All that is known of a title, or of what one belongs to. Null when that is nothing.
  BaseItemDto? find(String id) => switch ((_known.titles[id], _known.others[id])) {
    (final BaseItemDto title, _) => _withNote(title),
    (null, final BaseItemDto parent) => _withNotesInside(parent),
    _ => null,
  };

  /// What the server has counted in [parent] goes on with what has happened here to the titles in it.
  BaseItemDto _withNotesInside(BaseItemDto parent) =>
      countLeft(parent, watched: _countWatched(parent.id!, (title) => _notes[title]?.isPlayed));

  /// How many more titles of what has this [id] are watched than the server has said, or fewer. [isPlayed] is null for one of
  /// which there is nothing new.
  int _countWatched(String id, bool? Function(String title) isPlayed) {
    final (:titles, :parts, here: _, others: _) = _known;
    final own = parts[id] ?? const <String>{};
    final left = _notes.left;
    final away = left.keys.where((title) => left[title]!.holders.contains(id) && !own.contains(title));
    var more = 0;
    for (final part in own.followedBy(away)) {
      final now = isPlayed(part);
      if (now != null && now != (titles[part]?.isPlayed ?? left[part]!.isPlayed)) {
        more += now ? 1 : -1;
      }
    }
    return more;
  }

  /// [title] with what has happened to it here, or null when its file is not here.
  BaseItemDto? findHere(BaseItemDto title) => _isHere(title) ? _withNote(title) : null;

  /// What is here of [wish], in its order. A title that is not here as it is wanted now is so as it was before.
  List<BaseItemDto> listHere(DownloadWish wish) {
    final replaced = {for (final title in wish.replaced) title.id: title};
    return [for (final title in wish.titles) ?(findHere(title) ?? findHere(replaced[title.id] ?? title))];
  }

  /// What the titles belong to: seasons and series, albums and artists.
  Iterable<BaseItemDto> get parents => _known.others.values.map(_withNotesInside);

  bool hasTitle(String id) => _known.titles.containsKey(id);

  FetchReport reportOf(BaseItemDto title) => _isRefused(title)
      ? FetchReport(name: _nameOf(title), phase: FetchPhase.waiting)
      : _downloads.reportOf(_nameOf(title));

  /// What this person wants of the next episodes of the series that [item] is, or belongs to. Null when they never did.
  DownloadWish? findNextOf(BaseItemDto item) =>
      wishes.where((wish) => wish.kind == DownloadKind.next && wish.item.id == (item.seriesId ?? item.id)).firstOrNull;

  /// What they last wanted of a [series], in whatever way. Null when nothing of it is here or on its way.
  DownloadWish? findLastOf(BaseItemDto series) =>
      wishes.where((wish) => wish.titles.any((title) => title.seriesId == series.id)).lastOrNull;

  /// Whether somebody pressed for it, and the app does not only fetch it by itself.
  bool isAsked(BaseItemDto title) => _downloads.isAsked(_nameOf(title));

  /// Whether it may come where every byte costs something, whoever has allowed that.
  bool mayCost(BaseItemDto title) => _downloads.mayFileCost(_nameOf(title));

  DownloadProgress sumUp(DownloadWish wish) {
    final reports = [for (final title in wish.titles) reportOf(title)];
    int count(FetchPhase phase) => reports.where((report) => report.phase == phase).length;
    final here = count(FetchPhase.done);
    return (
      here: here,
      count: reports.length,
      received: reports.fold(0, (sum, report) => sum + report.received),
      total: [
        for (final (index, report) in reports.indexed)
          report.total ?? sizeOfFile(wish.titles[index].mediaSources.first) ?? report.received,
      ].fold(0, (sum, size) => sum + size),
      phase: switch (reports.length) {
        final count when count == here => FetchPhase.done,
        _ when wish.isPaused => FetchPhase.waiting,
        _ when count(FetchPhase.running) > 0 => FetchPhase.running,
        _ when count(FetchPhase.waiting) > 0 => FetchPhase.waiting,
        _ => FetchPhase.failed,
      },
      problem: wish.isPaused ? null : reports.map((report) => report.problem).nonNulls.firstOrNull,
    );
  }

  /// How it stands with [item], by itself or with what it was chosen with. Null when it is not to be here. Of a series only
  /// the next episodes can be.
  DownloadProgress? progressOf(BaseItemDto item) {
    final own = wishes.where((wish) => wish.item.id == item.id).firstOrNull;
    if (own != null) {
      return sumUp(own);
    }

    final title = _known.titles[item.id];
    if (title == null) {
      return null;
    }

    final FetchReport(:phase, :received, :total, :problem) = reportOf(title);
    return (
      here: phase == FetchPhase.done ? 1 : 0,
      count: 1,
      received: received,
      total: total ?? received,
      phase: phase,
      problem: problem,
    );
  }

  /// The quality in which [item] is here or on its way, by itself or with what it was chosen with. Null when it is neither.
  Quality? qualityOf(BaseItemDto item) =>
      wishes.where((wish) => wish.item.id == item.id).firstOrNull?.quality ??
      switch (_known.titles[item.id]?.mediaSources.first) {
        final MediaSourceInfo file => TitleCopy.qualityOf(file),
        null => null,
      };

  /// How long the rest of [wish] takes, or null while nobody can tell. What the server has not made yet is not counted.
  Duration? getTimeLeft(DownloadWish wish) {
    final part = wish.copyWith(titles: [...wish.titles.where((title) => !isMadeLater(title))]);
    final (:received, :total, here: _, count: _, phase: _, problem: _) = sumUp(part);
    return _downloads.getTimeLeft(part.titles.map(_nameOf), missing: total - received);
  }

  /// Whether the server has made [title] beforehand and nobody has looked at the app since, see [Downloads.unseen].
  bool isUnseen(BaseItemDto title) => _downloads.unseen.isNotEmpty && _downloads.unseen.contains(_nameOf(title));

  /// Those of them that are here as a whole.
  Iterable<BaseItemDto> get unseenHere =>
      wishes.expand((wish) => wish.titles).where((title) => isUnseen(title) && _isHere(title));

  /// Whether the server has to make [title] before any of it can be loaded.
  bool isMadeLater(BaseItemDto title) => _findLater(title) != null;

  /// What the server is to make of it beforehand, and the name of the file that comes of that. Null for what comes
  /// otherwise, or is on this device for them already.
  ({String name, NightWish wish})? _nightOf(BaseItemDto title) {
    final file = title.mediaSources.firstOrNull;
    final night = file == null ? null : TitleCopy.of(file)?.night;
    if (night == null) {
      return null;
    }

    final name = _nameOf(title);
    return _downloads.isOnDevice(name) && !_isRefused(title) ? null : (name: name, wish: night);
  }

  /// How it stands with that. Null once it is made.
  NightOrder? _findLater(BaseItemDto title) => switch (_nightOf(title)) {
    (:final name, wish: _) => switch (_nights[name]) {
      NightOrder(state: NightState.made) => null,
      final order => order ?? NightOrder.untold,
    },
    null => null,
  };

  /// What the server has said last about the file of this [name].
  NightOrder? findNight(String name) => _nights[name];

  /// How it stands with what the server makes of [wish] beforehand. Null when all of that is made, or there is none.
  NightProgress? nightOf(DownloadWish wish) => _sumUpNights(wish.titles);

  /// Whether any of [wish] that is not here yet was to be made beforehand, and the server does not do that any more.
  bool isNightOver(DownloadWish wish) => wish.titles.any(
    (title) => !_isHere(title) && title.mediaSources.any((file) => TitleCopy.of(file)?.isNightOver ?? false),
  );

  /// How it stands with [item], by itself or with what it was chosen with.
  NightProgress? nightOfItem(BaseItemDto item) =>
      _sumUpNights(wishes.where((wish) => wish.item.id == item.id).firstOrNull?.titles ?? [?_known.titles[item.id]]);

  NightProgress? _sumUpNights(List<BaseItemDto> titles) {
    final orders = [for (final title in titles) ?_findLater(title)];
    if (orders.isEmpty) {
      return null;
    }

    final next = _nextNights.map((state) => orders.where((order) => order.state == state).firstOrNull).nonNulls;
    final first = next.firstOrNull ?? orders.first;
    final times = orders.map((order) => order.readyAt).nonNulls;
    return (
      count: orders.length,
      state: first.state,
      percent: first.progress,
      readyAt: times.fold(null, (last, time) => last == null || time.isAfter(last) ? time : last),
      trouble: first.state.isStuck
          ? null
          : orders.map((order) => order.state).where((state) => state.isStuck).firstOrNull,
    );
  }

  /// What is said first of several.
  static const _nextNights = [
    NightState.making,
    NightState.waiting,
    NightState.untold,
    NightState.changed,
    NightState.noRoom,
  ];

  /// Asks the server what there is to take, and what it would make of that in this [quality]. Throws [ApiException] and
  /// [PlaceGone].
  Future<DownloadOffer> look(
    BaseItemDto item,
    DownloadKind kind, {
    Quality quality = Quality.best,
    int readyCount = nextEpisodeCount,
  }) async {
    final round = _round;
    final finder = _newFinder();
    final titles = await finder.getTitles(
      item,
      kind,
      readyCount: readyCount,
      refused: findNextOf(item)?.refused ?? const {},
    );
    final holder = kind == DownloadKind.title ? null : (await finder.getFacts([item.id!])).firstOrNull ?? item;
    final others = kind == DownloadKind.next
        ? _listOthers(DownloadWish.keyOf(kind, item), quality: quality)
        : const <String, BaseItemDto>{};
    bool isKnown(BaseItemDto title) => others.containsKey(title.id);
    return DownloadOffer(
      kind: kind,
      titles: await _offer(
        [...titles.where((title) => !isKnown(title))],
        isEachFile: kind == DownloadKind.title,
        quality: quality,
      ),
      known: [
        for (final title in titles.where(isKnown))
          (item: title, files: const [], isHere: _known.here.containsKey(title.id)),
      ],
      room: await _downloads.getRoom(),
      holder: holder,
      parents: await finder.getParents(titles, holder: holder),
      quality: quality,
      readyCount: readyCount,
      round: round,
    );
  }

  /// The same [offer] in another [quality]. Nobody has to say again what there is for that. Throws [ApiException] and
  /// [PlaceGone].
  Future<DownloadOffer> lookAgain(DownloadOffer offer, {required Quality quality}) async => DownloadOffer(
    kind: offer.kind,
    titles: await _offer(
      [for (final title in offer.titles) title.item],
      isEachFile: offer.kind == DownloadKind.title,
      quality: quality,
    ),
    known: offer.known,
    room: await _downloads.getRoom(),
    holder: offer.holder,
    parents: offer.parents,
    quality: quality,
    readyCount: offer.readyCount,
    round: offer.round,
  );

  /// Which codecs there are to choose from for what the server makes for this device, the simplest first.
  List<String> listCodecs() => mapCopyCapabilities(_findCapabilities())?.listCodecs() ?? const [];

  /// Which of them the owner of the server has switched off. The switches hold for all that it converts, so any [video] will
  /// do to find out. Throws as [lookAgain] does.
  Future<Set<String>> findSwitchedOff(BaseItemDto video) async {
    final asked = [...listCodecs().skip(1)];
    final answers = await Future.wait([
      for (final codec in asked)
        // With so little, no file is enough as it is.
        _offer(
          [video],
          isEachFile: false,
          quality: Quality.custom(CustomQuality(codec: codec, most: leastBitrate)),
        ),
    ]);
    return {
      for (final (index, titles) in answers.indexed)
        if (titles.single.files.any((file) => file.gaps.contains(QualityGap.codecSwitchedOff))) asked[index],
    };
  }

  /// What [look] says of several things that somebody chose at once, each in the quality that [findQuality] has for it, and
  /// with as many episodes as [findReadyCount] says.
  Future<List<DownloadOffer>> lookAll(
    List<BaseItemDto> items, {
    Quality Function(BaseItemDto item) findQuality = _takeBest,
    int Function(BaseItemDto item) findReadyCount = _takeUsual,
  }) async => [
    for (final some in portionsOf(items, copiesAskedAtOnce))
      ...await Future.wait([
        for (final item in some)
          look(item, DownloadKind.of(item), quality: findQuality(item), readyCount: findReadyCount(item)),
      ]),
  ];

  static Quality _takeBest(BaseItemDto item) => Quality.best;
  static int _takeUsual(BaseItemDto item) => nextEpisodeCount;

  /// Asks the server for copies of what does not play here, or is more than [quality]. [isEachFile] is for when someone may
  /// choose among several of one title. Otherwise the one that comes as it is is enough. [audioIndex] is for one whose sound
  /// is known already.
  Future<List<OfferedTitle>> _offer(
    List<BaseItemDto> titles, {
    required Quality quality,
    bool isEachFile = false,
    int? audioIndex,
  }) async {
    final (capabilities, choices) = (_findCapabilities(), _findChoices());
    int? findSound(BaseItemDto title, MediaSourceInfo file) => audioIndex ?? _findSound(title, file);
    final listed = {
      for (final title in titles)
        title: listFiles(
          title,
          capabilities,
          choices: choices,
          findSound: (file) => findSound(title, file),
          quality: fitQuality(title, quality),
        ),
    };
    final asked = [
      for (final MapEntry(key: title, value: files) in listed.entries)
        if (isEachFile || !files.any((file) => file.isEnough))
          for (final file in files)
            if (!file.isEnough) (title: title, file: file),
    ];
    final maker = asked.isEmpty ? null : await _newMaker();
    final answered = <TitleFile, TitleFile>{};
    while (answered.length < asked.length) {
      await Future.wait([
        for (final (:title, :file) in asked.skip(answered.length).take(copiesAskedAtOnce))
          maker!
              .ask(title, file.source, audioIndex: findSound(title, file.source), quality: file.quality)
              .then(
                (answer) => answered[file] = file.withAnswer(
                  answer,
                  isPlayed: canPlayFile(file.source, capabilities, choices: choices),
                ),
              ),
      ]);
    }
    return [
      for (final MapEntry(key: title, value: files) in listed.entries)
        _describe(title, [for (final file in files) answered[file] ?? file]),
    ];
  }

  OfferedTitle _describe(BaseItemDto item, List<TitleFile> files) =>
      (item: item, files: files, isHere: _findSame(item, files) != null);

  Future<CopyMaker> _newMaker() async {
    final client = _clientNow;
    return CopyMaker(
      client: client,
      files: _files,
      capabilities: _findCapabilities(),
      choices: _findChoices(),
      policy: (await client.user.getCurrentUser()).policy,
      logger: _logger,
      nightCodecs: _nightCodecs,
      isLimited: _isTimeLimited(),
    );
  }

  Set<String> get _nightCodecs => readNightCodecs(ServerPlugin.recall(_store, _account.id));

  /// Whether the server makes anything for them while nobody watches.
  bool get isNightOffered => _nightCodecs.isNotEmpty;

  /// What would come of a [wish] for the night, and when. Null when the server makes nothing then any more. Throws
  /// [ApiException].
  Future<NightOrder?> foretellNight(NightWish wish) async {
    try {
      return await _nights.foretell(wish);
    } on NightsOver {
      _nightsEnd.add(null);
      return null;
    }
  }

  /// Has [offer] brought here. [file] is for a title with several of them. Without one it is the first that plays here, or
  /// a copy of one. [audioIndex] is the track that a copy is to have. [mayCost] is what somebody chose for this alone, see
  /// [DownloadWish.mayCost], [removesWatched] the same, and [time] is for what the server converts. Throws [NoRoomLeft] when
  /// there is not even room to write that down, and [ApiException].
  Future<void> add(
    DownloadOffer offer, {
    MediaSourceInfo? file,
    int? audioIndex,
    bool? mayCost,
    bool? removesWatched,
    DownloadTime time = DownloadTime.now,
  }) async {
    final isAll = await _takeOffers([offer]);
    final isNext = offer.kind == DownloadKind.next;
    // Whoever has just chosen another version or sound of one of them means that one.
    final others = isNext ? _listOthers(offer.key!, quality: offer.quality) : const <String, BaseItemDto>{};
    final titles = [
      ...offer.known.map((title) => others[title.item.id]).nonNulls,
      ...await _choose(offer.titles, wanted: file, audioIndex: audioIndex, time: time, known: others),
    ];
    if (titles.isEmpty && !isNext) {
      return;
    }

    // What is just being written down is known then, and has this wish as well.
    await _inTurn(() {
      final before = wishes.where((wish) => wish.key == offer.key).firstOrNull;
      return _downloads.put(
        _account.id,
        DownloadWish(
          kind: offer.kind,
          titles: isNext ? _withHere(before, titles) : titles,
          addedAt: _now(),
          holder: offer.holder,
          parents: offer.parents,
          refused: before?.refused ?? const {},
          mayCost: mayCost,
          quality: offer.quality,
          readyCount: offer.readyCount,
          removesWatched: removesWatched ?? before?.removesWatched,
        ).map(_bringUpToDate),
        outdated: _listOutdated(titles),
      );
    });
    if (!isAll) {
      unawaited(refreshAgain());
    }
  }

  /// The titles of all wishes but the one with this [key], as they are meant to come. Of one that several have it is the one
  /// in this [quality], if there is any.
  Map<String, BaseItemDto> _listOthers(String key, {required Quality quality}) {
    final others = wishes.where((wish) => wish.key != key);
    final (same, different) = (
      others.where((wish) => wish.quality == quality),
      others.where((wish) => wish.quality != quality),
    );
    return {
      for (final wish in different.followedBy(same))
        for (final title in wish.titles) title.id!: title,
    };
  }

  /// The next episodes with those that are here of what was wanted [before]. Nobody has said that these are to go.
  List<BaseItemDto> _withHere(DownloadWish? before, List<BaseItemDto> next) {
    final ids = {for (final title in next) title.id};
    return [...next, if (before != null) ...listHere(before).where((title) => !ids.contains(title.id))]..sort(byNumber);
  }

  /// [item] from an offer with what is known of it by now. Someone may have taken a while to choose.
  BaseItemDto _bringUpToDate(BaseItemDto item) {
    final known = _known.titles[item.id] ?? _known.others[item.id];
    final marks = switch (_notes.left[item.id]) {
      (:final isPlayed, holders: _) when known == null => {...?item.userData?.json, 'Played': isPlayed},
      _ => known?.userData?.json,
    };
    return marks == null ? item : BaseItemDto({...item.json, 'UserData': marks});
  }

  /// Has what is in [offers] brought here in the place of these [copies], wherever this person wanted those. All else that
  /// was chosen with them stays as it is. [file] is for one title by itself, and otherwise each keeps its version. The rest
  /// is as for [add].
  Future<void> replace(
    List<BaseItemDto> copies,
    List<DownloadOffer> offers, {
    MediaSourceInfo? file,
    int? audioIndex,
    bool? mayCost,
    DownloadTime time = DownloadTime.now,
  }) async {
    final isAll = await _takeOffers(offers);
    final offered = {
      for (final offer in offers)
        for (final title in offer.titles) title.item.id: title,
    };
    final others = <String, BaseItemDto>{};
    for (final copy in copies) {
      final wanted = file ?? copy.mediaSources.first;
      final chosen = await _choose([?offered[copy.id]], wanted: wanted, audioIndex: audioIndex, time: time);
      if (chosen.firstOrNull case final BaseItemDto other) {
        others[_nameOf(copy)] = other;
      }
    }
    final outdated = _listOutdated(others.values);
    for (final wish in wishes) {
      await _downloads.change(
        _account.id,
        wish.key,
        (wish) => _replaceIn(wish, others, mayCost: mayCost),
        outdated: outdated,
      );
    }
    if (!isAll) {
      unawaited(refreshAgain());
    }
  }

  /// [wish] with [others] in the place of its titles, by the names of the files that these had.
  DownloadWish _replaceIn(DownloadWish wish, Map<String, BaseItemDto> others, {required bool? mayCost}) {
    final copies = [...wish.titles.where((title) => others.containsKey(_nameOf(title)))];
    if (copies.isEmpty) {
      return wish;
    }

    final titles = [
      for (final title in wish.titles)
        switch (others[_nameOf(title)]) {
          final BaseItemDto other => _bringUpToDate(other),
          null => title,
        },
    ];
    final qualities = {for (final title in titles) TitleCopy.qualityOf(title.mediaSources.first)};
    return wish.copyWith(
      titles: titles,
      // They play until the others are here.
      replaced: [...wish.replaced, ...copies.where(_isHere)],
      mayCost: mayCost,
      unasked: wish.unasked.difference({for (final copy in copies) copy.id}),
      isPaused: false,
      // What comes next still has the one that somebody chose for that.
      quality: wish.kind == DownloadKind.next || qualities.length > 1 ? null : qualities.single,
    );
  }

  Set<String> _listOutdated(Iterable<BaseItemDto> titles) => {
    for (final title in titles)
      if (_isReplacing(title)) _nameOf(title),
  };

  /// Whether what is here under the name of [title] is another file, which the server had before.
  bool _isReplacing(BaseItemDto title) => (_known.here[title.id] ?? const []).any(
    (own) => _nameOf(own) == _nameOf(title) && own.mediaSources.first.size != title.mediaSources.first.size,
  );

  /// Without those that this person may not have, and those that would not play here. What is [known] comes already.
  Future<List<BaseItemDto>> _choose(
    List<OfferedTitle> titles, {
    MediaSourceInfo? wanted,
    int? audioIndex,
    required DownloadTime time,
    Map<String, BaseItemDto> known = const {},
  }) async {
    final chosen = <BaseItemDto>[];
    for (final (:item, :files, isHere: _) in titles.where((title) => title.item.canDownload ?? true)) {
      if (known[item.id] case final BaseItemDto own) {
        chosen.add(own);
        continue;
      }

      if (_findSame(item, files, wanted: wanted, audioIndex: audioIndex) case final BaseItemDto here) {
        chosen.add(here);
        continue;
      }

      final file = _findFile(files, wanted: wanted, audioIndex: audioIndex);
      if (file == null) {
        continue;
      }

      final TitleFile(:source, :canPlay) = file;
      final copy = await findCopyWith(item, file, audioIndex: audioIndex);
      if (canPlay || copy != null) {
        final timed = time == DownloadTime.now ? copy?.withoutNight() : copy;
        chosen.add(await _keep(item, timed?.describe(source) ?? source));
      }
    }
    return chosen;
  }

  static TitleFile? _findFile(List<TitleFile> files, {required MediaSourceInfo? wanted, required int? audioIndex}) {
    bool canCome(TitleFile file) => file.canCome || file.sounds.contains(audioIndex);
    return files.where((file) => canCome(file) && wanted != null && file.source.id == wanted.id).firstOrNull ??
        chooseFile(files) ??
        files.where(canCome).firstOrNull;
  }

  /// The file of [title] that [add] brings here for somebody who has chosen a [version] or the sound of a track. Null when
  /// that is here already, and when nothing can come.
  TitleFile? findMissing(OfferedTitle title, {MediaSourceInfo? version, int? audioIndex}) =>
      _findSame(title.item, title.files, wanted: version, audioIndex: audioIndex) == null
      ? _findFile(title.files, wanted: version, audioIndex: audioIndex)
      : null;

  /// [item] as it is here, made of one of the [files] that the server has by now. The server may well make another copy of
  /// that today, such as a smaller one for someone who is not at home. That is no reason to have it again. Null when
  /// someone chose another version, other sound or another quality than that has.
  BaseItemDto? _findSame(BaseItemDto item, List<TitleFile> files, {MediaSourceInfo? wanted, int? audioIndex}) {
    bool isSame(BaseItemDto title) {
      final own = title.mediaSources.first;
      final file = files.where((file) => file.source.id == own.id && file.source.size == own.size).firstOrNull;
      if (file == null || file.source.id != (wanted?.id ?? own.id)) {
        return false;
      }

      return switch (TitleCopy.of(own)) {
        final TitleCopy copy =>
          copy.quality == file.quality &&
              (audioIndex == null || copy.recount(file.source, before: own).audioIndex == audioIndex),
        // The server may be of no help with a smaller one.
        null => file.quality.isMetBy(own) || file.refusal != null,
      };
    }

    return _known.here[item.id]?.reversed.where(isSame).firstOrNull;
  }

  Future<BaseItemDto> _keep(BaseItemDto item, MediaSourceInfo source) async =>
      keepFile(item, source, version: await _findVersion(item, source));

  /// The copy that comes of [file]. Another one is made for the sound of another track. Throws [ApiException].
  Future<TitleCopy?> findCopyWith(BaseItemDto item, TitleFile file, {required int? audioIndex}) async {
    final TitleFile(:source, :copy, :canPlay, :quality) = file;
    final isOther = (!canPlay || copy != null) && audioIndex != null && audioIndex != copy?.audioIndex;
    if (!isOther) {
      return copy;
    }

    final answer = await (await _newMaker()).ask(item, source, audioIndex: audioIndex, quality: quality);
    return answer.copy ?? copy;
  }

  /// Null for the first one, whose facts are those of the title.
  Future<BaseItemDto?> _findVersion(BaseItemDto item, MediaSourceInfo source) async {
    if (source.id == item.id || item.mediaSources.length < 2) {
      return null;
    }

    try {
      return await _newFinder().getVersion(source.id!);
    } on RequestRejected catch (error) {
      _logger.debug('Nothing known of that version: $error');
      return null;
    }
  }

  /// Has what is missing of [wish] wait, or go on from where it was. Whoever has it go on has pressed for all of it.
  Future<void> pause(DownloadWish wish, {required bool isPaused}) => _downloads.change(
    _account.id,
    wish.key,
    (wish) => wish.copyWith(isPaused: isPaused, unasked: isPaused ? null : const {}),
  );

  /// Whether [wish] may go over networks where every byte costs something. Whoever allows that has pressed for all of it.
  Future<void> allowCost(DownloadWish wish, {required bool isAllowed}) => _downloads.change(
    _account.id,
    wish.key,
    (wish) => wish.copyWith(mayCost: isAllowed, unasked: isAllowed ? const {} : null),
  );

  /// Has the server make what is missing of [wish] while it is loaded, for whoever does not wait for the night. They have
  /// pressed for all of it, or for those with these [ids].
  Future<void> bringNow(DownloadWish wish, {Set<String>? ids}) {
    bool isMeant(BaseItemDto title) => ids?.contains(title.id) ?? true;
    return _downloads.change(
      _account.id,
      wish.key,
      (wish) => wish
          .map((title) => isMeant(title) ? _withoutNight(title) : title)
          .copyWith(isPaused: false, unasked: wish.unasked.where((id) => !(ids?.contains(id) ?? true)).toSet()),
    );
  }

  /// Those of [wish] that the server was to make beforehand, and of which nothing comes by itself.
  List<BaseItemDto> listStuck(DownloadWish wish) => [
    ...wish.titles.where((title) => _findLater(title)?.state.isStuck ?? false),
  ];

  BaseItemDto _withoutNight(BaseItemDto title, {bool isOver = false}) {
    if (_nightOf(title) == null) {
      return title;
    }

    final file = title.mediaSources.first;
    return withFile(title, TitleCopy.of(file)!.withoutNight(isOver: isOver).describe(file));
  }

  /// Has the server try once more what of [wish] came to nothing there.
  Future<void> orderAgain(DownloadWish wish) async {
    await _nights.forgetState({...listStuck(wish).map(_nameOf)});
    await askNights();
  }

  /// Has another number of the next episodes ready from now on, see [DownloadWish.readyCount]. With none of them, those that
  /// are here stay, and so do those on their way that somebody has pressed for.
  Future<void> keepReady(DownloadWish wish, int readyCount) async {
    bool isWanted(BaseItemDto title) => readyCount > 0 || _isHere(title) || !wish.unasked.contains(title.id);
    // One that somebody has seen to its end has none until there is another episode.
    if (readyCount == 0 && !wish.titles.any(isWanted)) {
      return remove(wish);
    }

    await _downloads.change(
      _account.id,
      wish.key,
      (wish) => wish.copyWith(titles: _narrow(wish, isWanted), readyCount: readyCount),
    );
    if (readyCount > 0) {
      await refreshAgain();
    }
  }

  /// Whether those that were watched make room by themselves, see [DownloadWish.removesWatched].
  Future<void> setRemoval(DownloadWish wish, {required bool isOn}) =>
      _downloads.change(_account.id, wish.key, (wish) => wish.copyWith(removesWatched: isOn));

  /// The titles of [wish] that are still wanted. One that is here in another quality stays as it is.
  static List<BaseItemDto> _narrow(DownloadWish wish, bool Function(BaseItemDto title) isWanted) => [
    for (final title in wish.titles)
      ?isWanted(title) ? title : wish.replaced.where((old) => old.id == title.id).firstOrNull,
  ];

  Future<void> remove(DownloadWish wish) => _drop({wish.key});

  Future<void> removeAll() => _drop({for (final wish in wishes) wish.key});

  Future<void> _drop(Set<String> keys) async {
    await _writeNotesOf({
      for (final wish in wishes)
        if (keys.contains(wish.key))
          for (final title in wish.titles) title.id!,
    });
    await _downloads.drop(_account.id, keys);
    await _forgetOthers();
  }

  /// Whether the server still has to hear of something that this person did.
  bool get hasUntold => _notes.hasUntold || (_isTimeLimited() && away.hasUntold);

  /// Whether that is about the title with this [id].
  bool isUntold(String id) => !(_notes[id]?.isTold ?? true);

  /// What was noted of titles that are not here any more, as far as the server knows it.
  Future<void> _forgetOthers() => _notes.keep({..._known.titles.keys});

  /// Those that were watched to the end, which someone may want to have the room of. One that they have seen before and are
  /// in the middle of is still to be seen. Songs and books are none of them: they are kept to be heard again.
  List<BaseItemDto> get watched => [
    ...titles.where(
      (title) => title.isPlayed && title.resumePosition == Duration.zero && !title.isSong && !title.isBook,
    ),
  ];

  /// Those of them that were watched since they were taken along. Someone who takes along what they know wants to see it
  /// once more. Of the next episodes nobody has seen any when they came.
  List<BaseItemDto> get watchedSince {
    final since = <String, DateTime>{};
    for (final wish in wishes.where((wish) => wish.kind != DownloadKind.next)) {
      for (final title in wish.titles) {
        since.update(title.id!, (at) => at.isAfter(wish.addedAt) ? at : wish.addedAt, ifAbsent: () => wish.addedAt);
      }
    }
    return [
      ...watched.where((title) {
        final addedAt = since[title.id];
        return addedAt == null || (title.userData?.lastPlayedDate?.isAfter(addedAt) ?? false);
      }),
    ];
  }

  /// Those of them that make room by themselves. [isUsual] says whether they do unless somebody has said otherwise for their
  /// series.
  List<BaseItemDto> listOutworn({required bool isUsual}) {
    final own = {
      for (final wish in wishes)
        if (wish.isMovingOn) wish.item.id: ?wish.removesWatched,
    };
    return [...watchedSince.where((title) => own[title.seriesId] ?? isUsual)];
  }

  /// Takes these away, whoever chose them: by themselves, or with a season.
  Future<void> removeTitles(Set<String> ids) async {
    List<BaseItemDto> leave(DownloadWish wish) => [...wish.titles.where((title) => !ids.contains(title.id))];
    bool isOver(DownloadWish wish) => switch (wish.kind) {
      DownloadKind.title => ids.contains(wish.item.id),
      DownloadKind.whole => leave(wish).isEmpty,
      DownloadKind.next => !wish.isMovingOn && leave(wish).isEmpty,
    };
    // Those they have seen the app does not find again by itself. If it does, somebody has begun anew.
    final refused = ids.difference({for (final title in watched) title.id});
    await _writeNotesOf(ids);
    await _downloads.drop(_account.id, {
      for (final wish in wishes)
        if (isOver(wish)) wish.key,
    });
    for (final wish in wishes) {
      await _downloads.change(_account.id, wish.key, (wish) {
        final left = leave(wish);
        return left.length == wish.titles.length
            ? wish
            : wish.copyWith(titles: left, refused: {...wish.refused, ...refused});
      });
    }
    await _forgetOthers();
  }

  /// Takes down what has happened to a title that is here. See [WatchNotes.change].
  Future<void> note(
    String id,
    WatchNote Function(WatchNote note) change, {
    required bool isTold,
    bool isMoving = false,
  }) async {
    final before = _notes[id]?.isPlayed;
    final noted = _notes.change(id, change, isTold: isTold, isMoving: isMoving);
    if (isTold && _notes[id]?.isPlayed != before) {
      // The server counts otherwise from now on.
      _round++;
    }
    await noted;
    _downloads.recountUntold();
    final isNext = wishes.any((wish) => wish.kind == DownloadKind.next && wish.titles.any((title) => title.id == id));
    if (isTold && isNext && (_notes[id]?.isPlayed ?? false)) {
      unawaited(refresh());
    }
  }

  /// Tells the server what it has missed, asks what has changed there, and finds the next episodes. To be done whenever
  /// the app comes into view and when the server is back.
  Future<void> refresh() async {
    if (await tell()) {
      await compare();
    }
  }

  /// Tells the server what it has missed, also about titles that were taken away since. Returns false when it did not
  /// listen.
  Future<bool> tell() => _telling ??= _askFirst(_tell).whenComplete(() => _telling = null);

  /// Asks what has changed there, and finds the next episodes.
  Future<void> compare() => _comparing ??= _askFirst(() async {
    if (wishes.isNotEmpty) {
      await _renew();
      await _findNext();
    }
    await askNights(again: true);
  }).whenComplete(() => _comparing = null);

  /// The same as [_ask] for what comes before [askNights]. Nothing is asked there any more when the server is away already.
  Future<bool> _askFirst(Future<void> Function() work) async {
    final isHeard = await _ask(work);
    if (!isHeard) {
      _lastNight = (at: _now(), isHeard: false);
    }
    return isHeard;
  }

  /// Whether something may come of what the server is to make while nobody watches, so that it is worth asking.
  bool get hasNights => wishes.any((wish) => !(nightOf(wish)?.state.isStuck ?? true));

  /// Has the server hear what else it is to make by now, or that it need not any more because that is here or was taken away.
  void tellNights() {
    if (_nights.isDue({..._nightWishes.keys})) {
      askNights().ignore();
    }
  }

  /// Asks the server how it stands with what it makes while nobody watches, and tells it what that is to be. Nothing is asked
  /// for somebody who wants none of that. [again] is for what it has refused before, too.
  Future<void> askNights({bool again = false}) {
    _isNightDue = true;
    _isAskedAgain |= again;
    return _askingNights ??= _ask(() async {
      while (_isNightDue) {
        _isNightDue = false;
        await _askNights();
      }
    }).then((isHeard) => _lastNight = (at: _now(), isHeard: isHeard)).whenComplete(() => _askingNights = null);
  }

  /// When it is worth asking next while nobody looks at the app: whether something is made, or episodes were watched elsewhere
  /// and others are to come. Null while there is nothing to wait for.
  DateTime? findNextNight() => _newClient()?.token == null ? null : _findFirst([?_findNextMade(), ?_findNextWatched()]);

  DateTime? _findNextMade() {
    final orders = [
      for (final wish in wishes)
        if (!wish.isPaused)
          for (final title in wish.titles)
            if (_findLater(title) case final NightOrder order when !order.state.isStuck) order,
    ];
    if (orders.isEmpty) {
      return null;
    }

    final (:at, :isHeard) = _lastAsk;
    final ready = _findFirst(orders.map((order) => order.readyAt).nonNulls);
    if (!isHeard || ready == null) {
      return at.add(nightAskLongPause);
    }

    final (guess, soonest) = (ready.add(nightAskDelay), at.add(nightAskPause));
    return guess.isAfter(soonest) ? guess : soonest;
  }

  DateTime? _findNextWatched() {
    if (!wishes.any((wish) => wish.isMovingOn && !wish.isPaused) || _isHeld) {
      return null;
    }

    final next = _lastAsk.at.add(nightAskLongPause).toLocal();
    return next.hour >= episodesAskFrom || next.hour < episodesAskUntil
        ? next
        : DateTime(next.year, next.month, next.day, episodesAskFrom);
  }

  ({DateTime at, bool isHeard}) get _lastAsk => _lastNight ?? (at: _now(), isHeard: true);

  static DateTime? _findFirst(Iterable<DateTime> times) =>
      times.fold(null, (first, time) => first == null || time.isBefore(first) ? time : first);

  /// By the names of their files.
  Map<String, NightWish> get _nightWishes => {
    for (final wish in wishes)
      for (final title in wish.titles)
        if (_nightOf(title) case (:final name, :final wish)) name: wish,
  };

  Future<void> _askNights() async {
    if (_nights.isEmpty && _nightWishes.isEmpty) {
      return;
    }

    final again = _isAskedAgain;
    _isAskedAgain = false;
    final before = _readNights();
    try {
      await _nights.hear();
      final changed = [
        for (final title in wishes.expand((wish) => wish.titles))
          if (_findLater(title)?.state == NightState.changed) title,
      ];
      // Its tracks may have other numbers by now.
      await _renewFiles(changed);
      await _nights.order(_nightWishes, again: again);
    } on NightsOver {
      await _endNights();
    } finally {
      await _noteNights(before, again: again);
    }
  }

  Map<String, NightOrder> _readNights() => {for (final name in _nightWishes.keys) name: ?_nights[name]};

  /// Whoever fetches files hears of what is made by now.
  Future<void> _noteNights(Map<String, NightOrder> before, {required bool again}) async {
    final now = _readNights();
    final made = {
      for (final title in wishes.expand((wish) => wish.titles))
        if (now[_nameOf(title)] case final NightOrder order when order.state == NightState.made)
          _nameOf(title): order.facts.withBitrate(findRate(order.size ?? 0, (title.runTimeTicks ?? 0).ticks)),
    };
    await _downloads.noteUnseen({...made.keys.where((name) => before[name]?.state != NightState.made)});
    if (now.keys.any((name) => now[name]!.file != before[name]?.file) || now.length != before.length) {
      await _downloads.settleNights(made);
    } else if (now.keys.any((name) => !identical(now[name], before[name]))) {
      _downloads.progress.value++;
    }
    if (again) {
      await _downloads.retry(names: {...made.keys.where(_isWorthAnotherTry)});
    }
  }

  /// Whether the server may hand out by now what it has refused. A file that is not the one it tells of would be that again
  /// at once, on and on.
  bool _isWorthAnotherTry(String name) => switch (_downloads.reportOf(name).problem) {
    null || FetchProblem.changed => false,
    final problem => !problem.mayPass,
  };

  /// What was to be made while nobody watches is made while it is loaded, as on a server without our plugin.
  Future<void> _endNights() async {
    await _nights.clear();
    await _change((title) => _withoutNight(title, isOver: true));
    _nightsEnd.add(null);
  }

  /// Nobody is there any more for what the server was to make.
  Future<void> takeBackNights() async {
    await _askingNights;
    if (!_nights.isEmpty) {
      await _ask(_nights.takeBack);
    }
  }

  /// The same as [refresh] for what has changed there just now. A comparison that runs already may have asked before that.
  Future<void> refreshAgain() => _refreshingNext ??= Future<void>.value(_comparing).then((_) {
    _refreshingNext = null;
    return refresh();
  });

  /// Returns whether the server was there for [work].
  Future<bool> _ask(Future<void> Function() work) async {
    if (_newClient()?.token == null) {
      return false;
    }

    try {
      await work();
      return true;
    } on ServerUnreachable catch (error) {
      _logger.debug('What is here was not compared: $error');
    } on Exception catch (error, stack) {
      _logger.error('Could not compare what is here', error, stack);
    }
    return false;
  }

  /// A device that has woken the app may end it at any moment, so what was told by then is written down on the way.
  Future<void> _tell() async {
    final untold = _notes.untold;
    final told = <String, UserItemDataDto?>{};
    var writtenAt = _now();
    await for (final MapEntry(key: id, value: marks) in NoteTeller(
      client: _newClient()!,
      logger: _logger,
      now: _now,
    ).tell(untold)) {
      // One that is gone there but still here keeps its note. Nothing else knows it, and the title may come back.
      if (marks != null || !hasTitle(id)) {
        told[id] = marks;
      }
      final now = _now();
      if (now.difference(writtenAt).abs() >= toldInterval) {
        await _forgetTold(told, untold);
        told.clear();
        writtenAt = now;
      }
    }
    await _forgetTold(told, untold);
    await _tellTime();
  }

  /// How long they have watched goes the same way at the same moment.
  Future<void> _tellTime() async {
    if (!_isTimeLimited() || !away.canTell || !(away.isPlanned || away.hasUntold)) {
      return;
    }

    try {
      await away.tell(_newClient()!);
    } on RequestRejected catch (error) {
      // What they have watched is told all the same.
      _logger.debug('The server does not count by itself what was watched: $error');
    }
  }

  Future<void> _forgetTold(Map<String, UserItemDataDto?> told, Map<String, WatchNote> untold) async {
    if (told.isEmpty) {
      return;
    }

    _round++;
    await _setMarks({for (final MapEntry(key: id, value: marks) in told.entries) id: ?marks});
    await _notes.forget({for (final id in told.keys) id: untold[id]!});
    _downloads.recountUntold();
    _changes.add(LibraryChange.marked({...told.keys}));
  }

  /// Writes down what the server knows of each title, where that is news. Of a series or a season without [marks] of its own
  /// it is news how many are left, when some of its titles were watched.
  Future<void> _setMarks(Map<String, UserItemDataDto> marks) => _inTurn(() => _writeMarks(marks));

  Future<void> _inTurn(Future<void> Function() write) {
    final done = _marking.then((_) => write());
    _marking = done.onError((_, _) {});
    return done;
  }

  Future<void> _writeMarks(Map<String, UserItemDataDto> marks) async {
    final watched = {
      for (final id in _known.others.keys)
        if (!marks.containsKey(id)) id: _countWatched(id, (title) => marks[title]?.played),
    };
    await _notes.leave({
      for (final MapEntry(key: id, value: (:holders, isPlayed: _)) in _notes.left.entries)
        if (marks[id]?.played case final bool isPlayed) id: (holders: holders, isPlayed: isPlayed),
    });
    await _change(
      (item) => switch (marks[item.id]) {
        null => countLeft(item, watched: watched[item.id] ?? 0),
        final UserItemDataDto own when isSameJson(own.json, item.userData?.json) => item,
        final UserItemDataDto own => BaseItemDto({...item.json, 'UserData': own.json}),
      },
    );
  }

  /// The marks of [fresh] items hold for all that is known of these. The server has counted in them what it was told by then,
  /// so that is written down first, or it would count twice.
  Future<void> _takeOver(Iterable<BaseItemDto> fresh) =>
      _setMarks({..._readNotes((id) => !isUntold(id)), for (final item in fresh) item.id!: ?item.userData});

  /// The same for what [offers] have brought along. Returns false when there is more to ask: they are older than what is
  /// known here, or the server counts otherwise, because something was watched elsewhere.
  Future<bool> _takeOffers(List<DownloadOffer> offers) async {
    if (offers.any((offer) => offer.round != _round)) {
      return false;
    }

    final fresh = [for (final offer in offers) ...offer._items];
    final isCounted = fresh.every((item) => (find(item.id!) ?? item).unplayedCount == item.unplayedCount);
    await _takeOver(fresh);
    return isCounted;
  }

  /// Titles with these [ids] are about to go. What was watched of a series stays so without them. What the server has not
  /// heard of yet it does not count either, however often it is asked until then.
  Future<void> _writeNotesOf(Set<String> ids) => _inTurn(() async {
    await _writeMarks(_readNotes((id) => ids.contains(id) && !isUntold(id)));
    final (:titles, :parts, here: _, others: _) = _known;
    await _notes.leave({
      for (final id in ids)
        if (titles[id] case final BaseItemDto title)
          id: (
            holders: {
              for (final MapEntry(key: holder, value: own) in parts.entries)
                if (own.contains(id)) holder,
            },
            isPlayed: title.isPlayed,
          ),
    });
  });

  /// How it stands with those titles that [isMeant], where something was noted of them.
  Map<String, UserItemDataDto> _readNotes(bool Function(String id) isMeant) => {
    for (final MapEntry(key: id, value: title) in _known.titles.entries)
      if (_notes[id] != null && isMeant(id)) id: _withNote(title).userData!,
  };

  Future<void> _change(BaseItemDto Function(BaseItemDto title) change, {Set<String> outdated = const {}}) async {
    for (final wish in wishes) {
      await _downloads.change(_account.id, wish.key, (wish) => wish.map(change), outdated: outdated);
    }
  }

  /// Takes over the numbers that the tracks of [item] have on the server by now, for a file that is here. It counts anew
  /// when subtitles are put beside a video, and everything here is known by these numbers.
  Future<void> recount(BaseItemDto item) async {
    final counted = [
      for (final wish in wishes)
        ...[
          ...wish.replaced,
          ...wish.titles,
        ].where((title) => title.id == item.id && !identical(_recount(title, item), title)),
    ];
    if (counted.isEmpty) {
      return;
    }

    try {
      final client = _newClient()!;
      await _change(
        (title) => title.id == item.id ? _recount(title, item) : title,
        outdated: {
          for (final title in counted)
            for (final uri in listSubtitles(client, title)) nameOfCopy(uri, serverId: _account.serverId)!,
        },
      );
    } on Exception catch (error, stack) {
      _logger.error('Could not write down the new tracks', error, stack);
    }
  }

  BaseItemDto _recount(BaseItemDto title, BaseItemDto item) {
    final own = title.mediaSources.first;
    final file = item.mediaSources.where((file) => file.id == own.id && file.size == own.size).firstOrNull;
    if (file == null || !_isHere(title) || _listTracks(file) == _listTracks(own)) {
      return title;
    }

    final counted = TitleCopy.of(own)?.recount(file, before: own).describe(file) ?? file;
    return withFile(title, counted);
  }

  static String _listTracks(MediaSourceInfo file) => [
    for (final MediaStream(:index, :type, :codec, :language, :path) in file.mediaStreams)
      '$index $type $codec $language $path',
  ].join('\n');

  Future<void> _renew() async {
    final (:titles, :others, here: _, parts: _) = _known;
    final finder = _newFinder();
    final before = {for (final id in titles.keys) id: ?_notes[id]};
    final asked = {...titles.keys, ...others.keys, ..._notes.left.keys};
    final found = {for (final item in await finder.getMarks(asked)) item.id!: item};
    _round++;
    await _removeForbidden(titles, found);
    await _notes.leave({
      for (final id in asked)
        if (!found.containsKey(id)) id: null,
    });
    await _setMarks({for (final MapEntry(key: id, value: item) in found.entries) id: ?item.userData});
    await _notes.forget({
      for (final MapEntry(key: id, value: note) in before.entries)
        if (note.isTold && found.containsKey(id)) id: note,
    });
    // One title may be to come twice, with the sound of another track each.
    Iterable<BaseItemDto> listMissing() =>
        wishes.expand((wish) => wish.titles).where((title) => found.containsKey(title.id) && !_isHere(title));
    await _renewFiles([...listMissing()]);
    // The server still knows them, so their files may be there again.
    await _downloads.retry(
      names: {...listMissing().where((title) => reportOf(title).problem == FetchProblem.gone).map(_nameOf)},
    );
  }

  Future<void> _removeForbidden(Map<String, BaseItemDto> titles, Map<String, BaseItemDto> found) async {
    final policy = (await _newClient()!.user.getCurrentUser()).policy;
    final limitKey = '${_account.id}/library_limit';
    final limit = policy?.libraryLimit;
    final isNew = limit != _store.read(limitKey);
    final hidden = isNew && limit != null
        ? await _findHidden([...titles.values.where((title) => found.containsKey(title.id))])
        : const <String>{};
    // With a limit by age or by tags, nobody says whether what is missing was deleted or is kept from this person.
    final isMissingKept = policy?.hidesTitles ?? false;
    final forbidden = {
      for (final MapEntry(key: id, value: title) in titles.entries)
        if (hidden.contains(id) ||
            switch (found[id]) {
              null => isMissingKept,
              // What was only to be made beforehand stays in the list, and says that it may not come.
              final mark => mark.canDownload == false && _nightOf(title) == null,
            })
          id,
    };
    if (forbidden.isNotEmpty) {
      _logger.debug('The server no longer allows ${forbidden.length} titles');
      await removeTitles(forbidden);
    }
    if (isNew && _isKnown()) {
      await _store.write(limitKey, limit);
    }
  }

  /// Which of [titles] are in libraries that this person does not see. An album or a season is in one library as a whole.
  Future<Set<String>> _findHidden(List<BaseItemDto> titles) async {
    final together = <String, Set<String>>{};
    for (final title in titles) {
      (together[title.albumId ?? title.seasonId ?? title.id!] ??= {}).add(title.id!);
    }
    final hidden = <String>{};
    for (final ids in together.values) {
      if (await ItemSource(_newClient()!).isHidden(ids.first)) {
        hidden.addAll(ids);
      }
    }
    return hidden;
  }

  /// The server may have other files by now for [titles] that are still to come.
  Future<void> _renewFiles(List<BaseItemDto> titles) async {
    if (titles.isEmpty) {
      return;
    }

    final found = {
      for (final item in await _newFinder().getFacts({for (final title in titles) title.id!})) item.id!: item,
    };
    for (final wish in wishes) {
      final renewed = <String, BaseItemDto>{};
      for (final own in wish.titles.where((title) => found.containsKey(title.id) && !_isHere(title))) {
        renewed[_nameOf(own)] = await _chooseAgain(found[own.id]!, own, quality: wish.quality) ?? own;
      }
      await _downloads.change(
        _account.id,
        wish.key,
        (wish) => wish.map((title) {
          // What a title belongs to has no file.
          final item = found.containsKey(title.id) ? renewed[_nameOf(title)] : null;
          return item == null || _isHere(title) || isSameJson(item.json, title.json) ? title : item;
        }),
      );
    }
  }

  /// [own] with what the server has of [item] by now, or null when that is nothing for this device. A copy of the same file
  /// stays the same one, so that it goes on where it was. No other version takes the place of one that is still there:
  /// someone may have chosen it.
  Future<BaseItemDto?> _chooseAgain(BaseItemDto item, BaseItemDto own, {required Quality quality}) async {
    final before = own.mediaSources.first;
    final file = item.mediaSources.where((file) => file.id == before.id).firstOrNull;
    if (file == null) {
      return (await _choose(
        await _offer([item], quality: quality),
        time: TitleCopy.of(before)?.night == null ? DownloadTime.now : DownloadTime.overnight,
      )).firstOrNull;
    }

    final copy = TitleCopy.of(before);
    final audioIndex = findRenumbered(copy?.audioIndex, before: before, after: file);
    if (copy != null &&
        file.size == before.size &&
        audioIndex == copy.audioIndex &&
        reportOf(own).problem != FetchProblem.gone) {
      return _keep(item, copy.describe(file));
    }

    final only = BaseItemDto({
      ...item.json,
      'MediaSources': [file.json],
    });
    // What comes as it is was wanted like that, whatever the others of the same wish are.
    final isAsItIs = copy == null && file.size == before.size;
    final offered = await _offer([only], quality: isAsItIs ? Quality.best : quality, audioIndex: audioIndex);
    final TitleFile(:canCome, copy: other) = offered.single.files.single;
    final timed = copy?.night == null ? other?.withoutNight() : other;
    return canCome ? _keep(item, timed?.describe(file) ?? file) : null;
  }

  /// Nobody waits for those that were found like that, so a server that makes films while nobody watches does so. None come
  /// where they would not play, see [isHeld].
  Future<void> _findNext() async {
    for (final wish in wishes.where((wish) => wish.isMovingOn && !_isHeld)) {
      final finder = _newFinder();
      final next = await finder.getTitles(
        wish.holder!,
        DownloadKind.next,
        readyCount: wish.readyCount,
        refused: wish.refused,
      );
      final ids = {for (final title in next) title.id};
      final known = {for (final title in wish.titles) title.id};
      final others = _listOthers(wish.key, quality: wish.quality);
      final unknown = [...next.where((title) => !known.contains(title.id))];
      final added = [
        ...unknown.map((title) => others[title.id]).nonNulls,
        ...await _choose(
          await _offer([...unknown.where((title) => !others.containsKey(title.id))], quality: wish.quality),
          time: DownloadTime.overnight,
        ),
      ];
      // Those seen elsewhere before they were here need not come any more.
      bool isWanted(BaseItemDto title) => ids.contains(title.id) || _isHere(title);
      if (added.isEmpty && wish.titles.every(isWanted)) {
        continue;
      }

      final parents = await finder.getParents([...wish.titles.where(isWanted), ...added], holder: wish.holder);
      await _takeOver(parents);
      await _downloads.change(_account.id, wish.key, (current) {
        // Somebody has taken them anew meanwhile, maybe in another quality, or wants more of them or none. What comes next was
        // looked up for that.
        if (current.addedAt != wish.addedAt || current.readyCount != wish.readyCount) {
          return current;
        }

        final titles = [..._narrow(current, isWanted), ...added];
        final unasked = {...current.unasked, for (final title in added) title.id!};
        return current.copyWith(
          titles: titles..sort(byNumber),
          parents: parents,
          unasked: unasked.intersection({for (final title in titles) title.id!}),
        );
      });
    }
  }

  JellyfinClient get _clientNow =>
      _newClient() ?? (throw const ServerUnreachable('Nobody is signed in', wasHeard: false));

  TitleFinder _newFinder() {
    final client = _clientNow;
    return TitleFinder(
      client: client,
      library: Library(client: client, logger: _logger),
    );
  }

  @override
  ({MediaSourceInfo source, Uri uri})? findFile(String itemId, {String? version, int? audioIndex}) {
    bool isHeard(MediaSourceInfo file) => switch (TitleCopy.of(file)) {
      final TitleCopy copy when audioIndex != null => copy.audioIndex == audioIndex,
      _ => true,
    };
    // The one that somebody wanted last goes first, as in what is known of the title.
    final titles = [
      ...?_known.here[itemId]?.reversed.where(
        (title) => !isHeld(title) && (version == null || title.mediaSources.first.id == version),
      ),
    ];
    final title = titles.where((title) => isHeard(title.mediaSources.first)).firstOrNull ?? titles.firstOrNull;
    final uri = title == null ? null : _downloads.locate(_nameOf(title));
    return uri == null ? null : (source: title!.mediaSources.first, uri: uri);
  }

  /// The name of what is at [uri] on the server, when there is a copy of that here.
  String? findCopy(Uri uri) {
    final book = findBook(uri);
    final name = switch (book == null ? null : _known.titles[book]) {
      final BaseItemDto title => _nameOf(title),
      null => nameOfCopy(uri, serverId: _account.serverId),
    };
    return name != null && _downloads.isHere(name) ? name : null;
  }

  @override
  Future<List<BaseItemDto>> getTitles() async => [
    for (final wish in wishes)
      if (listHere(wish).any(_isHeard)) wish.item,
  ];

  @override
  Future<List<BaseItemDto>> getSongs(String id) async => [
    for (final wish in wishes.where((wish) => wish.item.id == id).take(1)) ...listHere(wish).where(_isHeard),
  ];

  static bool _isHeard(BaseItemDto title) => title.type == BaseItemKind.audio || title.type == BaseItemKind.audioBook;
}
