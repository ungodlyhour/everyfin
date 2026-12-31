import 'dart:math';

import 'remote.dart';

enum GridPart { tools, covers, letters }

class LibraryGrid {
  LibraryGrid({this.rows = 2, this.columns = 7});

  final int rows;
  final int columns;
  static const alphabet = '#ABCDEFGHIJKLMNOPQRSTUVWXYZ';

  int total = 0;
  int index = 0;
  int tool = 0;
  int letter = 0;
  GridPart part = GridPart.covers;

  /// Stands where another one did, which had room for more or fewer.
  void follow(LibraryGrid other) {
    total = other.total;
    index = other.index;
    tool = other.tool;
    letter = other.letter;
    part = other.part;
  }

  int get row => index ~/ columns;
  int get rowCount => (total + columns - 1) ~/ columns;
  int get first => min(row, max(0, rowCount - rows));
  int offset(int step, int viewport) => min(row * step, max(0, rowCount * step - viewport));
  int get start => first * columns;

  /// The covers of which something is in sight, once the rows are moved up by [offset]. Below the top of the first there is
  /// [room] for them.
  Iterable<int> inSight(int offset, int step, int room) sync* {
    for (var i = offset ~/ step * columns; i < min(total, (offset + room + step - 1) ~/ step * columns); i++) {
      yield i;
    }
  }

  int get end => min(total, start + rows * columns);

  Iterable<int> get kept sync* {
    for (int i = max(0, start - columns); i < min(total, end + columns); i++) {
      yield i;
    }
  }

  void jump(int to) {
    index = to.clamp(0, max(0, total - 1));
    part = total == 0 ? GridPart.tools : GridPart.covers;
  }

  void page(int direction) {
    if (direction > 0) {
      jump(index >= 2 * columns ? index - 2 * columns : index % columns);
    } else {
      jump(index + 2 * columns);
    }
  }

  void move(Key key, int tools, {bool letters = true, bool repeat = false}) {
    switch (part) {
      case GridPart.tools:
        if (key == Key.down && total > 0) part = GridPart.covers;
        if (key == Key.left && tool > 0) tool--;
        if (key == Key.right && tool < tools - 1) tool++;
      case GridPart.letters:
        if (key == Key.left || key == Key.back) part = GridPart.covers;
        if (key == Key.up) {
          if (letter == 0) {
            part = GridPart.tools;
          } else {
            letter--;
          }
        }
        if (key == Key.down && letter + 1 < alphabet.length) letter++;
      case GridPart.covers:
        if (total == 0 && key != Key.up) return;
        if (key == Key.up) {
          if (row == 0) {
            part = GridPart.tools;
          } else {
            index -= columns;
          }
        }
        if (key == Key.down && (row + 1) * columns < total) index = min(total - 1, index + columns);
        if (key == Key.left && index % columns > 0) index--;
        if (key == Key.right) {
          if ((index + 1) % columns == 0 || index + 1 == total) {
            if (letters && !repeat) part = GridPart.letters;
          } else {
            index++;
          }
        }
    }
  }
}
