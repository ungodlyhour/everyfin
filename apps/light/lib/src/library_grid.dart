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
  int letter = 1;
  GridPart part = GridPart.covers;

  int get row => index ~/ columns;
  int get first => max(0, row - rows + 1);
  int get start => first * columns;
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

  void move(Key key, int tools) {
    switch (part) {
      case GridPart.tools:
        if (key == Key.down && total > 0) part = GridPart.covers;
        if (key == Key.left && tool > 0) tool--;
        if (key == Key.right && tool < tools - 1) tool++;
      case GridPart.letters:
        if (key == Key.left || key == Key.back) jump(index);
        if (key == Key.up && letter > 0) letter--;
        if (key == Key.down && letter + 1 < alphabet.length) letter++;
      case GridPart.covers:
        if (total == 0) return;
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
            part = GridPart.letters;
          } else {
            index++;
          }
        }
    }
  }
}
