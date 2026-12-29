import '../constants.dart';

/// What happens to a file on its way into the library. Of several files, what comes first here says most.
enum DownloadStage {
  loading,

  /// All of it is here. It is checked, unpacked, renamed and put into the library.
  importing,

  /// Others come first.
  waiting,

  /// It was found, and is only loaded later in case a better one comes.
  delayed,

  /// Nobody sends it, or something is wrong with it.
  stalled,
  paused,

  /// It was found, and whatever would load it does not answer.
  unreachable,
  failed,
}

/// Those that lead into the library by themselves.
const _moving = {DownloadStage.loading, DownloadStage.importing, DownloadStage.waiting};

typedef EpisodeRef = ({int season, int number, String? name});

/// One file, or a whole season in one.
class ComingFile {
  const ComingFile({
    required this.id,
    required this.stage,
    this.size = 0,
    this.left = 0,
    this.timeLeft,
    this.arrivesAt,
    this.completedAt,
    this.isLate = false,
    this.episodes = const [],
  });

  /// Another one for each file of each title.
  final String id;
  final DownloadStage stage;

  /// In bytes. 0 where nobody knows.
  final int size;
  final int left;

  /// Until it is downloaded, by the guess of whatever does that.
  final Duration? timeLeft;

  /// About when it is in the library. Null where that is not worth saying. See [ArrivalTimes].
  final DateTime? arrivesAt;

  /// When first seen whole, even after the estimate has passed.
  final DateTime? completedAt;

  /// Whether it takes longer to get into the library than it should.
  final bool isLate;

  /// None for a film.
  final List<EpisodeRef> episodes;

  /// Whether the guess is worth something. At the start it is mostly missing or far too long, and a program that knows
  /// nothing may say that no time is left.
  bool get _hasGuess {
    final isEarly = stage == DownloadStage.loading && size - left < size * earlyProgress;
    final isMoving = stage == DownloadStage.loading || stage == DownloadStage.waiting;
    return isMoving && !isEarly && (timeLeft ?? Duration.zero) > Duration.zero && timeLeft! <= longestArrival;
  }

  /// What somebody sees of it.
  Object get _look => (id, stage, size, left, arrivesAt, isLate, episodes.length);

  ComingFile _with({required DateTime? arrivesAt, DateTime? completedAt, bool? isLate, List<EpisodeRef>? episodes}) =>
      ComingFile(
        id: id,
        stage: stage,
        size: size,
        left: left,
        timeLeft: timeLeft,
        arrivesAt: arrivesAt,
        completedAt: completedAt ?? this.completedAt,
        isLate: isLate ?? this.isLate,
        episodes: episodes ?? this.episodes,
      );
}

/// What is on its way into the library of a title, or of some episodes of it.
class Download {
  const Download(this.files, {this.isCut = false});

  /// Never none.
  final List<ComingFile> files;

  /// Whether there may be more of it than the service was told.
  final bool isCut;

  /// Null where nobody knows how large it is.
  double? get progress {
    int sum(int Function(ComingFile file) of) => files.fold(0, (sum, file) => sum + of(file));
    final size = sum((file) => file.size);
    return size == 0 ? null : (1 - sum((file) => file.left) / size).clamp(0, 1);
  }

  /// While one file gets ready and another one still waits, all of it is on its way.
  DownloadStage get stage {
    final stages = {for (final file in files) file.stage};
    final first = DownloadStage.values.firstWhere(stages.contains);
    return stages.length > 1 && _moving.contains(first) ? DownloadStage.loading : first;
  }

  /// See [ComingFile.isLate], where nothing else is on its way.
  bool get isLate => stage == DownloadStage.importing && files.any((file) => file.isLate);

  /// When the first complete file was seen.
  DateTime? get firstComplete => ([for (final file in files) ?file.completedAt]..sort()).firstOrNull;

  /// When the first of it is in the library.
  DateTime? get firstArrival => _arrivals.firstOrNull;

  /// When all of it is. Null as long as that is not known of each file, or when there may be more.
  DateTime? get lastArrival => isCut || _arrivals.length < files.length ? null : _arrivals.last;

  List<DateTime> get _arrivals => [for (final file in files) ?file.arrivesAt]..sort();

  /// By their number. Several files can be one episode.
  List<EpisodeRef> get episodes {
    final episodes = {
      for (final file in files)
        for (final episode in file.episodes) (episode.season, episode.number): episode,
    };
    return [...episodes.values]..sort((a, b) {
      final bySeason = a.season.compareTo(b.season);
      return bySeason == 0 ? a.number.compareTo(b.number) : bySeason;
    });
  }

