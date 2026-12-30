import '../lib/src/remote.dart';

void check(bool holds, String what) {
  if (!holds) throw StateError(what);
}

void main() {
  check(Key.of(10009) == Key.back && Key.of(27) == Key.back, 'Back and Escape leave the same page');
  check(Key.of(13) == Key.ok && Key.of(65376) == Key.ok, 'Done on the keyboard is OK');
  check(Key.of(0) == null, 'Other keys stay with the TV');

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
  window.clear(release);
  check(window.values.isEmpty && released.contains(last), 'Leaving a page drops every remaining card');
  print('Passed remote and card lifetime checks');
}
