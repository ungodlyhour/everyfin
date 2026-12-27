import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../platform/platform.dart';

/// A picture from the server, wherever that is by now. Its address has to change whenever the picture does.
class StoredPicture extends ImageProvider<StoredPicture> {
  const StoredPicture(
    this.uri, {
    required this.serverId,
    this.width,
    this.authorization,
    this.isOutside = false,
    this.isKept = true,
    required PictureStore store,
  }) : _store = store;

  /// A picture this much wider than asked for is not worth the work of making it smaller.
  static const _spare = 1.2;

  final Uri uri;
  final String serverId;

  /// How wide it was asked for. A server sends some far larger all the same, and in 4K one takes 33 MB. So no more of it is
  /// unpacked than has a use. Null for the whole picture.
  final int? width;

  /// For one that the server shows to nobody without a sign-in.
  final String? authorization;

  /// Whether it is of a title that is not on the server. It may still be on the same host.
  final bool isOutside;

  /// Whether it stays on this device, which is for those that are seen again and again.
  final bool isKept;
  final PictureStore _store;

  @override
  Future<StoredPicture> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(StoredPicture key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _open(decode), scale: 1, debugLabel: '$uri');

  Future<Codec> _open(ImageDecoderCallback decode) async {
    try {
      return await _load(decode);
    } on Object {
      // Else the failure would be kept as if it were the picture.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  Future<Uint8List> _fetch() =>
      _store.load(uri, serverId: serverId, authorization: authorization, isOutside: isOutside, isKept: isKept);

  Future<Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await _fetch();
    try {
      return await _unpack(bytes, decode);
    } on Exception {
      // The one on the disk may be damaged. One that came just now fails in the same way again.
      if (!await _store.drop(uri, serverId: serverId)) {
        rethrow;
      }

      return _unpack(await _fetch(), decode);
    }
  }

  Future<Codec> _unpack(Uint8List bytes, ImageDecoderCallback decode) async =>
      decode(await ImmutableBuffer.fromUint8List(bytes), getTargetSize: width == null ? null : _limit);

  TargetImageSize _limit(int sent, int height) =>
      sent > width! * _spare ? TargetImageSize(width: width) : TargetImageSize(width: sent, height: height);

  @override
  bool operator ==(Object other) =>
      other is StoredPicture && (other.uri, other.serverId, other.width) == (uri, serverId, width);

  @override
  int get hashCode => Object.hash(uri, serverId, width);

  @override
  String toString() => 'StoredPicture($uri)';
}
