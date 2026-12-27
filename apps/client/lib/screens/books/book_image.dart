import 'package:flutter/widgets.dart';

import 'book_picture.dart';
import 'page_look.dart';

/// A picture on the page of a book. A drawing that is nothing but its lines gets a ground where nobody would see them on
/// the page itself.
class BookImage extends StatelessWidget {
  const BookImage({
    super.key,
    required this.picture,
    required this.paints,
    this.alignment = Alignment.center,
    this.isGapless = false,
    this.description,
    this.errorBuilder,
  });

  final BookPicture picture;

  /// Of the page it is on.
  final PagePaints paints;
  final Alignment alignment;

  /// See [Image.gaplessPlayback].
  final bool isGapless;

  /// Only to be heard. Null for one that says nothing.
  final String? description;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) => Image(
    image: picture,
    fit: BoxFit.contain,
    alignment: alignment,
    gaplessPlayback: isGapless,
    semanticLabel: description,
    excludeFromSemantics: description == null,
    errorBuilder: errorBuilder,
    // What the picture is made of is known as soon as it is there.
    frameBuilder: (context, child, frame, _) => switch (picture.shades) {
      final shades? when frame != null => switch (shades.groundOn(paints)) {
        final Color ground => CustomPaint(
          painter: _GroundPainter(color: ground, picture: shades.size, alignment: alignment),
          child: child,
        ),
        null => child,
      },
      _ => child,
    },
  );
}

/// A little larger than the picture, whose lines often go up to its edge.
class _GroundPainter extends CustomPainter {
  const _GroundPainter({required this.color, required this.picture, required this.alignment});

  static const _margin = 8.0;

  final Color color;
  final Size picture;
  final Alignment alignment;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = applyBoxFit(BoxFit.contain, picture, size).destination;
    canvas.drawRect(alignment.inscribe(shown, Offset.zero & size).inflate(_margin), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GroundPainter old) => old.color != color || old.picture != picture || old.alignment != alignment;
}
