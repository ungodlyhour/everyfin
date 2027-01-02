import 'dart:async';
import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../beforehand.dart';
import '../constants.dart';
import '../library/item_abilities.dart';
import '../library/item_facts.dart';
import '../library/library.dart';
import '../library/library_change.dart';
import '../music/loudness.dart';
import '../music/music_facts.dart';
import '../observable.dart';
import '../open_question.dart';
import '../ports.dart';
import '../preferences.dart';
import 'chapters.dart';
import 'comeback.dart';
import 'elsewhere.dart';
import 'connection.dart';
import 'custom_quality.dart';
import 'language_wishes.dart';
import 'last_played.dart';
import 'offers.dart';
import 'planner.dart';
import 'play_queue.dart';
import 'playback.dart';
import 'playback_director.dart';
import 'player.dart';
import 'quality.dart';
import 'sleep_timer.dart';
import 'still_watching.dart';
import 'track_memory.dart';
import 'video_extras.dart';
import 'viewing_settings.dart';

enum QueuePhase {
  idle,

  /// Fetching what the server knows about the next item.
  loading,

  /// Handed over to [Playback], which has phases of its own.
  open,

  /// One video is over and the next is announced.
  upNext,

  /// The item itself could not be fetched.
  failed,
}

/// The server says that this person may not play anything.
class PlaybackNotAllowed implements Exception {
  const PlaybackNotAllowed();
}

/// The time for which somebody may watch is over for today.
class TimeIsOver implements Exception {
  const TimeIsOver();
}

/// All that the server's answer about a title depends on. The tracks to start with follow the settings of the person.
typedef _TitleQuestion = ({String id, int revision, UserDto? person});

class QueuePlayerState {
  const QueuePlayerState({
    this.phase = QueuePhase.idle,
    this.item,
    this.failure,
    this.secondsLeft,
    this.isAskingToGoOn = false,
  });

  final QueuePhase phase;
  final BaseItemDto? item;
  final Exception? failure;

  /// Until the next one starts by itself. Null when it waits to be asked.
  final int? secondsLeft;

  /// Nobody may be watching any more, so the next one waits for an answer.
  final bool isAskingToGoOn;
}

/// Why nobody sees the picture of what plays.
enum PictureHiding {
  /// Nobody may, such as in a car that drives.
  forbidden,

  /// Nobody looks at the app. Whoever does again finds the same page.
  unseen,
}

/// What the server says became of a title on other devices, and what it has noted of that now.
typedef _Found = ({Elsewhere news, UserItemDataDto? note});

const _Found _nothingFound = (news: Elsewhere.unchanged, note: null);

/// Plays a queue on the device's one player: opens each item, moves on at its end,
/// and is what every remote controls, whether in the hand or on a phone.
///
/// Whoever hosts it calls [tick] about twice a second while it is not idle.
class QueuePlayer {
  QueuePlayer({
    required this.playback,
    required this.queue,
    required Library library,
    required VideoExtras extras,
    required Profile profile,
    required Connection connection,
    required DevicePreferences device,
    required PersonPreferences person,
    required Logger logger,
    DateTime Function()? now,
  }) : _library = library,
       _extras = extras,
       _profile = profile,
       _connection = connection,
       _device = device,
       _person = person,
       _logger = logger,
       _now = now ?? DateTime.now {
    playback.elsewhere = _elsewhere;
    playback.state.listen(_onPlayback);
    playback.releases.listen((_) => director == null && playback.isInterrupted ? unawaited(_carryOn()) : null);
    queue.state.listen(_onQueue);
    isUnnoted.listen((_) => playback.report());
    person.loudness.listen((_) => unawaited(_applyLoudness()));
    playback.volume.value = PlaybackVolume(level: _ownLevel);
    playback.state.listen((_) => _noteOutage());
    state.listen((_) => _noteOutage());
    _stopListening = [
      device.musicQuality.listen((_) => unawaited(_onMusicQuality())),
      device.musicQualityCostly.listen((_) => unawaited(_onMusicQuality())),
      connection.listen(() => unawaited(_onLine())),
      playback.lineSpeed.listen((speed) => speed == null ? null : connection.learnSpeed(speed)),
    ];
  }

  final Playback playback;
  final PlayQueue queue;
  final Library _library;
  final VideoExtras _extras;
  final Profile _profile;
  final Connection _connection;
  final DevicePreferences _device;
  final PersonPreferences _person;
  final Logger _logger;
  final DateTime Function() _now;

  /// The settings and the network of the device outlive the person, and would keep everything of theirs in memory.
  late final List<void Function()> _stopListening;

  final state = Observable(const QueuePlayerState());
  QueueState _reported = const QueueState();
  int? _heardQueue;

  /// Whether nothing of what plays is noted, neither on the server nor in this app.
  Observable<bool> get isUnnoted => playback.isUnnoted;

  /// Why there is no picture for now, see [hidePicture]. Null where there is nothing against one.
  final pictureHiding = Observable<PictureHiding?>(null);

  bool get isPictureHidden => pictureHiding.value != null;

  /// What someone could say yes to right now, such as passing over the intro. That is [acceptOffer].
  final offer = Observable<Offer?>(null);

  /// What was on when playing last stopped.
  final lastPlayed = Observable<LastPlayed?>(null);

  /// What someone chose with [setLevel]. A level that a phone sets ends with what plays, because whoever has only the
  /// TV's own remote could not undo it.
  late int _ownLevel = _device.volume.value.clamp(0, PlaybackVolume.highest);
  Timer? _volumeRest;

  /// Of the version that plays.
  final chapters = Observable<List<Chapter>>(const []);

  /// The one that plays. Null where there are none.
  Chapter? get chapter {
    final all = chapters.value;
    return all.isEmpty ? null : all[max(0, all.indexAt(playback.position.value))];
  }

  /// The intro, the credits and so on, as far as this person wants to hear of them.
  final parts = Observable<List<Segment>>(const []);
  late final _offers = OfferWatch(_person);
  late final sleep = SleepTimer(now: _now);
  late final _stillWatching = StillWatching(limit: () => _person.stillWatching.value, now: _now);

  /// See [prepare].
  late final _titles = Beforehand<_TitleQuestion, BaseItemDto>(now: _now);
  late final _leadingUp = Beforehand<String, List<BaseItemDto>>(now: _now);

  /// Every request to play takes a new number. Work that finds its number is old gives up.
  int _attempt = 0;

  /// Goes up whenever somebody says whether it plays. What was to decide that later on then does so no more.
  int _wishes = 0;

  /// Whether what is on here was watched on another device. What waits goes by the answer.
  late final _elsewhere = OpenQuestion(_lookElsewhere, limit: elsewhereLimit);
  DateTime? _lookedElsewhereAt;

  /// Which of the [_wishes] has waited for that in vain. Nobody waits twice for one press.
  int? _waited;

  /// How the last one was asked for.
  ({Duration? from, TrackChoice tracks}) _wanted = (from: null, tracks: const TrackChoice());

  /// What the server had of the title that is on, or announced, when it was last asked [at], and the place it had been told
  /// by then. What it has later is compared with that. Until it was asked, this is what the queue knew. The [count] says how
  /// often it was begun without the starts that it was told from here.
  ({String entryId, Duration? told, TitleNote note, int? count, bool isAsked, DateTime at})? _known;

  /// The place that the server had of that title when it was opened, or when this last went to one from elsewhere.
  Duration? _openedFrom;

  /// When the clock last ran for what is on. It stands still while a computer sleeps, which not every one tells.
  DateTime? _tickedAt;

  /// Goes up with every place that someone chooses by hand.
  int _places = 0;

  /// Goes up with everything someone asks to play, and when they stop. Whoever has to look something up first takes a
  /// number with [ask], and plays only while nobody has asked for anything since.
  final asked = Observable(0);

  /// Includes additions and claims that might start playback without cancelling an earlier request.
  int get requests => asked.value + _otherRequests;
  int _otherRequests = 0;

  bool _isClosed = false;

  /// Opens the entry once more, just as it was asked for.
  late Future<void> Function({required bool isPaused}) _openAgain;

  /// How the video was played when what goes with it was asked for. Null before that, which waits until it plays.
  ({bool isHeard})? _extrasFor;

  /// Whether the device went out another way while nobody saw the picture.
  bool _isLineUnseen = false;

  /// The server went away while this was meant to play.
  ({QueueEntry entry, DateTime since})? _outage;
  DateTime? _askedAt;
  bool _isAsking = false;

  /// Entries that only lead up to the film. One that cannot be played is no reason to stop.
  Set<String> _introIds = const {};

  /// What someone chose by hand since they asked for something to play, and in which series that was last. It goes for
  /// all that follows, also where nothing is kept for another day.
  ({SeriesTracks tracks, String? seriesId}) _chosen = _nothingChosen;
  static const _nothingChosen = (tracks: SeriesTracks(), seriesId: null);

  /// Picked for the film, which has to wait for its intros.
  TrackChoice _tracksAfterIntros = const TrackChoice();
  Duration _countdown = Duration.zero;
  DateTime? _countedAt;

  /// What just ended while the next one is announced.
  QueueEntry? _ended;

  /// The first episode in the queue, as long as the ones before it have not been looked for.
  String? _earliestId;

  /// The film that an entry belongs to, itself included, once the queue has all parts of it.
  final _films = <String, QueueEntry>{};

  /// Someone took up the offer of the next episode, so it needs no announcement.
  bool _isNextChosen = false;

  /// Set while the app is out of sight, where the device takes the player away. Completes with whether it is back
  /// soon enough for music to go on.
  Completer<bool>? _hidden;
  DateTime? _hiddenAt;

  /// When someone last saw the app, whatever has gone on or begun since. Null while someone does.
  DateTime? _seenUntil;

  /// Whether going out of sight cut the music off.
  bool _isMusicCut = false;
  int _brokenSongs = 0;

  /// The song that the player goes on with by itself, and what its volume was worked out from.
  ({QueueEntry entry, double volume, Loudness loudness})? _expected;

  bool get isIdle => state.value.phase == QueuePhase.idle;

  /// Whether what plays only leads up to the film that somebody chose.
  bool get isLeadingUp => _isIntro(queue.state.value.current);

  bool get hasVideo => !isIdle && !(state.value.item?.isHeard ?? false);

  /// Whether somebody is at a video, with its picture or with the screen off for a while.
  bool get isWatching =>
      hasVideo ||
      pictureHiding.value != PictureHiding.forbidden && !isIdle && !(queue.state.value.current?.item.isHeard ?? true);

  /// Nothing is open any more to pause or to move around in.
  bool get _isOver => state.value.phase == QueuePhase.upNext || hasFailed;

  /// While the next one loads, the player still says how the one before ended.
  bool get hasFailed => switch (state.value.phase) {
    QueuePhase.failed => true,
    QueuePhase.open => playback.state.value.phase == PlaybackPhase.failed,
    _ => false,
  };

