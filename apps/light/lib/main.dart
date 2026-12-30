import 'dart:js_interop';
import 'dart:math';

import 'package:web/web.dart' as web;

import 'src/browser_player.dart';
import 'src/pages.dart';
import 'src/platform.dart';
import 'src/player/samsung.dart' show installArrayAt;
import 'src/player/samsung_parts.dart';

void main() {
  installArrayAt();
  run(LightPlatform(hasSamsungPlayer ? samsungParts() : browserParts()));
}

void run(LightPlatform platform) {
  final page = web.document.getElementById('screen') as web.HTMLElement;
  void fit() {
    final scale = min(web.window.innerWidth / 1920, web.window.innerHeight / 1080);
    page.style.transform = 'translate(-50%, -50%) scale($scale)';
  }

  fit();
  web.window.addEventListener('resize', ((web.Event _) => fit()).toJS);
  App(platform, page).start();
}
