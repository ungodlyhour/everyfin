import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import 'download.dart';
import 'outside_item.dart';

/// How it stands with a title or a season, in one quality.
enum Standing {
  free,
  declined,
  failed,
  waiting,
  approved,
  loading,
  partlyThere,
  there,
  blocked;

  /// Whether it can be another one any moment without anybody here doing something.
  bool get isUnderWay => this == waiting || this == approved || this == loading;
}

enum RequestStatus { waiting, approved, declined, failed, finished }

class TitleRequest {
  const TitleRequest({
    required this.id,
    required this.title,
    required this.status,
    required this.is4k,
    required this.askerId,
    required this.askerName,
    this.askerMail,
    required this.askedAt,
    required this.changedAt,
    this.seasons = const [],
  });

  final int id;
  final OutsideRef title;
  final RequestStatus status;
  final bool is4k;

  /// Not the id on our server.
  final int askerId;

  /// Empty when nobody says.
  final String askerName;

  /// Only for whoever decides.
  final String? askerMail;
  final DateTime askedAt;

  /// When it was decided, or arrived.
  final DateTime changedAt;
  final List<int> seasons;

  /// Another service can have its number for something else.
  ({int id, DateTime askedAt}) get key => (id: id, askedAt: askedAt);

  bool isSame(TitleRequest other) => key == other.key;

  /// A list or a title may still have the request from before more seasons were added.
  bool confirms(TitleRequest sent) =>
      isSame(sent) &&
      !changedAt.isBefore(sent.changedAt) &&
      (status == RequestStatus.declined || sent.seasons.every(seasons.contains));
}

/// How it stands with a title in one quality, as far as the last answer said. Lists say less than the page of a title:
/// they leave [requests] and [seasons] empty.
class Report {
  const Report({
    this.standing = Standing.free,
    this.download,
    this.requests = const [],
    this.seasons = const {},
    this.serverId,
    this.isAvailableOrBlockedInSeerr,
    this.lastArrival,
    this.endedAt,
  });

  final Standing standing;
  final Download? download;

  /// Whether at least some of it is.
  bool get isThere => standing == Standing.there || standing == Standing.partlyThere;

  /// Newest first, of everybody.
  final List<TitleRequest> requests;

  /// By number. A season that is missing here is free.
  final Map<int, Standing> seasons;

  /// Which item of our server it is, as far as the service knows.
  final String? serverId;

  /// Only when the plugin reports a separate library for Seerr. Declining a film could clear that status there.
  final bool? isAvailableOrBlockedInSeerr;

  /// When a season of it was last complete.
  final DateTime? lastArrival;

  /// When a download that could have ended disappeared from this quality while the page was open.
  final DateTime? endedAt;

  Report _after(Report previous, DateTime now) {
    if (standing != Standing.approved) {
      return this;
    }
    final ended = switch (previous) {
      Report(standing: Standing.loading, download: final download?) when download.canBeOver(now) =>
        download.firstComplete ?? now,
      _ => previous.endedAt,
    };
    return ended == null || now.difference(ended) > importLimit
        ? this
        : _with(download: download, seasons: seasons, endedAt: ended);
  }

  /// The same with what is known of its download by now.
  Report withDownload(Download? download) => _with(download: download, seasons: seasons);

  Report _having(Iterable<int> numbers) => _with(
    download: download,
    seasons: {
      ...seasons,
      for (final number in numbers)
        if (seasons[number] != Standing.partlyThere) number: Standing.there,
    },
  );

  Report _with({
    required Download? download,
    required Map<int, Standing> seasons,
    String? serverId,
    DateTime? endedAt,
  }) => Report(
    standing: standing,
    download: download,
    requests: requests,
    seasons: seasons,
    serverId: serverId ?? this.serverId,
    isAvailableOrBlockedInSeerr: isAvailableOrBlockedInSeerr,
    lastArrival: lastArrival,
    endedAt: endedAt ?? this.endedAt,
  );
}

/// A card can open the 4K copy even when only some episodes are here.
Report summarize(Report normal, Report in4k) {
  if (!in4k.isThere) {
    return normal;
  }
  if (normal.standing == Standing.free) {
    return in4k;
  }
  if (normal.isThere || normal.serverId != null || in4k.serverId == null) {
    return normal;
  }

  return normal._with(download: normal.download, seasons: normal.seasons, serverId: in4k.serverId);
}

/// A line in a list of requests.
typedef RequestEntry = ({TitleRequest request, Report report});

