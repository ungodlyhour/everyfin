import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../constants.dart';
import '../library/home.dart';
import '../library/item_abilities.dart';
import '../library/item_facts.dart';
import '../library/item_source.dart';
import '../library/library.dart';
import '../library/library_change.dart';
import '../library/shelf.dart';
import '../observable.dart';
import '../ports.dart';
import '../portions.dart';
import '../preferences.dart';
import 'outside_item.dart';
import 'requests.dart';
import 'seerr_connection.dart';
import 'standing.dart';

typedef SuggestionReason = ({ShelfKind kind, String name});

/// Outside cards have to keep their names and pictures. Library items are read again by
/// id so a film watched since yesterday cannot come back with the saved row.
class KeptMixedSuggestions {
  const KeptMixedSuggestions(this.day, this.ids, this.outside, this.reasons);

  static const none = KeptMixedSuggestions('', [], {}, {});
  final String day;
  final List<String> ids;
  final Map<String, BaseItemDto> outside;
  final Map<String, SuggestionReason> reasons;

  static KeptMixedSuggestions? read(Object? json) {
    if (json case {'day': final String day, 'items': final List<Object?> items}) {
      final ids = <String>[];
      final outside = <String, BaseItemDto>{};
      final reasons = <String, SuggestionReason>{};
      for (final saved in items) {
        if (saved case {'id': final String id}) {
          ids.add(id);
          if (saved case {'outside': final Map<String, Object?> card} when readOutsideId(id) != null) {
            outside[id] = BaseItemDto(card);
          }
          if (saved case {'kind': final String kind, 'name': final String name}) {
            if (ShelfKind.values.asNameMap()[kind] case final value?) {
              reasons[id] = (kind: value, name: name);
            }
          }
        }
      }
      return KeptMixedSuggestions(day, ids, outside, reasons);
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'day': day,
    'items': [
      for (final id in ids)
        {'id': id, 'outside': ?outside[id]?.json, 'kind': ?reasons[id]?.kind.name, 'name': ?reasons[id]?.name},
    ],
  };
}

/// The same twenty choices in Search and Discover. A request changes its sign without
/// making a new selection.
class MixedSuggestions {
  MixedSuggestions({
    required this.client,
    required this.home,
    required this.library,
    required this.profile,
    required this.preferences,
    required this.connection,
    required this.requests,
    required this.logger,
  }) {
    var limit = _limit;
    profile.user.listen((_) {
      if (limit != _limit) {
        limit = _limit;
        _forget();
      }
    });
    library.revision.listen((_) {
      final items = row.value?.items.value;
      final change = library.change;
      if (items != null && (change.isContent || change.isAbout(items))) {
        _day = null;
        unawaited(_loading = _choose(_basis, ++_turn, renew: false, change: change));
      }
    });
    connection.state.listen((state) {
      if (state != SeerrState.on) {
        _forget();
      }
    });
    connection.rights.listen((_) {
      if (_day != null || _loading != null) {
        _forget();
      }
    });
    connection.moves.listen((_) {
      preferences.mixedSuggestions.value = KeptMixedSuggestions.none;
      _forget();
    });
  }

  final JellyfinClient client;
  final Home home;
  final Library library;
  final Profile profile;
  final PersonPreferences preferences;
  final SeerrConnection connection;
  final Requests requests;
  final Logger logger;

  final row = Observable<Shelf?>(null);
  late final _source = ItemSource(client, fields: const [...describedFields, ItemFields.providerIds]);
  Future<void>? _loading;
  String? _choosing;
  String? _day;
  int _turn = 0;

  SuggestionReason? reasonOf(BaseItemDto item) =>
      row.value == null ? null : preferences.mixedSuggestions.value.reasons[item.id];

  String get _limit => [profile.policy?.limit, ...home.leftOut].join(' ');

  void _forget() {
    _turn++;
    _day = null;
    _choosing = null;
    _loading = null;
    row.value = null;
  }

  String get _basis {
    final day = requests.now().toLocal().subtract(dayStart);
    final tag = requests.language();
    return [
      '${day.year}-${day.month}-${day.day}',
      connection.person?.id,
      connection.person?.permissions,
      tag.language,
      if (tag.script != null) tag.script,
      tag.country,
      _limit,
    ].join(' ');
  }

