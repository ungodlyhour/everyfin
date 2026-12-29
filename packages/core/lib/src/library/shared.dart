import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../portions.dart';
import 'artwork.dart';
import 'item_query.dart';
import 'item_source.dart';

/// What titles can have in common, besides people and collections.
enum SharedKind { genre, studio, tag }

/// One such thing and where it leads. It has no picture of its own, so an [example] of what is there lends it one.
class Shared {
  const Shared({required this.kind, required this.name, required this.query, this.example, this.count = 0});

  final SharedKind kind;
  final String name;
  final ItemQuery query;
  final BaseItemDto? example;

  /// How many titles have it.
  final int count;
}

/// What [item] has in common with something else here: genres first, then studios, then tags. What only it has leads
/// nowhere, so that is left out.
Future<List<Shared>> findShared(BaseItemDto item, ItemSource source) async {
  final found = <({Shared shared, List<BaseItemDto> others})>[];
  for (final portion in portionsOf(_listOf(item).take(sharedLimit).toList(), sharedAtOnce)) {
    found.addAll(
      await Future.wait([
        for (final one in portion)
          source.getSome(one.query, limit: sharedExamples).then((some) {
            return (
              shared: Shared(kind: one.kind, name: one.name, query: one.query, count: some.total),
              others: [...some.items.where((other) => other.id != item.id)],
            );
          }),
      ]),
    );
  }

  final used = <String?>{};
  return [
    for (final (:shared, :others) in found)
      if (_pick(others, used) case final BaseItemDto example)
        Shared(kind: shared.kind, name: shared.name, query: shared.query, example: example, count: shared.count),
  ];
}

/// Another one as soon as [item] is another title, or has other genres, studios or tags.
String sharedKey(BaseItemDto item) =>
    [item.id, for (final one in _listOf(item)) '${one.kind.name} ${one.name}'].join('\n');

/// Rather one with a picture that no other has.
BaseItemDto? _pick(List<BaseItemDto> others, Set<String?> used) {
  final pictured = others.where((other) => other.wide != null);
  final example = pictured.where((other) => !used.contains(other.id)).firstOrNull ?? pictured.firstOrNull;
  used.add(example?.id);
  return example ?? others.firstOrNull;
}

Iterable<Shared> _listOf(BaseItemDto item) sync* {
  final kinds = switch (item.type) {
    BaseItemKind.musicVideo => const [BaseItemKind.musicVideo],
    BaseItemKind.book || BaseItemKind.audioBook => const [BaseItemKind.book, BaseItemKind.audioBook],
    BaseItemKind.movie || BaseItemKind.series => const [BaseItemKind.movie, BaseItemKind.series],
    _ => const <BaseItemKind>[],
  };
  if (kinds.isEmpty) {
    return;
  }

  for (final genre in item.genreItems) {
    if ((genre.id, genre.name) case (final id?, final name?)) {
      yield Shared(
        kind: SharedKind.genre,
        name: name,
        query: ItemQuery(kinds: kinds, genreIds: [id]),
      );
    }
  }
  for (final studio in item.studios) {
    if ((studio.id, studio.name) case (final id?, final name?)) {
      yield Shared(
        kind: SharedKind.studio,
        name: name,
        query: ItemQuery(kinds: kinds, studioIds: [id]),
      );
    }
  }
  for (final tag in item.tags) {
    yield Shared(
      kind: SharedKind.tag,
      name: tag,
      query: ItemQuery(kinds: kinds, tags: [tag]),
    );
  }
}
