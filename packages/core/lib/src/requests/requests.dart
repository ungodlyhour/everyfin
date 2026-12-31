import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../constants.dart';
import '../language/language.dart';
import '../library/item_source.dart';
import '../library/paged_list.dart';
import '../library/shelf.dart';
import '../observable.dart';
import '../portions.dart';
import '../ports.dart';
import '../preferences.dart';
import 'download.dart';
import 'outside_item.dart';
import 'own_requests.dart';
import 'seerr_client.dart';
import 'seerr_connection.dart';
import 'standing.dart';
import 'title_cards.dart';

/// Whose requests a list is about.
enum RequestFilter {
  waiting,
  all,
  own;

  /// The lists there are for someone.
  static List<RequestFilter> of(SeerrPerson? person) => [
    for (final filter in values)
      if (filter.allows(person)) filter,
  ];

  bool allows(SeerrPerson? person) => switch (this) {
    waiting => person?.canDecide ?? false,
    all => person?.canSeeOthers ?? false,
    own => true,
  };
}

const _kinds = {BaseItemKind.movie: OutsideKind.film, BaseItemKind.series: OutsideKind.series};

/// Numbers count only until another service answers.
typedef _RequestKey = ({int id, DateTime askedAt});

/// What can be found by its name.
const _named = {..._kinds, BaseItemKind.person: OutsideKind.person};

/// What someone can ask for, and how it stands with it.
class Requests {
  Requests({
    required SeerrConnection connection,
    required JellyfinClient client,
    required Profile profile,
    required this.language,
    required this.now,
    required Logger logger,
    PersonPreferences? preferences,
  }) : _connection = connection,
       _client = client,
       _profile = profile,
       _logger = logger {
    own = OwnRequests(
      load: (start, limit) => _askForRequests(RequestFilter.own, start: start, limit: limit),
      withdrawn: (request) => _settled[request.key] == Standing.free,
      now: now,
      logger: logger,
      preferences: preferences,
    );
    connection.moves.listen((_) {
      _forget();
      acts.value++;
      unawaited(countWaiting());
    });
    connection.state.listen((state) {
      if (state != SeerrState.on) {
        _forget();
      }
    });
    connection.rights.listen((_) {
      if (!(connection.person?.canDecide ?? false)) {
        waiting.value = 0;
      }
      revision.value++;
    });
  }

  final SeerrConnection _connection;
  final JellyfinClient _client;
  final Profile _profile;

  /// Of the texts about titles. Its country decides which age ratings they have.
  final LanguageTag Function() language;
  final DateTime Function() now;
  final Logger _logger;

  /// Goes up whenever it stands differently with something.
  final revision = Observable(0);

  /// The first page, whether asked for by the list or by a row.
  late final OwnRequests own;

  int _firstTurn = 0;

  void _forget() {
    _firstTurn = ++_turn;
    _settled.clear();
    _reports.clear();
    _kept.clear();
    _changed.clear();
    waiting.value = 0;
    own.clear();
    revision.value++;
  }

  /// How many wait for an answer, for those who decide. Otherwise 0.
  final waiting = Observable(0);

  /// Goes up with everything someone here asked for, took back or decided, also when it was refused. And when another
  /// service answers from now on.
  final acts = Observable(0);

  /// An open page takes care of refreshing its title after a change, including one made from a menu.
  final _pagesOf = <OutsideRef, Set<void Function(OutsideRef, TitleRequest?)>>{};

  void Function() watchTitle(OutsideRef title, void Function(OutsideRef, TitleRequest?) refresh) {
    final pages = _pagesOf[title] ??= {};
    pages.add(refresh);
    return () {
      pages.remove(refresh);
      if (pages.isEmpty) {
        _pagesOf.remove(title);
      }
    };
  }

  /// What became of those that waited until someone here decided or took them back, which a list on its way may not know
  /// yet. Null where someone else was quicker.
  final _settled = <_RequestKey, Standing?>{};

  final _reports = <String, Report>{};

  /// Whether our server keeps something from this person, by [_keptKey]. The two versions of a film can be two items there.
  final _kept = <String, bool>{};

  /// Goes up with every change someone makes here, so that an answer from before it can be told.
  int _turn = 0;
  final _changed = <String, int>{};

  /// What this person may do, while that is asked for again.
  Future<void>? _rights;

  /// Those on their way. Several parts of a page can want the same one, which is long.
  final _titles = <(OutsideRef, int, LanguageTag), Future<OutsideTitle>>{};

  /// The same for pages of requests. After a decision every list of them wants the newest.
  final _pages = <(RequestFilter, int, int, int), Future<({List<RequestEntry> items, int total})>>{};

  late final _arrivals = ArrivalTimes(now);

  /// The collection each known film belongs to.
  final _collections = <OutsideRef, int?>{};

  final _outlooks = <OutsideRef, Outlook>{};
  final _seasons = <OutsideRef, List<BaseItemDto>>{};

  /// By which our own series are known outside.
  final _numbers = <String, int>{};

  /// Of titles that someone asked for, for lists that have only their numbers.
  late final cards = TitleCards(
    language: language,
    load: (title) async => (await _getTitle(title)).item,
    logger: _logger,
  );

  /// As far as anything has said so.
  Report reportOf(BaseItemDto item) => _reports[item.id] ?? const Report();

  /// When something of [request] comes out, if that is still ahead. Only known once its card is.
  DateTime? nextDayOf(TitleRequest request) =>
      _outlooks[request.title]?.nextDay(today: now(), seasons: request.seasons);

