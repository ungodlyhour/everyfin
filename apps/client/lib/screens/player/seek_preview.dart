import 'dart:async';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../scope.dart';
import '../../theme.dart';
import 'preview_sheets.dart';

/// The picture at one moment of the video, cut from a sheet of them.
class SeekPreviewImage extends StatefulWidget {
  const SeekPreviewImage({
    super.key,
    required this.previews,
    required this.position,
    this.rest = Duration.zero,
    this.isRunning = false,
    this.width = usualWidth,
  });

  static const usualWidth = 256.0;

  final SeekPreviews previews;
  final Duration position;

  /// How long to wait for another sheet. A mouse can pass all of them at once, and only the last one matters.
  final Duration rest;

  /// Whether a held key takes the mark over many sheets. Then the next one is asked for only once the last one has come,
  /// for where the mark is by then.
  final bool isRunning;
  final double width;

  @override
  State<SeekPreviewImage> createState() => _SeekPreviewImageState();
}

class _SeekPreviewImageState extends State<SeekPreviewImage> {
  Timer? _rest;

  /// Which sheet is wanted. It may still be on its way.
  int? _number;
  bool _isOnItsWay = false;
  int _direction = 1;

  /// What is on screen. While a sheet is on its way that is the last picture of the one before.
  ({ui.Image sheet, SeekPreview preview})? _shown;
  late final PreviewSheetsState _sheets = PreviewSheets.of(context);

  /// A sheet can also fail once this is gone, and then there is nobody to ask for it.
  late final Logger _logger;

  @override
  void initState() {
    super.initState();
    _logger = ServicesScope.of(context).logger;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(SeekPreviewImage old) {
    super.didUpdateWidget(old);
    if (old.previews != widget.previews) {
      _number = null;
    }
    if (old.position != widget.position) {
      _direction = widget.position > old.position ? 1 : -1;
    }
    _follow();
  }

  @override
  void dispose() {
    _rest?.cancel();
    _shown?.sheet.dispose();
    super.dispose();
  }

  void _follow() {
    final preview = widget.previews.at(widget.position);
    if (preview.sheet == _number) {
      final shown = _shown;
      if (shown != null && shown.preview.sheet == _number) {
        _shown = (sheet: shown.sheet, preview: preview);
        _fetchAhead();
      }
      return;
    }

    if (widget.isRunning && _isOnItsWay) {
      return;
    }

    _rest?.cancel();
    _number = preview.sheet;
    if (_sheets.find(_uriOf(preview.sheet)) case final ui.Image sheet) {
      return _receive(sheet);
    }

    widget.rest == Duration.zero ? unawaited(_load(preview.sheet)) : _rest = Timer(widget.rest, () => _load(_number!));
  }

  Future<void> _load(int number) async {
    final previews = widget.previews;
    bool isWanted() =>
        mounted &&
        _number == number &&
        widget.previews == previews &&
        // One that the mark has run past is not worth unpacking.
        previews.at(widget.position).sheet == number;
    _isOnItsWay = true;
    try {
      // A sheet holds a hundred pictures, so unpacking more pixels than are shown is a waste of memory.
      final pixels = (widget.width * MediaQuery.devicePixelRatioOf(context)).round();
      final sheet = await _sheets.load(_uriOf(number), width: pixels * previews.columns, isWanted: isWanted);
      if (sheet != null) {
        setState(() => _receive(sheet));
      }
    } on Object catch (error) {
      _logFailure(error);
      if (isWanted()) {
        // Rather no picture than one of another place.
        setState(() {
          _shown?.sheet.dispose();
          _shown = null;
        });
      }
    } finally {
      if (_number == number) {
        _isOnItsWay = false;
        mounted ? _follow() : null;
      }
    }
  }

  void _receive(ui.Image sheet) {
    _shown?.sheet.dispose();
    _shown = (sheet: sheet, preview: widget.previews.at(widget.position));
    _fetchAhead();
  }

  /// The next sheet, for someone who keeps going the same way. Not before half of this one is behind them. It is unpacked
  /// when they get there, because each takes a lot of memory.
  void _fetchAhead() {
    final ahead = widget.previews.at(widget.position + widget.previews.sheetLength * 0.5 * _direction).sheet;
    if (ahead != _number) {
      _sheets.fetch(_uriOf(ahead)).then<void>((_) {}, onError: (Object error, _) => _logFailure(error)).ignore();
    }
  }

  Uri _uriOf(int sheet) => widget.previews.sheetUri(SessionScope.of(context).client, sheet);

  void _logFailure(Object error) => _logger.debug('No preview for this place: $error');

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.width,
    height: widget.width / widget.previews.aspectRatio,
    child: switch (_shown) {
      null => const ColoredBox(color: Palette.surface),
      (:final sheet, :final preview) => CustomPaint(painter: _CutPainter(sheet, widget.previews, preview)),
    },
  );
}

/// The picture of where the next press leads, smaller and darker beside that at the mark. It is cut from the sheet that is
/// unpacked for the mark, and nothing is asked for: of a place on another sheet there is no picture.
class SeekStepImage extends StatelessWidget {
  const SeekStepImage({super.key, required this.previews, required this.position, required this.width});

  final SeekPreviews previews;
  final Duration position;
  final double width;

  @override
  Widget build(BuildContext context) {
    final preview = previews.at(position);
    return CustomPaint(
      size: Size(width, width / previews.aspectRatio),
      painter: _StepPainter(
        sheets: PreviewSheets.of(context),
        uri: previews.sheetUri(SessionScope.of(context).client, preview.sheet),
        previews: previews,
        preview: preview,
      ),
    );
  }
}

class _StepPainter extends CustomPainter {
  _StepPainter({required this.sheets, required this.uri, required this.previews, required this.preview})
    : super(repaint: sheets.unpacked);

  static const _shade = Color(0x73000000);

  final PreviewSheetsState sheets;
  final Uri uri;
  final SeekPreviews previews;
  final SeekPreview preview;

  @override
  void paint(Canvas canvas, Size size) {
    final sheet = sheets.find(uri);
    if (sheet == null) {
      return;
    }

    _CutPainter(sheet, previews, preview).paint(canvas, size);
    sheet.dispose();
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = _shade)
      ..drawRect(
        (Offset.zero & size).deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Palette.textMuted,
      );
  }

  @override
  bool shouldRepaint(_StepPainter old) => old.uri != uri || old.preview != preview || old.sheets != sheets;
}

class _CutPainter extends CustomPainter {
  const _CutPainter(this.sheet, this.previews, this.preview);

  final ui.Image sheet;
  final SeekPreviews previews;
  final SeekPreview preview;

  @override
  void paint(Canvas canvas, Size size) {
    // The last sheet can be shorter than the others, but never narrower.
    final width = sheet.width / previews.columns;
    final height = width / previews.aspectRatio;
    canvas.drawImageRect(
      sheet,
      Offset(preview.column * width, preview.row * height) & Size(width, height),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_CutPainter old) => old.sheet != sheet || old.preview != preview;
}
