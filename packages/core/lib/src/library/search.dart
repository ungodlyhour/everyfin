import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../background.dart';
import '../constants.dart';
import '../downloads/here_groups.dart';
import '../downloads/person_downloads.dart';
import '../names/heard_names.dart';
import '../names/name_index.dart';
import '../names/number_keys.dart';
import '../names/title_names.dart';
import '../once.dart';
import '../ports.dart';
import '../words.dart';
import 'item_query.dart';
import 'item_source.dart';
import 'shelf.dart';

/// What can be found, in the order it is shown in. What stands together shares a row.
const _rows = [
  [BaseItemKind.movie],
  [BaseItemKind.series],
  [BaseItemKind.episode],
  [BaseItemKind.person],
  [BaseItemKind.studio],
  [BaseItemKind.playlist],
  [BaseItemKind.musicArtist],
  [BaseItemKind.musicAlbum],
  [BaseItemKind.audio],
  [BaseItemKind.video, BaseItemKind.musicVideo],
  [BaseItemKind.liveTvProgram],
  [BaseItemKind.liveTvChannel],
  [BaseItemKind.photoAlbum],
  [BaseItemKind.photo],
  [BaseItemKind.audioBook],
  [BaseItemKind.book],
  [BaseItemKind.boxSet],
];

/// What has no library of its own, so that every search looks for it.
const _everywhere = [BaseItemKind.person, BaseItemKind.studio];

const _suggested = [BaseItemKind.movie, BaseItemKind.series, BaseItemKind.musicArtist];

/// The ID of a library that stands for what is on this device, for whoever wants to search in that.
const hereLibraryId = 'here';

/// What somebody most likely looks for, going by the names on this device.
class Guess {
  Guess._(List<NameHit> hits, {required this.next, required this.shelf})
    : _hits = {for (final hit in hits) hit.title.id: hit};

  final Map<String, NameHit> _hits;

  /// The letters and digits that lead on to some title. Null where only the server may say that there is one.
  final Set<String>? next;

  /// The titles. Whatever is told of this guess comes from what is in there.
  final Shelf shelf;

  Iterable<NameHit> get _shown => (shelf.items.value ?? const []).map((item) => _hits[item.id]).nonNulls;

  bool has(BaseItemDto item) => _hits.containsKey(item.id);

  /// What was typed, in letters. Null while nobody knows.
  String? get reading => _shown.firstOrNull?.reading;

  /// The words that can be meant, the most likely one first.
  List<String> get words => [
    ...{for (final hit in _shown) hit.word}.take(wordLimit),
  ];

  /// The word that led to [item].
  String? wordOf(BaseItemDto item) => _hits[item.id]?.word;
}

/// Finds things by name, in everything or in one [library]. With [here] that is what is on this device, and nobody has to
/// be asked.
class Search {
  Search({
    required JellyfinClient client,
    required Background background,
    required Logger logger,
    required DateTime Function() now,
    this.library,
    this.here,
    this.beyond,
    TitleNames? names,
    Set<String> begun = const {},
  }) : _names = names,
       _begun = begun,
       _client = client,
       _background = background,
       _logger = logger,
       _now = now,
       // Titles are told apart by their number elsewhere.
       _source = ItemSource(client, fields: [...cardFields, if (beyond != null) ItemFields.providerIds]);

  final BaseItemDto? library;
  final PersonDownloads? here;

  /// The row for what the library does not have, below what it has.
  final Shelf? Function(String term, List<Shelf> above)? beyond;
  final TitleNames? _names;

  /// What somebody is in the middle of comes before what they are not.
  final Set<String> _begun;
  final JellyfinClient _client;
  final Background _background;
  final Logger _logger;
  final DateTime Function() _now;
  final ItemSource _source;

  /// What the server has said about titles since somebody came here to search.
  final _cards = <String, BaseItemDto>{};
  late final _kinds = Once(_findKinds);

  /// Something to pick without typing: favourites first, then whatever comes up.
  Future<List<Shelf>> getSuggestions() async {
    if (here case final PersonDownloads here) {
      return [
        Shelf.of(
          [...groupTitles(here).map((group) => group.item).take(shelfLimit)],
          id: 'suggestions here',
          kind: ShelfKind.suggestions,
        ),
      ];
    }

    final kinds = await _getKinds();
    final suggested = [..._suggested.where(kinds.contains)];
    return [
      if (suggested.isNotEmpty)
        Shelf(
          id: 'suggestions',
          kind: ShelfKind.suggestions,
          logger: _logger,
          load: _source.keep(() => _suggest(suggested)),
        ),
    ];
  }

