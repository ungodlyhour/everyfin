import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:light/src/player/av_lists.dart';
import 'package:light/src/player/samsung.dart';
import 'package:light/src/player/samsung_keys.dart';
import 'package:web/web.dart' as web;

@JS()
external void pressKeys();
@JS()
external void sayWords();
@JS()
external void tested(String status);

Future<void> main() async {
  installArrayAt();
  try {
    final reported = askSamsung();
    if (reported.platform != '5.5' || reported.uhd != true || reported.hdr != false) throw 'capabilities';
    web.document.dispatchEvent(web.Event('unavailable'));
    final fallback = askSamsung();
    if (fallback.uhd != null || fallback.hdr != null || fallback.playback.video.single.codec != 'h264') {
      throw 'capability fallback';
    }
    final buttons = <ControlButton>[];
    final digits = <String>[];
    samsungKeys.presses.listen((p) => buttons.add((p as ControlPress).button));
    samsungKeys.digits.listen(digits.add);
    pressKeys();
    final lists = AvLists();
    final uri = Uri.parse('https://test.invalid/live.m3u8');
    if (await lists.read(uri) != 'all' || await lists.readFrom(uri, 18) != 'rest') throw 'lists';
    if (buttons.single != ControlButton.playPause || digits.join() != '22') throw 'keys';
    final player = samsungPlayer;
    showVideoIn(web.document.querySelector('#frame'));
    final film = await player.open(uri, isGrowing: true);
    await film.prepare();
    await film.play();
    await Future.wait([film.seek(const Duration(seconds: 1)), film.seek(const Duration(seconds: 2))]);
    if (await film.getPosition() < const Duration(seconds: 2)) throw 'position';
    if (!await film.selectAudio((count) => count - 1)) throw 'audio';
    if ((await film.listSubtitles()).single.kind != SubtitleKind.text) throw 'track';
    final words = film.readSubtitles(0).first;
    sayWords();
    final cue = (await words).single as InnerCue;
    if (cue.end! - cue.start != const Duration(seconds: 2) || cue.text != 'Words') throw 'cue';
    final interrupted = film.events.first;
    web.document.dispatchEvent(web.Event('hide'));
    if (await interrupted is! PlayerInterrupted) throw 'hide';
    web.document.dispatchEvent(web.Event('show'));
    await film.play();
    web.window.dispatchEvent(web.Event('pagehide'));
    await film.close();
    try {
      await player.open(uri.resolve('error'));
      throw 'missing error';
    } on PlayerException catch (error) {
      if (error.reason != 'InvalidValuesError') throw 'name ${error.reason}';
    }
    tested('ok');
  } on Object catch (error) {
    tested('$error');
  }
}