  /// The seasons that [request] is about, as far as anybody knows them. Only known once its card is.
  List<BaseItemDto> seasonsOf(TitleRequest request) => [
    for (final season in _seasons[request.title] ?? const <BaseItemDto>[])
      if (request.seasons.contains(season.indexNumber)) season,
  ];

  /// How many episodes those have together. Null for a film, and while one of them is unknown.
  int? episodesOf(TitleRequest request) {
    final seasons = seasonsOf(request);
    return seasons.isEmpty || seasons.length < request.seasons.length
        ? null
        : seasons.fold<int>(0, (sum, season) => sum + season.childCount!);
  }

  /// Whether [item] is on our server, but not for this person. Null as long as nobody knows.
  bool? isKept(BaseItemDto item) => _isKept(reportOf(item), item.id!);

  /// The same for what was asked for, in the quality that was.
  bool? isRequestKept(RequestEntry entry) {
    final (:request, :report) = entry;
    return entry.standing == Standing.there
        ? _isKept(report, outsideId(request.title.kind, request.title.number))
        : false;
  }

  bool? _isKept(Report report, String id) => _canBeKept && report.isThere ? _kept[_keptKey(report, id)] : false;

  /// What the service does not know on our server is only known by the [id] of its card.
  static String _keptKey(Report report, String id) => report.serverId ?? id;

  bool get _canBeKept => _profile.policy?.hidesAnything ?? false;

  SeerrPerson? get person => _connection.person;

  /// Whether some seasons of a series can come without the others.
  bool get takesSingleSeasons => _connection.facts?.takesSingleSeasons ?? true;

  bool canAsk(BaseItemDto item, {bool is4k = false}) => switch (item.outside) {
    (:final kind, number: _) => _canAsk(kind, is4k: is4k),
    null => false,
  };

  bool mayRequest(OutsideKind kind) =>
      _connection.state.value == SeerrState.on && (_canAsk(kind, is4k: false) || _canAsk(kind, is4k: true));

  bool get mayRequestAnything => _kinds.values.any(mayRequest);

  bool canRequest(BaseItemDto item) =>
      _connection.state.value == SeerrState.on &&
      const {Standing.free, Standing.declined}.contains(reportOf(item).standing) &&
      (canAsk(item) || canAsk(item, is4k: true));

  bool _canAsk(OutsideKind kind, {required bool is4k}) {
    final facts = _connection.facts;
    final has4k = kind == OutsideKind.film ? facts?.hasFilms4k : facts?.hasSeries4k;
    return (!is4k || (has4k ?? false)) && (_connection.person?.canAsk(kind, is4k: is4k) ?? false);
  }

  /// The row below what the library has. Null for a library of neither films nor series, and when not connected.
  Shelf? newSearchShelf(String term, {required List<Shelf> above, BaseItemDto? library}) {
    final rows = [
      for (final shelf in above)
        if (shelf.all?.kinds.any(_named.containsKey) ?? false) shelf,
    ];
    final kinds = library == null
        ? _named.values
        : [for (final row in rows) ...row.all!.kinds.map((kind) => _kinds[kind]).nonNulls];
    final isShown = SeerrState.connected.contains(_connection.state.value);
    return isShown && kinds.isNotEmpty
        ? _newRow(
            id: ['outside', term, ?library?.id].join(' '),
            kind: ShelfKind.notInLibrary,
            open: () async => _openSearch(term, rows: rows, kinds: {...kinds}),
          )
        : null;
  }

  /// Nothing is called missing that our own server could not look up. What it has but keeps from this person is in here
  /// too, because it is in none of the rows above.
  Future<PagedList<BaseItemDto>> _openSearch(
    String term, {
    required List<Shelf> rows,
    required Set<OutsideKind> kinds,
  }) async {
    await Future.wait([for (final row in rows) row.ensure()]);
    if (rows.map((row) => row.failure.value).nonNulls.firstOrNull case final failure?) {
      throw failure;
    }

    final ours = {
      for (final row in rows)
        for (final item in row.items.value ?? const <BaseItemDto>[]) (kind: _named[item.type], number: item.tmdbNumber),
    };
    bool isElsewhere(OutsideCard card) => kinds.contains(card.item.outside!.kind) && !ours.contains(card.item.outside);
    return _newList(
      SeerrList.search(term),
      onCards: (cards) => _findKept(cards.where(isElsewhere).map((card) => card.report)),
      isWanted: (card) => isElsewhere(card) && (_isMissing(card) || isKept(card.item) != false),
    );
  }

  static bool _isMissing(OutsideCard card) => card.report.standing != Standing.blocked && !card.report.isThere;

  /// Without repeats, and without what the owner wants left out.
  PagedList<BaseItemDto> newList(SeerrList list) => _newList(
    list,
    onCards: (cards) => _followKept(cards.map((card) => card.report)),
    isWanted: (card) {
      final (standing, facts) = (card.report.standing, _connection.facts);
      return !(card.item.type == BaseItemKind.person ||
          standing == Standing.blocked ||
          ((facts?.hidesThere ?? false) && card.report.isThere) ||
          ((facts?.hidesRequested ?? false) && standing.isUnderWay));
    },
  );

