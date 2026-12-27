import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../platform.dart';

/// The touch surface of the remote, as the engine tells of it (flutter-tvos 1.14, `TvRemoteProtocol`). It makes arrows of
/// swipes by itself, and tells of the thumb only after it was given settings for the first time.
class TvosSurface implements RemoteSurface {
  TvosSurface(this._logger);

  static const _settings = MethodChannel('flutter/tv_remote', JSONMethodCodec());
  static const _news = BasicMessageChannel<Object?>('flutter/tv_remote_touches', JSONMessageCodec());

  /// From the middle of the surface to its edge is 1 for the engine.
  static const _width = 2.0;

  /// After so many moves the same way the engine takes a thumb for a swipe. The second is more than any thumb makes.
  static const _swipeMoves = 3;
  static const _noSwipe = 1 << 30;

  /// Presses farther out than this are arrows. Nothing is farther out than 1.
  static const _edges = 0.5;
  static const _noEdges = 2.0;

  final Logger _logger;
  final _thumb = StreamController<ThumbNews>.broadcast(sync: true);
  SurfaceUse _use = SurfaceUse.arrows;

  /// What the engine was told last. Null as long as it was told nothing.
  SurfaceUse? _told;
  bool _isTouched = false;

  /// Whether this touch belongs to somebody else: to the engine, which has made an arrow of it, or to a screen reader.
  bool _isTaken = false;

  /// Whether whoever listens has heard of this touch.
  bool _isPassedOn = false;

  @override
  Stream<ThumbNews> get thumb => _thumb.stream;

  @override
  set use(SurfaceUse use) {
    if (use == _use) {
      return;
    }

    if (_told == null) {
      _news.setMessageHandler((message) async => _onNews(message! as Map<String, Object?>));
    }
    _use = use;
    if (use == SurfaceUse.arrows) {
      _isPassedOn = false;
      // The rest of the swipe that has led away from there is none of its own.
      _isTaken = _isTouched;
    }
    if (!_isTaken) {
      _tell();
    }
  }

  void _tell() {
    if (_told != _use) {
      _told = _use;
      unawaited(_configure(_use));
    }
  }

  Future<void> _configure(SurfaceUse use) async {
    try {
      await _settings.invokeMethod<Object?>('configure', {
        'continuousSwipeMoveThreshold': use == SurfaceUse.arrows ? _swipeMoves : _noSwipe,
        'dpadDeadZone': use == SurfaceUse.thumbAndOk ? _noEdges : _edges,
        // As they are without this. Whoever sends some is expected to send all.
        'keyRepeatInitialDelayMs': 400,
        'keyRepeatIntervalMs': 80,
        'shortSwipeThreshold': 0.3,
        'fastSwipeThreshold': 0.5,
      });
    } on Exception catch (error, stack) {
      // Swipes are arrows then, as everywhere else.
      _logger.error('The remote cannot be told what its surface is for', error, stack);
    }
  }

  void _onNews(Map<String, Object?> news) {
    switch (news['type']) {
      case 'started':
        _begin();
        _pass(ThumbPhase.down, news);
      case 'move':
        if (!_isTouched) {
          // The app can have come to the front with a thumb on the remote.
          _begin();
        }
        _pass(_isPassedOn ? ThumbPhase.move : ThumbPhase.down, news);
      case 'ended':
        if (_isPassedOn) {
          _pass(ThumbPhase.up, news);
        }
        _end();
      case 'cancelled':
        _end();
      case 'key' when news['source'] == 'swipe':
        _isTaken = true;
    }
  }

  /// The end of the last touch may be missing, so whatever that had to wait for is done now as well.
  void _begin() {
    _end();
    _isTouched = true;
    _isTaken = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.accessibleNavigation;
  }

  void _end() {
    _isTouched = _isTaken = _isPassedOn = false;
    _tell();
  }

  void _pass(ThumbPhase phase, Map<String, Object?> news) {
    if (_use == SurfaceUse.arrows || _isTaken) {
      return;
    }

    _isPassedOn = true;
    final (x, y) = (news['x']! as num, news['y']! as num);
    _thumb.add((phase: phase, spot: (x: x / _width, y: y / _width)));
  }
}