  /// Null when none of them is on its way.
  Download? ofSeasons(Iterable<int> seasons) => _where((episode) => seasons.contains(episode.season));

  /// The same for one episode.
  Download? ofEpisode(int? season, int? number) =>
      _where((episode) => episode.season == season && episode.number == number)?._complete;

  Download? _where(bool Function(EpisodeRef episode) isWanted) {
    final some = [
      for (final file in files)
        if (file.episodes.where(isWanted).toList() case final episodes when episodes.isNotEmpty)
          file._with(episodes: episodes, arrivesAt: file.arrivesAt),
    ];
    return some.isEmpty ? null : Download(some, isCut: isCut);
  }

  /// The episodes in all of [downloads], each as the first of them has it. Null when there are none, as for a film.
  static Download? joinEpisodes(List<Download> downloads) {
    final known = <(int, int)>{};
    final files = <ComingFile>[];
    for (final download in downloads) {
      files.addAll([...?download._where((episode) => !known.contains((episode.season, episode.number)))?.files]);
      known.addAll([for (final episode in download.episodes) (episode.season, episode.number)]);
    }
    return files.isEmpty ? null : Download(files, isCut: downloads.any((download) => download.isCut));
  }

  /// All that there is of one episode is known.
  Download get _complete => Download(files);

  /// Whether it can have come to its end when nothing is heard of it any more. One in the middle of it, or that was not
  /// moving, was rather taken back, or pushed out of a full list.
  bool canBeOver(DateTime now) => files.any(
    (file) =>
        file.stage == DownloadStage.importing ||
        (file.stage == DownloadStage.loading &&
            (file.size == 0 || file.left < file.size) &&
            (file.arrivesAt == null || file.arrivesAt!.difference(now) <= importLimit)),
  );

  /// Whether nobody would see a difference to [other].
  bool isLike(Download? other) =>
      other != null &&
      isCut == other.isCut &&
      files.length == other.files.length &&
      files.indexed.every((file) => file.$2._look == other.files[file.$1]._look);
}

/// Tells about when a download is in the library, and keeps to it. The guess of whatever downloads it is another one each
/// time, and nobody can plan with a time that jumps.
class ArrivalTimes {
  ArrivalTimes(this._now);

  final DateTime Function() _now;

  final _estimates = <String, _Estimate>{};

  /// Since when each is known to be here as a whole. How long it has been before that nobody says.
  final _whole = <String, DateTime>{};

  /// What an answer says of [download] just now.
  Download tell(Download download) {
    final now = _now();
    return Download([for (final file in download.files) _tellFile(file, now: now)], isCut: download.isCut);
  }

  ComingFile _tellFile(ComingFile file, {required DateTime now}) {
    if (file.stage == DownloadStage.importing) {
      _estimates.remove(file.id);
      final since = _whole[file.id] ??= now;
      final ready = since.add(importTime);
      return file._with(
        completedAt: since,
        arrivesAt: ready.isAfter(now) ? ready : null,
        isLate: now.difference(since) > importLimit,
      );
    }

    _whole.remove(file.id);
    if (!file._hasGuess) {
      _estimates.remove(file.id);
      return file;
    }

    final estimate = _estimates[file.id] ??= _Estimate();
    final arrival = estimate.update(file, now: now);
    return file._with(arrivesAt: arrival.isAfter(now) ? arrival : null);
  }
}

/// A second look at the same figures from Seerr is neither a new guess nor confirmation of a change of speed.
class _Estimate {
  (DownloadStage, int, int, Duration?)? _sample;
  DateTime? _told;
  int _direction = 0;
  bool _reversing = false;

  DateTime update(ComingFile file, {required DateTime now}) {
    final sample = (file.stage, file.size, file.left, file.timeLeft);
    final told = _told;
    if (told != null && _sample == sample) {
      return told;
    }
    _sample = sample;
    final guess = now.add(file.timeLeft! + importTime);
    if (told == null || !told.isAfter(now)) {
      _direction = 0;
      _reversing = false;
      return _told = guess;
    }

    final change = guess.difference(told);
    final left = told.difference(now);
    final near = left < nearArrival || guess.difference(now) < nearArrival;
    final small = near
        ? change.abs() < const Duration(minutes: 1)
        : change.abs() <= arrivalMargin || change.abs() <= left * arrivalSlack;
    if (small) {
      _reversing = false;
      return told;
    }

    // Take the first correction. Before going back the other way, wait for a second distinct reading.
    final direction = change.isNegative ? -1 : 1;
    if (near && direction == -_direction && !_reversing) {
      _reversing = true;
      return told;
    }
    _reversing = false;
    _direction = direction;
    return _told = guess;
  }
}
