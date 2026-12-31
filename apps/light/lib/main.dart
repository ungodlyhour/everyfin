import 'dart:js_interop';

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
  fitScreen();
  web.window.addEventListener('resize', ((web.Event _) => fitScreen()).toJS);
  App(platform, page).start();
}