  Future<List<BaseItemDto>> _suggest(List<BaseItemKind> kinds) async => (await _client.library.getItems(
    parentId: library?.id,
    recursive: true,
    includeItemTypes: kinds,
    sortBy: const [ItemSortBy.isFavoriteOrLiked, ItemSortBy.random],
    sortOrder: const [SortOrder.descending, SortOrder.ascending],
    fields: cardFields,
    enableImageTypes: cardImages,
    imageTypeLimit: 1,
    limit: shelfLimit,
    enableTotalRecordCount: false,
  )).items;

  NameIndex? get _index => here == null ? _names?.index : null;

  /// At once, and without asking anybody. Null when no name fits, or there are none here.
  Guess? guess(String typed) {
    final found = _index?.find(typed, libraryId: library?.id, first: _begun);
    if (found == null || found.hits.isEmpty) {
      return null;
    }

    final titles = [for (final hit in found.hits) hit.title];
    return Guess._(
      found.hits,
      next: _names!.isGuarded ? null : found.next,
      shelf: Shelf(
        // Rows with the same ID keep what they show, and there may be other names by now.
        id: ['best', typed, ?library?.id, Object.hashAll(titles.map((title) => title.id))].join(' '),
        kind: ShelfKind.bestMatches,
        logger: _logger,
        // For whoever wants to know what is in the library.
        all: ItemQuery(term: withDigits(typed), kinds: {for (final title in titles) title.kind}.toList()),
        // Where something may be kept from somebody, only what the server says this time. It does not tell them of a title
        // that they may no longer see.
        known: _names.isGuarded ? null : [for (final title in titles) _cards[title.id] ?? title.toItem()],
        load: () => _fillIn(titles),
      ),
    );
  }

  Future<List<BaseItemDto>> _fillIn(List<NamedTitle> titles) async {
    final cards = await _source.getInOrder([for (final title in titles) title.id]);
    final ids = {for (final card in cards) card.id!};
    _cards.addAll({for (final card in cards) card.id!: card});
    unawaited(
      _names!.forget({
        for (final title in titles)
          if (!ids.contains(title.id)) title.id,
      }),
    );
    return cards;
  }

  /// What somebody most likely said, out of all that was [heard].
  Future<String> understand(List<String> heard) async {
    final index = _index;
    final text = index == null ? null : await _background.runHeavy(index.size, () => index.understand(heard));
    return text != null && (heard.contains(text) || await _mayName(text)) ? text : heard.first;
  }

  /// Whether the [name] of a title may be on the screen, for somebody who did not say it themselves.
  Future<bool> _mayName(String name) async {
    if (!_names!.isGuarded) {
      return true;
    }

    final guess = this.guess(name);
    await guess?.shelf.ensure();
    return guess?.reading != null;
  }

  /// Nothing else has channels, and Jellyfin 10.11 finds none of them inside of Live TV.
  String? get _parentId => library?.collectionType == CollectionType.livetv ? null : library?.id;

  /// What there is in the end: a [guess] about the same, and a row for each kind that a library here can hold, without
  /// what is in the guess already.
  Future<List<Shelf>> find(String typed, {Guess? guess}) async {
    if (here case final PersonDownloads here) {
      return _findHere(here, withDigits(typed));
    }

    final kinds = await _getKinds();
    final term = await _read(typed, guess);
    final rows = [
      ?guess?.shelf,
      for (final row in _rows)
        if ([...row.where(kinds.contains)] case final List<BaseItemKind> found when found.isNotEmpty)
          _row(
            ItemQuery(term: term, kinds: found, parentId: _parentId),
            guess: guess,
          ),
    ];
    return [...rows, ?beyond?.call(term, rows)];
  }

  /// The server knows nothing of number keys.
  Future<String> _read(String typed, Guess? guess) async {
    if (guess != null && hasNumberKeys(typed)) {
      await guess.shelf.ensure();
    }
    return hasNumberKeys(typed) ? guess?.reading ?? withDigits(typed) : typed;
  }

