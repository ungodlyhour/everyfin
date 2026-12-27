import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:client/components/artwork_image.dart';
import 'package:client/components/stored_picture.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart' show ImageType;

import 'harness.dart';

/// Has the same picture for whoever asks.
class _OnePicture extends FakePictures {
  _OnePicture(this._bytes);

  final Uint8List _bytes;

  @override
  Future<Uint8List> load(
    Uri uri, {
    required String serverId,
    String? authorization,
    bool isOutside = false,
    bool isKept = true,
  }) async => _bytes;
}

Future<Uint8List> _draw(int width, int height) async {
  final recorder = PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFF336699), BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  /// The size of what a picture of [size] is unpacked to where one [width] wide was asked for.
  Future<Size> unpack(WidgetTester tester, Size size, {int? width}) async => (await tester.runAsync(() async {
    final store = _OnePicture(await _draw(size.width.toInt(), size.height.toInt()));
    final picture = StoredPicture(Uri.parse('http://server/a'), serverId: 's1', width: width, store: store);
    final info = Completer<ImageInfo>();
    final stream = picture.resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((image, _) => info.complete(image), onError: info.completeError);
    stream.addListener(listener);
    final image = await info.future;
    stream.removeListener(listener);
    addTearDown(PaintingBinding.instance.imageCache.clear);
    return Size(image.image.width.toDouble(), image.image.height.toDouble());
  }))!;

  for (final (what, sent, width, unpacked) in [
    ('far larger than asked for is unpacked as large as asked for', const Size(1600, 900), 400, const Size(400, 225)),
    ('a little larger stays as it is', const Size(440, 240), 400, const Size(440, 240)),
    ('smaller stays as it is', const Size(200, 100), 400, const Size(200, 100)),
    ('asked for whole stays as it is', const Size(1600, 900), null, const Size(1600, 900)),
  ]) {
    testWidgets('a picture $what', (tester) async {
      expect(await unpack(tester, sent, width: width), unpacked);
    });
  }

  testWidgets('the picture of a title says how wide it was asked for', (tester) async {
    final ctx = TestContext(tester, const {});
    await ctx.start();
    const artwork = Artwork(itemId: 'film', type: ImageType.chapter, tag: 'c', index: 0);

    final picture = artworkProvider(tester.element(find.byType(Navigator).last), artwork, 200) as StoredPicture;

    expect((picture.width, picture.uri.queryParameters['maxWidth']), (320, '320'));
    await ctx.finish();
  });
}