  /// Waits for [onCards] before it asks what is wanted.
  PagedList<BaseItemDto> _newList(
    SeerrList list, {
    required FutureOr<void> Function(List<OutsideCard> cards) onCards,
    required bool Function(OutsideCard card) isWanted,
  }) => PagedList(
    pageSize: shelfLimit,
    load: _Gathering((page) async {
      final isForeign = _isForeign(list);
      final (:cards, :pages) = await _getCards(list, page: page);
      await onCards(cards);
      final wanted = [...cards.where(isWanted)];
      return (cards: await isForeign ? await _translate(wanted) : wanted, pages: pages);
    }).load,
  );

  /// Whether [list] comes in another language than everything else here.
  Future<bool> _isForeign(SeerrList list) async {
    if (list.takesLanguage) {
      return false;
    }

    LanguageTag? own;
    try {
      own = await _connection.runWithoutPictures((service) => service.getLanguage(_connection.person!.id));
    } on Exception catch (error) {
      _logger.debug('Nobody knows which language they have chosen there: $error');
    }
    final theirs = own ?? _connection.facts?.language;
    return theirs != null && !SeerrClient.isSameLanguage(theirs, language());
  }

  /// The same titles with their names, texts and pictures in our language. Each of them is a question of its own. Once
  /// none can be had, the rest stays as it is.
  Future<List<OutsideCard>> _translate(List<OutsideCard> foreign) async {
    final translated = <OutsideCard>[];
    for (final some in portionsOf(foreign, titlesAtOnce)) {
      final items = await Future.wait(some.map((card) => cards.get(card.item.outside!)));
      if (items.every((item) => item.name == null)) {
        break;
      }

      translated.addAll([
        for (final (index, item) in items.indexed)
          item.name == null ? some[index] : (item: item, report: some[index].report),
      ]);
    }
    return [...translated, ...foreign.skip(translated.length)];
  }

  Future<({List<OutsideCard> cards, int pages})> _getCards(SeerrList list, {required int page}) async {
    final asked = _turn;
    final answer = await _connection.run((service) => service.getCards(list, page: page, language: language()));
    _learn(answer.cards, asked: asked);
    return answer;
  }

  /// Finds out what our server keeps from this person of what [reports] are about. For someone who sees everything nobody
  /// is asked.
  Future<void> _findKept(Iterable<Report> reports) async {
    final ids = {
      if (_canBeKept)
        for (final report in reports)
          if (report.isThere) ?report.serverId,
    };
    if (ids.isEmpty) {
      return;
    }

    final seen = await _findSeen([...ids]);
    _noteKept({for (final id in ids) id: !seen.contains(id)});
  }

  /// The same for what is on the screen meanwhile.
  void _followKept(Iterable<Report> reports) => unawaited(
    _findKept(reports).onError<Exception>((error, _) => _logger.debug('Nobody knows what is kept from them: $error')),
  );

  Future<Set<String>> _findSeen(List<String> ids) async {
    final source = ItemSource(_client, fields: const [ItemFields.parentId]);
    final listed = await source.getInOrder(ids);
    if (_profile.policy?.libraryLimit == null) {
      return {for (final item in listed) item.id!};
    }

    // What is in one folder is in one library, so the first of each speaks for all.
    final folders = <String, List<String>>{};
    for (final item in listed) {
      (folders[item.parentId ?? item.id!] ??= []).add(item.id!);
    }
    final seen = <String>{};
    for (final some in portionsOf([...folders.values], titlesAtOnce)) {
      final hidden = await Future.wait(some.map((ids) => source.isHidden(ids.first)));
      seen.addAll([
        for (final (index, ids) in some.indexed)
          if (!hidden[index]) ...ids,
      ]);
    }
    return seen;
  }

  void _noteKept(Map<String, bool> kept) {
    final hasChanged = kept.entries.any((entry) => _kept[entry.key] != entry.value);
    _kept.addAll(kept);
    if (hasChanged) {
      revision.value++;
    }
  }

  /// A row of titles loads when someone gets there. One of names to choose from, such as genres, loads at once and is
  /// left out when they cannot be had.
  Shelf newShelf(DiscoverRow row) {
    final (:id, :kind, :name, :list) = row;
    return list == null
        ? Shelf(
            id: 'outside $id',
            kind: kind,
            logger: _logger,
            load: () => _connection.run((service) => service.getSubjects(_subjects[kind]!, language: language())),
          )
        : _newRow(id: 'outside $id', kind: kind, name: name, open: () async => newList(list));
  }

  static const _subjects = {
    ShelfKind.filmGenres: OutsideKind.filmGenre,
    ShelfKind.seriesGenres: OutsideKind.seriesGenre,
    ShelfKind.studios: OutsideKind.studio,
    ShelfKind.networks: OutsideKind.network,
  };

  /// The start of a list. It opens anew whenever the row loads.
  Shelf _newRow({
    required String id,
    required ShelfKind kind,
    String? name,
    required Future<PagedList<BaseItemDto>> Function() open,
  }) {
    late PagedList<BaseItemDto> list;
    return Shelf(
      id: id,
      kind: kind,
      name: name,
      logger: _logger,
      isLazy: true,
      limit: shelfLimit,
      whole: () => list,
      load: () async => (list = await open()).take(shelfLimit),
    );
  }

