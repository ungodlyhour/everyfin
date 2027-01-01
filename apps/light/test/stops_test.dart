import 'package:test/test.dart';

import '../lib/src/remote.dart';
import '../lib/src/stops.dart';

void main() {
  late List<String> done;
  late Stops<String> sut;

  /// A story, some [buttons], and two things to choose before playing.
  void tell({List<String> buttons = const ['play', 'trailer', 'more']}) {
    for (final line in [
      const ['story'],
      buttons,
      const ['audio', 'subtitles'],
    ]) {
      sut.line();
      for (final name in line) {
        sut.add(name, name, () => done.add(name));
      }
    }
  }

  setUp(() {
    done = [];
    sut = Stops();
    tell();
  });

  String? lead(String from, Key key) => switch (sut.lead(sut.find(from)!, key)) {
    final at? => sut.nameAt(at),
    null => null,
  };

  for (final (from, key, to) in const [
    ('play', Key.right, 'trailer'),
    ('play', Key.left, 'play'),
    ('more', Key.right, 'more'),
    ('subtitles', Key.right, 'subtitles'),
    ('audio', Key.left, 'audio'),
    ('play', Key.up, 'story'),
    ('play', Key.down, 'audio'),
    ('story', Key.up, null),
    ('subtitles', Key.down, null),
    ('play', Key.ok, null),
  ]) {
    test('${key.name} from $from leads to ${to ?? 'what is around them'}', () => expect(lead(from, key), to));
  }

  test('comes back to where somebody was in a line', () {
    expect(lead('trailer', Key.down), 'audio');
    expect(lead('audio', Key.up), 'trailer');
  });

  test('comes back to it when everything is told anew', () {
    lead('more', Key.down);
    sut.clear();
    tell(buttons: ['play', 'replay', 'trailer', 'more']);

    expect(lead('audio', Key.up), 'more');
  });

  test('begins a line with its first stop when the one somebody was on is gone', () {
    lead('trailer', Key.down);
    sut.clear();
    tell(buttons: ['play', 'more']);

    expect(lead('audio', Key.up), 'play');
  });

  test('does what belongs to the one that was chosen', () {
    sut.choose(sut.find('trailer')!);

    expect(done, ['trailer']);
  });

  test('knows nothing of what is no longer there', () {
    sut.clear();

    expect(sut.find('play'), isNull);
    expect(sut.find(null), isNull);
  });
}
