import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  group('PhotoWalk', () {
    int? step(int from, {int right = 0, int down = 0, bool isRepeat = false}) =>
        PhotoWalk().step(from, total: 20, columns: 6, right: right, down: down, isRepeat: isRepeat);

    test('goes along a line and stops at its ends', () {
      expect(step(7, right: -1), 6);
      expect(step(6, right: -1), 6);
      expect(step(10, right: 1), 11);
      expect(step(11, right: 1), 11);
      expect(step(19, right: 1), 19);
    });

    test('goes to the last picture where the last line is shorter', () => expect(step(17, down: 1), 19));

    test('leads out at the top and at the foot, but not while the key is held', () {
      expect(step(3, down: -1), isNull);
      expect(step(19, down: 1), isNull);
      expect(step(3, down: -1, isRepeat: true), 3);
      expect(step(19, down: 1, isRepeat: true), 19);
    });

    test('takes more lines at once the longer the key is held', () {
      final sut = PhotoWalk();
      var at = 0;
      final steps = <int>[];
      for (var i = 0; i < 20; i++) {
        final next = sut.step(at, total: 1000, columns: 6, down: 1, isRepeat: i > 0)!;
        steps.add((next - at) ~/ 6);
        at = next;
      }

      expect(steps, [...List.filled(6, 1), ...List.filled(6, 2), ...List.filled(6, 4), 8, 8]);
      expect(sut.step(at, total: 1000, columns: 6, down: 1, isRepeat: false), at + 6);
    });
  });
}
