import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  /// A line at a desk, 1000 wide with 600 above it, for two hours: 7.2 seconds for each unit of the page.
  const width = 1000.0;
  const room = 600.0;
  const film = Duration(hours: 2);
  final finest = const TimelineSpan(end: film).finest;

  late LineHold sut;

  setUp(() => sut = LineHold(finest: finest));

  bool moveTo(double along, {double off = 0}) => sut.moveTo(along, off: off, width: width, room: room);

  /// How much of the film the mark goes for each unit that the hand goes to the right at that height.
  double secondsAt(double off) {
    sut = LineHold(finest: finest);
    moveTo(500);
    moveTo(500, off: off);
    final from = sut.share;
    moveTo(510, off: off);
    return (sut.share - from) * film.inSeconds / 10;
  }

  test('on the line and near it, the mark is under the hand', () {
    for (final (along, off) in [(100.0, 0.0), (700.0, 48.0), (250.0, -48.0)]) {
      expect(moveTo(along, off: off), isFalse);
      expect((sut.share, sut.scale), (along / width, 1.0));
    }
  });

  test('the farther the hand is from the line, the shorter a step is, down to half a second', () {
    final steps = [
      for (final off in [0.0, 60.0, 120.0, 200.0, 300.0, 360.0, 500.0]) secondsAt(-off),
    ];
    expect(steps.first, closeTo(7.2, 0.001));
    for (var i = 1; i < 6; i++) {
      expect(steps[i], lessThan(steps[i - 1]));
    }
    expect(steps[5], closeTo(0.5, 0.001));
    expect(steps[6], closeTo(0.5, 0.001));
    expect(secondsAt(200), closeTo(secondsAt(-200), 0.001), reason: 'below the line as above it');
  });

  test('begins to be so without a leap', () {
    expect(secondsAt(-49), closeTo(7.2, 0.1));
  });

  test('up and down move nothing', () {
    moveTo(300);
    for (var off = 0.0; off <= 500; off += 7) {
      moveTo(300, off: -off);
      expect(sut.share, closeTo(0.3, 1e-9));
    }
  });

  test('says when the hand is back on the line, where the mark is under it again', () {
    moveTo(300);
    moveTo(300, off: -360);
    moveTo(500, off: -360);
    expect(sut.share, closeTo(0.3 + 200 * 0.5 / film.inSeconds, 1e-9));

    expect(moveTo(500, off: -20), isTrue);
    expect((sut.share, sut.scale), (0.5, 1.0));
    expect(moveTo(501), isFalse);
  });

  test('never leaves the line', () {
    moveTo(-40);
    expect(sut.share, 0);
    moveTo(990);
    moveTo(990, off: -100);
    moveTo(3000, off: -100);
    expect(sut.share, 1);
  });

  test('a song has no finer steps than those on its line', () {
    sut = LineHold(finest: const TimelineSpan(end: Duration(minutes: 4)).finest);
    moveTo(300);
    expect(moveTo(500, off: -400), isFalse);
    expect((sut.share, sut.scale), (0.5, 1.0));
    expect(moveTo(500), isFalse);
  });

  test('a remote that points is on the line for longer', () {
    sut = LineHold(finest: finest, zone: pointerLineZone);
    moveTo(300);
    moveTo(400, off: -80);
    expect((sut.share, sut.scale), (0.4, 1.0));
    moveTo(400, off: -90);
    expect(sut.scale, lessThan(1));
  });

  test('where there is hardly any room above the line, it is the finest at once', () {
    moveTo(300);
    sut.moveTo(400, off: 49, width: width, room: 40);
    expect(sut.scale, closeTo(0.5 / 7.2, 1e-9));
  });

  test('follows a line that changes under the hand', () {
    moveTo(300);
    sut.moveTo(300, off: 0, width: 600, room: room);
    expect(sut.share, 0.5);
  });
}