  /// What waits because the time for today is over, and whether it goes on from where it was stopped. The next episode waits
  /// as well. Null while nothing does.
  ({BaseItemDto item, bool isLeftHalfway})? get waitsForTime {
    final QueuePlayerState(:phase, :item, :failure) = state.value;
    final isRefused = phase == QueuePhase.open && playback.state.value.problem == PlaybackProblem.notAllowed;
    return switch ((item, queue.state.value.after?.item)) {
      (final BaseItemDto item, _) when failure is TimeIsOver => (
        item: item,
        isLeftHalfway: lastPlayed.value?.item.id == item.id && !item.isTvChannel,
      ),
      (final BaseItemDto item, _) when isRefused && isTimeOver() => (item: item, isLeftHalfway: false),
      (_, final BaseItemDto next) when phase == QueuePhase.upNext && isTimeOver() => (item: next, isLeftHalfway: false),
      _ => null,
    };
  }

  /// Where the programme begins that the picture of a channel is from, as far as anyone knows.
  Duration? Function()? findProgrammeStart;

  /// Whether nothing else may begin today, because the time of whoever watches is over.
  bool Function() isTimeOver = () => false;

  /// Asks once more whether it is, before that keeps somebody from a film that is on this device.
  Future<void> Function() renewTime = () async {};

  /// Whether there is a [director], for whoever has to know when that changes.
  final isDirected = Observable(false);

  /// Whether the server is out of reach, and what stopped for that goes on by itself once it is back.
  final awaitsServer = Observable(false);

  /// Who decides about playing while it is not the viewer alone. Null when it is.
  PlaybackDirector? get director => queue.director;

  set director(PlaybackDirector? director) {
    queue.director = director;
    isDirected.value = director != null;
    if (director != null) {
      _lookBack();
      unawaited(playback.setSpeed(1));
      return;
    }

    // What ended or broke in the meantime was theirs to deal with.
    _onPlayback(playback.state.value);
  }

  /// Count this for the installer and respect a later stop, without calling off a film someone just asked for.
  int askWithoutReplacing() {
    _otherRequests++;
    return asked.value;
  }

  int ask() {
    sleep.forgetPast();
    _endVisit();
    return ++asked.value;
  }

  /// Plays an item, followed by whatever belongs after it, such as later episodes.
  /// Returns whether the choice was accepted, even if the file later fails to open.
  Future<bool> play(
    BaseItemDto item, {
    Duration from = Duration.zero,
    TrackChoice tracks = const TrackChoice(),
    int? request,
  }) async {
    request ??= ask();
    if (request != asked.value) return false;
    if (director != null) {
      final following = await _getFollowing(item);
      return playAll([item, ...following], from: from, tracks: tracks, request: request);
    }

    _stillWatching.touch();
    _chosen = _nothingChosen;
    _rememberTracks(item, _findVersion(item, tracks.sourceId), tracks);
    _begin([item]);
    final entry = queue.state.value.current;
    _earliestId = entry?.id;
    final started = _open(from: from, tracks: tracks, isFirst: true);
    unawaited(_addEpisodeBefore(entry!));
    final following = await _getFollowing(item);
    if (following.isNotEmpty && queue.state.value.entries.contains(entry)) {
      queue.add(following);
    }
    await started;
    return true;
  }

  /// Only what somebody has seen before goes on without its picture. Anything else waits for somebody who looks.
  void _begin(List<BaseItemDto> items, {int start = 0, bool isShuffled = false}) {
    if (pictureHiding.value == PictureHiding.unseen) {
      pictureHiding.value = null;
    }
    queue.replace(items, start: start, isShuffled: isShuffled);
  }

  /// For someone who is about to [play] this: asks the server now what it would have to be asked then. That costs it
  /// little and changes nothing there. What no longer fits by then is asked again.
  Future<void> prepare(BaseItemDto item, {Duration from = Duration.zero, TrackChoice tracks = const TrackChoice()}) {
    if (from == Duration.zero && _hasIntros(item)) {
      _leadingUp.ask(item.id!, () => _extras.getIntros(item.id!)).ignore();
    }
    return _prepare(item, tracks: tracks);
  }

  Future<void> _prepare(BaseItemDto item, {TrackChoice tracks = const TrackChoice(), PlaybackState? previous}) async {
    if (item.isHeard || item.type == BaseItemKind.tvChannel) {
      return;
    }

    try {
      // The server first has to hear how far the last video was watched.
      await playback.reported;
      final found = await _titles.ask(_describe(item.id!), () => _library.getItem(item.id!));
      if (await _getKnownLimit(isMusic: false) case final BitrateLimit limit) {
        _askHowToPlay(found, limit: limit, tracks: tracks, previous: previous);
      }
    } on Exception catch (error) {
      _logger.debug('Nothing prepared: $error');
    }
  }

  _TitleQuestion _describe(String id) => (id: id, revision: _library.revision.value, person: _profile.user.value);

  void _askHowToPlay(
    BaseItemDto item, {
    required BitrateLimit limit,
    required TrackChoice tracks,
    PlaybackState? previous,
  }) => playback.askBeforehand(
    item,
    tracks: _findTracks(item, picked: tracks, previous: previous),
    maxBitrate: limit.chosen,
    measuredBitrate: limit.measured,
    custom: limit.custom,
  );

  /// Where to go on in a video that was left at [place]. The others in a group are already where they want to be.
  Duration getResumePoint(BaseItemDto item, Duration place) {
    final stepBack = Duration(seconds: _person.resumeStepBack.value);
    if (place == Duration.zero || director != null || item.isHeard) {
      return place;
    }

    // From the very beginning a film would start with its trailers.
    const earliest = Duration(seconds: 1);
    return place - stepBack < earliest ? earliest : place - stepBack;
  }

  /// What comes with [item] is only listened to where that is.
  static List<BaseItemDto> _likewise(BaseItemDto item, List<BaseItemDto> others) =>
      item.isSoundAlone ? [for (final other in others) other.asSound] : others;

  Future<List<BaseItemDto>> _getFollowing(BaseItemDto item) async {
    try {
      return _likewise(item, await _library.getFollowing(item));
    } on Exception catch (error, stack) {
      _logger.error('Could not find out what comes next', error, stack);
      return const [];
    }
  }

  /// Pass the [request] from [ask] when a lookup has already begun this choice.
  /// Without [from], an audiobook goes on where it was left.
  Future<bool> playAll(
    List<BaseItemDto> items, {
    int start = 0,
    FilmParts? parts,
    Duration? from,
    TrackChoice tracks = const TrackChoice(),
    bool isShuffled = false,
    int? request,
  }) async {
    if (items.isEmpty || (request ?? ask()) != asked.value) return false;

    if (director case final PlaybackDirector director) {
      return director.play(items, start: start, from: from ?? Duration.zero, tracks: tracks, isShuffled: isShuffled);
    }

    _stillWatching.touch();
    _chosen = _nothingChosen;
    _begin(items, start: start, isShuffled: isShuffled);
    if (parts != null) {
      _goToPart(parts);
    }
    await _open(from: from, tracks: tracks, isFirst: true);
    return true;
  }

  /// Opens what the queue is at, and waits there to be started.
  Future<void> openPaused({required Duration from, TrackChoice tracks = const TrackChoice()}) =>
      _open(from: from, tracks: tracks, isPaused: true);

  /// What someone could go on with another day. Null for what cannot wait, is not theirs alone or is not to be noted
  /// anywhere, and for what only leads up to a film.
  Halfway? get halfway {
    final PlaybackState(:phase, :isLive) = playback.state.value;
    final QueueState(:entries, :current) = queue.state.value;
    final isOpen = state.value.phase == QueuePhase.open;
    final isOver = phase == PlaybackPhase.ended || phase == PlaybackPhase.failed;
    final isMoving = isOpen ? isLive : current?.item.isTvChannel ?? false;
    // What the server was only away for goes on once that is back.
    final canWait = _isCutOff || (isOpen && !isOver);
    if (current == null || !canWait || isMoving || director != null || isUnnoted.value || _isIntro(current)) {
      return null;
    }

    final films = [
      ...{for (final entry in entries) _films[entry.id] ?? entry},
    ];
    final film = _films[current.id] ?? current;
    return Halfway(
      itemIds: [for (final film in films) film.item.id!],
      index: films.indexOf(film),
      partId: current == film ? null : current.item.id,
      position: isOpen ? playback.position.value : _wanted.from ?? current.item.resumePosition,
      tracks: isOpen ? _tracksOn : _wanted.tracks,
      // The server has not heard of where that was cut off.
      trace: current.item.isSong || playback.isUntold(current.item.id!)
          ? null
          : _trace(current, _isCutOff ? _toldPlace : playback.position.value),
    );
  }

  /// What plays now, for going on with just that.
  TrackChoice get _tracksOn {
    final PlaybackState(:source, :audioIndex, :subtitleIndex, :secondSubtitleIndex) = playback.state.value;
    return TrackChoice(
      sourceId: source?.id,
      audioIndex: audioIndex,
      subtitleIndex: subtitleIndex ?? noSubtitles,
      secondSubtitleIndex: secondSubtitleIndex,
    );
  }

  /// Lines up again what was left, and waits for someone to go on. Nothing when it is gone from the server, or when it was
  /// watched to its end elsewhere.
  Future<void> bringBack(Halfway left) async {
    final request = ask();
    final Halfway(:itemIds, :index, :partId, :position, :tracks) = left;
    final id = itemIds[index];
    // All at once, and the first that fails is what whoever asks wants to know.
    final coming = (
      // By itself, because the server lists no second version of a film.
      _titles.ask(_describe(id), () => _library.getItem(id)),
      _library.getItems([...itemIds.where((other) => other != id)]),
      partId == null ? Future.value(const <BaseItemDto>[]) : _extras.getParts(id),
      _findLeft(left),
    );
    await Future.wait([coming.$1, coming.$2, coming.$3, coming.$4]);
    final (item, others, parts, found) = await coming.wait;
    final isGone = partId != null && !parts.any((part) => part.id == partId);
    final news = found?.news ?? Elsewhere.unchanged;
    if (request != asked.value || isGone || news == Elsewhere.over) {
      return;
    }

    final known = {id: item, for (final other in others) other.id!: other};
    // The same title may be in there more than once.
    final start = itemIds.take(index).where(known.containsKey).length;
    queue.replace([for (final id in itemIds) ?known[id]], start: start);
    if (partId != null) {
      _goToPart((files: parts, start: parts.indexWhere((part) => part.id == partId)));
    }
    final opened = _open(
      from: news == Elsewhere.moved ? readNote(found!.note).place : position,
      tracks: tracks,
      isPaused: true,
      news: news,
    );
    if (found == null) {
      final TitleTrace(:note, :count) = left.trace!;
      _know(queue.state.value.current!, note, count: count);
      _elsewhere.raise();
      // They have waited for that once.
      _waited = _wishes;
    }
    await opened;
  }

  /// What became of what was [left] when the device ended the app. Null where nobody says so.
  Future<_Found?> _findLeft(Halfway left) async {
    final Halfway(:partId, :position, :trace) = left;
    final itemId = partId ?? left.itemIds[left.index];
    // A song has no place on the server, and of what was watched without the server that does not know yet.
    if (trace == null) {
      return _nothingFound;
    }

    try {
      final found = await _judge(trace, itemId, versionId: left.tracks.sourceId).timeout(elsewhereLimit);
      final (:news, :note) = found;
      if (note == null) {
        return found;
      }

      _clearOver(itemId, news: news, note: note);
      final isOwnLater =
          news == Elsewhere.moved && _isOwnLater(position, told: trace.told, there: readNote(note).place);
      return (news: isOwnLater ? Elsewhere.unchanged : news, note: note);
    } on Exception catch (error) {
      // What is on this device comes back without the server, which is asked again while that waits.
      _logger.debug('Nobody said what was watched elsewhere: $error');
      return null;
    }
  }

