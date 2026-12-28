import 'dart:async';
import 'dart:convert';
import 'dart:ffi';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../shared/c_library.dart';
import 'tv_services.dart';

/// What the plane is told of a film, in the order that the TV knows it by.
enum PlaneState { gone, there, playing, paused }

/// Hears what the TV says of the [task] with that number: 1 once it is done, on every TV that somebody has looked at.
typedef PlaneTold = void Function(int task, int event, String reply);

/// The other end, in `plane.cc`. Everything but [open] gives back the number of a task that the TV has begun, or less than 0 for a no.
class NativePlane {
  NativePlane([DynamicLibrary? library]) : _library = library ?? DynamicLibrary.process();

  static const _missing = -2;

  final DynamicLibrary _library;
  late final _take = _find('everyfin_plane_take');
  late final _describe = _find('everyfin_plane_describe');
  late final _state = _library.lookupFunction<Int64 Function(Int32, Int32), int Function(int, int)>(
    'everyfin_plane_state',
  );
  late final _fill = _library.lookupFunction<Int64 Function(), int Function()>('everyfin_plane_fill');

  int Function(Pointer<Uint8>) _find(String name) =>
      _library.lookupFunction<Int64 Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>(name);

  /// Null where the TV has no such plane, as from webOS 5 on, and false when it does not give it away.
  bool? open(String appId, PlaneTold onTold) {
    final hear = NativeCallable<Void Function(Int64, Int64, Pointer<Uint8>)>.listener((
      int task,
      int event,
      Pointer<Uint8> reply,
    ) {
      final copy = readText(reply);
      release(reply.cast());
      onTold(task, event, copy);
    })..keepIsolateAlive = false;
    final open = _library
        .lookupFunction<Int64 Function(Pointer<Uint8>, Pointer<Void>), int Function(Pointer<Uint8>, Pointer<Void>)>(
          'everyfin_plane_open',
        );
    final answer = withText(appId, (appId) => open(appId, hear.nativeFunction.cast()));
    if (answer != 0) {
      hear.close();
    }
    return answer == _missing ? null : answer == 0;
  }

  int take(String film) => withText(film, _take);

  int setState(PlaneState state, {required bool isSeen}) => _state(isSeen ? 1 : 0, state.index);

  int describe(String picture) => withText(picture, _describe);

  int fill() => _fill();
}

/// Where a TV with webOS 4 shows films, one of 2018 or 2019. It has no windows for them: they lie on the one plane behind all apps, and
/// the picture stays black until the TV has heard whose film is on it, what the picture is made of, and where to show it. What is said
/// when is after `media/neva/webos/system_media_manager_acb.cc` in https://github.com/webosose/chromium84-temp, the browser that LG has
/// published for these TVs. A film always fills the screen: how a TV counts the places on it differs from one to the other.
class FilmPlane {
  FilmPlane(this._native, {required String appId, required Logger logger}) : _appId = appId, _logger = logger {
    AppLifecycleListener(onHide: () => _onSeen(isSeen: false), onShow: () => _onSeen(isSeen: true));
  }

  /// What a film has in place of the name of a window. The media service of these TVs opens none without, and looks no further at it.
  static const window = 'plane';

  /// The TV takes one word while it is still busy with the last, and then forgets one of them. With these pauses others had a picture on
  /// TVs of both years, and without them somebody only had the sound.
  static const _pause = Duration(milliseconds: 200);
  static const _pictureTakes = Duration(milliseconds: 300);

  /// How long to wait for the TV to say that something is done. It may go on without, as nobody promises that word.
  static const _longestTask = Duration(seconds: 1);

  /// What comes after a task that was done.
  static const _done = 1;

  final NativePlane _native;
  final String _appId;
  final Logger _logger;

  bool? _isOpen;
  bool _isRefused = false;
  final _films = <String, _PlaneFilm>{};

  /// The one that has the plane.
  _PlaneFilm? _shown;
  bool _isSeen = true;

  /// What it has heard last of the one that has it.
  (PlaneState, {bool isSeen})? _told;

  final _tasks = <int, String>{};
  Completer<void>? _isDone;
  int _awaited = 0;

  bool get isOpen => _isOpen ?? false;

  /// Whether the TV has a plane and said no to the app.
  bool get isRefused => _isRefused;

  /// Hears of the film that the TV gave no plane to. There would only be its sound.
  void Function(String film)? onRefused;

  /// Asks for the plane, once. False where the TV has none, or keeps it.
  bool open() => _isOpen ??= _open();

  bool _open() {
    final answer = _native.open(_appId, _onTold);
    if (answer != null) {
      _logger.debug('The TV has a plane for films${answer ? '' : ', and does not give it to the app'}');
    }
    _isRefused = answer == false;
    return answer ?? false;
  }

  /// What the media service says of a film. Comes to nothing on a TV with windows.
  void hear(String name, TvAnswer event) {
    if (!isOpen) {
      return;
    }

    final film = _films[name] ??= _PlaneFilm(name);
    switch (event) {
      case {'loadCompleted': _} when film != _shown:
        unawaited(_show(film));
      case {'videoInfo': final Map<Object?, Object?> picture}:
        _onPicture(film, jsonEncode(describePicture(name, picture)));
      case {'playing': _}:
        _onState(film, PlaneState.playing);
      case {'paused': _} || {'endOfStream': _}:
        _onState(film, PlaneState.paused);
      case {'unloadCompleted': _}:
        leave(name);
    }
  }

  /// The film is about to go, and gives the plane back before.
  void leave(String name) {
    final film = _films.remove(name);
    if (film != null && film == _shown) {
      _shown = null;
      _tell(PlaneState.gone);
    }
  }