  /// With our own item for it, which Seerr may not know. A card has the name already, so our server is asked beside it,
  /// and what is in the library is found without Seerr as well. A page that has [shown] it already keeps what is on it then.
  Future<OutsideTitle> getTitle(BaseItemDto item, {OutsideTitle? shown}) async {
    final asked = {if (item.name case final name?) name: _findByName(name, item)..ignore()};
    if (_connection.person != null && !canAsk(item)) {
      _followRights();
    }
    final before = own.entries;
    final OutsideTitle title;
    try {
      title = await _getTitle(item.outside!);
    } on Exception {
      final ours = asked.isEmpty ? null : await findInLibrary(item, asked: asked);
      if (ours == null) {
        rethrow;
      }

      return OutsideTitle(
        item: shown?.item ?? item,
        normal: reportOf(item),
        seasons: shown?.seasons ?? const [],
        isAnswered: false,
        inLibrary: ours,
      );
    }

    final found = title.foundAs(
      await findInLibrary(title.item, asked: asked),
      canBeKept: _canBeKept,
      previous: shown == null ? null : (shown, now()),
    );
    _updateOwn(before, found);

    return found;
  }

  /// A title page may be the first to hear that a request has arrived.
  void _updateOwn(List<RequestEntry> before, OutsideTitle title) {
    final entries = own.entries;
    final changes = <int, RequestEntry>{};
    for (final (index, entry) in entries.indexed) {
      if (entry.request.title != title.item.outside || !before.contains(entry)) {
        continue;
      }

      final report = title.report(is4k: entry.request.is4k);
      for (final request in report.requests) {
        if (!request.isSame(entry.request) || !_isOwn(request)) {
          continue;
        }

        final latest = (request: request, report: report);
        final changed =
            latest.standing != entry.standing ||
            !_isAlike(latest.download, entry.download) ||
            report.serverId != null && report.serverId != entry.report.serverId;
        if (changed && !request.changedAt.isBefore(entry.request.changedAt)) {
          changes[index] = latest;
        }
      }
    }
    if (changes.isNotEmpty) {
      own.replace([for (final (index, entry) in entries.indexed) changes[index] ?? entry]);
    }
  }

  /// Who could not ask for anything may have been given the right since.
  void _followRights() => _rights ??= _connection
      .refreshPerson()
      .onError<Exception>((error, _) => _logger.debug('Nobody knows what they may do now: $error'))
      .whenComplete(() => _rights = null);

  Future<OutsideTitle> _getTitle(OutsideRef title) {
    final tag = language();
    final question = (title, _turn, tag);
    // Unawaited, because it would wait for itself.
    return _titles[question] ??= _askForTitle(title, tag).whenComplete(() => unawaited(_titles.remove(question)));
  }

  Future<OutsideTitle> _askForTitle(OutsideRef title, LanguageTag tag) async {
    final asked = _turn;
    final known = await _connection.run(
      (service) => service.getTitle(
        title,
        language: tag,
        hasSpecials: _connection.facts?.hasSpecials ?? false,
        // Beside this it may be asked what they may see.
        viewer: () async {
          await _rights;
          return _connection.person;
        },
      ),
    );
    if (tag != language() || asked < _firstTurn) {
      return known;
    }

    final answer = known.withDownloads(normal: _tell(known.normal).download, in4k: _tell(known.in4k).download);
    _learn([(item: answer.item, report: summarize(answer.normal, answer.in4k))], asked: asked, isWhole: true);
    _collections[title] = answer.collection;
    _outlooks[title] = answer.outlook;
    _seasons[title] = answer.seasons;
    return answer;
  }

  /// With about when it is in the library.
  Report _tell(Report report) => switch (report.download) {
    final Download download => report.withDownload(_arrivals.tell(download)),
    null => report,
  };

  /// Someone from a cast. One of ours when the library has them: their page then takes the place of this one.
  Future<BaseItemDto> getPerson(BaseItemDto person) async {
    final outside = _connection.run((service) => service.getPerson(person.outside!.number, language: language()))
      ..ignore();
    return await findInLibrary(person) ?? await outside;
  }

  /// A request can be for another copy of a film than the first one a search finds.
  Future<BaseItemDto?> findArrival(RequestEntry entry) async {
    final id = entry.report.serverId;
    final BaseItemDto? item;
    if (id != null) {
      item = await _getOurs(id);
    } else {
      final card = await cards.get(entry.request.title);
      if (card.name == null) {
        return null;
      }

      final found = await findInLibrary(card);
      if (found?.id == null) {
        return null;
      }

      item = _canBeKept ? await _getOurs(found!.id!) : found;
    }
    if (item == null ||
        item.playAccess == PlayAccess.none ||
        item.isPlaceHolder == true ||
        item.locationType == LocationType.virtual ||
        item.id == null) {
      return null;
    }

    if (entry.request.title.kind == OutsideKind.film) {
      return item.type == BaseItemKind.movie ? item : null;
    }

    if (item.type != BaseItemKind.series || item.childCount == 0) {
      return null;
    }

    final seasons = await _getOwnSeasons(item.id!);
    return seasons.isNotEmpty && entry.request.seasons.every(seasons.contains) ? item : null;
  }

  /// Our own item for a title or person from outside, if this person can see it. Names that were [asked] for already are
  /// not asked for again.
  Future<BaseItemDto?> findInLibrary(BaseItemDto item, {Map<String, Future<BaseItemDto?>> asked = const {}}) async {
    final ours = await _findOurs(item, asked: asked);
    final report = reportOf(item);
    if (_canBeKept && report.isThere && (ours != null || report.serverId != null)) {
      _noteKept({_keptKey(report, item.id!): ours == null});
    }
    return ours;
  }