  /// Whoever comes back to a film sees where they left it, rather than black. A [director] and a channel start by
  /// themselves where the others are. Where they have watched on elsewhere meanwhile, they see that place, or nothing of
  /// what is over.
  Future<void> showAgain() async {
    await (_isElsewhereFirst ? followElsewhere() : null);
    if (_hidden == null && hasVideo && director == null && !playback.state.value.isLive) {
      _lookBack();
      await playback.showAgain();
    }
  }

  /// Something was watched or marked, here or on another device. What waits here follows that, now or once it has the
  /// player back, and what plays once it waits.
  void hearOfElsewhere(LibraryChange change) {
    final versionId = state.value.phase == QueuePhase.open ? playback.state.value.source?.id : null;
    final item = _shared?.item;
    // While something opens the server is asked for it anyway, and what it says now is of the last time it was on here.
    if (item != null &&
        state.value.phase != QueuePhase.loading &&
        change.isAbout([
          item,
          BaseItemDto({'Id': versionId}),
        ])) {
      _elsewhere.raise();
      if (_isWaiting && _hidden == null) {
        unawaited(_elsewhere.ask());
      }
    }
  }

  /// What is on, or announced, if someone can go on with it elsewhere: it is theirs alone, and the server keeps their place.
  QueueEntry? get _shared {
    final isAnnounced = state.value.phase == QueuePhase.upNext;
    final QueueState(:current, :after) = queue.state.value;
    final entry = isAnnounced ? after : current;
    final PlaybackState(:isLive, :isGrowing) = playback.state.value;
    final isMoving = state.value.phase == QueuePhase.open && (isLive || isGrowing);
    final isKept = entry != null && !entry.item.isSong && !entry.item.isTvChannel && !_isIntro(entry) && !isMoving;
    return isKept && !isIdle && director == null && !isUnnoted.value ? entry : null;
  }

  /// Whether that waits for someone. What could not be opened is looked at when it is opened again.
  bool get _isWaiting => switch (state.value.phase) {
    QueuePhase.upNext => true,
    QueuePhase.open => playback.isPaused.value || playback.state.value.phase == PlaybackPhase.failed,
    _ => false,
  };

  /// For how long nobody has asked what became of it, or has seen it move.
  Duration get _unasked {
    final since = _known == null ? elsewhereLimit + leastElsewhere : _now().difference(_known!.at);
    final isPaused = state.value.phase == QueuePhase.open && playback.state.value.phase == PlaybackPhase.paused;
    final rested = isPaused ? playback.rested : since;
    return rested < since ? rested : since;
  }

  /// Whether somebody may have gone on with it elsewhere. Within a moment nobody has got anywhere.
  bool get _mayBeElsewhere => _elsewhere.isOpen && _shared != null && _unasked >= leastElsewhere;

  /// Whether somebody who wants to go on waits for that first. What is opened again waits for it there.
  bool get _isElsewhereFirst => _isWaiting && _mayBeElsewhere && _waited != _wishes;

  /// Asks the server what has become of what waits here, where that is not known, and goes by it: what is over elsewhere is
  /// over here too. Otherwise the server would take the old place for the newest, and what is over for begun.
  ///
  /// Nobody waits for that longer than [elsewhereLimit]. Where the answer comes later, and nobody has gone on by then, it
  /// still counts.
  Future<void> followElsewhere() async => _elsewhere.isOpen ? await _elsewhere.ask() : null;

  /// While that is not known, it is asked again and again, and once soon after someone has paused. The server says then
  /// what it makes of the place here, and its owner may have chosen how much of a title it takes for seen.
  void _lookElsewhereWhenDue() {
    final entry = _shared;
    if (entry == null) {
      // Nobody can be in this elsewhere, so the server goes on hearing of it.
      return _elsewhere.settle(_elsewhere.number);
    }
    if (!_isWaiting || _hidden != null || playback.isAside) {
      return;
    }

    final isNew = !_isKnown(entry) && (state.value.phase == QueuePhase.upNext || _unasked >= restBeforeLook);
    final last = _lookedElsewhereAt;
    final isDue = last == null || _now().difference(last) >= progressReportInterval || _known?.entryId != entry.id;
    if ((_elsewhere.isOpen || isNew) && isDue) {
      unawaited(_elsewhere.ask());
    }
  }

  /// Nothing of an announced one was told.
  Duration? get _toldPlace => state.value.phase == QueuePhase.open ? playback.toldPlace : null;

  bool _isKnown(QueueEntry entry) => switch (_known) {
    (:final entryId, :final told, :final isAsked, note: _, count: _, at: _) =>
      isAsked && entryId == entry.id && told == _toldPlace,
    null => false,
  };

  void _know(QueueEntry entry, TitleNote note, {required int? count, bool isAsked = true}) => _known = (
    entryId: entry.id,
    told: _toldPlace,
    note: note,
    count: count == null ? null : count - playback.startsTold,
    isAsked: isAsked,
    at: _now(),
  );

  /// What [item] says of itself. That is the note of a film, which does not tell whether another version was seen.
  static TitleNote _readNote(BaseItemDto item, {String? versionId}) =>
      (place: item.resumePosition, isPlayed: item.isPlayed || (versionId != null && versionId != item.id));

  /// What the server makes of the [place] where this waits, as far as anybody knows. Null for one that it was not told.
  TitleNote _expectNote(QueueEntry entry, Duration? place) {
    final known = _known?.entryId == entry.id ? _known : null;
    final PlaybackState(:source, :duration) = playback.state.value;
    final (place: last, :isPlayed) = known?.note ?? _readNote(entry.item, versionId: source?.id);
    // It calls a title seen once somebody here was close to the end, and that stays when they go back.
    final wasPlayed =
        isPlayed ||
        (_toldPlace != null &&
            expectNote(entry.item, playback.furthestTold, length: duration, isPlayed: false).isPlayed);
    final isExact = place == null || (known != null && known.isAsked && known.told == place);
    return isExact
        ? (place: last, isPlayed: wasPlayed)
        : expectNote(entry.item, place, length: duration, isPlayed: wasPlayed);
  }

  /// What to compare with later, for something that waits at [place].
  TitleTrace _trace(QueueEntry entry, Duration? place) {
    final isOpen = state.value.phase == QueuePhase.open;
    final known = _known?.entryId == entry.id ? _known : null;
    final had = _expectNote(entry, _toldPlace);
    return TitleTrace(
      note: _expectNote(entry, place),
      length: isOpen ? playback.state.value.duration : entry.item.runtime ?? Duration.zero,
      told: _toldPlace ?? had.place,
      isKept: had.place > Duration.zero,
      isForgotten: isOpen && playback.isForgotten,
      opened: isOpen ? _openedFrom : null,
      count: switch (known?.count) {
        final int count => count + playback.startsTold,
        null => null,
      },
      leftPlaying: isOpen ? _findLeftPlaying(since: known?.at) : null,
    );
  }

  /// Once the server was asked after its patience was at an end, it does nothing more by itself.
  LeftPlaying? _findLeftPlaying({required DateTime? since}) {
    final left = playback.leftPlaying;
    final isOver = left != null && since != null && since.difference(left.at) > silentSessionLimit;
    return isOver ? null : left;
  }

  Future<UserItemDataDto?> _getNote(String itemId, {String? versionId}) async =>
      pickNote(await _library.getNotes({?versionId, itemId}), itemId: itemId, versionId: versionId);

  /// Whether someone has got further here than they had [there], which the server was not told. Nobody knows then which of
  /// the two was later.
  static bool _isOwnLater(Duration position, {required Duration? told, required Duration there}) =>
      told != null && (position - told).abs() >= leastElsewhere && there < position;

  Future<_Found> _findElsewhere(QueueEntry entry, {String? versionId}) async {
    if (playback.isUntold(entry.item.id!)) {
      return _nothingFound;
    }

    return _judge(_trace(entry, _toldPlace), entry.item.id!, versionId: versionId);
  }

  Future<_Found> _judge(TitleTrace trace, String itemId, {String? versionId}) async {
    final counting = trace.leftPlaying == null ? Future.value(false) : _connection.isCounting();
    final note = await _getNote(itemId, versionId: versionId);
    return note == null ? _nothingFound : (news: trace.judge(note, at: _now(), isCounting: await counting), note: note);
  }

  Future<void> _lookElsewhere() async {
    do {
      final entry = _shared;
      final number = _elsewhere.number;
      if (entry == null) {
        return _elsewhere.settle(number);
      }
      if (!_isWaiting) {
        return;
      }

      _lookedElsewhereAt = _now();
      final (hidden, places, phase) = (_hidden, _places, state.value.phase);
      bool isOld() =>
          entry != _shared || phase != state.value.phase || hidden != _hidden || places != _places || !_isWaiting;
      // What an outage has cut off goes on by itself for whoever sits in front of it. Somebody who has turned to it
      // elsewhere does not.
      Future<void> leaveToSomebody() async => _isCutOff && !isOld() ? await playback.pause() : null;
      try {
        // The server has to hear first where it was left here.
        await playback.reported.timeout(lastReportLimit, onTimeout: () {});
        final told = _toldPlace;
        // Right after that, a mark is what it makes of this place.
        final isFirst = !_isKnown(entry) && _unasked < leastElsewhere;
        final versionId = phase == QueuePhase.open ? playback.state.value.source?.id : null;
        final found = await _findElsewhere(entry, versionId: versionId);
        if (hidden != _hidden) {
          return;
        }
        if (isOld() || told != _toldPlace) {
          continue;
        }

        // What the queue knows of an announced one may be old.
        final isNews = !isFirst || (phase == QueuePhase.open && found.news == Elsewhere.moved);
        final from = playback.position.value;
        if (isNews && await _follow(entry, found, isOld: isOld)) {
          return;
        }

        // What the server had taken from here without an answer leads nowhere else.
        final isTurnedTo =
            found.news == Elsewhere.forgotten || (playback.position.value - from).abs() >= leastElsewhere;
        await (isNews && isTurnedTo ? leaveToSomebody() : null);

        _know(
          entry,
          found.note == null ? _expectNote(entry, told) : readNote(found.note),
          count: found.note?.playCount,
        );
        if (hidden != null) {
          // Whatever happens while nobody is here comes after this.
          return;
        }

        // Nothing goes on by itself before this is known too.
        if (phase == QueuePhase.open &&
            await playback.giveWay().timeout(lastReportLimit, onTimeout: () => playback.isAside)) {
          await leaveToSomebody();
          // They are in it elsewhere, and may be anywhere by the time that this goes on.
          return _elsewhere.raise();
        }

        _elsewhere.settle(number);
        phase == QueuePhase.open ? playback.report() : null;
      } on Exception catch (error) {
        // It is asked again before this goes on.
        _logger.debug('Nobody said what was watched elsewhere: $error');
        return;
      }
    } while (_elsewhere.isOpen);
  }