  Future<void> load({bool renew = false}) async {
    if (!requests.mayRequestAnything) {
      _forget();
      return;
    }
    final basis = _basis;
    if (_choosing != null && _choosing != basis) {
      _forget();
    }
    if (!renew && _day == basis) {
      return;
    }

    return _loading ??= _choose(basis, ++_turn, renew: renew);
  }

  void checkDay() {
    if (_day != _basis) {
      unawaited(load());
    }
  }

  Future<void> _choose(String basis, int turn, {required bool renew, LibraryChange? change}) async {
    _choosing = basis;
    try {
      await _load(basis, turn, renew: renew, change: change);
    } on Exception catch (error) {
      logger.debug('Suggestions can wait: $error');
    } finally {
      if (turn == _turn) {
        _loading = null;
      }
    }
  }

  Future<void> _load(String basis, int turn, {required bool renew, LibraryChange? change}) async {
    final reasons = <String, SuggestionReason>{};
    final kept = preferences.mixedSuggestions.value;
    final List<BaseItemDto> items;
    final restoring = !renew && kept.day == basis;
    if (restoring) {
      items = await _restore(kept, reasons, change);
    } else {
      final [local, outside] = await Future.wait([_ours(reasons, renew: renew), _outside(reasons, turn)]);
      items = [
        for (var i = 0; i < shelfLimit; i++) ...[?local.elementAtOrNull(i), ?outside.elementAtOrNull(i)],
      ].take(shelfLimit).toList();
    }
    if (turn != _turn || basis != _basis || !requests.mayRequestAnything || items.isEmpty && !restoring) {
      return;
    }

    _show(basis, items, reasons);
  }

  void _show(String basis, List<BaseItemDto> items, Map<String, SuggestionReason> reasons) {
    _day = basis;
    preferences.mixedSuggestions.value = KeptMixedSuggestions(
      basis,
      [for (final item in items) item.id!],
      {
        for (final item in items)
          if (item.isOutside) item.id!: item,
      },
      {for (final item in items) item.id!: ?reasons[item.id]},
    );
    row.value = items.isEmpty ? null : Shelf.of(items, id: 'for you', kind: ShelfKind.forYou);
  }

  /// A film that arrived keeps its place and reason, now under the library ID that
  /// watching or disliking it will change. Save only after all the answers came.
  Future<List<BaseItemDto>> _restore(
    KeptMixedSuggestions kept,
    Map<String, SuggestionReason> reasons,
    LibraryChange? change,
  ) async {
    final ids = kept.ids.where((id) => !kept.outside.containsKey(id)).toList();
    final known = {for (final item in await _source.getInOrder(ids)) item.id!: item};
    if (change != null && !change.isContent) {
      known.addAll(kept.outside);
    } else {
      if (change == null && kept.outside.isNotEmpty) {
        await connection.prepare();
      }
      for (final some in portionsOf(kept.outside.values.toList(), titlesAtOnce)) {
        final ours = await Future.wait(some.map(requests.findInLibrary));
        for (final (index, card) in some.indexed) {
          final report = requests.reportOf(card);
          if (report.standing != Standing.blocked && (!report.isThere || ours[index] != null)) {
            known[card.id!] = ours[index] ?? card;
          }
        }
      }
    }
    final result = <BaseItemDto>[];
    for (final id in kept.ids) {
      if (known[id] case final found?) {
        final item = change?.applyTo(found) ?? found;
        if (item.isOutside || _fresh(item)) {
          result.add(item);
          if (kept.reasons[id] case final reason?) {
            reasons[item.id!] = reason;
          }
        }
      }
    }
    return result;
  }

  /// One unavailable recommendation must not cost the whole row.
  Future<List<BaseItemDto>> _available(Future<List<BaseItemDto>> page) async {
    try {
      return await page;
    } on Exception catch (error) {
      logger.debug('No suggestions from this page: $error');
      return const [];
    }
  }

  bool _fresh(BaseItemDto item) =>
      !item.isPlayed &&
      !item.isInProgress &&
      (item.userData?.playedPercentage ?? 0) == 0 &&
      item.userData?.likes != false &&
      !home.begun.contains(item.id);

