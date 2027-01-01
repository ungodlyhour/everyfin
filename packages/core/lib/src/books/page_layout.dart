import 'dart:math';

import 'book_chapter.dart';
import 'book_style.dart';
import 'epub.dart';
import 'page_look.dart';
import 'picture_size.dart';
import 'text_reading.dart';

/// A paragraph that somebody who can draw it has laid out.
abstract interface class LaidText {
  /// As much as its longest line takes.
  double get width;
  double get lineHeight;
  int get lineCount;

  /// How many characters stand before the [line].
  int startOf(int line);
}

/// Lays out [block] in lines of this [width], or in a single one.
typedef TextSetter<T extends LaidText> = T Function(TextBlock block, {double? width});

/// Something on a page of text, at a [place] on the screen.
sealed class PagePiece<T extends LaidText> {
  const PagePiece(this.place);

  final PageArea place;
}

/// Some lines of a [paragraph].
class LinesPiece<T extends LaidText> extends PagePiece<T> {
  const LinesPiece(super.place, {required this.paragraph, this.above = 0, this.text = ''});

  final T paragraph;

  /// How much of the paragraph stands before these lines, on this page or the one before.
  final double above;
  final String text;
}

class PicturePiece<T extends LaidText> extends PagePiece<T> {
  const PicturePiece(super.place, {required this.picture});

  final PictureBlock picture;
}

/// A gap between two scenes.
class RulePiece<T extends LaidText> extends PagePiece<T> {
  const RulePiece(super.place);
}

class LaidPage<T extends LaidText> implements TextPage {
  const LaidPage({required this.look, required this.start, required this.end, required this.pieces});

  /// What it was made for. Pages of an old look stay on screen until the new ones are ready.
  final PageLook look;

  @override
  final int start;
  @override
  final int end;
  final List<PagePiece<T>> pieces;

  String get text => [
    for (final piece in pieces)
      if (piece is LinesPiece<T> && piece.text.isNotEmpty) piece.text,
  ].join('\n');
}

/// Fills pages with the text of a book.
class PageLayout<T extends LaidText> {
  PageLayout({required this.book, required this.look, required this.isRightToLeft, required TextSetter<T> set})
    : _set = set;

  /// How long to work before the screen may move again.
  static const _slice = Duration(milliseconds: 5);
  static const _measuredTogether = 6;

  final Epub book;
  final PageLook look;
  final bool isRightToLeft;
  final TextSetter<T> _set;

  final _pages = <LaidPage<T>>[];
  final _sizes = <PictureBlock, PictureSize?>{};
  late final double _columnWidth = look.columnWidth;
  late final double _height = look.pageArea.height;
  var _pieces = <PagePiece<T>>[];

  /// Null until there is something on the page.
  int? _start;
  int _end = 0;
  int _column = 0;

  /// How far down the column the next line goes.
  double _y = 0;

  /// What goes beside the next line, such as the number in a list.
  ({T text, double indent})? _pendingMarker;

  bool get _isAtTop => _y == 0;

  double get _room => _height - _y;

  Future<List<LaidPage<T>>> make(List<BookBlock> blocks) async {
    await _measure([...blocks.whereType<PictureBlock>()]);
    if (blocks case [final PictureBlock picture]) {
      _fillPage(picture);
      return _pages;
    }

    final watch = Stopwatch()..start();
    for (final block in blocks) {
      switch (block) {
        case TextBlock():
          _addText(block);
        case PictureBlock():
          _addPicture(block);
        case RuleBlock():
          _addRule(block);
      }
      if (watch.elapsed > _slice) {
        await Future<void>.delayed(Duration.zero);
        watch.reset();
      }
    }
    _endPage();
    return _pages;
  }

  Future<void> _measure(List<PictureBlock> pictures) async {
    for (var start = 0; start < pictures.length; start += _measuredTogether) {
      await Future.wait([
        for (final picture in pictures.skip(start).take(_measuredTogether))
          book.getPictureSize(picture.path).then((size) => _sizes[picture] = size),
      ]);
    }
  }

  /// Covers and plates have a page to themselves, however many columns there are.
  void _fillPage(PictureBlock picture) {
    final area = look.singlePage;
    final size = _sizeOf(picture, width: area.width, height: area.height);
    if (size != null) {
      final left = area.left + (area.width - size.width) / 2;
      final top = area.top + (area.height - size.height) / 2;
      _pages.add(
        LaidPage(
          look: look,
          start: picture.start,
          end: picture.end,
          pieces: [PicturePiece(Rectangle(left, top, size.width, size.height), picture: picture)],
        ),
      );
    } else if (picture.description.isNotEmpty) {
      _addText(_describe(picture));
      _endPage();
    }
  }