  /// Goes by what was [found] of what waits here. Returns whether that is no longer there, or was old by then.
  Future<bool> _follow(QueueEntry entry, _Found found, {required bool Function() isOld}) async {
    final isAnnounced = state.value.phase == QueuePhase.upNext;
    final (:place, isPlayed: _) = readNote(found.note);
    switch (found.news) {
      case Elsewhere.over:
        final next = await _findUnseen(entry, since: found.note!.lastPlayedDate);
        if (!isOld()) {
          _clearOver(entry.item.id!, news: found.news, note: found.note!);
          await _leaveOver(next);
        }
        return true;
      case Elsewhere.moved when isAnnounced:
        await _leaveOver(entry.item.withNote(found.note!));
        return true;
      case Elsewhere.moved when !_isOwnLater(playback.position.value, told: _toldPlace, there: place):
        _offers.jump(from: playback.position.value, to: place);
        _openedFrom = place;
        await playback.followTo(place);
        return isOld();
      case Elsewhere.forgotten when !isAnnounced:
        await playback.forget();
        return isOld();
      case _:
        return false;
    }
  }

  /// A report from here may have come after someone had seen it to its end, and then the server has a place of it again.
  void _clearOver(String itemId, {required Elsewhere news, required UserItemDataDto note}) {
    if (news == Elsewhere.over && readNote(note).place > Duration.zero) {
      _library.setPlayed(note.itemId ?? itemId, isPlayed: true).ignore();
    }
  }

  /// What is left to see after [seen] in the queue, which was at [since]. Null where that is nothing.
  Future<BaseItemDto?> _findUnseen(QueueEntry seen, {required DateTime? since}) async {
    final QueueState(:entries, :repeat) = queue.state.value;
    final behind = [...entries.skip(entries.indexOf(seen) + 1).take(elsewhereAhead)];
    final again = repeat == RepeatMode.repeatAll ? entries.first.item : null;
    try {
      // The rest of the same film, which the server lists nowhere.
      final film = _films[seen.id];
      for (final part in behind.takeWhile((entry) => film != null && _films[entry.id] == film)) {
        final note = await _getNote(part.item.id!);
        if (note == null || !(note.played ?? false)) {
          return note == null ? part.item : part.item.withNote(note);
        }
      }

      final others = [...behind.where((entry) => film == null || _films[entry.id] != film)];
      final items = others.isEmpty
          ? const <BaseItemDto>[]
          : await _library.getItems([for (final entry in others) entry.item.id!]);
      final next = findUnseen(items, since: since);
      return next < 0 ? again : items[next];
    } on Exception catch (error) {
      _logger.debug('What comes next was not looked at: $error');
      return behind.firstOrNull?.item ?? again;
    }
  }

  /// Gives up what waits here as if it had ended here, for the pages behind it to stand on what comes [next].
  Future<void> _leaveOver(BaseItemDto? next) {
    final QueueState(:current, :entries, :index) = queue.state.value;
    final upTo = entries.indexWhere((entry) => entry.item.id == next?.id, index + 1);
    final last = LastPlayed(
      item: current!.item,
      versionId: playback.state.value.source?.id,
      upNext: next,
      position: next?.resumePosition ?? Duration.zero,
      played: {for (final entry in entries.take(upTo < 0 ? index + 1 : upTo)) entry.item.id!},
    );
    // First, because whoever hears that nothing is on may stop it once more.
    playback.leaveOver();
    return _end(last: last);
  }

  // Screens and remotes press these rather than [playback]'s own, so there is one place that knows
  // what the viewer asked for.

  /// Goes on with whatever waits: a video that is paused, the next episode, or what failed.
  Future<void> unpause() async {
    final wish = ++_wishes;
    _doubtWhatWasCutOff();
    if (_isElsewhereFirst) {
      await followElsewhere();
      if (wish != _wishes || isIdle) {
        return;
      }

      _waited = _elsewhere.isOpen ? wish : null;
    }

    if (state.value.phase == QueuePhase.upNext) {
      return _next();
    }

    if (hasFailed) {
      _lookBack();
      // It would open paused after a press on pause since.
      await playback.play();
      return _retry();
    }

    await (director?.unpause() ?? _carryOn());
  }

  /// Whoever goes on after a pause by themselves comes through here, whatever they pressed and whatever had paused it.
  Future<void> _carryOn() {
    _lookBack();
    return playback.play();
  }

  /// After a pause of a while it goes on a little before the place where it was left. Asked for again and again during the
  /// pause, so that nobody has to wait for that later.
  void _lookBack() {
    final earliest = _findEarliest();
    final back = pauseStepBacks.where((step) => playback.rested >= step.pause).lastOrNull?.back;
    if (earliest == null || back == null) {
      return unawaited(playback.returnTo(null));
    }

    final position = playback.position.value;
    final most = position - pauseStepBacks.last.back;
    final from = earliest > most ? earliest : most;
    final place = position - back > from ? position - back : from;
    final isWorthIt = position - place >= leastStepBack;
    unawaited(playback.returnTo(isWorthIt ? place : null, earliest: from));
  }

  /// How far back somebody may find themselves after a pause, see [Playback.watchedFrom]. Null for nowhere but where they
  /// were: with music, and in a group, which stays together.
  Duration? _findEarliest() {
    final PlaybackState(:item, :isLive) = playback.state.value;
    final from = playback.watchedFrom;
    if (from == null || item == null || item.isTune || director != null || !_person.isSteppingBack.value) {
      return null;
    }

    final begun = isLive ? findProgrammeStart?.call() : null;
    return begun != null && begun > from ? begun : from;
  }

  /// The next episode then waits to be asked.
  Future<void> pause() async {
    _wishes++;
    if (state.value.phase == QueuePhase.upNext) {
      final QueuePlayerState(:item, :isAskingToGoOn) = state.value;
      state.value = QueuePlayerState(phase: QueuePhase.upNext, item: item, isAskingToGoOn: isAskingToGoOn);
      return;
    }

    await (director?.pause() ?? playback.pause());
  }

  Future<void> togglePause() {
    if (_isOver) {
      return unpause();
    }

    final isOn = director == null ? !playback.isPaused.value : playback.state.value.phase == PlaybackPhase.playing;
    return isOn ? pause() : unpause();
  }

  /// What plays here waits for the [work], such as listening to somebody, and goes on after it. Another device does not:
  /// others may be watching there.
  Future<T> whileQuiet<T>(Future<T> Function() work) async {
    if (director != null || playback.state.value.phase != PlaybackPhase.playing) {
      return work();
    }

    final item = playback.state.value.item;
    await playback.pause();
    try {
      return await work();
    } finally {
      // Unless somebody has ended it, or gone on to something else.
      final PlaybackState(phase: now, item: open) = playback.state.value;
      if (now == PlaybackPhase.paused && open?.id == item?.id) {
        await _carryOn();
      }
    }
  }

  /// A group cannot be told to go to a place in a broadcast.
  bool get canSeek => playback.canSeek && !(director != null && playback.state.value.isLive);

  Future<void> seekTo(Duration position) {
    // Whoever chooses a place wants to be there, wherever else they have been.
    _places++;
    _elsewhere.settle(_elsewhere.number);
    playback.dropPlaceNews();
    _offers.jump(from: playback.position.value, to: position);
    return director?.seekTo(position) ?? playback.seekTo(position);
  }

  Future<void> seekBy(Duration offset) => seekTo(playback.startOf(offset) + offset);

  /// Goes there and plays on, also after a pause.
  Future<void> playFrom(Duration position) => _unpauseAfter(seekTo(position));

  /// Not before the [jump] is over, or the old place would be heard first. By then somebody may have paused it, or gone on
  /// to something else.
  Future<void> _unpauseAfter(Future<void> jump) async {
    final (wishes, attempt) = (_wishes, _attempt);
    await jump;
    if (wishes == _wishes && attempt == _attempt) {
      await unpause();
    }
  }

  /// Goes to what is broadcast now.
  Future<void> catchUp() async {
    if (director != null && playback.state.value.isLive) {
      // For everyone, so that they still see the same.
      return goTo(queue.state.value.current);
    }

    if (!playback.canSeek) {
      // Tuning in again is the only way there.
      return retry();
    }

    await _unpauseAfter(director?.seekTo(playback.reach.value) ?? playback.catchUp());
  }

  Future<void> next() {
    _waited = null;
    return _next();
  }

  Future<void> _next() {
    if (state.value.isAskingToGoOn) {
      _stillWatching.touch();
    }
    return goTo(queue.state.value.after);
  }

  /// Goes back to the start first, like every music player.
  Future<void> previous() async {
    final QueueState(:before, :current) = queue.state.value;
    if (before != null && playback.position.value <= restartLimit) {
      return goTo(before);
    }

    await (_isOver ? goTo(current) : seekTo(Duration.zero));
  }

  Future<void> goTo(QueueEntry? entry) async {
    if (director case final PlaybackDirector director when entry != null) {
      return director.goTo(entry);
    }

    final isAfterIntros = _isIntro(queue.state.value.current) && !_isIntro(entry);
    final isAnnounced = state.value.phase == QueuePhase.upNext && entry == queue.state.value.after;
    final isElsewhereFirst = isAnnounced && _mayBeElsewhere;
    if (!queue.goTo(entry)) {
      return;
    }

    if (isAfterIntros) {
      // They have had their turn, so that Previous and repeat do not bring them back.
      _introIds.forEach(queue.remove);
      _introIds = const {};
    }
    unawaited(_addEpisodeBefore(entry!));
    if (isElsewhereFirst) {
      return _openOnceMore(from: null, previous: playback.state.value);
    }

    await (isAfterIntros ? _open(tracks: _tracksAfterIntros) : _open(from: null, previous: playback.state.value));
  }

  /// Until the handover the streams still belong to the item that just stopped. A paused one can be changed also after the
  /// device's player was given back.
  bool get canSelectTracks =>
      state.value.phase == QueuePhase.open && playback.state.value.phase != PlaybackPhase.stopped;

  /// Goes on in another version of the same item, such as the one in 4K.
  Future<void> selectVersion(String sourceId) async {
    if (!canSelectTracks) return;
    final playing = playback.state.value;
    final version = playing.item?.mediaSources.where((source) => source.id == sourceId).firstOrNull;
    if (version != null && sourceId != playing.source?.id) {
      await _open(
        from: playback.position.value,
        tracks: carryTracks(previous: playing, next: version),
      );
    }
  }

  Future<void> selectAudio(int index) {
    if (!canSelectTracks) return Future.value();
    final selected = playback.selectAudio(index);
    _rememberPlaying(TrackChoice(audioIndex: index));
    return selected;
  }

  /// Null turns subtitles off.
  Future<void> selectSubtitle(int? index) {
    if (!canSelectTracks) return Future.value();
    final selected = playback.selectSubtitle(index);
    _rememberSubtitles();
    return selected;
  }

  Future<void> selectSecondSubtitle(int? index) {
    if (!canSelectTracks) return Future.value();
    final selected = playback.selectSecondSubtitle(index);
    _rememberSubtitles();
    return selected;
  }

  void _rememberSubtitles() {
    final PlaybackState(:subtitleIndex, :secondSubtitleIndex) = playback.state.value;
    _rememberPlaying(
      TrackChoice(subtitleIndex: subtitleIndex ?? noSubtitles, secondSubtitleIndex: secondSubtitleIndex),
    );
  }

