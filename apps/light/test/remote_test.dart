import 'package:core/core.dart';

import '../lib/src/remote.dart';

void check(bool holds, String what) {
  if (!holds) throw StateError(what);
}

void main() {
  check(Key.of(10009) == Key.back && Key.of(27) == Key.back, 'Back and Escape leave the same page');
  check(Key.of(13) == Key.ok && Key.of(65376) == Key.ok, 'Done on the keyboard is OK');
  check(Key.of(0) == null, 'Other keys stay with the TV');
  check(
    const ControlPress(ControlButton.play).isPlay && const ControlPress(ControlButton.playPause).isPlay,
    'Play has a key of its own or one with pause',
  );
  check(!const ControlPress(ControlButton.pause).isPlay, 'Pause plays nothing');

  final remote = Remote([1, 10, 2, 1]);
  check(!remote.move(Key.left) && !remote.move(Key.up), 'The first button keeps the highlight');
  remote.move(Key.down);
  for (var i = 1; i < 10; i++) {
    check(remote.move(Key.right) && remote.column == i, 'Right moves one card');
  }
  check(!remote.move(Key.right), 'The last card stays selected');
  remote.move(Key.down);
  check(remote.column == 0 && remote.move(Key.right), 'A new row starts at its first card');
  remote.move(Key.down);
  check(!remote.move(Key.down) && remote.column == 0, 'The last row keeps the highlight');
  remote.move(Key.up);
  check(remote.column == 1, 'Up returns to the second card');
  remote.move(Key.up);
  check(remote.column == 9 && remote.move(Key.left), 'The longer row kept its own place');
  remote.remember(2, -1);
  check(remote.at(2) == 0, 'An unknown episode starts the row at the beginning');
  remote.append(2);
  check(remote.column == 8, 'The highlight stays in place when another row arrives');
  for (var i = 0; i < 3; i++) {
    remote.move(Key.down);
  }
  check(remote.row == 4 && remote.column == 0 && remote.move(Key.right), 'The new row can be reached');
  remote.insert(1, 3);
  check(remote.row == 5 && remote.column == 1 && remote.at(2) == 8, 'A row above it leaves the highlight where it is');
  remote.removeAt(1);
  check(remote.row == 4 && remote.column == 1 && remote.at(1) == 8, 'So does one that goes');
  remote.change(1, 4, 8);
  check(remote.at(1) == 3, 'A row with fewer cards keeps its last one');
  remote.removeAt(4);
  check(remote.row == 3 && remote.column == 0, 'The highlight goes up when its row was the last');

  final among = Remote([2, 3, 4], lists: {1});
  among.move(Key.right);
  for (var i = 0; i < 3; i++) {
    check(among.move(Key.down) && among.row == 1 && among.column == i, 'Down goes through what lies below each other');
  }
  check(!among.move(Key.right), 'Nothing is beside it');
  among
    ..move(Key.down)
    ..move(Key.up);
  check(among.row == 1 && among.column == 2 && among.move(Key.up), 'Up comes back to the last of them');
  among
    ..move(Key.up)
    ..move(Key.up);
  check(among.row == 0 && among.column == 1, 'And leaves them at the first');

  Strip lines(int focus) => Strip.centred(count: 50, step: 58, extent: 580, focus: focus, margin: 40);
  check(lines(3).offset == 0, 'The top of a list stays where it is');
  check(lines(20).offset == 58 * 16, 'In a long list the highlight is in the middle, with whole lines above it');
  check(lines(49).offset == 58 * 50 + 40 - 580, 'There is some room below the last line');

  Strip rows(int focus) => Strip.around(count: 20, step: 134, extent: 680, focus: focus, margin: 80);
  check(rows(1).offset == 0 && rows(19).offset == 20 * 134 + 80 - 680, 'A list of rows ends where its last one does');
  check(rows(5).offset == 5 * 134 + 67 - 340, 'In between a row is right in the middle, and another one can be cut');
  Strip menu(int focus) => Strip.around(count: 12, step: 58, extent: 604, focus: focus);
  check(menu(4).offset == 0, 'The top of a menu stays where it is');
  check(menu(5).offset == 17, 'What is lit is in the middle of a menu, to the pixel');
  check(menu(11).offset == 92, 'The last line of a menu ends where the menu does');

  final window = Window<Object>();
  final released = <Object>{};
  void release(Object card) => check(released.add(card), 'A card and its picture are released only once');
  void show(int focus) {
    final strip = Strip(count: 1000, step: 246, extent: 1836, focus: focus);
    window.show(strip.kept, (_) => Object(), release);
    check(
      strip.first <= focus && focus * strip.step + 219 <= strip.offset + strip.extent,
      'The entire selected cover is visible',
    );
    check(window.values.length <= 10, 'Even a thousand titles keep at most two spare cards');
  }

  show(0);
  final first = window[0];
  final neighbour = window[6];
  show(6);
  check(window[0] == first && released.isEmpty, 'One card outside the screen stays ready');
  show(7);
  check(released.single == first && window[6] == neighbour, 'Only the distant card loses its picture');
  show(999);
  check(released.contains(neighbour), 'The first covers have gone at the end of the row');
  final last = window[999];
  window.dropFrom(999, release);
  check(!window.has(999) && window.has(998) && released.contains(last), 'What moves on is made again');
  final before = window[998];
  window.renew(998, (_) => Object(), release);
  check(window[998] != before && released.contains(before), 'A card that says something else is made again');
  window.clear(release);
  check(window.values.isEmpty && released.contains(last), 'Leaving a page drops every remaining card');
  print('Passed remote and card lifetime checks');
}