  Future<BaseItemDto?> _findOurs(BaseItemDto item, {required Map<String, Future<BaseItemDto?>> asked}) async {
    // Our server may have it under the name from where it was made.
    for (final name in {?item.name, ?item.originalTitle}) {
      if (await (asked[name] ?? _findByName(name, item)) case final ours?) {
        return ours;
      }
    }

    // It can lack the number there.
    final id = reportOf(item).serverId;
    return id == null ? null : await _getOurs(id);
  }

  /// By itself, because a list has it also when this person does not see its library.
  Future<BaseItemDto?> _getOurs(String id) async {
    try {
      return await _client.library.getItem(itemId: id);
    } on RequestRejected catch (error) {
      if (error.statusCode != 404) {
        rethrow;
      }

      return null;
    }
  }

  Future<BaseItemDto?> _findByName(String name, BaseItemDto item) async {
    final found = await _client.library.getItems(
      searchTerm: name,
      recursive: true,
      includeItemTypes: [item.type!],
      fields: const [...cardFields, ItemFields.providerIds],
      enableImageTypes: cardImages,
      imageTypeLimit: 1,
      limit: searchLimit,
      enableTotalRecordCount: false,
    );
    return found.items.where((ours) => ours.tmdbNumber == item.outside!.number).firstOrNull;
  }

  /// Only one page per starting title. A recommendation must be both absent and open for a request.
  Future<List<BaseItemDto>> recommendations(OutsideRef? title) async {
    final list = title != null
        ? SeerrList.similarTo(title)
        : mayRequest(OutsideKind.film)
        ? SeerrList.popularFilms
        : SeerrList.popularSeries;
    final foreign = _isForeign(list);
    final answer = await _getCards(list, page: 1);
    final wanted = [
      for (final card in answer.cards)
        if (card.report.standing == Standing.free && card.report.serverId == null && canRequest(card.item)) card,
    ];
    return [for (final card in await foreign ? await _translate(wanted) : wanted) card.item];
  }

  Future<List<BaseItemDto>> missingSuggestions(List<BaseItemDto> titles) => _getMissing(titles);

  /// What is not in the library around a film, series, person or collection, also one from outside. Nothing is called
  /// missing that our own server could not look up.
  Future<List<BaseItemDto>> getMissingAround(BaseItemDto item) async {
    final number = await _findNumber(item);
    if (number == null) {
      return const [];
    }

    final asked = _turn;
    final cards = await _getAround(item, number);
    _learn(cards, asked: asked);
    final kind = _kinds[item.type];
    final seen = <String?>{if (kind != null) outsideId(kind, number)};
    return _getMissing([
      for (final card in cards)
        if (_isMissing(card) && seen.add(card.item.id)) card.item,
    ]);
  }

  /// The first of [titles] that our own server does not have either. Seerr does not know what is in a library it does not
  /// look at, or what came since it last looked.
  Future<List<BaseItemDto>> _getMissing(List<BaseItemDto> titles) async {
    final missing = <BaseItemDto>[];
    for (var start = 0; start < titles.length && missing.length < shelfLimit; start += titlesAtOnce) {
      final some = titles.skip(start).take(titlesAtOnce).toList();
      final ours = await Future.wait(some.map(findInLibrary));
      missing.addAll([
        for (final (index, title) in some.indexed)
          if (ours[index] == null) title,
      ]);
    }
    return missing.take(shelfLimit).toList();
  }

  Future<List<OutsideCard>> _getAround(BaseItemDto item, int number) async => switch (item.type) {
    BaseItemKind.movie => await _getAroundFilm((kind: OutsideKind.film, number: number)),
    BaseItemKind.series => await _getSimilar((kind: OutsideKind.series, number: number)),
    BaseItemKind.person => await _connection.run((service) => service.getCredits(number, language: language())),
    BaseItemKind.boxSet => await _getCollection(number),
    _ => const [],
  };

  Future<List<OutsideCard>> _getAroundFilm(OutsideRef film) async => [
    for (final cards in await Future.wait([_getCollectionOf(film), _getSimilar(film)])) ...cards,
  ];

  Future<List<OutsideCard>> _getCollectionOf(OutsideRef film) async {
    final collection = _collections.containsKey(film) ? _collections[film] : (await _getTitle(film)).collection;
    return collection == null ? const [] : await _getCollection(collection);
  }

  Future<List<OutsideCard>> _getCollection(int number) =>
      _connection.run((service) => service.getCollection(number, language: language()));

  Future<List<OutsideCard>> _getSimilar(OutsideRef title) async =>
      (await _getCards(SeerrList.similarTo(title), page: 1)).cards;

  /// Null when nobody is connected, or when our server does not know the number. Cards do not have it.
  Future<int?> _findNumber(BaseItemDto item) async => switch (item) {
    _ when _connection.state.value != SeerrState.on => null,
    BaseItemDto(:final outside?) => outside.number,
    BaseItemDto(providerIds: null, :final id?) => (await _client.library.getItem(itemId: id)).tmdbNumber,
    _ => item.tmdbNumber,
  };

  /// What more there is to ask for around a film or series of the library, and to decide: the seasons it lacks, or the
  /// film in 4K. Null when there can be nothing, or when its number is not known.
  Future<OutsideTitle?> getOutside(BaseItemDto ours) async {
    final kind = _kinds[ours.type];
    final number = kind == null ? null : await _findNumber(ours);
    if (kind == null || number == null) {
      return null;
    }

    final title = (kind: kind, number: number);
    if (kind == OutsideKind.series) {
      final answer = _getTitle(title)..ignore();
      final ownSeasons = await _getOwnSeasons(ours.id!);
      return (await answer).foundAs(ours, ownSeasons: ownSeasons);
    }

    final has4k = await _connection.runWithoutPictures(
      (_) async =>
          _canAsk(kind, is4k: true) ||
          (_connection.facts?.hasFilms4k ?? false) && (_connection.person?.canDecide ?? false),
    );
    return has4k ? (await _getTitle(title)).foundAs(ours) : null;
  }