  void _rememberPlaying(TrackChoice chosen) {
    final PlaybackState(:item, :source) = playback.state.value;
    if (item != null) {
      _rememberTracks(item, source, chosen);
    }
  }

  /// Keeps for what follows, and for the whole series, what someone chose by hand. What merely happened to be on is
  /// nobody's wish.
  void _rememberTracks(BaseItemDto item, MediaSourceInfo? source, TrackChoice chosen) {
    final audio = _profile.isAudioRemembered.value ? chosen.audioIndex : null;
    final subtitle = _profile.areSubtitlesRemembered.value ? chosen.subtitleIndex : null;
    if (source == null || (audio == null && subtitle == null)) {
      return;
    }

    SeriesTracks change(SeriesTracks tracks) {
      final changed = audio == null ? tracks : tracks.withAudio(audio, source);
      return subtitle == null ? changed : changed.withSubtitles(subtitle, source, second: chosen.secondSubtitleIndex);
    }

    final seriesId = item.seriesId;
    _chosen = (tracks: change(_findChosen(item)), seriesId: seriesId);
    if (seriesId != null && !isUnnoted.value) {
      _person.rememberTracks(seriesId, change(_person.tracksOfSeries(seriesId)));
    }
  }

  SeriesTracks _tracksOfSeries(BaseItemDto item) => switch (item.seriesId) {
    final String id => _person.tracksOfSeries(id),
    null => const SeriesTracks(),
  };

  /// All that was chosen by hand and goes for [item]. What was chosen for its series counts more than what was chosen
  /// just now in something else.
  SeriesTracks _findChosen(BaseItemDto item) {
    final ofSeries = _tracksOfSeries(item);
    return item.seriesId == _chosen.seriesId ? _chosen.tracks.or(ofSeries) : ofSeries.or(_chosen.tracks);
  }

  /// The audio and subtitles for one version of a video as chosen for its series, as far as the person's settings say
  /// so. Null for what the server decides.
  TrackChoice recallTracks(BaseItemDto item, MediaSourceInfo source) => _recall(_tracksOfSeries(item), source);

  TrackChoice _recall(SeriesTracks chosen, MediaSourceInfo source) {
    final TrackChoice(:audioIndex, :subtitleIndex, :secondSubtitleIndex) = chosen.findIn(source);
    final areSubtitlesKept = _profile.areSubtitlesRemembered.value;
    return TrackChoice(
      audioIndex: _profile.isAudioRemembered.value ? audioIndex : null,
      subtitleIndex: areSubtitlesKept ? subtitleIndex : null,
      secondSubtitleIndex: areSubtitlesKept ? secondSubtitleIndex : null,
    );
  }

  /// The audio to start with where nobody chose any. Null for what the server decides, which may be what someone chose
  /// for this video before. A copy on this device has only one.
  int? findSound(BaseItemDto item, MediaSourceInfo source) {
    final isKept = _profile.isAudioRemembered.value && item.userData?.lastPlayedDate != null;
    return playback.findCopiedSound(item, source) ??
        (isKept ? null : playback.findSound(source, wished: findWishedSound(source, wishes: _audioWishes)));
  }

  /// The same for subtitles, which can depend on the audio that is [heard].
  int? findSubtitles(BaseItemDto item, MediaSourceInfo source, {required int? heard}) {
    final isKept = _profile.areSubtitlesRemembered.value && item.userData?.lastPlayedDate != null;
    final hasOthers = _audioWishes.length > 1 || _subtitleWishes.length > 1;
    return isKept || !hasOthers
        ? null
        : findWishedSubtitles(
            source,
            wishes: _subtitleWishes,
            mode: SubtitleChoice.of(_profile.subtitleMode.value),
            heard: heard ?? source.defaultAudioStreamIndex,
          );
  }

  /// Holds from now on, wherever this device is now. Null goes back to how it was before anyone chose. What someone has put
  /// together is there for them the next time as well.
  Future<void> setQuality(Quality? quality) async {
    if (_isHeard) {
      final setting = _connection.musicQuality;
      setting.value = quality ?? setting.initial;
      return;
    }

    final attempt = _attempt;
    keepCustom(quality);
    final setting = await _connection.getQuality();
    setting.value = quality ?? setting.initial;
    _instead = null;
    final limit = await _getLimit(isMusic: false);
    if (attempt == _attempt && !isIdle) {
      await playback.setMaxBitrate(
        limit.chosen,
        measuredBitrate: limit.measured,
        automaticBitrate: limit.automatic,
        custom: limit.custom,
      );
    }
  }

  /// Has what somebody put together there for them the next time, and tried again if it was too slow for the server before.
  void keepCustom(Quality? quality) {
    if (quality?.custom case final CustomQuality custom) {
      _person.customQuality.value = custom;
      playback.tryCodecAgain(custom.codec);
    }
  }

  /// Has the server send what is on in [quality], although it is on this device as well. That goes for this time only: the
  /// next title plays from here again if it can, and so does this one with null: see [Playback.fileHere].
  Future<void> playFromServer(Quality? quality) async {
    final here = quality == null ? playback.fileHere?.id : null;
    if (here != null && here != playback.state.value.source?.id) {
      return selectVersion(here);
    }

    final attempt = _attempt;
    keepCustom(quality);
    _instead = quality;
    final limit = quality == null ? null : await _getLimit(isMusic: _isHeard);
    if (attempt == _attempt && !isIdle) {
      await playback.playFromServer(limit);
    }
  }

  /// See [playFromServer].
  Quality? _instead;

  /// The ways someone can choose from for this video. Empty when there is only one. The broadcast itself cannot be
  /// paused, so of that the server always makes something.
  List<Delivery> get deliveries {
    final policy = _profile.policy;
    final isFile = !playback.state.value.isGrowing;
    final helped = [
      if (isFile && policy?.enablePlaybackRemuxing != false) Delivery.repackaged,
      if (policy?.enableVideoPlaybackTranscoding != false) Delivery.converted,
    ];
    return [if (isFile && helped.isNotEmpty) Delivery.original, ...helped];
  }

  /// Null has it played in the best way again.
  Future<void> selectDelivery(Delivery? delivery) => playback.selectDelivery(delivery);

  /// A [director] keeps everyone at the same place, and so at the same speed. A broadcast comes in no faster.
  bool get canSetSpeed => director == null && !playback.state.value.isLive;

  Future<void> setSpeed(double speed) async => canSetSpeed ? await playback.setSpeed(speed) : null;

  void setPictureShape(PictureShape shape) {
    _device.pictureShape.value = shape;
    playback.setPictureShape(shape);
  }

  /// Passes over what [offer] names.
  Future<void> acceptOffer() async {
    switch (offer.value) {
      case SkipOffer(:final segment):
        await _pass(segment);
      case NextOffer():
        _isNextChosen = true;
        await playback.finish();
      case SleepOffer():
        sleep.extend();
        offer.value = null;
      case null:
        break;
    }
  }

  void dismissOffer() {
    if (offer.value case final Offer current) {
      current is SleepOffer ? sleep.hideWarning() : _offers.dismiss(current);
      offer.value = null;
    }
  }

  /// Whether something plays, or is about to.
  bool get isMoving => switch ((state.value.phase, playback.state.value.phase)) {
    (QueuePhase.loading, _) => true,
    (QueuePhase.open, PlaybackPhase.loading || PlaybackPhase.playing) => true,
    _ => false,
  };

  /// Tells that someone is there. Call it for every key they press, here or on a phone.
  void noteActivity() => _stillWatching.touch();

  Future<void> retry() {
    _waited = null;
    return _retry();
  }

  Future<void> _retry() async {
    final canGoOn = state.value.phase == QueuePhase.open && playback.state.value.source != null;
    if (!canGoOn) {
      // A group says when to go on.
      return _openAgain(isPaused: director != null || playback.isPaused.value);
    }

    _doubtWhatWasCutOff();
    if (_isElsewhereFirst) {
      final (attempt, wishes, isPaused) = (_attempt, _wishes, playback.isPaused.value);
      await followElsewhere();
      if (attempt != _attempt || _hidden != null) {
        return;
      }

      if (!isPaused && wishes == _wishes) {
        // Whoever asked for it is here, also where somebody was in it elsewhere.
        await playback.play();
      }
    }

    _lookBack();
    await playback.retry();
  }

  bool get _isCutOff =>
      state.value.failure is ServerUnreachable ||
      (state.value.phase == QueuePhase.open && playback.state.value.problem == PlaybackProblem.serverUnreachable);

  /// The server has ended its session by then, and says nothing of somebody who only goes on elsewhere.
  void _doubtWhatWasCutOff() => _isCutOff && _unasked >= leastElsewhere ? _elsewhere.raise() : null;

  void _noteOutage() {
    final entry = queue.state.value.current;
    if (entry == null || !_isCutOff) {
      awaitsServer.value = false;
      return;
    }

    final now = _now();
    if (_outage?.entry != entry) {
      _elsewhere.raise();
    }
    final outage = _outage?.entry == entry ? _outage! : (entry: entry, since: now);
    _outage = outage;
    awaitsServer.value = now.difference(outage.since) <= outageLimit;
  }

  /// Nobody says when an outage is over, so this asks now and then, and goes on as soon as it is.
  Future<void> _followOutage() async {
    _noteOutage();
    if (!awaitsServer.value || _isAsking || _hidden != null) {
      return;
    }

    final entry = queue.state.value.current;
    final now = _now();
    if (_askedAt != null && now.difference(_askedAt!) < outageCheckInterval) {
      return;
    }

    _isAsking = true;
    _askedAt = now;
    final isBack = await _connection.isReady();
    _isAsking = false;
    bool isCutOff() => _isCutOff && _hidden == null && entry == queue.state.value.current;
    if (isBack && isCutOff() && _isWaiting && (_mayBeElsewhere || _elsewhere.isAwaited)) {
      await followElsewhere();
    }
    if (_isWaiting && (_mayBeElsewhere || (playback.isAside && !playback.isPaused.value))) {
      // Nobody has asked for it, so it goes on neither without an answer nor while somebody is in it elsewhere. Where it
      // only waits, its picture comes back.
      return;
    }
    if (isBack && isCutOff()) {
      await retry();
    }
  }

  Future<void> stop() {
    ask();
    return _end();
  }

  /// How loud everything here plays from now on, also after the next start.
  void setLevel(int level) {
    _ownLevel = level.clamp(0, PlaybackVolume.highest);
    _turnVolume(PlaybackVolume(level: _ownLevel));
  }

  /// Until playing stops, or [setLevel].
  void toggleMute() {
    final PlaybackVolume(:level, :isMuted) = playback.volume.value;
    _turnVolume(PlaybackVolume(level: level, isMuted: !isMuted));
  }

  void _turnVolume(PlaybackVolume next) {
    unawaited(playback.turnVolume(next));
    _volumeRest?.cancel();
    _volumeRest = Timer(volumeRest, () {
      _device.volume.value = _ownLevel;
      unawaited(playback.setVolume(playback.volume.value));
    });
  }

  Future<void> _end({LastPlayed? last}) async {
    _volumeRest?.cancel();
    _device.volume.value = _ownLevel;
    lastPlayed.value = last ?? _findLastPlayed() ?? lastPlayed.value;
    sleep.forgetPast();
    _attempt++;
    offer.value = null;
    chapters.value = const [];
    parts.value = const [];
    state.value = const QueuePlayerState();
    queue.clear();
    _films.clear();
    await playback.stop();
    playback.volume.value = PlaybackVolume(level: _ownLevel);
    if (isIdle) {
      playback.rest();
    }
  }

