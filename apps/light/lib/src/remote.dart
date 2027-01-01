import 'dart:math';

import 'package:core/core.dart';

enum Key {
  left,
  right,
  up,
  down,
  ok,
  back;

  static Key? of(int code) => switch (code) {
    37 => left,
    38 => up,
    39 => right,
    40 => down,
    13 || 65376 => ok,
    27 || 10009 || 65385 => back,
    _ => null,
  };
}

extension PlayKey on ControlRequest {
  /// Some remotes have a key that plays, others one that pauses as well.
  bool get isPlay => switch (this) {
    ControlPress(button: ControlButton.play || ControlButton.playPause) => true,
    _ => false,
  };
}

/// Each row remembers its column even after all its cards have left the screen.
class Remote {
  Remote(this.lengths, {this.row = 0, int column = 0, this.lists = const {}})
    : _columns = List.filled(lengths.length, 0, growable: true) {
    _columns[row] = column;
  }

  final List<int> lengths;
  final List<int> _columns;

  /// The rows with everything below each other rather than side by side.
  final Set<int> lists;
  int row;
  int get column => _columns[row];
  int at(int row) => _columns[row];
  void remember(int row, int column) => _columns[row] = column.clamp(0, lengths[row] - 1);

  void append(int length) {
    lengths.add(length);
    _columns.add(0);
  }

  /// Another row comes before the one at [row].
  void insert(int row, int length) {
    lengths.insert(row, length);
    _columns.insert(row, 0);
    if (this.row >= row) this.row++;
  }

  void removeAt(int row) {
    lengths.removeAt(row);
    _columns.removeAt(row);
    if (this.row > row || this.row == lengths.length) this.row--;
  }

  /// A row has other cards now. The highlight comes to the one at [column].
  void change(int row, int length, int column) {
    lengths[row] = length;
    remember(row, column);
  }

  bool move(Key key) {
    final (back, on) = lists.contains(row) ? (Key.up, Key.down) : (Key.left, Key.right);
    switch (key) {
      case _ when key == back && column > 0:
        _columns[row]--;
      case _ when key == on && column + 1 < lengths[row]:
        _columns[row]++;
      case Key.up when row > 0:
        row--;
      case Key.down when row + 1 < lengths.length:
        row++;
      default:
        return false;
    }
    return true;
  }
}

/// Keep full cards on either side of the highlight where there is room.
class Strip {
  Strip({
    required this.count,
    required this.step,
    required this.extent,
    required int focus,
    bool alignStart = false,
    int margin = 0,
  }) : offset = alignStart
           ? min(focus * step, max(0, count * step + margin - extent))
           : min(max(0, focus - extent ~/ step + 2), max(0, count - extent ~/ step)) * step;

  /// The highlight stays in the middle for as long as there is something on both sides of it. Below the last there is a
  /// [margin].
  Strip.centred({
    required this.count,
    required this.step,
    required this.extent,
    required int focus,
    required int margin,
  }) : offset = ((focus + 0.5 - extent / step / 2).round() * step).clamp(0, max(0, count * step + margin - extent));

  /// The same for a list that can begin with a part of a row.
  Strip.around({required this.count, required this.step, required this.extent, required int focus, int margin = 0})
    : offset = ((focus + 0.5) * step - extent / 2).round().clamp(0, max(0, count * step + margin - extent));

  final int count;
  final int step;
  final int extent;
  final int offset;
  int get first => offset ~/ step;
  int get end => min(count, ((offset + extent) / step).ceil());

  Iterable<int> get kept sync* {
    for (var i = max(0, first - 1); i < min(count, end + 1); i++) {
      yield i;
    }
  }
}

/// Owns exactly the things on screen and their immediate neighbours.
class Window<T extends Object> {
  final _kept = <int, T>{};
  bool has(int index) => _kept.containsKey(index);
  T operator [](int index) => _kept[index]!;
  Iterable<T> get values => _kept.values;

  void show(Iterable<int> wanted, T Function(int) create, void Function(T) release) {
    final places = wanted.toSet();
    for (final index in _kept.keys.where((i) => !places.contains(i)).toList()) {
      release(_kept.remove(index)!);
    }
    for (final index in places) {
      _kept.putIfAbsent(index, () => create(index));
    }
  }

  /// Lets go of those that are of no use any more, wherever they are.
  void drop(bool Function(T) test, void Function(T) release) => _kept.removeWhere((_, thing) {
    final isDropped = test(thing);
    if (isDropped) release(thing);
    return isDropped;
  });

  /// Makes the one at [index] anew.
  void renew(int index, T Function(int) create, void Function(T) release) {
    release(_kept.remove(index)!);
    _kept[index] = create(index);
  }

  /// For when others take the places from [index] on.
  void dropFrom(int index, void Function(T) release) {
    for (final late in _kept.keys.where((i) => i >= index).toList()) {
      release(_kept.remove(late)!);
    }
  }

  void clear(void Function(T) release) {
    _kept.values.forEach(release);
    _kept.clear();
  }
}