extension RequestStanding on RequestEntry {
  /// How it stands with what was asked for, which of a series can be less than there is of it.
  Standing get standing {
    final (:request, :report) = this;
    final seasons = [for (final number in request.seasons) report.seasons[number]];
    final isLoading = seasons.isEmpty ? report.download != null : seasons.contains(Standing.loading);
    return switch (request.status) {
      _ when seasons.isEmpty && report.standing == Standing.there => Standing.there,
      RequestStatus.waiting => Standing.waiting,
      RequestStatus.declined => Standing.declined,
      RequestStatus.failed => Standing.failed,
      RequestStatus.finished => Standing.there,
      RequestStatus.approved when seasons.isNotEmpty && seasons.every((season) => season == Standing.there) =>
        Standing.there,
      RequestStatus.approved when _hasCome => Standing.there,
      RequestStatus.approved => isLoading ? Standing.loading : Standing.approved,
    };
  }

  Duration? refreshAfter(DateTime now) => switch (standing) {
    Standing.loading => titleRefresh,
    _ when request.status == RequestStatus.waiting => requestRefresh,
    Standing.approved => now.difference(request.changedAt) > searchTime ? searchRefresh : requestRefresh,
    _ => null,
  };

  /// Of what was asked for alone.
  Download? get download => request.seasons.isEmpty ? report.download : report.download?.ofSeasons(request.seasons);

  /// Older versions of the service leave a request for seasons approved once they are there. That the series is complete
  /// says nothing about specials, nor about a season that was approved since.
  bool get _hasCome =>
      report.standing == Standing.there &&
      !request.seasons.contains(specialsSeason) &&
      !(report.lastArrival?.isBefore(request.changedAt) ?? false);
}

/// A card, and how it stands with it.
typedef OutsideCard = ({BaseItemDto item, Report report});

/// A series Sonarr finds by its name.
typedef SeriesMatch = ({int number, String name, int? year, String? overview});

/// When there is something of a title to be had at all, as far as anybody knows. All of these are days.
class Outlook {
  const Outlook({this.homeDay, this.cinemaDay, this.episodes = const []});

  /// The first on which a film can be watched at home, wherever that is.
  final DateTime? homeDay;

  /// The first on which it is in cinemas.
  final DateTime? cinemaDay;

  /// On which episodes of a series come out, as far as the service says so: the first of each season, and the next one.
  final List<({int season, DateTime day})> episodes;

  /// The next one, from [today] on. Of a series that of its [seasons], or of any without them.
  DateTime? nextDay({required DateTime today, List<int> seasons = const []}) {
    final days = [
      ?homeDay ?? cinemaDay,
      for (final (:season, :day) in episodes)
        if (seasons.isEmpty || seasons.contains(season)) day,
    ].where((day) => !day.isBefore(_startOf(today)));
    return days.isEmpty ? null : days.reduce((one, other) => one.isBefore(other) ? one : other);
  }

  /// Whether a film is only to be seen in cinemas so far, and nobody knows until when. Of an older one the day is just
  /// missing.
  bool isInCinemas(DateTime today) =>
      homeDay == null && cinemaDay != null && !cinemaDay!.isAfter(today) && today.difference(cinemaDay!) < cinemaLimit;

  static DateTime _startOf(DateTime time) => DateTime(time.year, time.month, time.day);
}

/// Everything the page of a title shows.
class OutsideTitle {
  OutsideTitle({
    required this.item,
    this.normal = const Report(),
    this.in4k = const Report(),
    this.seasons = const [],
    this.outlook = const Outlook(),
    this.collection,
    this.isMatched = true,
    this.isAnswered = true,
    this.inLibrary,
    this.canBeKept = false,
  });

  /// Filled the way the server fills its own, with cast, genres and trailers.
  final BaseItemDto item;
  final Report normal;
  final Report in4k;

  /// Those that can exist on this server: with episodes, and specials only where it takes them. Specials come last.
  final List<BaseItemDto> seasons;

  final Outlook outlook;

  /// The number of the collection a film belongs to.
  final int? collection;

  /// Whether its number at TheTVDB is known, by which Sonarr gets a series. Otherwise whoever asks says which one it is.
  final bool isMatched;

  /// Whether the service said all of this now. Otherwise it could not, and there is only what our library has.
  final bool isAnswered;

  /// Our own item, when this person can see it. Its page opens instead.
  final BaseItemDto? inLibrary;

  /// Whether our server may have titles that this person does not see.
  final bool canBeKept;

  /// Whether it is on our server, but not for this person.
  bool get isKept {
    final Report(:isThere, :serverId) = summarize(normal, in4k);
    return canBeKept && inLibrary == null && isThere && serverId != null;
  }

