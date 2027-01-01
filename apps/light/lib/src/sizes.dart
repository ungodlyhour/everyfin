import 'dart:math';

typedef Sizes = Map<String, dynamic>;

/// What [sizesAt] changes. The stylesheet has them under the same names.
const resized = [
  'canvas',
  'growth',
  'rowsTop',
  'summaryLines',
  'summaryBelow',
  'backdrop',
  'example',
  'keyHeight',
  'padHeight',
  'albumSize',
  'requestWidth',
  'serverSide',
  'entryCode',
  'pairNumber',
  'splitSquare',
  'splitPoster',
  'playingCover',
  'songSide',
  'songBeside',
  'songTimeline',
];

/// The sizes where everything is drawn at [percent] of what is [usual]: the larger, the smaller the canvas, as in TvCanvas
/// in the client. Large pictures give way where it is lower, so that the words beside them still fit. What fills a part of
/// the screen, and not a number of units, grows with it.
Sizes sizesAt(Sizes usual, int percent) {
  int number(String name) => (usual[name] as num).round();
  int width(String name) => (usual[name]['w'] as num).round();
  int height(String name) => (usual[name]['h'] as num).round();
  Sizes scaled(String name, double by) => {'w': (width(name) * by).round(), 'h': (height(name) * by).round()};
  if (percent == 100) return usual;

  // Rounded up, it still reaches every edge.
  final canvas = {'w': (width('canvas') * 100 / percent).ceil(), 'h': (height('canvas') * 100 / percent).ceil()};
  final wide = canvas['w']!;
  final low = canvas['h']!;
  final growth = max(1.0, wide / width('canvas'));
  final missing = height('canvas') - low;
  final taken = max(0, missing);
  final room = wide - 2 * number('gutter');
  int cover(String name, int most) => [number(name) - missing, number(name) * 2, most].reduce(min);

  // What two columns share is what is beside and between them.
  final columns = 2 * number('entryLeft') + number('entrySpace');
  final serverSide = number('serverSide') * (wide - columns) ~/ (width('canvas') - columns);
  // The number beside the code has as much room as that, and stays in one line.
  final code = min(number('entryCode'), (wide - columns - serverSide - number('entryInset')) ~/ 2);
  final side = cover('songSide', wide ~/ 3);
  final shelf = height('poster') + number('shelfTitle') + number('labelHeight') + number('belowShelf');
  final rowsTop = min(number('rowsTop'), low - shelf);

  /// The picture of what a list belongs to.
  Sizes split(String name) => scaled(name, max(number('splitLeast') / 100, 1 - taken / 2 / height(name)));
  int lines({num above = 0}) =>
      min(number('summaryLines'), (rowsTop - usual['topBar'] - usual['aboveSummary'] - above) ~/ usual['summaryLine']);
  return {
    ...usual,
    'canvas': canvas,
    'growth': growth,
    'rowsTop': rowsTop,
    // Below a title there are fewer lines about it, or none.
    'summaryLines': lines(),
    'summaryBelow': max(0, lines(above: usual['secondLine'])),
    'backdrop': scaled('backdrop', growth),
    'example': scaled('example', wide / width('canvas')),
    'keyHeight': number('keyHeight') - taken ~/ 14,
    'padHeight': number('padHeight') - taken ~/ 14,
    'albumSize': number('albumSize') - taken ~/ 2,
    // Beside the code its explanation takes fewer lines then.
    'requestWidth': number('requestWidth') + taken,
    'serverSide': serverSide,
    'entryCode': code,
    'pairNumber': number('pairNumber') * code ~/ number('entryCode'),
    'splitSquare': split('square'),
    'splitPoster': split('poster'),
    'playingCover': cover('playingCover', max(wide ~/ 4, room - number('playingGap') - number('playingWidth'))),
    'songSide': side,
    'songBeside': max(min(number('songBeside'), wide * number('songShare') ~/ 100), side),
    'songTimeline': min(number('songTimeline'), room),
  };
}
