import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../platform.dart';
import 'web_player.dart';

/// What browsers call picture in picture. It has the picture and nothing of the page, so also none of the subtitles.
class BrowserSmallWindow implements SmallWindow {
  BrowserSmallWindow._(this._player) {
    for (final video in _player.videos) {
      video
        ..addEventListener('enterpictureinpicture', _look.toJS)
        ..addEventListener('leavepictureinpicture', _look.toJS);
    }
  }

  /// Null in a browser that has none, or lets no page open it.
  static BrowserSmallWindow? find(WebPlayer player) =>
      web.document.pictureInPictureEnabled ? BrowserSmallWindow._(player) : null;

  final WebPlayer _player;

  @override
  final Observable<bool> isOn = Observable(false);

  void _look(web.Event _) => isOn.value = web.document.pictureInPictureElement == _player.video;

  @override
  bool get takesApp => false;

  /// Chromium asks for it when somebody goes to another tab, and Safari does so by itself.
  @override
  Future<void> offer(Size? picture) async {
    for (final video in _player.videos) {
      video.goesSmall = picture != null;
    }
    try {
      web.window.navigator.mediaSession.setActionHandler(
        'enterpictureinpicture',
        picture == null ? null : ((JSObject _) => enter().ignore()).toJS,
      );
    } on Object {
      return;
    }
  }

  @override
  Future<bool> enter() async {
    try {
      await _player.video.requestPictureInPicture().toDart;
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> leave() async {
    if (isOn.value) {
      await web.document.exitPictureInPicture().toDart;
    }
  }
}

extension on web.HTMLVideoElement {
  @JS('autoPictureInPicture')
  external set goesSmall(bool isOn);
}