  /// The same for one of its seasons.
  bool isSeasonKept(int? number, {required bool is4k}) =>
      isKept && report(is4k: is4k).seasons[number] == Standing.there;

  Report report({required bool is4k}) => is4k ? in4k : normal;

  /// The episodes that are on their way, each in the ordinary version or else in 4K. What nobody wants any more can still
  /// be loading.
  late final Download? coming = Download.joinEpisodes([
    for (final Report(:standing, :isThere, :download) in [normal, in4k])
      if (standing.isUnderWay || isThere) ?download,
  ]);

  /// Whether any of it can stand otherwise any moment without anybody here doing something. Once it is in the library, that
  /// is up to our own page.
  bool get isUnderWay =>
      inLibrary == null &&
      (coming != null ||
          [normal, in4k].any((report) => [report.standing, ...report.seasons.values].any((one) => one.isUnderWay)));

  /// Seerr can mark it available before the library can open it.
  bool get awaitsLibrary =>
      inLibrary == null && [normal, in4k].any((report) => report.isThere && report.serverId == null);

  /// The last answer may still be about an earlier request or other seasons.
  bool stillWaitingFor(TitleRequest sent) {
    final answer = report(is4k: sent.is4k);
    if (inLibrary != null || answer.standing == Standing.blocked) {
      return false;
    }

    final open = sent.seasons.isEmpty
        ? _isOpen(answer.standing)
        : sent.seasons.any((number) => _isOpen(answer.seasons[number]));
    return open && !answer.requests.any((request) => request.confirms(sent));
  }

  Duration? refreshAfter(DateTime now, {TitleRequest? pending}) {
    if (inLibrary != null) {
      return null;
    }
    if (awaitsLibrary || coming != null || normal.endedAt != null || in4k.endedAt != null) {
      return titleRefresh;
    }
    var after = pending != null && stillWaitingFor(pending) ? requestRefresh : null;
    for (final report in [normal, in4k]) {
      final states = [report.standing, ...report.seasons.values];
      if (states.contains(Standing.loading)) {
        return titleRefresh;
      }
      if (states.contains(Standing.waiting)) {
        after = requestRefresh;
      }
      if (states.contains(Standing.approved)) {
        after ??= searchRefresh;
        final approved = report.requests.where((request) => request.status == RequestStatus.approved);
        if (approved.isEmpty || approved.any((request) => now.difference(request.changedAt) <= searchTime)) {
          after = requestRefresh;
        }
      }
    }
    return after;
  }

  /// The same with what is known of both downloads by now.
  OutsideTitle withDownloads({required Download? normal, required Download? in4k}) => OutsideTitle(
    item: item,
    normal: this.normal.withDownload(normal),
    in4k: this.in4k.withDownload(in4k),
    seasons: seasons,
    outlook: outlook,
    collection: collection,
    isMatched: isMatched,
    inLibrary: inLibrary,
    canBeKept: canBeKept,
  );

  /// With our own item for it, and the numbers of the seasons we have. The service can be behind on those, but it knows
  /// best when only some episodes are there.
  OutsideTitle foundAs(
    BaseItemDto? ours, {
    Iterable<int> ownSeasons = const [],
    bool canBeKept = false,
    (OutsideTitle, DateTime)? previous,
  }) {
    Report follow(Report report, {required bool is4k}) => switch (previous) {
      (final shown, final now) when ours == null => report._after(shown.report(is4k: is4k), now),
      _ => report,
    };
    return OutsideTitle(
      item: item,
      normal: follow(normal._having(ownSeasons), is4k: false),
      in4k: follow(in4k, is4k: true),
      seasons: seasons,
      outlook: outlook,
      collection: collection,
      isMatched: isMatched,
      isAnswered: isAnswered,
      inLibrary: ours,
      canBeKept: canBeKept,
    );
  }

  /// The seasons that can be asked for.
  List<int> openSeasons({required bool is4k}) => [
    for (final season in seasons)
      if (_isOpen(report(is4k: is4k).seasons[season.indexNumber])) season.indexNumber!,
  ];

  static bool _isOpen(Standing? standing) =>
      standing == null || standing == Standing.free || standing == Standing.declined;
}

/// How much more someone may ask for: films, or seasons.
class Allowance {
  const Allowance({this.limit, this.used = 0, this.days, this.nextOn});

  /// Null for as many as they like.
  final int? limit;
  final int used;

  /// Over how many days it is counted, back from now. Null for ever.
  final int? days;

  /// When it is used up, the day the next one is possible.
  final DateTime? nextOn;

  int? get left => switch (limit) {
    null => null,
    final limit => used < limit ? limit - used : 0,
  };

  bool allows(int count) => left == null || count <= left!;
}