  Future<void> _show(_PlaneFilm film) async {
    _shown = film;
    _told = null;
    final taken = _native.take(film.name);
    _note('take the film ${film.name}', taken);
    await Future<void>.delayed(_pause);
    if (film != _shown) {
      return;
    }

    // Of these two it is known what a no is. After any other LG's browser goes on, and so does this.
    final task = taken < 0 ? taken : _tell(PlaneState.there);
    if (task < 0 && _isSeen) {
      return _giveUp(film);
    }

    await _settle(task, _pause);
    // With the sound alone there never is one.
    await film.hasPicture.future;
    if (film != _shown) {
      return;
    }

    await _describe(film);
    if (film == _shown) {
      film.isShown = true;
      _fill(film);
    }
  }

  void _giveUp(_PlaneFilm film) {
    _isOpen = false;
    _isRefused = true;
    _shown = null;
    onRefused?.call(film.name);
  }

  /// One picture after the other, until the TV knows the last.
  Future<void> _describe(_PlaneFilm film) =>
      film.describing ??= _describeAll(film).whenComplete(() => film.describing = null);

  Future<void> _describeAll(_PlaneFilm film) async {
    while (film == _shown && film.described != film.picture) {
      final picture = film.described = film.picture!;
      final task = _native.describe(picture);
      _note('describe $picture', task);
      await _settle(task, _pictureTakes);
    }
  }

  void _fill(_PlaneFilm film) {
    _note('fill the screen', _native.fill());
    _tell(film.state);
  }

  void _onPicture(_PlaneFilm film, String picture) {
    if (picture == film.picture) {
      return;
    }

    film.picture = picture;
    if (film.isShown) {
      unawaited(_describe(film));
    } else if (!film.hasPicture.isCompleted) {
      film.hasPicture.complete();
    }
  }

  void _onState(_PlaneFilm film, PlaneState state) {
    film.state = state;
    if (film != _shown || !film.isShown || !_isSeen) {
      return;
    }

    state == PlaneState.playing ? _fill(film) : _tell(state);
  }

  /// The TV wants to hear that a film is there before anything else of it, whenever the app goes or comes.
  void _onSeen({required bool isSeen}) {
    _isSeen = isSeen;
    final film = _shown;
    if (film == null) {
      return;
    }

    _tell(PlaneState.there);
    if (isSeen && film.isShown) {
      _fill(film);
    }
  }

  /// Nothing where it would be the same word again: LG's browser never says one twice.
  int _tell(PlaneState state) {
    final word = (state, isSeen: _isSeen);
    if (word == _told) {
      return 0;
    }

    _told = word;
    final task = _native.setState(state, isSeen: _isSeen);
    _note('${_isSeen ? 'in front' : 'behind'}, the film is ${state.name}', task);
    return task;
  }

  void _note(String what, int task) {
    _logger.debug('The plane: $what: ${task < 0 ? 'no' : 'task $task'}');
    _tasks[task] = what;
  }

  /// As long as the [pause], and until the TV has said that the [task] is done.
  Future<void> _settle(int task, Duration pause) async {
    final done = _isDone = Completer<void>();
    _awaited = task;
    final word = task > 0 ? done.future.timeout(_longestTask, onTimeout: () {}) : Future<void>.value();
    await (Future<void>.delayed(pause), word).wait;
  }

  void _onTold(int task, int event, String reply) {
    final what = _tasks.remove(task);
    _logger.debug('The plane: task $task (${what ?? 'of nobody'}): ${event == _done ? 'done' : '$event, $reply'}');
    final waiting = _isDone;
    if (task == _awaited && waiting != null && !waiting.isCompleted) {
      waiting.complete();
    }
  }
}

class _PlaneFilm {
  _PlaneFilm(this.name);

  final String name;

  /// As the plane wants to have it.
  String? picture;
  final hasPicture = Completer<void>();

  /// The one that the TV has heard of, or hears of now.
  String? described;
  Future<void>? describing;
  PlaneState state = PlaneState.there;

  /// Whether the plane knows all of it.
  bool isShown = false;
}

/// What the plane has to know of the picture of a [film], made from what the media service says in `videoInfo`.
Map<String, Object?> describePicture(String film, Map<Object?, Object?> info) {
  final (pattern, order) = _readDepth(info['mode3D']);
  final (original, _) = _readDepth(info['actual3D']);
  final [across, down] = switch ('${info['pixelAspectRatio']}'.split(':').map(int.tryParse).toList()) {
    [final int across, final int down] => [across, down],
    _ => [1, 1],
  };
  return {
    'context': film,
    'content': 'movie',
    'video': {
      'scanType': 'VIDEO_${info['scanType'] ?? 'progressive'}'.toUpperCase(),
      'width': info['width'],
      'height': info['height'],
      'bitRate': info['bitRate'] ?? 0,
      'frameRate': info['frameRate'] ?? 0,
      'adaptive': false,
      'path': 'network',
      'pixelAspectRatio': {'width': across, 'height': down},
      'data3D': {'currentPattern': pattern, 'typeLR': order, 'originalPattern': original},
      if (info['SEI'] case final Map<Object?, Object?> light) 'mediaSei': light,
      if (info['VUI'] case final Map<Object?, Object?> colours) 'mediaVui': colours,
      'hdrType': info['hdrType'] ?? 'none',
    },
  };
}

/// How the pictures for the two eyes lie in one, and whose comes first.
(String pattern, String order) _readDepth(Object? mode) => switch (mode) {
  final String mode when mode.endsWith('RL') || mode.endsWith('LR') => (
    mode.substring(0, mode.length - 3),
    mode.substring(mode.length - 2),
  ),
  'bottom_top' => ('top_bottom', 'RL'),
  final String mode when mode.isNotEmpty => (mode, 'LR'),
  _ => ('2d', 'LR'),
};