  /// Those with something in them. For whoever wants to see what is missing, our server lists the others as well.
  Future<List<int>> _getOwnSeasons(String seriesId) async => [
    for (final season in (await _client.show.getSeasons(seriesId: seriesId, isMissing: false)).items)
      ?season.indexNumber,
  ];

  /// What is on its way for a series of ours. Null when that is nothing, or when its number is not known.
  Future<Download?> getComing(String seriesId) async {
    final number = _numbers[seriesId] ?? await _findNumber(BaseItemDto.of(id: seriesId));
    if (number == null) {
      return null;
    }

    _numbers[seriesId] = number;
    return (await _getTitle((kind: OutsideKind.series, number: number))).coming;
  }

  /// Pages sharing a limit ask once. A change while waiting needs a fresh answer afterwards.
  final _allowances = <OutsideKind, Future<Allowance>>{};

  Future<Allowance> getAllowance(OutsideKind kind) =>
      _allowances[kind] ??= _latestAllowance(kind).whenComplete(() => unawaited(_allowances.remove(kind)));

  Future<Allowance> _latestAllowance(OutsideKind kind) async {
    final asked = _turn;
    final allowance = await _askAllowance(kind);
    return asked == _turn ? allowance : _latestAllowance(kind);
  }

  /// Without an answer as many as they like, because the service itself refuses what is too much.
  Future<Allowance> _askAllowance(OutsideKind kind) async {
    final Allowance allowance;
    try {
      final (:films, :seasons) = await _connection.runWithoutPictures(
        (service) => service.getAllowances(_connection.person!.id),
      );
      allowance = kind == OutsideKind.film ? films : seasons;
    } on Exception catch (error) {
      _logger.debug('Nobody knows how many requests are left: $error');
      return const Allowance();
    }

    try {
      return allowance.left == 0 ? await _findNext(allowance, kind: kind) : allowance;
    } on Exception catch (error) {
      _logger.debug('Nobody knows when the next request is possible: $error');
      return allowance;
    }
  }

  /// The day enough of what was asked for no longer counts.
  Future<Allowance> _findNext(Allowance allowance, {required OutsideKind kind}) async {
    final Allowance(:limit, :used, :days) = allowance;
    if (days == null) {
      return allowance;
    }

    final entries = await newRequestList(RequestFilter.own).take(pageSize);
    final period = Duration(days: days);
    final since = now().subtract(period);
    final counted = [
      for (final (:request, report: _) in entries.reversed)
        if (request.title.kind == kind && request.status != RequestStatus.declined && request.askedAt.isAfter(since))
          request,
    ];
    var surplus = used - limit!;
    for (final request in counted) {
      surplus -= kind == OutsideKind.film ? 1 : request.seasons.length;
      if (surplus < 0) {
        return Allowance(limit: limit, used: used, days: days, nextOn: request.askedAt.add(period));
      }
    }
    return allowance;
  }

  /// What a series can be that the service could not match by itself.
  Future<List<SeriesMatch>> getMatches(OutsideTitle title) =>
      _connection.run((service) => service.getMatches(title.item.outside!.number));

  /// Completes when it is asked for, also by a press before this one of which the answer got lost.
  Future<void> ask(OutsideTitle title, {required bool is4k, List<int> seasons = const [], SeriesMatch? match}) async {
    cards.remember(title.item);
    try {
      await _change(
        title.item.outside!,
        (service) => _send(service, title, is4k: is4k, seasons: seasons, match: match),
      );
    } on Exception catch (error) {
      final refusal = switch (error) {
        SeerrRefused(reason: Refusal.taken) => Refusal.taken,
        ServerUnreachable(wasHeard: true) => Refusal.silent,
        _ => null,
      };
      if (refusal == null) {
        rethrow;
      }

      if (!await _isAskedFor(title, is4k: is4k, seasons: seasons)) {
        throw SeerrRefused(refusal);
      }
    }
  }

  /// More seasons go into their request that still waits, so that whoever decides sees one.
  Future<TitleRequest> _send(
    SeerrClient service,
    OutsideTitle title, {
    required bool is4k,
    required List<int> seasons,
    required SeriesMatch? match,
  }) async {
    final ref = title.item.outside!;
    final waiting = ref.kind == OutsideKind.series ? ownWaiting(title.report(is4k: is4k)) : null;
    if (waiting != null) {
      try {
        await _requireSame(service, waiting);
        final changed = await service.changeSeasons(waiting, {...waiting.seasons, ...seasons}.toList()..sort());
        _compare(changed, seasons);
        return changed;
      } on SeerrRefused catch (error) {
        if (error.reason != Refusal.decided && error.reason != Refusal.gone) {
          rethrow;
        }
      }
    }
    final sent = await service.ask(ref, is4k: is4k, seasons: seasons, match: match);
    _compare(sent, seasons);
    return sent;
  }

