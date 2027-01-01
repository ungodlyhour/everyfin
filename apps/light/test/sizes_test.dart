import 'package:light/src/sizes.dart';
import 'package:test/test.dart';

void main() {
  final Sizes usual = {
    'canvas': {'w': 1280, 'h': 720},
    'poster': {'w': 146, 'h': 219},
    'square': {'w': 176, 'h': 176},
    'backdrop': {'w': 960, 'h': 540},
    'example': {'w': 320, 'h': 180},
    'growth': 1,
    'gutter': 56,
    'rowsTop': 340,
    'topBar': 92,
    'aboveSummary': 118.25,
    'secondLine': 30.25,
    'summaryLine': 25.2,
    'summaryLines': 2,
    'summaryBelow': 2,
    'shelfTitle': 40,
    'labelHeight': 54,
    'belowShelf': 14,
    'keyHeight': 52,
    'padHeight': 66,
    'albumSize': 300,
    'requestWidth': 585,
    'entryLeft': 110,
    'entrySpace': 70,
    'serverSide': 450,
    'entryCode': 230,
    'entryInset': 28,
    'pairNumber': 76,
    'splitLeast': 50,
    'playingCover': 430,
    'playingWidth': 560,
    'playingGap': 60,
    'songSide': 350,
    'songBeside': 350,
    'songShare': 40,
    'songTimeline': 1040,
    'navHeight': 44,
  };

  test('keeps every size at 100 %', () => expect(sizesAt(usual, 100), same(usual)));

  test('gives the words beside large pictures their room where everything is larger', () {
    final sizes = sizesAt(usual, 125);
    expect(sizes['canvas'], {'w': 1024, 'h': 576});
    expect(sizes['rowsTop'], 249, reason: 'the first row of Home still fits');
    expect([sizes['summaryLines'], sizes['summaryBelow']], [1, 0], reason: 'with what there is room for above it');
    expect([sizes['albumSize'], sizes['keyHeight']], [228, 42]);
    expect(
      [sizes['splitSquare'], sizes['splitPoster']],
      [
        {'w': 104, 'h': 104},
        {'w': 98, 'h': 147},
      ],
    );
    expect(
      [sizes['playingCover'], sizes['songSide'], sizes['songBeside'], sizes['songTimeline']],
      [286, 206, 350, 912],
    );
    expect([sizes['requestWidth'], sizes['serverSide']], [729, 333]);
    expect([sizes['entryCode'], sizes['pairNumber']], [186, 61], reason: 'as much for the number as for the code');
    expect(sizes['backdrop'], usual['backdrop']);
    expect(sizes['growth'], 1);
    expect(sizes['navHeight'], 44);
  });

  test('lets only what fills the screen grow where everything is smaller', () {
    final sizes = sizesAt(usual, 80);
    expect(sizes['canvas'], {'w': 1600, 'h': 900});
    expect(sizes['backdrop'], {'w': 1200, 'h': 675});
    expect(sizes['growth'], 1.25, reason: 'subtitles go with the film');
    expect([sizes['summaryLines'], sizes['summaryBelow']], [2, 2]);
    expect([sizes['rowsTop'], sizes['albumSize'], sizes['keyHeight']], [340, 300, 52]);
    expect(sizes['splitPoster'], sizes['poster'], reason: 'there is room for all of it');
    expect([sizes['entryCode'], sizes['pairNumber']], [230, 76]);
    expect([sizes['playingCover'], sizes['songSide'], sizes['songTimeline']], [610, 530, 1040]);
  });

  test('has a canvas that reaches the edges at every level', () {
    for (final percent in [80, 90, 110, 125]) {
      final canvas = sizesAt(usual, percent)['canvas'];
      expect(canvas['w'] * percent, inInclusiveRange(1280 * 100, 1280 * 100 + percent));
      expect(canvas['h'] * percent, inInclusiveRange(720 * 100, 720 * 100 + percent));
    }
  });

  test('names all it changes', () {
    final sizes = sizesAt(usual, 80), larger = sizesAt(usual, 125);
    for (final name in usual.keys) {
      if (sizes[name] != usual[name] || larger[name] != usual[name]) expect(resized, contains(name));
    }
  });
}
