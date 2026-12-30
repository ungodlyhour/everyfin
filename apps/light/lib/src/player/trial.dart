/// Place the silent motion.mp4 beside the page. Supply silent sources with
/// -DTRIAL_MP4=... -DTRIAL_HLS=... and an HTTP receiver with -DTRIAL_POST=...
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import 'av_player.dart';
import 'samsung.dart';

@JS('tizen.filesystem.resolve')
external void _resolve(String path, JSFunction yes, JSFunction no, String mode);

extension type _File(JSObject _) implements JSObject {
  external String toURI();
}

@JS('tizen.application.getCurrentApplication')
external _App _app();

extension type _App(JSObject _) implements JSObject {
  external void exit();
}

Future<String> _local() async {
  final result = Completer<String>();
  final relative = Uri.parse(web.window.location.href).resolve('motion.mp4').toString();
  void fallback(JSAny? _) {
    if (!result.isCompleted) result.complete(relative);
  }

  try {
    _resolve(
      const String.fromEnvironment('TRIAL_FILE', defaultValue: 'wgt-package/motion.mp4'),
      ((_File file) {
        try {
          if (!result.isCompleted) result.complete(file.toURI());
        } on Object {
          fallback(null);
        }
      }).toJS,
      fallback.toJS,
      'r',
    );
  } on Object {
    fallback(null);
  }
  return result.future.timeout(const Duration(seconds: 2), onTimeout: () => relative);
}

Future<Map<String, Object?>> _tryFilm(String source, String address) async {
  final report = <String, Object?>{'source': source};
  final positions = <String, int>{};
  final ended = Completer<String>();
  AvSession? session;
  try {
    final uri = Uri.tryParse(address);
    if (uri == null || (source == 'local' ? uri.scheme != 'file' : !{'http', 'https'}.contains(uri.scheme))) {
      throw const PlayerException('InvalidAddress');
    }
    final film = session = await samsungPlayer.open(uri);
    film.events.listen((event) {
      if (!ended.isCompleted) {
        ended.complete(switch (event) {
          PlayerFailed() => event.reason,
          PlayerEnded() => 'EarlyEnd',
          _ => 'Interrupted',
        });
      }
    });
    Future<void> mark(String name) async {
      positions[name] = (await film.getPosition()).inMilliseconds;
    }

    Future<void> wait(int seconds) async {
      final problem = await ended.future.timeout(Duration(seconds: seconds), onTimeout: () => '');
      if (problem.isNotEmpty) throw PlayerException(problem);
    }

    await film.prepare();
    await film.play();
    await mark('play');
    await wait(4);
    await mark('beforeSeek');
    await film.seek(const Duration(seconds: 2), late: const Duration(milliseconds: 250));
    await mark('seek');
    await wait(5);
    await film.pause();
    await mark('pause');
    await wait(1);
    await film.play();
    await mark('resume');
    await wait(5);
    await mark('finish');
    if (film.firstMovement == null) throw const PlayerException('AVPlayNoProgress');
  } on PlayerException catch (error) {
    report['error'] = error.reason;
  } on Object {
    report['error'] = 'TrialError';
  } finally {
    report['firstMovementMs'] = session?.firstMovement?.inMilliseconds;
    report['durationMs'] = session?.duration?.inMilliseconds;
    report['positionsMs'] = positions;
    await session?.close();
  }
  return report;
}

Future<void> main() async {
  installArrayAt();
  try {
    final capabilities = askSamsung();
    final results = [
      await _tryFilm('local', await _local()),
      await _tryFilm('mp4', const String.fromEnvironment('TRIAL_MP4')),
      await _tryFilm('hls', const String.fromEnvironment('TRIAL_HLS')),
    ];
    const destination = String.fromEnvironment('TRIAL_POST');
    if (destination.isNotEmpty) {
      await web.window
          .fetch(
            destination.toJS,
            web.RequestInit(
              method: 'POST',
              headers: web.Headers()..set('Content-Type', 'application/json'),
              body: jsonEncode({'capabilities': capabilities, 'films': results}).toJS,
            ),
          )
          .toDart
          .timeout(const Duration(seconds: 5));
    }
  } on Object {
    // An unreachable receiver must not leave the TV in the trial.
  } finally {
    samsungPlayer.rest();
    try {
      _app().exit();
    } on Object {
      web.window.close();
    }
  }
}
