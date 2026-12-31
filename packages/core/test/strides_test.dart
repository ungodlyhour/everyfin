import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  group(Strides, () {
    test('goes further the longer a key is held, and begins anew with the next press', () {
      final sut = Strides(const [1, 3]);
      expect(sut.take(isRepeat: false), 1);
      expect([for (var i = 0; i < repeatsPerStride; i++) sut.take(isRepeat: true)].last, 3);
      expect(sut.take(isRepeat: false), 1);
    });
  });

  group(RowStrides, () {
    int hold(int count) {
      final sut = RowStrides()..take(isRepeat: false, count: count);
      return [for (var i = 0; i < 100; i++) sut.take(isRepeat: true, count: count)].last;
    }

    test('goes row by row through a short list', () => expect(hold(99), 1));

    test('goes faster the longer the list is', () {
      expect(hold(500), 10);
      expect(hold(100000), 200);
    });
  });
}
