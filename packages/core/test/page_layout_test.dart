import 'package:core/core.dart';
import 'package:test/test.dart';

import 'archives.dart';
import 'fakes.dart';

/// Text in which every letter is half as wide as it is high, and lines break anywhere.
class _Typed implements LaidText {
  _Typed(this.text, {required this.size, required this.lineHeight, required this.room});

  final String text;
  final double size;
  final double? room;

  @override
  final double lineHeight;

  int get _perLine => room == null ? text.length : room! * 2 ~/ size;

  @override
  double get width => room ?? text.length * size / 2;

  @override
  int get lineCount => (text.length / _perLine).ceil();

  @override
  int startOf(int line) => line * _perLine;
}

void main() {
  PageLook newLook({TextSize size = TextSize.medium, bool hasTwoColumns = true}) => PageLook(
    BookPreferences(MemoryStore(), 'me')
      ..textSize.value = size
      ..hasTwoColumns.value = hasTwoColumns,
    width: 1280,
    height: 720,
  );

  Future<List<LaidPage<_Typed>>> make(
    String body, {
    PageLook? look,
    bool isRightToLeft = false,
    Map<String, Object> pictures = const {},
  }) async {
    final book = await openEpub(
      newNovel(
        extra: {
          'OEBPS/text/one.xhtml': '<html><body>$body</body></html>',
          for (final MapEntry(:key, :value) in pictures.entries) 'OEBPS/text/$key': value,
        },
      ),
    );
    final shown = look ?? newLook();
    return PageLayout(
      book: book,
      look: shown,
      isRightToLeft: isRightToLeft,
      set: (block, {width}) {
        final size = shown.fontSizeOf(block);
        return _Typed(block.text, size: size, lineHeight: size * shown.lineShareOf(block), room: width);
      },
    ).make((await book.getChapter(0)).blocks);
  }

  for (final size in TextSize.values) {
    for (final isRightToLeft in [true, false]) {
      test(
        '${size.name} text${isRightToLeft ? ' from right to left' : ''} is all there, and stays on the page',
        () async {
          final look = newLook(size: size);
          final body = [
            for (var i = 0; i < 60; i++) ...[
              if (i % 15 == 0) '<h2>Heading $i</h2>',
              i % 7 == 0 ? '<ul><li>${'Item $i. ' * 20}</li></ul>' : '<p>${'Line $i. ' * 20}</p>',
              if (i % 20 == 10) '<hr/>',
            ],
          ].join();

          final pages = await make(body, look: look, isRightToLeft: isRightToLeft);

          final area = look.pageArea;
          for (final (index, page) in pages.indexed) {
            expect(page.start, index == 0 ? 0 : pages[index - 1].end);
            for (final PagePiece(:place) in page.pieces) {
              expect(place.left, greaterThanOrEqualTo(area.left - 0.1));
              expect(place.right, lessThanOrEqualTo(area.right + 0.1));
              expect(place.top, greaterThanOrEqualTo(area.top - 0.1));
              expect(place.bottom, lessThanOrEqualTo(area.bottom + 0.1));
            }
          }
        },
      );
    }
  }

  test('the last line of a paragraph does not stand alone in the next column', () async {
    final look = newLook(hasTwoColumns: false);
    final perLine = look.columnWidth * 2 ~/ look.fontSize;
    for (var before = 1; before < 20; before++) {
      final pages = await make('${'<p>One</p>' * before}<p>${'x' * perLine * 4}</p>', look: look);

      final parts = [
        for (final page in pages)
          for (final piece in page.pieces.whereType<LinesPiece<_Typed>>())
            if (piece.text.startsWith('x')) (piece.place.height / piece.paragraph.lineHeight).round(),
      ];
      expect(parts.fold(0, (sum, count) => sum + count), 4);
      expect(parts, isNot(contains(1)), reason: '$before before it');
    }
  });

  test('the number of an item stands beside it, on the other side where lines run from the right', () async {
    for (final isRightToLeft in [false, true]) {
      final page = (await make('<ol><li>First</li></ol>', isRightToLeft: isRightToLeft)).single;

      final [number, item] = page.pieces.cast<LinesPiece<_Typed>>();
      expect((number.paragraph.text, item.text), ('1.', 'First'));
      expect(
        isRightToLeft ? number.place.left : item.place.left,
        greaterThan(isRightToLeft ? item.place.right : number.place.right),
      );
      expect(page.text, 'First');
    }
  });

  test('a picture that stands alone has the whole page, and one among the text only its column', () async {
    final pictures = {'map.png': newPicture(3000, 2000)};
    final look = newLook();
    final alone = (await make('<img src="map.png"/>', pictures: pictures)).single.pieces.single;
    final among = (await make(
      '<p>Before.</p><img src="map.png"/>',
      pictures: pictures,
    )).expand((page) => page.pieces).whereType<PicturePiece<_Typed>>().single;

    expect(alone.place.height, closeTo(look.pageArea.height, 0.1));
    expect(among.place.width, closeTo(look.columnWidth, 0.1));
  });

  test('a picture that is missing is described, and without words nothing takes its place', () async {
    final pages = await make('<p>Before.</p><img src="gone.png" alt="A map"/><img src="gone.png"/>');

    expect(pages.single.text, 'Before.\nA map');
    expect(await make(' '), isEmpty);
  });
}
