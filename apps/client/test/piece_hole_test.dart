import 'package:client/platform/web/piece_hole.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (what, place, had, pieces, end) in <(String, double, List<Stretch>, List<(Stretch, bool)>, double?)>[
    (
      'a picture that begins after its sound',
      0,
      [(start: 1.6, end: 4)],
      [((start: 0, end: 2), true), ((start: 2, end: 4), true), ((start: 4, end: 6), false)],
      1.6,
    ),
    (
      'a picture that only begins in the second piece',
      0,
      [(start: 2.5, end: 4)],
      [((start: 0, end: 2), true), ((start: 2, end: 4), true)],
      2.5,
    ),
    ('a list that begins after its place', 0, [(start: 1.6, end: 4)], [((start: 1.6, end: 4), true)], 1.6),
    (
      'the edge of a piece, with something much later from before',
      1200,
      [(start: 1194, end: 1199.93), (start: 2394, end: 2436)],
      [
        ((start: 1194.08, end: 1200.08), true),
        ((start: 1200.08, end: 1206.08), false),
        ((start: 2394.08, end: 2436), true),
      ],
      null,
    ),
    (
      'a piece that is still to come',
      0,
      [(start: 2, end: 4)],
      [((start: 0, end: 2), false), ((start: 2, end: 4), true)],
      null,
    ),
    ('so little that a browser goes over it', 0, [(start: 0.05, end: 2)], [((start: 0, end: 2), true)], null),
    ('nothing at all', 0, [], [((start: 0, end: 2), true)], null),
    ('a list that nobody has', 0, [(start: 1.6, end: 4)], [], null),
  ]) {
    test('A film goes on ${end == null ? 'nowhere' : 'at $end'}: $what', () {
      expect(findHoleEnd(place, had: had, pieces: pieces), end);
    });
  }
}
