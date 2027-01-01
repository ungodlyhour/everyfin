import 'dart:math';

import 'book_chapter.dart';
import 'book_preferences.dart';

/// A part of the screen, in its units.
typedef PageArea = Rectangle<double>;

/// How far the text stays away from each edge of the screen.
typedef PageMargins = ({double left, double top, double right, double bottom});

/// How pages of text look: what someone likes, on a screen of this size.
class PageLook {
  /// Across the room, and in a window.
  PageLook(BookPreferences preferences, {required this.width, required this.height})
    : fontSize = _fontSizes[preferences.textSize.value]!,
      spine = null,
      columns = preferences.columns,
      colours = preferences.colours.value,
      footer = _footer,
      _margins = (left: _side, top: _top, right: _side, bottom: _bottom);

  /// In a hand. The usual size is as large as the device wants its texts, and [growth] is what of that no zoom can do. Nothing lies below
  /// what the system has at the [edges].
  PageLook.inHand(
    BookPreferences preferences, {
    required this.width,
    required this.height,
    required PageMargins edges,
    required double growth,
    this.spine,
  }) : fontSize = _handFontSizes[preferences.textSize.value]! * (_isSmall(width, height) ? 1 : _largerPage) * growth,
       columns = spine != null || canHaveColumnsOn(width, height) ? preferences.columns : 1,
       colours = preferences.colours.value,
       footer = max(_least, edges.bottom),
       _margins = (
         left: edges.left + (spine != null || _isSmall(width, height) ? _smallSide : _largeSide),
         top: max(_least, edges.top) + _handGap,
         right: edges.right + (spine != null || _isSmall(width, height) ? _smallSide : _largeSide),
         bottom: max(_least, edges.bottom) + _handFooter,
       );

  /// Whether two pages of text have room beside each other on something held in a hand.
  static bool canHaveColumnsOn(double width, double height) => width >= _leastForColumns && width > height;

  static bool _isSmall(double width, double height) => min(width, height) < _smallBelow;

  static const _fontSizes = {
    TextSize.small: 20.0,
    TextSize.medium: 24.0,
    TextSize.large: 28.0,
    TextSize.larger: 33.0,
    TextSize.largest: 40.0,
  };

  /// An arm away.
  static const _handFontSizes = {
    TextSize.small: 16.0,
    TextSize.medium: 18.5,
    TextSize.large: 21.5,
    TextSize.larger: 25.0,
    TextSize.largest: 30.0,
  };
  static const _largerPage = 1.1;
  static const _smallBelow = 600.0;
  static const _leastForColumns = 900.0;
  static const _smallSide = 26.0;
  static const _largeSide = 56.0;

  /// At the top and the bottom, where the system has nothing.
  static const _least = 14.0;
  static const _handGap = 8.0;

  /// Of the line below the text.
  static const _handFooter = 34.0;
  static const _footer = 20.0;
  static const _top = 50.0;
  static const _bottom = 62.0;
  static const _side = 84.0;
  static const _middle = 80.0;
  static const _lineHeight = 1.5;
  static const _headingLineHeight = 1.25;
  static const _headings = [1.7, 1.4, 1.2, 1.1, 1.0, 1.0];

  /// Longer lines make the eye lose its place on the way back. In widths of a letter that is as wide as high.
  static const _longestLine = 34;

  /// Deeper lists and quotes would leave no room for their text.
  static const _deepestIndent = 4;

  /// Books give the sizes of their pictures for text this large.
  static const _pictureFontSize = 16;

  /// What is left of the size of its letters for a [TextRun.isSmall].
  static const smallShare = 0.7;

  /// Of the screen.
  final double width, height;

  /// Where the page is bent, which no text may cross.
  final PageArea? spine;
  final double fontSize;
  final int columns;
  final PageColours colours;

  /// How far above the lower edge the line stands that says where the page is.
  final double footer;
  final PageMargins _margins;

  double get lineHeight => fontSize * _lineHeight;

  double get paragraphGap => lineHeight * 0.45;

  /// Of a break between two scenes.
  double get ruleHeight => lineHeight * 1.5;

  /// Between the number of an item in a list and its text.
  double get markerGap => fontSize * 0.45;

  /// A heading takes at least two lines of its text along.
  double get roomAfterHeading => paragraphGap + lineHeight * 2;

  double get pictureScale => fontSize / _pictureFontSize;

  /// Everything between the edges of the page.
  PageArea get pageArea => Rectangle(
    _margins.left,
    _margins.top,
    width - _margins.left - _margins.right,
    height - _margins.top - _margins.bottom,
  );

  /// A plate and the heading at the foot of a page never straddle the spine either.
  PageArea get singlePage {
    final area = pageArea;
    return spine == null ? area : Rectangle(area.left, area.top, spine!.left - _smallSide - area.left, area.height);
  }

  /// Of each of the [columns].
  double get columnWidth {
    final room = switch (spine) {
      final gap? when columns == 2 => min(singlePage.width, pageArea.right - gap.right - _smallSide),
      final _? => singlePage.width,
      null => (pageArea.width - _middle * (columns - 1)) / columns,
    };
    return min(room, fontSize * _longestLine);
  }

  PageArea getColumn(int index, {required bool isRightToLeft}) {
    final area = pageArea;
    final wide = columnWidth;
    final taken = wide * columns + _middle * (columns - 1);
    final place = isRightToLeft ? columns - 1 - index : index;
    final left = switch (spine) {
      final gap? when place == 1 => gap.right + _smallSide,
      final _? => singlePage.right - wide,
      null => area.left + (area.width - taken) / 2 + place * (wide + _middle),
    };
    return Rectangle(left, area.top, wide, area.height);
  }

  double fontSizeOf(TextBlock block) => fontSize * (block.heading == 0 ? 1 : _headings[block.heading - 1]);

  /// How high a line of [block] is, in heights of its letters.
  double lineShareOf(TextBlock block) => block.heading > 0 ? _headingLineHeight : _lineHeight;

  double gapBefore(TextBlock block) => block.heading > 0 ? lineHeight : paragraphGap;

  double indentOf(TextBlock block) => min(block.indent, _deepestIndent) * fontSize * 1.3;
}
