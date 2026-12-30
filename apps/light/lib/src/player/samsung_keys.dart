import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'av_keys.dart';

@JS('tizen.tvinputdevice')
external _Input get _input;

extension type _Input(JSObject _) implements JSObject {
  external JSArray<_Key> getSupportedKeys();
  external void registerKeyBatch(JSArray<JSString> names, JSFunction done, JSFunction failed);
  external void registerKey(String name);
}

extension type _Key(JSObject _) implements JSObject {
  external String get name;
  external int get code;
}

/// Access once when the page starts. Subscribe to presses and digits for the lifetime of a page.
final samsungKeys = _register();

AvKeys _register() {
  final keys = AvKeys();
  final codes = <int, String>{};
  try {
    for (final key in _input.getSupportedKeys().toDart) {
      if (AvKeys.names.contains(key.name)) codes[key.code] = key.name;
    }
  } on Object {
    // Ordinary keyboards can still send named keys.
  }
  void oneByOne(JSAny? _) {
    for (final name in codes.values) {
      try {
        _input.registerKey(name);
      } on Object {
        continue;
      }
    }
  }

  if (codes.isNotEmpty) {
    try {
      _input.registerKeyBatch(codes.values.map((key) => key.toJS).toList().toJS, (() {}).toJS, oneByOne.toJS);
    } on Object {
      oneByOne(null);
    }
  }

  web.window.addEventListener(
    'keydown',
    ((web.KeyboardEvent event) {
      // Somebody is typing an address or a password.
      if (web.document.activeElement?.tagName == 'INPUT') return;
      final name = codes[event.keyCode] ?? event.key;
      if (keys.press(name, repeat: event.repeat)) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    }).toJS,
    true.toJS,
  );
  const actions = {
    'play': 'MediaPlay',
    'pause': 'MediaPause',
    'stop': 'MediaStop',
    'nexttrack': 'MediaTrackNext',
    'previoustrack': 'MediaTrackPrevious',
    'seekbackward': 'MediaRewind',
    'seekforward': 'MediaFastForward',
  };
  for (final entry in actions.entries) {
    try {
      web.window.navigator.mediaSession.setActionHandler(
        entry.key,
        ((JSAny? _) {
          keys.press(entry.value, media: true);
        }).toJS,
      );
    } on Object {
      continue;
    }
  }
  return keys;
}
