import 'package:client/screens/books/page_layout.dart';
import 'package:client/screens/books/text_page.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/archives.dart';
import 'books_test.dart' show newBook, openBookOf;

void main() {
  for (final phone in const [Size(390, 844), Size(320, 568), Size(1024, 768)]) {
    testWidgets('no line of a long paragraph is cut in half on $phone, after a heading of the same size', (
      tester,
    ) async {
      final words = List.filled(900, 'It was told').join(' ');
      final ctx = await openBookOf(
        tester,
        item: newBook('b1'),
        file: newNovel(extra: {'OEBPS/text/one.xhtml': '<html><body><h5>A small one</h5><p>$words</p></body></html>'}),
        phone: phone,
      );

      for (final size in TextSize.values) {
        ctx.session.books.preferences.textSize.value = size;
        await ctx.settle();
        final pieces = tester
            .widget<TextPageView>(find.byType(TextPageView).first)
            .page
            .pieces
            .cast<LinesPiece<PaintedText>>();
        for (final LinesPiece(:place, :paragraph, :above) in pieces) {
          var edge = 0.0;
          final edges = [edge, for (final line in paragraph.painter.computeLineMetrics()) edge += line.height];
          for (final cut in [above, above + place.height]) {
            expect(edges.any((edge) => (edge - cut).abs() < 0.1), isTrue, reason: '$size: $cut is within a line');
          }
        }
      }
      await ctx.finish();
    });
  }
}
