import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../theme.dart';
import 'book_image.dart';
import 'book_picture.dart';
import 'page_layout.dart';
import 'page_look.dart';

/// One page of text over the whole screen, with where it is in the book below it.
class TextPageView extends StatelessWidget {
  const TextPageView({
    super.key,
    required this.page,
    required this.getPicture,
    required this.heading,
    required this.progress,
  });

  final BookPage page;
  final BookPicture Function(PictureBlock picture) getPicture;
  final String heading;
  final String progress;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ColoredBox(
      color: page.look.paints.paper,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label: page.text,
            child: CustomPaint(
              painter: _PagePainter(page: page, color: page.look.paints.quiet),
              isComplex: true,
            ),
          ),
          for (final piece in page.pieces)
            if (piece case PicturePiece(:final place, :final picture))
              Positioned.fromRect(
                rect: place.rect,
                child: BookImage(
                  picture: getPicture(picture),
                  paints: page.look.paints,
                  description: picture.description,
                  errorBuilder: (_, _, _) => Center(
                    child: Text(picture.description, style: _footer, textAlign: TextAlign.center),
                  ),
                ),
              ),
          Positioned(
            left: page.look.pageArea.left,
            right: page.look.screen.width - page.look.singlePage.right,
            bottom: page.look.footer,
            child: Row(
              spacing: 40,
              children: [
                Expanded(
                  child: Text(heading, style: _footer, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Text(progress, style: _footer),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  TextStyle get _footer => TextStyles.small.copyWith(color: page.look.paints.quiet);
}

class _PagePainter extends CustomPainter {
  const _PagePainter({required this.page, required this.color});

  static const _dot = 3.0;
  static const _dotGap = 26.0;
  static const _overhang = 12.0;

  final BookPage page;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final piece in page.pieces) {
      switch (piece) {
        case LinesPiece(:final place, :final paragraph, :final above):
          final lines = place.rect;
          canvas
            ..save()
            // Letters that lean may reach past the edge of the column.
            ..clipRect(Rect.fromLTRB(lines.left - _overhang, lines.top, lines.right + _overhang, lines.bottom));
          paragraph.painter.paint(canvas, lines.topLeft.translate(0, -above));
          canvas.restore();
        case RulePiece(:final place):
          for (final step in [-1, 0, 1]) {
            canvas.drawCircle(place.rect.center.translate(step * _dotGap, 0), _dot, Paint()..color = color);
          }
        case PicturePiece():
          break;
      }
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) => old.page != page || old.color != color;
}