  /// Takes away what plays because the time is over, rather than ending it. It keeps its place, and [unpause] goes on from
  /// there once there is more time.
  Future<void> holdBack() async {
    if (state.value.phase != QueuePhase.open || hasFailed || director != null) {
      return stop();
    }

    final from = playback.state.value.isLive ? Duration.zero : playback.position.value;
    final tracks = _tracksOn;
    lastPlayed.value = _findLastPlayed() ?? lastPlayed.value;
    _attempt++;
    final current = queue.state.value.current!;
    _known = (
      entryId: current.id,
      told: null,
      note: _expectNote(current, from),
      count: _known?.entryId == current.id ? _known!.count : null,
      isAsked: true,
      at: _now(),
    );
    _openAgain = ({required isPaused}) => _openOnceMore(from: from, tracks: tracks, isPaused: isPaused);
    offer.value = null;
    state.value = QueuePlayerState(phase: QueuePhase.failed, item: state.value.item, failure: const TimeIsOver());
    await playback.stop();
  }

  /// What the server has just refused waits for more time as well.
  void noteTimeIsOver() {
    if (state.value.phase == QueuePhase.open && playback.state.value.problem == PlaybackProblem.notAllowed) {
      state.value = QueuePlayerState(phase: QueuePhase.failed, item: state.value.item, failure: const TimeIsOver());
    }
  }

  LastPlayed? _findLastPlayed() {
    final QueueState(:current, :after, :index, :entries) = queue.state.value;
    // What was held back is known since then.
    if (current == null || isIdle || isUnnoted.value || state.value.failure is TimeIsOver) {
      return null;
    }

    // Between songs resume at the next one. A new album has to start before it takes that place.
    if (current.item.isHeard &&
        queue.number != _heardQueue &&
        (state.value.phase == QueuePhase.loading || playback.state.value.phase == PlaybackPhase.loading)) {
      return null;
    }

    final isOpen = state.value.phase == QueuePhase.open;
    final PlaybackState(:phase, :source, :duration) = playback.state.value;
    final position = isOpen ? playback.position.value : Duration.zero;
    final isWatched = duration > Duration.zero && position >= duration * watchedShare;
    final isFinished =
        state.value.phase == QueuePhase.upNext || (isOpen && (phase == PlaybackPhase.ended || isWatched));
    return LastPlayed(
      item: current.item,
      versionId: source?.id,
      upNext: isFinished ? after?.item : current.item,
      position: isFinished ? after?.item.resumePosition ?? Duration.zero : position,
      played: {for (final entry in entries.take(index + 1)) entry.item.id!},
    );
  }

  /// For when this person is no longer the one here. What they asked for just before stays silent too.
  Future<void> close() {
    _isClosed = true;
    for (final stopListening in _stopListening) {
      stopListening();
    }
    return stop();
  }

  /// Nobody sees the app any longer. What plays may go on.
  void leave() => _seenUntil ??= _now();

  /// After a long time it is as if the app had started again, for whoever comes back and for whoever asks for something
  /// from elsewhere. What was left halfway still goes on as it was.
  void _endVisit() {
    if (_seenUntil case final DateTime left when isIdle && _now().difference(left) >= visitLimit) {
      isUnnoted.value = false;
    }
  }

  /// The TV takes the player away from hidden apps, so give it back in good order.
  Future<void> suspend() async {
    _wishes++;
    leave();
    if (_hidden == null) {
      _hidden = Completer();
      _hiddenAt = _now();
      _isMusicCut = _isMusicOn;
    }
    if (hasVideo && playback.state.value.phase == PlaybackPhase.stopped) {
      // The queue is still fetching the film. Pause the pending start as well.
      await playback.pause();
    }
    final suspended = playback.suspend();
    // Only now, for the server to hear where it was left.
    _elsewhere
      ..raise()
      ..drop();
    unawaited(_elsewhere.ask());
    await suspended;
    if (_hidden != null) {
      playback.rest();
    }
  }

  /// The app has the player back: someone sees it again, or only music goes on.
  void resume({bool isSeen = true}) {
    // The TV may have stopped our clock as well, so the time away is not on it.
    _countedAt = _now();
    if (isSeen) {
      _endVisit();
      _seenUntil = null;
    }
    if (_hidden case final Completer<bool> hidden) {
      final isSoon = _now().difference(_hiddenAt!) < musicReturnLimit;
      _hidden = null;
      _tickedAt = null;
      _elsewhere.drop();
      hidden.complete(isSoon);
      if (_isMusicCut && isSoon) {
        unawaited(_carryOnAfterCut());
      }
    }
  }

  /// A book may have been listened to elsewhere since.
  Future<void> _carryOnAfterCut() async {
    final wishes = _wishes;
    await (_isElsewhereFirst ? followElsewhere() : null);
    if (wishes == _wishes && !isIdle) {
      await _carryOn();
    }
  }

  /// Nobody may see a picture from now on, such as in a car that drives. The sound of what plays goes on where it is, and
  /// all that follows is only listened to as well, until [showPicture].
  void hidePicture([PictureHiding why = PictureHiding.forbidden]) => _turnPicture(why);

  /// The picture of what plays comes back where its sound is by now. What was begun for its sound alone stays that.
  void showPicture() => _turnPicture(null);

  void _turnPicture(PictureHiding? why) {
    final wasHidden = isPictureHidden;
    pictureHiding.value = why;
    if (isPictureHidden != wasHidden && !(queue.state.value.current?.item.isHeard ?? true)) {
      _changeClothes();
    }
  }

  /// Whether what was begun for its sound alone has a picture that somebody may see now.
  bool get canWatch => !isPictureHidden && (state.value.item?.isSoundAlone ?? false);

  /// Goes on with that picture, and so does all that follows.
  void watch() {
    if (canWatch) {
      queue.update((item) => item.asVideo);
      _changeClothes();
    }
  }

  /// See [_dress].
  void _changeClothes() {
    final QueuePlayerState(:phase, :item, :failure, :secondsLeft, :isAskingToGoOn) = state.value;
    if (item == null) {
      return;
    }

    if (phase != QueuePhase.failed && playback.state.value.phase == PlaybackPhase.stopped) {
      return unawaited(_openAgain(isPaused: playback.isPaused.value));
    }

    if (phase == QueuePhase.upNext && isPictureHidden && secondsLeft != null) {
      // Nobody sees what is announced.
      return unawaited(next());
    }

    final turned = isPictureHidden ? item.asSound : item.asVideo;
    state.value = QueuePlayerState(
      phase: phase,
      item: turned,
      failure: failure,
      secondsLeft: secondsLeft,
      isAskingToGoOn: isAskingToGoOn,
    );
    unawaited(_turnInto(turned));
  }

  Future<void> _turnInto(BaseItemDto item) async {
    if (_isWaiting && _isElsewhereFirst) {
      final attempt = _attempt;
      await followElsewhere();
      if (attempt != _attempt) {
        return;
      }
    }

    final hasOpened = await playback.turnInto(
      item,
      findLimit: () => _getLimit(isMusic: item.isHeard),
      // Whoever has only switched the screen off at home is better off without a gap.
      isDear: () => pictureHiding.value == PictureHiding.forbidden || _connection.isCostly,
    );
    if (_isLineUnseen && !isPictureHidden) {
      _isLineUnseen = false;
      if (!hasOpened) {
        await _onLine();
      }
    }
  }

  /// How a title of the queue is played for now.
  BaseItemDto _dress(BaseItemDto item) => isPictureHidden ? item.asSound : item;

  Future<void> _onMusicQuality() async {
    if (!_isHeard) {
      return;
    }

    final attempt = _attempt;
    // The line is not tried out while a song comes in along it.
    final limit = await _getKnownLimit(isMusic: true) ?? _noLimit;
    if (attempt == _attempt) {
      await playback.adaptTo(limit);
    }
  }

  /// The device goes out another way now, such as after it left the house. Nobody has to notice: a video changes its
  /// quality with the line, and a song plays to its end as it is.
  Future<void> _onLine() async {
    _askedAt = null;
    final QueuePlayerState(:item) = state.value;
    if (item == null) {
      return;
    }

    _isLineUnseen = isPictureHidden;
    final attempt = _attempt;
    // Whether it still is by then.
    playback.changeLine(() => _getLimit(isMusic: _isHeard));
    final limit = item.isHeard ? null : await _getKnownLimit(isMusic: false);
    if (limit != null && attempt == _attempt) {
      await playback.adaptTo(limit);
    }
  }

  Future<BitrateLimit> _getLimit({required bool isMusic}) async => isMusic && !_hasMusicLimit
      ? _noLimit
      : _allow(
          await _connection.getLimit(isMusic: isMusic, instead: _instead),
          isMusic: isMusic,
        );

  /// See [Connection.getKnownLimit].
  Future<BitrateLimit?> _getKnownLimit({required bool isMusic}) async =>
      switch (await _connection.getKnownLimit(isMusic: isMusic)) {
        final BitrateLimit limit => _allow(limit, isMusic: isMusic),
        null => null,
      };

  /// Nobody whom the server converts nothing for gets a limit that they did not choose, because it refuses all that is above
  /// it.
  BitrateLimit _allow(BitrateLimit limit, {required bool isMusic}) {
    final isOwn = limit.automatic != null || limit.custom != null;
    final isAsItIs = _profile.policy?.enableVideoPlaybackTranscoding == false && isOwn;
    return (isMusic ? _hasMusicLimit : !isAsItIs) ? limit : _noLimit;
  }

  /// That of music belongs to the device, so someone else may have chosen it.
  bool get _hasMusicLimit => _profile.policy?.enableAudioPlaybackTranscoding ?? true;

  static const BitrateLimit _noLimit = (chosen: null, measured: null, automatic: null, custom: null);

  bool get _isMusicOn {
    final phase = playback.state.value.phase;
    // A call that hides the app takes the sound first.
    final isOn =
        phase == PlaybackPhase.playing ||
        (phase == PlaybackPhase.loading && !playback.isPaused.value) ||
        playback.isBrieflyInterrupted;
    return isOn && state.value.phase == QueuePhase.open && _isHeard;
  }

  bool get _isHeard => state.value.item?.isHeard ?? false;

  Future<void> _applyLoudness() async {
    if (state.value.item case final BaseItemDto item) {
      await playback.setLoudness(volumeOf(item, _person.loudness.value));
    }
  }

  Future<void> tick() async {
    if (sleep.takeDue()) {
      return stop();
    }

    _count();
    final now = _now();
    if (_isWaiting && _tickedAt != null && now.difference(_tickedAt!) >= leastElsewhere) {
      _elsewhere.raise();
    }
    _tickedAt = now;
    _lookElsewhereWhenDue();
    if (playback.state.value.phase == PlaybackPhase.paused) {
      _lookBack();
    }
    await playback.tick();
    _followOffers();
    _followSong();
    unawaited(_followOutage());
  }