  /// It leaves out what someone else has asked for meanwhile, without a word.
  static void _compare(TitleRequest request, List<int> wanted) {
    final taken = wanted.where((number) => !request.seasons.contains(number)).length;
    if (taken > 0) {
      throw SeerrRefused(taken == wanted.length ? Refusal.nothingLeft : Refusal.partlyTaken);
    }
  }

  /// Whether they have a request for it that [before] did not have.
  Future<bool> _isAskedFor(OutsideTitle before, {required bool is4k, required List<int> seasons}) async {
    try {
      final asked = _turn;
      final after = await _getTitle(before.item.outside!);
      final known = before.report(is4k: is4k).requests;
      final report = after.report(is4k: is4k);
      for (final request in report.requests) {
        if (_isOwn(request) &&
            request.status != RequestStatus.declined &&
            (seasons.isEmpty ? !known.any(request.isSame) : seasons.every(request.seasons.contains))) {
          if (asked == _turn && !own.entries.any((entry) => request.isSame(entry.request))) {
            own.accepted((request: request, report: report));
          }
          return true;
        }
      }
      return false;
    } on Exception catch (error) {
      _logger.debug('Nobody knows whether it was asked for: $error');
      return false;
    }
  }

  bool _isOwn(TitleRequest request) => request.askerId == _connection.person?.id;

  /// The one of [report] this person can still take back.
  TitleRequest? ownWaiting(Report report) =>
      report.requests.where((request) => request.status == RequestStatus.waiting && _isOwn(request)).firstOrNull;

  /// Whether nobody has to decide on a request any more that a list still has as waiting.
  bool isSettled(TitleRequest request) => request.status == RequestStatus.waiting && _settled.containsKey(request.key);

  /// How it stands with what was asked for. Null as long as nobody knows what someone else decided.
  Standing? standingOf(RequestEntry entry) => isSettled(entry.request) ? _settled[entry.request.key] : entry.standing;

  Future<void> withdraw(TitleRequest request) =>
      _settle(request, (service) => service.withdraw(request.id), becomes: Standing.free);

  Future<void> decide(RequestEntry entry, {required bool isApproved}) {
    final (:request, :report) = entry;
    // Declining one for a film that is there after all, or blocked, would have it forget that.
    final isDone =
        report.isAvailableOrBlockedInSeerr ?? const {Standing.there, Standing.blocked}.contains(report.standing);
    return _settle(
      request,
      (service) => !isApproved && isDone && request.title.kind == OutsideKind.film
          ? service.withdraw(request.id)
          : service.decide(request.id, isApproved: isApproved),
      becomes: isApproved ? Standing.approved : Standing.declined,
    );
  }

  /// For when the title itself says that somebody else has decided [request], and lists still have it as waiting.
  void noteDecided(TitleRequest request) {
    if (_settled.containsKey(request.key)) {
      return;
    }

    _settled[request.key] = null;
    _askAnew();
  }

  Future<void> retry(TitleRequest request) => _change(request.title, (service) async {
    await _requireSame(service, request);
    await service.retry(request.id);
    return null;
  });

  /// Another service can have the number of [request] for something else. So once one has taken over, it is looked at
  /// there before anything is done to it.
  Future<void> _requireSame(SeerrClient service, TitleRequest request) async {
    if (_connection.moves.value == 0) {
      return;
    }

    final title = await service.getTitle(request.title, language: language());
    final known = title.report(is4k: request.is4k).requests;
    if (!known.any(request.isSame)) {
      throw const SeerrRefused(Refusal.gone);
    }
  }

  Future<void> _settle(
    TitleRequest request,
    Future<void> Function(SeerrClient service) change, {
    required Standing becomes,
  }) => _change(request.title, (service) async {
    await _requireSame(service, request);
    final key = request.key;
    try {
      await change(service);
    } on SeerrRefused catch (error) {
      // Someone else was quicker.
      if (const {Refusal.decided, Refusal.gone}.contains(error.reason)) {
        _settled[key] = error.reason == Refusal.gone ? Standing.free : null;
      }
      rethrow;
    }
    _settled[key] = becomes;
    return null;
  });

  /// Whatever was asked before this is out of date by then, also when it was refused.
  Future<void> _change(OutsideRef title, Future<TitleRequest?> Function(SeerrClient service) change) async {
    final asked = _turn;
    TitleRequest? sent;
    try {
      sent = await _connection.runWithoutPictures(change);
    } finally {
      _changed[outsideId(title.kind, title.number)] = _turn + 1;
      if (asked < _firstTurn || sent != null && sent.askerId != 0 && !_isOwn(sent)) {
        sent = null;
      }
      _askAnew(sent);
      // Other films share this film's limit, and other series this series' limit.
      for (final MapEntry(:key, value: pages) in _pagesOf.entries) {
        if (key.kind == title.kind) {
          for (final refresh in pages) {
            refresh(title, sent);
          }
        }
      }
      if (!_pagesOf.containsKey(title)) {
        unawaited(_getTitle(title).then<void>((_) {}, onError: (Object error) => _logger.debug('Not renewed: $error')));
      }
    }
  }

  /// Has everyone who shows requests ask for them again.
  void _askAnew([TitleRequest? sent]) {
    _turn++;
    own.changed(sent);
    acts.value++;
    unawaited(countWaiting());
  }

  /// Newest first. One's own come quickly, so that more of them are asked for at once.
  PagedList<RequestEntry> newRequestList(RequestFilter filter) =>
      filter == RequestFilter.own ? own.list : PagedList(pageSize: shelfLimit, load: _loader(filter));