  Future<List<BaseItemDto>> _ours(Map<String, SuggestionReason> reasons, {required bool renew}) async {
    final today = await home.suggestedToday(renew: renew);
    final ids = <String>{};
    for (var i = 0; i < shelfLimit; i++) {
      for (final row in today.rows) {
        if (row.ids.elementAtOrNull(i) case final id? when ids.add(id)) {
          if (row.name case final name?) {
            reasons[id] = (kind: row.kind, name: name);
          }
        }
      }
    }
    final requested = {for (final entry in requests.own.entries) entry.request.title};
    return [
      for (final item in await _source.getInOrder(ids.take(shelfLimit).toList()))
        if (_fresh(item) &&
            !requested.contains((
              kind: item.type == BaseItemKind.series ? OutsideKind.series : OutsideKind.film,
              number: item.tmdbNumber,
            )))
          item,
    ];
  }

  Future<List<BaseItemDto>> _outside(Map<String, SuggestionReason> reasons, int turn) async {
    final starts = await _starts();
    if (turn != _turn || !requests.mayRequestAnything) {
      return const [];
    }

    final pages = await Future.wait([
      if (starts.isEmpty) _available(requests.recommendations(null)),
      for (final title in starts.keys) _available(requests.recommendations(title)),
    ]);
    final seen = {...starts.keys, for (final entry in requests.own.entries) entry.request.title};
    final possible = <BaseItemDto>[];
    for (var i = 0; i < shelfLimit; i++) {
      for (final (index, page) in pages.indexed) {
        if (page.elementAtOrNull(i) case final item? when seen.add(item.outside!)) {
          possible.add(item);
          if (starts.isNotEmpty) {
            reasons[item.id!] = starts.values.elementAt(index);
          }
        }
      }
    }
    if (turn != _turn) {
      return const [];
    }

    return requests.missingSuggestions(possible);
  }

  /// The number on an episode is the episode's own, so look up its series with the others.
  Future<Map<OutsideRef, SuggestionReason>> _starts() async {
    final hidden = home.leftOut;
    final libraries = hidden.isEmpty
        ? <String?>[null]
        : [
            for (final view in home.keptViews ?? const <BaseItemDto>[])
              if (!hidden.contains(view.id)) view.id,
          ];
    final pages = await Future.wait([
      for (final parent in libraries)
        for (final liked in [false, true])
          client.library.getItems(
            parentId: parent,
            recursive: true,
            includeItemTypes: [BaseItemKind.movie, if (liked) BaseItemKind.series else BaseItemKind.episode],
            filters: [liked ? ItemFilter.isFavoriteOrLikes : ItemFilter.isPlayed],
            sortBy: const [ItemSortBy.datePlayed],
            sortOrder: const [SortOrder.descending],
            fields: const [ItemFields.providerIds],
            limit: shelfLimit,
            enableImages: false,
            enableTotalRecordCount: false,
          ),
    ]);
    final watched = [for (final page in pages) ...page.items.where((item) => item.isPlayed)];
    final series = {
      for (final item in await _source.getInOrder({for (final episode in watched) ?episode.seriesId}.take(3).toList()))
        item.id: item,
    };
    final liked = [
      for (final page in pages) ...page.items.where((item) => item.isFavorite || item.userData?.likes == true),
    ];
    final starts = <OutsideRef, SuggestionReason>{};
    for (var i = 0; i < shelfLimit && starts.length < 3; i++) {
      for (final candidate in [?watched.elementAtOrNull(i), ?liked.elementAtOrNull(i)]) {
        if (candidate.userData?.likes == false) {
          continue;
        }

        final item = series[candidate.seriesId] ?? candidate;
        final kind = switch (item.type) {
          BaseItemKind.movie => OutsideKind.film,
          BaseItemKind.series => OutsideKind.series,
          _ => null,
        };
        final number = item.tmdbNumber;
        if (starts.length < 3 && kind != null && number != null && number > 0) {
          starts[(kind: kind, number: number)] = (
            kind: candidate.isPlayed ? ShelfKind.becauseWatched : ShelfKind.becauseLiked,
            name: item.name ?? '',
          );
        }
      }
    }
    return starts;
  }
}