  /// Tells the player which song comes next, as soon as this one is nearly over.
  void _followSong() {
    final QueueState(:next) = queue.state.value;
    final PlaybackState(:phase, :duration) = playback.state.value;
    // Nobody knows when a song ends whose length is missing or turns out to be wrong.
    final isNearEnd = duration > Duration.zero && (duration - playback.position.value).abs() <= songLookahead;
    final isDue =
        playback.isGapless &&
        _isHeard &&
        next != null &&
        next.item.type == BaseItemKind.audio &&
        director == null &&
        !_isStoppingAfterThis &&
        phase == PlaybackPhase.playing &&
        isNearEnd;
    final expected = isDue
        ? (entry: next, volume: playback.volume.value.factor, loudness: _person.loudness.value)
        : null;
    if (expected == _expected) {
      return;
    }

    // At once, because it may take long to find out about another one, or fail.
    if (_expected != null && expected?.entry != _expected?.entry) {
      unawaited(playback.expect(null));
    }
    _expected = expected;
    if (expected != null) {
      unawaited(_expect(expected.entry.item));
    }
  }

  Future<void> _expect(BaseItemDto song) async {
    try {
      final found = await _titles.ask(_describe(song.id!), () => _library.getItem(song.id!));
      final limit = await _getLimit(isMusic: found.isHeard);
      if (_expected?.entry.item == song) {
        await playback.expect(
          found,
          tracks: _findTracks(found, picked: const TrackChoice(), previous: playback.state.value),
          maxBitrate: limit.chosen,
          measuredBitrate: limit.measured,
          loudness: volumeOf(found, _person.loudness.value),
        );
      }
    } on Exception catch (error) {
      _logger.debug('The next song will not come without a gap: $error');
    }
  }

  /// Without [from], a file of an audiobook goes on where it was left. Anything else starts at its beginning.
  Future<void> _open({
    Duration? from = Duration.zero,
    TrackChoice tracks = const TrackChoice(),
    PlaybackState? previous,
    bool isFirst = false,
    bool isPaused = false,
    Elsewhere news = Elsewhere.unchanged,
  }) async {
    if (_isClosed) {
      return;
    }

    final attempt = ++_attempt;
    final entry = queue.state.value.current!;
    final chosen = _dress(entry.item);
    _wanted = (from: from, tracks: tracks);
    _openAgain = ({required isPaused}) =>
        _openOnceMore(from: from, tracks: tracks, previous: previous, isFirst: isFirst, isPaused: isPaused);
    _extrasFor = null;
    _isNextChosen = false;
    _tickedAt = null;
    _elsewhere.settle(_elsewhere.number);
    _instead = null;
    _expected = null;
    _offers.begin();
    offer.value = null;
    chapters.value = const [];
    parts.value = const [];
    state.value = QueuePlayerState(phase: QueuePhase.loading, item: chosen);
    _know(
      entry,
      _readNote(entry.item, versionId: tracks.sourceId),
      count: entry.item.userData?.playCount,
      isAsked: false,
    );
    _openedFrom = entry.item.resumePosition;
    // The previous item must not run on, or even end, while the next one loads.
    final stopped = playback.stop();
    if (isPaused) {
      unawaited(playback.pause());
    }
    if (_profile.policy?.enableMediaPlayback == false) {
      // The server itself does not check this.
      state.value = QueuePlayerState(phase: QueuePhase.failed, item: chosen, failure: const PlaybackNotAllowed());
      return;
    }

    // The server is asked for anything else, and says it by itself.
    if (isTimeOver() && chosen.takesTime && playback.isHere(chosen.id!)) {
      await renewTime();
      if (attempt != _attempt) {
        return;
      }

      if (isTimeOver()) {
        state.value = QueuePlayerState(phase: QueuePhase.failed, item: chosen, failure: const TimeIsOver());
        return;
      }
    }

    final intros = isFirst && (from ?? Duration.zero) == Duration.zero ? _getIntros(chosen) : null;
    final place = _connection.place;
    final limits = playback.isHere(chosen.id!) ? null : _getLimit(isMusic: chosen.isHeard);
    // What is known of the title is nearly always still true, so both questions go out together.
    if (limits != null) {
      unawaited(
        limits.then((limit) {
          if (attempt == _attempt) {
            _askHowToPlay(chosen, limit: limit, tracks: tracks, previous: previous);
          }
        }),
      );
    }
    try {
      final known = await _titles.take(_describe(chosen.id!), () => _library.getItem(chosen.id!));
      // Whoever chose a track chose it among those that the server has.
      final found = tracks.hasTrack ? known : playback.describeHere(known);
      if (attempt == _attempt && !_elsewhere.isOpen) {
        _know(entry, _readNote(known, versionId: tracks.sourceId), count: known.userData?.playCount);
        _openedFrom = known.resumePosition;
      }
      // The server names a film that is recorded again after its file, so the name it was chosen by stays.
      final named = found.type == BaseItemKind.recording ? BaseItemDto({...found.json, 'Name': ?chosen.name}) : found;
      final item = _likewise(chosen, [named]).single;
      final limit = await limits;
      final leadingUp = await intros;
      await stopped;
      await playback.closed;
      final isMusicExpected = await _hidden?.future ?? true;
      if (attempt != _attempt) {
        return;
      }

      if (leadingUp != null && leadingUp.isNotEmpty) {
        return await _playIntros(leadingUp, tracks: tracks);
      }

      final meanwhile = await _findBeforeOpening(entry, versionId: tracks.sourceId);
      if (attempt != _attempt) {
        return;
      }

      final Elsewhere since = meanwhile.news == Elsewhere.unchanged ? news : meanwhile.news;
      if (since == Elsewhere.over) {
        final next = await _findUnseen(entry, since: meanwhile.note!.lastPlayedDate);
        _clearOver(item.id!, news: since, note: meanwhile.note!);
        return attempt == _attempt ? await _leaveOver(next) : null;
      }

      state.value = QueuePlayerState(phase: QueuePhase.open, item: item);
      unawaited(_addParts(entry, item));
      final isAgain = previous?.phase == PlaybackPhase.ended && previous?.item?.id == item.id;
      final wasLeft = item.type == BaseItemKind.audioBook && !isAgain;
      final there = meanwhile.news == Elsewhere.moved ? readNote(meanwhile.note).place : null;
      await _applyLoudness();
      if (attempt != _attempt) {
        return;
      }

      if (item.isHeard && !isMusicExpected) {
        await playback.pause();
        if (attempt != _attempt) return;
      }
      playback.setPictureShape(_device.pictureShape.value);
      await playback.start(
        item,
        from: there ?? from ?? (wasLeft ? item.resumePosition : Duration.zero),
        tracks: _findTracks(item, picked: tracks, previous: previous),
        maxBitrate: limit?.chosen,
        measuredBitrate: limit?.measured,
        automaticBitrate: limit?.automatic,
        custom: limit?.custom,
        findLimit: limits == null || place != _connection.place ? () => _getLimit(isMusic: item.isHeard) : null,
        entryId: entry.id,
        areTracksChosen: tracks.isAny,
        news: since,
      );
    } on Exception catch (error, stack) {
      if (attempt != _attempt) {
        return;
      }

      _logger.error('Could not open the item', error, stack);
      if (_isIntro(entry)) {
        return next();
      }

      if (error is RequestRejected && _passOver()) {
        return;
      }

      state.value = QueuePlayerState(phase: QueuePhase.failed, item: chosen, failure: error);
    }
  }

  /// What failed, was held back or was announced opens as it was asked for. Whatever may have happened to it meanwhile is still to be found
  /// out.
  Future<void> _openOnceMore({
    required Duration? from,
    TrackChoice tracks = const TrackChoice(),
    PlaybackState? previous,
    bool isFirst = false,
    bool isPaused = false,
  }) {
    final (isOpen, known) = (_elsewhere.isOpen, _known);
    final opened = _open(from: from, tracks: tracks, previous: previous, isFirst: isFirst, isPaused: isPaused);
    if (isOpen) {
      _elsewhere.raise();
      _known = known;
    }
    return opened;
  }

  /// What became of a title while it could not be opened, or while nobody saw the app.
  Future<_Found> _findBeforeOpening(QueueEntry entry, {String? versionId}) async {
    if (!_elsewhere.isOpen || entry != _shared || _waited == _wishes) {
      return _nothingFound;
    }

    final number = _elsewhere.number;
    try {
      final found = await _findElsewhere(entry, versionId: versionId).timeout(elsewhereLimit);
      _elsewhere.settle(number);
      return found;
    } on Exception catch (error) {
      // It is asked again while it waits.
      _logger.debug('Nobody said what was watched elsewhere: $error');
      return _nothingFound;
    }
  }

  /// What was picked for this video comes first, then what was chosen by hand for its series or what came before it, then
  /// what the last video had, and in the end what the server has least work with.
  TrackChoice _findTracks(BaseItemDto item, {required TrackChoice picked, PlaybackState? previous}) {
    final other = previous == null ? picked : _carryTracks(previous, item);
    final source = _findVersion(item, other.sourceId);
    if (source == null) {
      return other;
    }

    final recalled = previous == null ? recallTracks(item, source) : _recall(_findChosen(item), source);
    final hasSubtitle = picked.subtitleIndex == null && recalled.subtitleIndex != null;
    final audioIndex =
        picked.audioIndex ??
        recalled.audioIndex ??
        playback.findCopiedSound(item, source) ??
        other.audioIndex ??
        findSound(item, source);
    return TrackChoice(
      sourceId: source.id,
      audioIndex: audioIndex,
      subtitleIndex: hasSubtitle
          ? recalled.subtitleIndex
          : other.subtitleIndex ?? findSubtitles(item, source, heard: audioIndex),
      secondSubtitleIndex: hasSubtitle ? recalled.secondSubtitleIndex : other.secondSubtitleIndex,
    );
  }

  MediaSourceInfo? _findVersion(BaseItemDto item, [String? sourceId]) =>
      item.mediaSources.where((source) => source.id == sourceId).firstOrNull ??
      playback.findVersion(item) ??
      findOwnVersion(item);

  /// What was chosen for the last video goes for this one too, as far as the person's settings say so. What was only
  /// on because the language they want was missing does not.
  TrackChoice _carryTracks(PlaybackState previous, BaseItemDto item) {
    final next = findSameVersion(previous.source, item) ?? _findVersion(item);
    final source = previous.source;
    if (source == null || next == null) {
      return const TrackChoice();
    }

    final isMissedNoMore =
        isBetterServed(_audioWishes, before: source.audioStreams, after: next.audioStreams) ||
        isBetterServed(_subtitleWishes, before: source.subtitleStreams, after: next.subtitleStreams);
    return carryTracks(
      previous: previous,
      next: next,
      isAudioKept: _profile.isAudioRemembered.value && !isMissedNoMore,
      areSubtitlesKept: _profile.areSubtitlesRemembered.value && !isMissedNoMore,
    );
  }

  List<String> get _audioWishes =>
      listWishes(_profile.audioLanguage.value, others: _person.otherAudioLanguages.map((language) => language.value));

  List<String> get _subtitleWishes => listWishes(
    _profile.subtitleLanguage.value,
    others: _person.otherSubtitleLanguages.map((language) => language.value),
  );

  Future<List<BaseItemDto>>? _getIntros(BaseItemDto item) =>
      _hasIntros(item) ? _leadingUp.take(item.id!, () => _extras.getIntros(item.id!)) : null;