  PageLoader<RequestEntry> _loader(RequestFilter filter) => (start, limit) {
    final question = (filter, start, limit, _turn);
    return _pages[question] ??= _askForRequests(
      filter,
      start: start,
      limit: limit,
    ).whenComplete(() => unawaited(_pages.remove(question)));
  };

  Future<({List<RequestEntry> items, int total})> _askForRequests(
    RequestFilter filter, {
    required int start,
    required int limit,
  }) async {
    final asked = _turn;
    final rights = _connection.rights.value;
    final first = filter == RequestFilter.own && start == 0;
    final before = first ? own.entries : null;
    final extra = filter == RequestFilter.own && !first ? own.extra : 0;
    final answer = await _connection.runWithoutPictures(
      (service) => service.getRequests(
        personId: filter == RequestFilter.own ? _connection.person!.id : null,
        isWaitingOnly: filter == RequestFilter.waiting,
        start: start - extra,
        limit: limit,
      ),
    );
    if (asked < _firstTurn || rights != _connection.rights.value && !filter.allows(_connection.person)) {
      return (items: <RequestEntry>[], total: 0);
    }

    if (filter == RequestFilter.waiting && asked == _turn && (_connection.person?.canDecide ?? false)) {
      waiting.value = answer.total;
    }
    final received = [for (final (:request, :report) in answer.entries) (request: request, report: _tell(report))];
    final entries = filter == RequestFilter.own && asked == _turn ? own.reconcile(before, received) : received;
    _learn(_summarizeTitles(entries), asked: asked);
    _followKept(entries.map((entry) => entry.report));
    final total = answer.total + extra + entries.length - received.length;
    return (items: entries.length > limit ? entries.sublist(0, limit) : entries, total: total);
  }

  /// Asks again for what is in [list]. What someone here did shows at once, because the answer can take long.
  void renewList(PagedList<RequestEntry> list, RequestFilter filter) => list
    ..drop((entry) => filter == RequestFilter.waiting ? isSettled(entry.request) : standingOf(entry) == Standing.free)
    ..refresh();

  /// Several requests can be about one title, of which the furthest counts. Those in 4K say nothing about the ordinary
  /// version, which is what cards are about.
  static Iterable<OutsideCard> _summarizeTitles(List<RequestEntry> entries) {
    final reports = <String, Report>{};
    for (final (:request, :report) in entries.where((entry) => !entry.request.is4k)) {
      final id = outsideId(request.title.kind, request.title.number);
      final known = reports[id];
      if (known == null || report.standing.index > known.standing.index) {
        reports[id] = report;
      }
    }
    return [for (final MapEntry(:key, :value) in reports.entries) (item: BaseItemDto.of(id: key), report: value)];
  }

  Future<void> countWaiting() async {
    if (_connection.state.value != SeerrState.on) {
      waiting.value = 0;
      return;
    }

    try {
      final asked = _turn;
      final count = await _connection.runWithoutPictures(
        (service) async => _connection.person!.canDecide ? await service.countWaiting() : 0,
      );
      if (asked == _turn) {
        waiting.value = (_connection.person?.canDecide ?? false) ? count : 0;
      }
    } on Exception catch (error) {
      _logger.debug('Nobody knows how many requests wait: $error');
    }
  }

  /// Takes over how it stands with [cards], unless someone changed that here since it was [asked]. Only the page of a
  /// title says everything, so what is known from there is not lost to a list that says the same, except how far it is.
  void _learn(Iterable<OutsideCard> cards, {required int asked, bool isWhole = false}) {
    if (asked < _firstTurn) {
      return;
    }

    var hasChanged = false;
    for (final (:item, :report) in cards) {
      final id = item.id!;
      final known = _reports[id];
      if ((_changed[id] ?? 0) > asked || known == null && report.standing == Standing.free) {
        continue;
      }

      final told = _tell(report);
      final isSame = known?.standing == told.standing;
      _reports[id] = isSame && !isWhole ? known!.withDownload(told.download) : told;
      hasChanged |= !isSame || !_isAlike(known?.download, told.download);
    }
    if (hasChanged) {
      revision.value++;
    }
  }
}

bool _isAlike(Download? one, Download? other) => one == null ? other == null : one.isLike(other);

/// Fills pages from those of the service, of which some leave little once everything is left out that should be. A page
/// with a gap would show an empty card.
class _Gathering {
  _Gathering(this._load);

  final Future<({List<OutsideCard> cards, int pages})> Function(int page) _load;
  final _found = <BaseItemDto>[];
  final _seen = <String?>{};
  int _next = 1;
  bool _isOver = false;
  Future<void> _last = Future.value();

  /// One after another, because each goes on where the one before stopped.
  Future<({List<BaseItemDto> items, int total})> load(int start, int limit) {
    final answer = _last.then((_) => _fill(start, limit));
    _last = answer.then((_) {}, onError: (_) {});
    return answer;
  }

  Future<({List<BaseItemDto> items, int total})> _fill(int start, int limit) async {
    final end = start + limit;
    for (var asked = 0; _found.length < end && !_isOver && asked < gatherLimit; asked++) {
      final (:cards, :pages) = await _load(_next);
      _isOver = _next++ >= pages;
      _found.addAll([
        for (final card in cards)
          if (_seen.add(card.item.id)) card.item,
      ]);
    }
    _isOver = _isOver || _found.length < end;
    return (items: [..._found.skip(start).take(limit)], total: _found.length + (_isOver ? 0 : limit));
  }
}