  void _addText(TextBlock block) {
    final indent = look.indentOf(block);
    final width = _columnWidth - indent;
    final paragraph = _set(block, width: width);
    final lineHeight = paragraph.lineHeight;
    final lines = paragraph.lineCount;
    if (!block.isContinued && !_isAtTop) {
      _y += look.gapBefore(block);
    }
    // A heading at the bottom of a page says nothing about what comes next.
    if (block.heading > 0 && !_isAtTop && _room < lines * lineHeight + look.roomAfterHeading) {
      _endColumn();
    }
    if (block.marker case final String marker) {
      final text = TextBlock(start: block.start, runs: [TextRun(marker)], heading: block.heading);
      _pendingMarker = (text: _set(text), indent: indent);
    }

    var line = 0;
    while (line < lines) {
      final count = _countLines(lines - line, isStart: line == 0, room: _room / lineHeight);
      if (count == 0) {
        _endColumn();
        continue;
      }

      final start = line == 0 ? 0 : paragraph.startOf(line);
      final end = line + count == lines ? block.length : paragraph.startOf(line + count);
      _addMarker(lineHeight);
      _add(
        LinesPiece(
          _place(isRightToLeft ? 0 : indent, width, count * lineHeight),
          paragraph: paragraph,
          above: line * lineHeight,
          text: block.text.substring(start, max(start, end)),
        ),
        start: block.start + start,
        end: block.start + end,
      );
      line += count;
      // What room there still is was left for a reason.
      if (line < lines && !_isAtTop) {
        _endColumn();
      }
    }
  }

  /// Stands beside the first line, in the room left by the indent.
  void _addMarker(double lineHeight) {
    final marker = _pendingMarker;
    if (marker == null) {
      return;
    }

    _pendingMarker = null;
    final (:text, :indent) = marker;
    final left = isRightToLeft
        ? _columnWidth - indent + look.markerGap
        : max(0.0, indent - look.markerGap - text.width);
    _pieces.add(LinesPiece(_place(left, text.width, lineHeight), paragraph: text));
  }

  /// How many lines go into what is left of the column. Leaves no line of a paragraph on its own.
  int _countLines(int left, {required bool isStart, required double room}) {
    // Sums of heights are not exact.
    final fit = (room + 0.01).floor();
    if (fit >= left) {
      return left;
    }

    if (isStart && fit == 1 && !_isAtTop) {
      return 0;
    }

    final count = left - fit == 1 && fit > 2 ? fit - 1 : fit;
    return _isAtTop ? max(1, count) : max(0, count);
  }

  void _addPicture(PictureBlock picture) {
    final size = _sizeOf(picture, width: _columnWidth, height: _height);
    if (size == null) {
      if (picture.description.isNotEmpty) {
        _addText(_describe(picture));
      }
      return;
    }

    if (!_isAtTop) {
      _y += look.paragraphGap;
      if (size.height > _room) {
        _endColumn();
      }
    }
    final left = (_columnWidth - size.width) / 2;
    _add(
      PicturePiece(_place(left, size.width, size.height), picture: picture),
      start: picture.start,
      end: picture.end,
    );
  }

  void _addRule(RuleBlock rule) {
    if (_room < look.ruleHeight) {
      _endColumn();
    }
    _add(RulePiece(_place(0, _columnWidth, look.ruleHeight)), start: rule.start, end: rule.end);
  }

  /// In the units of the screen. Null when it cannot be found out.
  ({double width, double height})? _sizeOf(PictureBlock picture, {required double width, required double height}) {
    final size = _sizes[picture];
    if (size == null || size.width == 0 || size.height == 0) {
      return null;
    }

    final scale = [look.pictureScale, width / size.width, height / size.height].reduce(min);
    return (width: size.width * scale, height: size.height * scale);
  }

  /// Stands in for a picture that is missing or of a kind that cannot be shown.
  static TextBlock _describe(PictureBlock picture) => TextBlock(
    start: picture.start,
    runs: [TextRun(picture.description, isItalic: true)],
    placement: TextPlacement.centre,
  );

  PageArea _place(double left, double width, double height) {
    final column = look.getColumn(_column, isRightToLeft: isRightToLeft);
    return Rectangle(column.left + left, column.top + _y, width, height);
  }

  void _add(PagePiece<T> piece, {required int start, required int end}) {
    _pieces.add(piece);
    _start ??= start;
    _end = end;
    _y += piece.place.height;
    if (_room <= 0) {
      _endColumn();
    }
  }

  void _endColumn() {
    _y = 0;
    _column++;
    if (_column >= look.columns) {
      _endPage();
    }
  }

  void _endPage() {
    if (_start case final int start) {
      _pages.add(LaidPage(look: look, start: start, end: _end, pieces: _pieces));
    }
    _pieces = [];
    _start = null;
    _column = 0;
    _y = 0;
  }
}
