import 'dart:js_interop';
import 'dart:math';

import 'package:web/web.dart' as web;

import 'src/browser_player.dart';
import 'src/look.dart';
import 'src/pages.dart';
import 'src/platform.dart';
import 'src/player/samsung_parts.dart';
import 'src/words.dart';

void main() {
  loadWords();
  run(LightPlatform(hasSamsungPlayer ? samsungParts() : browserParts()));
}

void run(LightPlatform platform) {
  final page = web.document.getElementById('screen') as web.HTMLElement;
  void fit() {
    scale = min(web.window.innerWidth / widthOf('canvas'), web.window.innerHeight / heightOf('canvas'));
    page.style.transform = 'translate(-50%, -50%) scale($scale)';
  }

  fit();
  web.window.addEventListener('resize', ((web.Event _) => fit()).toJS);
  App(platform, page).start();
}