  /// Titles, and what they belong to.
  List<Shelf> _findHere(PersonDownloads here, String term) {
    final found = [
      for (final item in {for (final group in groupTitles(here)) group.item, ...here.parents, ...here.titles})
        if (hasWords([
          ?item.name,
          ?item.seriesName,
          ?item.album,
          for (final artist in item.artistItems) ?artist.name,
        ], term))
          item,
    ];
    final seen = <String>{};
    final items = [...found.where((item) => seen.add(item.id!))];
    return [
      for (final row in _rows)
        if ([...items.where((item) => row.contains(item.type))] case final List<BaseItemDto> some when some.isNotEmpty)
          Shelf(
            id: ['here', row.first.value, term].join(' '),
            kind: ShelfKind.itemKind,
            logger: _logger,
            all: ItemQuery(term: term, kinds: row),
            load: () async => some,
          ),
    ];
  }

  Shelf _row(ItemQuery query, {Guess? guess}) {
    final isProgramme = query.kinds.contains(BaseItemKind.liveTvProgram);
    return Shelf(
      // Rows with the same ID keep what they show. The names may only come now, and say what the number keys mean.
      id: [query.kinds.first.value, query.term, ?library?.id, ?guess?.shelf.id].join(' '),
      kind: ShelfKind.itemKind,
      logger: _logger,
      all: query,
      // The whole list would have every showing of every programme.
      limit: isProgramme ? null : searchLimit - (guess?._hits.length ?? 0),
      load: isProgramme
          ? () => _getProgrammes(query.term!)
          : () async => [
              for (final item in await _source.getFirst(query, limit: searchLimit))
                if (!(guess?.has(item) ?? false)) item,
            ],
    );
  }

  /// Without an answer it looks for everything, and asks again next time.
  Future<Set<BaseItemKind>> _getKinds() async {
    try {
      return await _kinds.get();
    } on Exception catch (error, stack) {
      _logger.error('Could not get the libraries to search', error, stack);
      return {for (final row in _rows) ...row};
    }
  }

  Future<Set<BaseItemKind>> _findKinds() async {
    if (library case final BaseItemDto library) {
      return _kindsIn(library);
    }

    // Someone who took a library off the screen may still look for what is in it.
    final views = await _client.userView.getUserViews(includeHidden: true);
    return {..._everywhere, for (final view in views.items) ..._kindsIn(view)};
  }

  static Set<BaseItemKind> _kindsIn(BaseItemDto view) => switch (view.collectionType) {
    CollectionType.movies => const {BaseItemKind.movie},
    CollectionType.tvshows => const {BaseItemKind.series, BaseItemKind.episode},
    CollectionType.boxsets => const {BaseItemKind.boxSet},
    CollectionType.playlists => const {BaseItemKind.playlist},
    CollectionType.music => const {BaseItemKind.musicArtist, BaseItemKind.musicAlbum, BaseItemKind.audio},
    CollectionType.musicvideos => const {BaseItemKind.musicVideo},
    CollectionType.homevideos ||
    CollectionType.photos => const {BaseItemKind.video, BaseItemKind.photoAlbum, BaseItemKind.photo},
    CollectionType.books => const {BaseItemKind.book, BaseItemKind.audioBook},
    CollectionType.livetv => const {BaseItemKind.liveTvProgram, BaseItemKind.liveTvChannel},
    _ => const {BaseItemKind.movie, BaseItemKind.series, BaseItemKind.episode, BaseItemKind.video},
  };

  /// The guide knows every showing on its own, so this keeps only the next one of each programme.
  Future<List<BaseItemDto>> _getProgrammes(String term) async {
    final showings = await _client.library.getItems(
      searchTerm: term,
      recursive: true,
      includeItemTypes: const [BaseItemKind.liveTvProgram],
      fields: const [ItemFields.channelInfo],
      enableImageTypes: cardImages,
      imageTypeLimit: 1,
      limit: showingLimit,
      enableTotalRecordCount: false,
    );
    final now = _now();
    final next = <String?, BaseItemDto>{};
    for (final showing in showings.items) {
      final (start, end) = (showing.startDate, showing.endDate);
      if (start == null || end == null || !end.isAfter(now)) {
        continue;
      }

      final known = next[showing.name];
      if (known == null || start.isBefore(known.startDate!)) {
        next[showing.name] = showing;
      }
    }
    return [...next.values.take(searchLimit)];
  }
}
