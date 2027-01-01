import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../theme.dart';
import 'page_look.dart';

typedef BookPage = LaidPage<PaintedText>;

/// A paragraph with what draws it.
class PaintedText implements LaidText {
  const PaintedText(this.painter, {required this.lineHeight, required this.isRightToLeft});

  final TextPainter painter;
  final bool isRightToLeft;

  @override
  final double lineHeight;

  @override
  double get width => painter.width;

  @override
  int get lineCount => (painter.height / lineHeight).round();

  @override
  int startOf(int line) {
    final inside = Offset(isRightToLeft ? painter.width : 0, line * lineHeight + lineHeight / 2);
    return painter.getLineBoundary(painter.getPositionForOffset(inside)).start;
  }
}

/// Lays out the text of a book with the typeface of what is [around] its pages.
class _PagePrinter {
  _PagePrinter(this.look, this.around, {required this.isRightToLeft});

  final PageLook look;
  final TextStyle around;
  final bool isRightToLeft;

  /// For each size of the letters and the room around them, which small headings have less of than the text. Lines are
  /// laid out in whole pixels, so it is not quite what was asked for.
  final _lineHeights = <(double?, double?), double>{};

  PaintedText set(TextBlock block, {double? width}) {
    final style = around
        .merge(TextStyles.body)
        .copyWith(
          color: look.paints.ink,
          fontSize: look.fontSizeOf(block),
          height: look.lineShareOf(block),
          fontWeight: block.heading > 0 ? FontWeight.w700 : null,
        );
    final painter = TextPainter(
      text: TextSpan(style: style, children: [for (final run in block.runs) _spanOf(run, style)]),
      textDirection: isRightToLeft ? TextDirection.rtl : TextDirection.ltr,
      textAlign: switch (block.placement) {
        TextPlacement.centre => TextAlign.center,
        TextPlacement.end => TextAlign.end,
        TextPlacement.start => TextAlign.start,
      },
      // Letters from other scripts may not push the lines apart, or columns would not line up.
      strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
    )..layout(minWidth: width ?? 0, maxWidth: width ?? double.infinity);
    final lineHeight = _lineHeights[(style.fontSize, style.height)] ??= painter.preferredLineHeight;
    return PaintedText(painter, lineHeight: lineHeight, isRightToLeft: isRightToLeft);
  }

  static TextSpan _spanOf(TextRun run, TextStyle style) => TextSpan(
    text: run.text,
    style: TextStyle(
      fontStyle: run.isItalic ? FontStyle.italic : null,
      fontWeight: run.isBold ? FontWeight.w700 : null,
      fontSize: run.isSmall ? style.fontSize! * PageLook.smallShare : null,
    ),
  );
}

/// Makes the pages of [book] look like this from now on. The style of what is [around] them has the typeface.
PageMaker<BookPage> pageMaker(Epub book, PageLook look, {required TextStyle around}) =>
    (blocks, {required isRightToLeft}) => PageLayout(
      book: book,
      look: look,
      isRightToLeft: isRightToLeft,
      set: _PagePrinter(look, around, isRightToLeft: isRightToLeft).set,
    ).make(blocks);
