import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:client/screens/details_screen.dart';
import 'package:client/screens/player_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

/// Answers as Jellyfin does: with the whole of a picture in 4K where nothing says how wide it may be at most.
class _Server extends FakePictures {
  _Server(this._whole, this._small);

  static Future<Uint8List> draw(int width, int height) async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFF336699), BlendMode.src);
    final image = await recorder.endRecording().toImage(width, height);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  final Uint8List _whole;
  final Uint8List _small;

  @override
  Future<Uint8List> load(
    Uri uri, {
    required String serverId,
    String? authorization,
    bool isOutside = false,
    bool isKept = true,
  }) async => uri.queryParameters.containsKey('maxWidth') ? _small : _whole;
}

/// What is unpacked at any moment, in bytes.
class _Unpacked {
  final _handles = <ui.Image>{};
  int most = 0;

  /// Whoever shows a picture has a handle of its own, and they all lead to the same.
  int get now => [
    for (final (index, image) in _handles.indexed)
      if (!_handles.take(index).any(image.isCloneOf)) image.width * image.height * 4,
  ].fold(0, (sum, size) => sum + size);

  void add(ui.Image image) {
    _handles.add(image);
    most = max(most, now);
  }

  void remove(ui.Image image) => _handles.remove(image);
}

void main() {
  final film = {
    'Id': 'night',
    'Name': 'Night drive',
    'Type': 'Movie',
    'MediaType': 'Video',
    'RunTimeTicks': 54000000000,
    'MediaSources': [
      {'Id': 'night', 'Container': 'mkv', 'SupportsDirectPlay': true, 'MediaStreams': <Object>[]},
    ],
    'Chapters': [
      for (var minute = 0; minute < 90; minute += 10)
        {'StartPositionTicks': minute * 600000000, 'Name': 'Part', 'ImageTag': 'c'},
    ],
  };

  /// As much as a TV keeps, see `ClientPlatform.pictureMemory`.
  const kept = 80 << 20;

  testWidgets('a film with chapters in 4K is left three times, and each time little is unpacked', (tester) async {
    final (whole, small) = (await tester.runAsync(
      () async => (await _Server.draw(3840, 2160), await _Server.draw(400, 225)),
    ))!;
    final cache = PaintingBinding.instance.imageCache;
    final usual = cache.maximumSizeBytes;
    cache.maximumSizeBytes = kept;
    final unpacked = _Unpacked();
    ui.Image.onCreate = unpacked.add;
    ui.Image.onDispose = unpacked.remove;
    addTearDown(() {
      ui.Image.onCreate = ui.Image.onDispose = null;
      cache
        ..clear()
        ..clearLiveImages()
        ..maximumSizeBytes = usual;
    });
    final ctx = TestContext(tester, {
      'GET /Items/Latest': [film],
      'GET /Items/night': film,
      'POST /Items/night/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': film['MediaSources']},
    });
    ctx.platform.pictures = _Server(whole, small);
    await ctx.start();
    await ctx.press([down, select]);
    await ctx.settlePictures();
    final before = unpacked.now;

    for (var turn = 1; turn <= 3; turn++) {
      await ctx.press([select]);
      expect(find.byType(PlayerScreen), findsOneWidget);
      final hold = ctx.platform.player.sessions.last.holdClose = Completer();
      unpacked.most = 0;
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaStop);
      await ctx.settle();
      await ctx.settlePictures();

      expect(find.byType(PlayerScreen), findsNothing);
      expect(find.byType(DetailsScreen), findsOneWidget);
      expect(unpacked.most, lessThan(16 << 20), reason: 'turn $turn');
      expect(unpacked.now, lessThanOrEqualTo(before), reason: 'turn $turn');
      hold.complete();
      await ctx.settle();
    }
    await ctx.finish();
  });
}
