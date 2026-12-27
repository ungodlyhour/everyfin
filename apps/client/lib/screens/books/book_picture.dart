import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'shades.dart';

/// The most of the screen a picture takes, in its own pixels. Without a height it may run on below.
typedef PictureBox = ({int width, int? height});

/// A picture from inside a book, made no larger than it is shown.
@immutable
class BookPicture extends ImageProvider<BookPicture> {
  const BookPicture({required this.book, required this.name, required this.read, required this.box});

  /// More than any sensible page has. Unpacking it would take more memory than a TV can spare.
  static const _mostInFile = 50 * 1000 * 1000;

  /// Four bytes each stay in memory for as long as it is shown. The pages before and after it have to fit in
  /// the image cache together.
  static const _mostShown = 10 * 1000 * 1000;

  /// Kept with the book, because a page that is shown again has its picture at once.
  static final _shades = Expando<Map<Object, Shades>>();

  /// What it belongs to. Other books have pictures of the same name.
  final Object book;
  final Object name;
  final Future<Uint8List> Function() read;
  final PictureBox box;

  /// Of one that is seen through, as soon as it has loaded.
  Shades? get shades => _shades[book]?[name];

  @override
  Future<BookPicture> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(BookPicture key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1, debugLabel: '$name');

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final bytes = await read();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final codec = await decode(buffer, getTargetSize: _fit);
      return shades == null && isSeeThrough(bytes) ? await _look(codec) : codec;
    } on Object {
      // What failed is tried again the next time someone wants to see it.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  Future<ui.Codec> _look(ui.Codec codec) async {
    final first = await codec.getNextFrame();
    (_shades[book] ??= {})[name] = await Shades.of(first.image);
    return _BegunCodec(codec, first);
  }

  ui.TargetImageSize _fit(int width, int height) {
    final pixels = width * height;
    if (pixels > _mostInFile) {
      throw BookException(BookProblem.unsupported, 'The picture has $pixels pixels');
    }

    final scale = [
      1.0,
      box.width / width,
      if (box.height case final int most) most / height,
      sqrt(_mostShown / pixels),
    ].reduce(min);
    return ui.TargetImageSize(width: max(1, (width * scale).round()), height: max(1, (height * scale).round()));
  }

  @override
  bool operator ==(Object other) =>
      other is BookPicture && identical(other.book, book) && other.name == name && other.box == box;

  @override
  int get hashCode => Object.hash(identityHashCode(book), name, box);
}

/// A picture whose first frame somebody has looked at already.
class _BegunCodec implements ui.Codec {
  _BegunCodec(this._codec, this._first);

  final ui.Codec _codec;
  ui.FrameInfo? _first;

  @override
  int get frameCount => _codec.frameCount;

  @override
  int get repetitionCount => _codec.repetitionCount;

  @override
  Future<ui.FrameInfo> getNextFrame() async {
    final first = _first;
    _first = null;
    return first ?? await _codec.getNextFrame();
  }

  @override
  void dispose() {
    _first?.image.dispose();
    _first = null;
    _codec.dispose();
  }
}