  bool _hasIntros(BaseItemDto item) {
    final isWanted = _person.isCinemaModeOn.value && !queue.isAdopted && !item.isHeard;
    return isWanted && (item.type == BaseItemKind.movie || item.type == BaseItemKind.episode);
  }

  Future<void> _playIntros(List<BaseItemDto> intros, {required TrackChoice tracks}) {
    final added = queue.addBefore(intros);
    _introIds = {for (final entry in added) entry.id};
    _tracksAfterIntros = tracks;
    queue.goTo(added.first);
    return _open(isPaused: playback.isPaused.value);
  }

  bool _isIntro(QueueEntry? entry) => _introIds.contains(entry?.id);

  /// Lets Previous go back further than where someone started.
  Future<void> _addEpisodeBefore(QueueEntry entry) async {
    if (entry.id != _earliestId || entry.item.type != BaseItemKind.episode || entry.item.seriesId == null) {
      return;
    }

    _earliestId = null;
    final before = _likewise(entry.item, await _extras.getEpisodeBefore(entry.item));
    if (before.isNotEmpty && queue.state.value.entries.contains(entry)) {
      _earliestId = queue.addFirst(before).first.id;
    }
  }

  Future<void> _addParts(QueueEntry entry, BaseItemDto item) async {
    if ((item.partCount ?? 1) < 2 || queue.isAdopted || _films.containsKey(entry.id)) {
      return;
    }

    _films[entry.id] = entry;
    final parts = _likewise(entry.item, await _extras.getParts(item.id!));
    if (parts.isNotEmpty && queue.state.value.current == entry) {
      _lineUpParts(entry, parts);
    } else {
      _films.remove(entry.id);
    }
  }

  /// Returns the new entries. The [film] has to be the current one.
  List<QueueEntry> _lineUpParts(QueueEntry film, List<BaseItemDto> parts) {
    final added = queue.addNext(parts);
    _films.addAll({
      for (final entry in [film, ...added]) entry.id: film,
    });
    return added;
  }

  void _goToPart(FilmParts parts) {
    final film = queue.state.value.current!;
    queue.goTo(_lineUpParts(film, _likewise(film.item, parts.files))[parts.start]);
  }

  Future<void> _loadExtras() async {
    // The parts that a title names itself are only looked for where there is something to see.
    final before = _extrasFor;
    final isNews = before == null || before.isHeard && !_isHeard;
    if (!isNews) {
      return;
    }

    final wish = _extrasFor = (isHeard: _isHeard);
    final attempt = _attempt;
    final source = playback.state.value.source;
    bool isCurrent() => attempt == _attempt && wish == _extrasFor && source?.id == playback.state.value.source?.id;

    final loading = _loadChapters();
    final segments = await _getSegments(source);
    if (!isCurrent()) {
      return;
    }

    before == null ? _offers.begin(segments) : _offers.renew(segments);
    parts.value = _offers.segments;
    // Another version's chapters may take longer than its intro.
    await loading;
    if (isCurrent() && chapters.value.isNotEmpty) {
      _offers.addNamedParts(_getNamedParts());
      parts.value = _offers.segments;
    }
  }

  /// Audiobooks have an opening and an end as well, but nobody is asked about those.
  List<Segment> _getNamedParts() {
    final PlaybackState(:item, :duration) = playback.state.value;
    final isEpisode = item?.type == BaseItemKind.episode;
    return _isHeard ? const [] : findNamedParts(chapters.value, duration: duration, isEpisode: isEpisode);
  }

  Future<void> _loadChapters() async {
    final attempt = _attempt;
    final PlaybackState(:item, :source, :isGrowing) = playback.state.value;
    if (item == null || source == null || isGrowing) {
      return;
    }

    final found = await _extras.getChapters(item, source);
    if (attempt == _attempt) {
      chapters.value = found;
    }
  }

  /// Those that nobody wants to hear of tell what comes after the credits.
  Future<List<Segment>> _getSegments(MediaSourceInfo? source) async {
    const types = PersonPreferences.segmentTypes;
    final isWanted = types.any((type) => _person.segmentAction(type).value != SegmentAction.none);
    // Jellyfin only checks HasSegments for files, even when a link has segments of its own.
    final isLink = (source?.protocol ?? MediaProtocol.file) != MediaProtocol.file;
    final mayHaveParts = source?.hasSegments == true || (isLink && !_isHeard && !playback.state.value.isLive);
    final id = source?.id;
    return id != null && mayHaveParts && isWanted ? _extras.getSegments(id, types: types) : const [];
  }

  void _followOffers() {
    final playing = playback.state.value;
    final isMoving = playing.phase == PlaybackPhase.playing;
    final isOpen = state.value.phase == QueuePhase.open && (isMoving || playing.phase == PlaybackPhase.paused);
    final secondsToSleep = sleep.secondsToWarn;
    if (isOpen && secondsToSleep != null) {
      offer.value = SleepOffer(secondsLeft: secondsToSleep);
      return;
    }

    if (!isOpen || playing.isLive) {
      offer.value = null;
      return;
    }

    final (offer: found, :skipped) = _offers.follow(
      playback.place,
      duration: playing.duration,
      isEpisode: playing.item?.type == BaseItemKind.episode,
      next: _findNextOffer(playing),
      isShared: director != null,
    );
    final isNextNews = found is NextOffer && offer.value is! NextOffer;
    offer.value = found;
    if (isNextNews) {
      _prepareNext();
    }
    if (skipped != null) {
      unawaited(_pass(skipped));
    }
  }

  /// A refusal that is only about the time would still be known once there is more.
  void _prepareNext() {
    if (isTimeOver()) {
      return;
    }

    if (queue.state.value.next case final QueueEntry next) {
      unawaited(_prepare(_dress(next.item), previous: playback.state.value));
    }
  }

  NextOffer? _findNextOffer(PlaybackState playing) {
    final next = queue.state.value.next;
    final isOther = next != null && next != queue.state.value.current && !_films.containsKey(next.id);
    if (!isOther || !_person.isNextOffered.value || isTimeOver()) {
      return null;
    }

    final left = playing.duration - playback.position.value;
    return NextOffer(next.item, secondsLeft: _isMovingOnAlone ? max(0, (left.inMilliseconds / 1000).ceil()) : null);
  }

  /// Whether the next episode starts without being asked for.
  bool get _isMovingOnAlone =>
      !_isStoppingAfterThis &&
      !isTimeOver() &&
      (director != null || (_profile.isAutoplayOn.value && !_stillWatching.isDue));

  /// A film goes on after its trailers, and with its second half after the first.
  bool get _isStoppingAfterThis {
    final QueueState(:current, :next) = queue.state.value;
    final isPart = next != null && (_isIntro(current) || _films.containsKey(next.id));
    return sleep.isAfterThis && !isPart;
  }

  Future<void> _pass(Segment segment) {
    final isClosing = _offers.isLast(segment, duration: playback.state.value.duration);
    return isClosing ? playback.finish() : seekTo(segment.end);
  }

  void _onPlayback(PlaybackState playing) {
    if (state.value.phase != QueuePhase.open) {
      return;
    }

    switch (playing.phase) {
      case PlaybackPhase.ended:
        _onEnded();
      case PlaybackPhase.playing || PlaybackPhase.paused:
        _heardQueue = queue.number;
        _brokenSongs = 0;
        _outage = null;
        unawaited(_loadExtras());
      case PlaybackPhase.failed when _isIntro(queue.state.value.current):
        unawaited(next());
      case PlaybackPhase.failed
          when playing.problem != PlaybackProblem.serverUnreachable && !(playing.problem?.isOfDevice ?? false):
        _passOver();
      case _:
    }
  }

  /// One song that cannot be played does not end the music. Several in a row do. A [director] may
  /// have others who can play it. An episode is not passed over, because the next one would tell how it ends.
  bool _passOver() {
    final after = queue.state.value.after;
    final isSong = _isHeard && !(state.value.item?.isSoundAlone ?? false);
    if (director != null || !isSong || after == null || ++_brokenSongs >= brokenSongLimit) {
      return false;
    }

    unawaited(goTo(after));
    return true;
  }

  /// Remotes on other devices show how the queue plays, so tell them when that changes.
  void _onQueue(QueueState queue) {
    final isSameEntry = queue.current != null && queue.current?.id == _reported.current?.id;
    // The server answers some reports with what it now knows about the item. Reporting that would go on for ever.
    final isNews = !queue.isLike(_reported);
    _reported = queue;
    if (isSameEntry && isNews && state.value.phase == QueuePhase.open) {
      playback.report();
    }

    // The announced one may be taken out of the queue.
    final isOver = queue.current == _ended && queue.after == null;
    if (state.value.phase == QueuePhase.upNext && isOver) {
      unawaited(_end());
    }
  }

  void _onEnded() {
    final next = queue.state.value.next;
    final wasOffered = offer.value is NextOffer;
    offer.value = null;
    if (_isStoppingAfterThis && !_isNextChosen) {
      return unawaited(stop());
    }

    if (director case final PlaybackDirector director) {
      return unawaited(director.onEnded());
    }

    if (next == null) {
      unawaited(_end());
      return;
    }

    final isAutomatic = _isMovingOnAlone;
    final following = _dress(next.item);
    // Whoever drives is awake. Whoever has switched the screen off may not be.
    final isAsleep = pictureHiding.value == PictureHiding.unseen && _stillWatching.isDue;
    final mayGoOn = _profile.isAutoplayOn.value && !isAsleep;
    if (following.isSoundAlone && following.type == BaseItemKind.episode && !mayGoOn) {
      // Nobody sees a question. Play goes on with that one.
      return unawaited(stop());
    }

    if (!_isAnnounced(following) || _isNextChosen || (wasOffered && isAutomatic)) {
      unawaited(goTo(next));
      return;
    }

    _ended = queue.state.value.current;
    _elsewhere.settle(_elsewhere.number);
    _countdown = upNextCountdown;
    _countedAt = _now();
    state.value = QueuePlayerState(
      phase: QueuePhase.upNext,
      item: state.value.item,
      secondsLeft: isAutomatic ? _countdown.inSeconds : null,
      isAskingToGoOn: _profile.isAutoplayOn.value && !isAutomatic,
    );
    _know(next, _readNote(next.item), count: next.item.userData?.playCount, isAsked: false);
    _prepareNext();
  }

  /// Episodes are worth a pause, where someone can see what is announced. Songs, and the parts of one film, run on.
  bool _isAnnounced(BaseItemDto next) =>
      next.type == BaseItemKind.episode && !next.isHeard && queue.state.value.repeat != RepeatMode.repeatOne;

  void _count() {
    if (state.value.phase != QueuePhase.upNext || state.value.secondsLeft == null) {
      return;
    }

    final now = _now();
    if (_hidden == null && !(_mayBeElsewhere && _elsewhere.isAwaited)) {
      _countdown -= now.difference(_countedAt!);
    }
    _countedAt = now;
    if (_countdown <= Duration.zero) {
      unawaited(next());
      return;
    }

    final seconds = (_countdown.inMilliseconds / 1000).ceil();
    if (seconds != state.value.secondsLeft) {
      state.value = QueuePlayerState(phase: QueuePhase.upNext, item: state.value.item, secondsLeft: seconds);
    }
  }
}
