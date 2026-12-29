import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../preferences.dart';
import 'shelf.dart';

/// A place on the home screen, from the top.
sealed class HomeRow {
  const HomeRow();
}

/// One of the rows that the official apps have too. What is in it is up to someone's settings.
class HomeSlot extends HomeRow {
  const HomeSlot(this.index);

  final int index;

  @override
  bool operator ==(Object other) => other is HomeSlot && other.index == index;

  @override
  int get hashCode => index.hashCode;
}

/// Has its own place without taking a slot from the official apps.
class RequestsRow extends HomeRow {
  const RequestsRow();
}

/// A collection, playlist or genre that someone put on their home screen.
class PinnedRow extends HomeRow {
  const PinnedRow({required this.id, required this.type, required this.name, required this.slotsAbove});

  static const _kinds = {BaseItemKind.boxSet, BaseItemKind.playlist, BaseItemKind.genre, BaseItemKind.musicGenre};

  static bool canBe(BaseItemDto item) => _kinds.contains(item.type);

  static List<PinnedRow>? readAll(Object? json) => json is! List
      ? null
      : [
          for (final row in json)
            if (row case {
              'id': final String id,
              'type': final String type,
              'name': final String name,
              'above': final int above,
            })
              PinnedRow(id: id, type: BaseItemKind(type), name: name, slotsAbove: above),
        ];

  final String id;
  final BaseItemKind type;
  final String name;

  /// How many of the official apps' rows it stands under. They can change those without knowing of this one.
  final int slotsAbove;

  BaseItemDto get item => BaseItemDto.of(id: id, type: type, name: name);

  @override
  bool operator ==(Object other) => other is PinnedRow && other.id == id;

  @override
  int get hashCode => id.hashCode;

  Map<String, Object?> toJson() => {'id': id, 'type': type.value, 'name': name, 'above': slotsAbove};

  PinnedRow copyWith({String? name, int? slotsAbove}) =>
      PinnedRow(id: id, type: type, name: name ?? this.name, slotsAbove: slotsAbove ?? this.slotsAbove);
}

/// A finger may be on the row that would move, or the highlight on the one going away.
/// Names and pictures can still come in while the places of the cards stay fixed.
class HomeRequests {
  HomeRequests(this._rows, this._arrange);

  final HomeRows _rows;
  final void Function() _arrange;
  final _held = <Object>{};
  Shelf? _next;
  Shelf? shown;

  void hold(Object who, {required bool held}) {
    if (held) {
      _held.add(who);
    } else if (_held.remove(who) && _held.isEmpty) {
      scheduleMicrotask(() => show(_next, offered: _rows.offersRequests));
    }
  }

  void show(Shelf? shelf, {required bool offered}) {
    _next = shelf;
    _rows.offersRequests = offered;
    if (shown == shelf) {
      return;
    }

    if (offered && _held.isNotEmpty) {
      final old = shown?.items.value;
      final next = shelf?.items.value;
      if (old == null ||
          next == null ||
          old.length != next.length ||
          old.indexed.any((pair) => pair.$2.id != next[pair.$1].id)) {
        return;
      }
    }
    shown = shelf;
    _arrange();
  }
}

/// All rows of the home screen in their order. Those of our own are kept beside those of the official apps.
class HomeRows {
  HomeRows({required PersonPreferences preferences, required int slots, this.afterWatching})
    : _pinned = preferences.pinnedRows,
      _requestsAt = preferences.requestsAt,
      _slots = slots;

  final Setting<List<PinnedRow>> _pinned;
  final int _slots;
  final Setting<int?> _requestsAt;
  final int Function()? afterWatching;
  bool offersRequests = false;

  List<HomeRow> get all {
    final rows = <HomeRow>[
      for (var above = 0; above <= _slots; above++) ...[
        ..._pinned.value.where((row) => row.slotsAbove.clamp(0, _slots) == above),
        if (above < _slots) HomeSlot(above),
      ],
    ];
    if (offersRequests) {
      final place = _requestsAt.value ?? rows.indexOf(HomeSlot(afterWatching!())) + 1;
      rows.insert(place.clamp(0, rows.length), const RequestsRow());
    }
    return rows;
  }

  bool has(BaseItemDto item) => _pinned.value.any((row) => row.id == item.id);

  /// Puts it below all others.
  void pin(BaseItemDto item) => _pinned.value = [
    ..._pinned.value.where((row) => row.id != item.id),
    PinnedRow(id: item.id!, type: item.type!, name: item.name ?? '', slotsAbove: _slots),
  ];

  void remove(String id) => _pinned.value = [..._pinned.value.where((row) => row.id != id)];

  void rename(String id, String name) =>
      _pinned.value = [for (final row in _pinned.value) row.id == id ? row.copyWith(name: name) : row];

  /// Moves a row under another one. Null for the top.
  void move(HomeRow row, {required HomeRow? under}) {
    final order = [...all]..remove(row);
    order.insert(under == null ? 0 : order.indexOf(under) + 1, row);
    if (offersRequests) {
      _requestsAt.value = order.indexOf(const RequestsRow());
    }
    var above = 0;
    final placed = <PinnedRow>[];
    for (final row in order) {
      switch (row) {
        case HomeSlot():
          above++;
        case RequestsRow():
          continue;
        case PinnedRow():
          placed.add(row.copyWith(slotsAbove: above));
      }
    }
    _pinned.value = placed;
  }
}
