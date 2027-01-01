part of 'pages.dart';

/// More than any sensible page has. Unpacking it would take more memory than such a TV can spare.
const _mostInFile = 30 * 1000 * 1000;

/// Four bytes each stay in memory for as long as a picture is shown.
const _mostShown = 10 * 1000 * 1000;

/// The most of the screen that a picture takes, in its own pixels. Without a height it may run on below.
typedef _PictureBox = ({int width, int? height});

/// A picture from inside a book, unpacked no larger than it is shown. It lies in pieces no higher than the screen, because
/// a page that is gone down can be longer than what an old TV draws in one.
class _BookPicture {
  _BookPicture._(this.element, this.size, this._shades);

  final web.HTMLElement element;
  final PictureSize size;

  /// What it is made of, where something behind it is seen.
  final PictureShades? _shades;

  /// Throws when it is broken, or too large to unpack.
  static Future<_BookPicture> unpack(Uint8List bytes, _PictureBox box) async {
    final file = web.Blob([bytes.toJS].toJS);
    final said = readPictureSize(bytes);
    final whole = said == null ? await _make(file) : null;
    final size = said ?? (width: whole!.width, height: whole.height);
    if (size.width * size.height > _mostInFile) {
      whole?.close();
      throw BookException(BookProblem.unsupported, 'The picture has ${size.width} by ${size.height} pixels');
    }

    final bitmap = await _make(whole ?? file, _fit(size, box));
    whole?.close();
    try {
      final shades = isSeeThrough(bytes) ? _look(bitmap) : null;
      return _BookPicture._(await _cut(bitmap), size, shades);
    } finally {
      bitmap.close();
    }
  }

  static PictureSize _fit(PictureSize size, _PictureBox box) {
    final share = [
      1.0,
      box.width / size.width,
      if (box.height case final most?) most / size.height,
      sqrt(_mostShown / (size.width * size.height)),
    ].reduce(min);
    return (width: max(1, (size.width * share).round()), height: max(1, (size.height * share).round()));
  }

  static Future<web.ImageBitmap> _make(web.ImageBitmapSource source, [PictureSize? size]) =>
      (size == null
              ? web.window.createImageBitmap(source)
              : web.window.createImageBitmap(
                  source,
                  web.ImageBitmapOptions(resizeWidth: size.width, resizeHeight: size.height, resizeQuality: 'medium'),
                ))
          .toDart;

  /// Each piece has the first line of the next one as well, so that nothing shows between them.
  static Future<web.HTMLElement> _cut(web.ImageBitmap bitmap) async {
    final element = web.document.createElement('div') as web.HTMLElement..className = 'book-picture';
    final (width, height) = (bitmap.width, bitmap.height);
    final step = pixels(heightOf('canvas'));
    for (var top = 0; top < height; top += step) {
      final rows = min(step + 1, height - top);
      final piece = await web.window.createImageBitmap(bitmap, 0.toJS, top, width, rows).toDart;
      final canvas = add(element, '', null, 'canvas') as web.HTMLCanvasElement
        ..width = width
        ..height = rows;
      canvas.style
        ..top = '${100 * top / height}%'
        ..height = '${100 * rows / height}%';
      (canvas.getContext('bitmaprenderer')! as web.ImageBitmapRenderingContext).transferFromImageBitmap(piece);
    }
    return element;
  }

  static PictureShades _look(web.ImageBitmap bitmap) {
    const side = PictureShades.side;
    final canvas = web.document.createElement('canvas') as web.HTMLCanvasElement
      ..width = side
      ..height = side;
    final context = canvas.getContext('2d')! as web.CanvasRenderingContext2D
      ..imageSmoothingQuality = 'medium'
      ..drawImage(bitmap, 0, 0, side, side);
    return PictureShades.read(Uint8List.sublistView(context.getImageData(0, 0, side, side).data.toDart));
  }

  /// A drawing that is nothing but its lines gets a ground where nobody would see them on a page in these [colours].
  void standOn(PageColours colours) {
    int code(String part) {
      final style = web.window.getComputedStyle(web.document.documentElement!);
      return int.parse(style.getPropertyValue('--page-${colours.name}-$part').trim().substring(1), radix: 16);
    }

    final needsGround = _shades?.needsGround(paper: code('paper'), ink: code('ink')) ?? false;
    element.classList.toggle('grounded', needsGround);
  }

  /// Gives its memory back at once.
  void letGo() {
    for (var i = 0; i < element.childNodes.length; i++) {
      (element.childNodes.item(i)! as web.HTMLCanvasElement)
        ..width = 0
        ..height = 0;
    }
    element.remove();
  }
}
