import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import '../platform/browser_page.dart';
import 'trackpad.dart';

/// The guide and things that go in steps take the place of a list under the pointer.
mixin TrackpadTarget {
  bool get mounted;
  bool get isFree => false;
  bool canMove(Axis axis, double by);
  void begin();
  void move(Offset by, {required bool turned});
  void end(Offset speed);
  void cancel() {}
}

/// Flutter gives the first list that wants a wheel event all of it. Look at the same hit test before that happens.
/// Nothing here takes a press, a mouse wheel or a finger on the screen.
class _Path extends HitTestEntry<TrackpadInput> {
  _Path(super.target, this.result);

  final HitTestResult result;
}

class TrackpadInput implements HitTestTarget {
  TrackpadInput(this.context, this.page);

  final BuildContext context;
  final BrowserPage? page;
  _Pan? _pan;
  Timer? _pause;

  void listen(HitTestResult result) => result.add(_Path(this, result));

  void cancel() {
    _pause?.cancel();
    _pause = null;
    final target = _pan?.target;
    _pan = null;
    if (target != null && target.mounted) {
      target.cancel();
    }
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    final path = (entry as _Path).result;
    switch (event) {
      case PointerPanZoomStartEvent():
        cancel();
        _start(event, path);
      case PointerPanZoomUpdateEvent() when _pan?.pointer == event.pointer:
        if (event.scale != 1 || event.rotation != 0) {
          _pan!.isPinching = true;
        } else if (!_pan!.isPinching) {
          _pan!.move(-event.panDelta, event);
        }
      case PointerPanZoomEndEvent() when _pan?.pointer == event.pointer:
        _finish(throwIt: !_pan!.isPinching && !_pan!.stopped(event.timeStamp));
      case PointerCancelEvent() when _pan?.pointer == event.pointer:
        cancel();
      case PointerScrollEvent() when page != null:
        if (_pause != null && event.timeStamp - _pan!.last >= trackpadPause) {
          _finish();
        }
        final isPad = switch (page!.wheelInPixels) {
          // A Firefox wheel can report pixels too. Leave Shift to the wheel handlers.
          true => !HardwareKeyboard.instance.isShiftPressed,
          false => false,
          null => event.kind == PointerDeviceKind.trackpad,
        };
        if (!isPad) {
          _finish();
          return;
        }
        if (_pan == null && !_start(event, path)) {
          return;
        }
        final pan = _pan!;
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {
          if (_pan != pan) {
            return;
          }
          pan.move(event.scrollDelta, event, path: path);
          event.respond(allowPlatformDefault: false);
          if (_pan == pan) {
            _pause?.cancel();
            _pause = Timer(trackpadPause, _finish);
          }
        });
      case PointerDownEvent():
        cancel();
    }
  }

  bool _start(PointerEvent event, HitTestResult path) {
    for (final entry in path.path) {
      final target = switch (entry.target) {
        RenderMetaData(metaData: final TrackpadTarget target) => target,
        final hit when _Lists.at(hit) != null => _Lists(path),
        _ => null,
      };
      if (target != null) {
        _pan = _Pan(context, target, event, entry.transform);
        return true;
      }
    }
    return false;
  }

  void _finish({bool throwIt = false}) {
    _pause?.cancel();
    _pause = null;
    final pan = _pan;
    _pan = null;
    if (pan != null && pan.target.mounted) {
      if (!pan.isPinching) {
        pan.apply(pan.direction.finish(), turned: false);
      }
      pan.target.end(throwIt ? pan.speed : Offset.zero);
    }
  }
}

class _Pan {
  _Pan(BuildContext context, this.target, PointerEvent event, this.transform)
    : direction = Trackpad(isFree: target.isFree, isBrowser: event is PointerScrollEvent),
      pointer = event.pointer,
      place = event.position,
      last = event.timeStamp,
      physics = ScrollConfiguration.of(context).getScrollPhysics(context),
      _newTracker = event is PointerScrollEvent
          ? null
          : ScrollConfiguration.of(context).velocityTrackerBuilder(context) {
    target.begin();
  }

  final TrackpadTarget target;
  final Trackpad direction;
  final Matrix4? transform;
  final int pointer;
  final ScrollPhysics physics;
  final GestureVelocityTrackerBuilder? _newTracker;
  VelocityTracker? _tracker;
  VelocityTracker? _turn;
  Offset place;
  Duration last;
  bool isPinching = false;
  Offset _distance = Offset.zero;
  Offset _step = Offset.zero;

  /// By the times of the events, so that a slow picture between two of them is no rest.
  bool stopped(Duration at) => at - last > trackpadStopped;

  void move(Offset by, PointerEvent event, {HitTestResult? path}) {
    if (!target.mounted || by == Offset.zero) {
      return;
    }

    place = event.position;
    final before = direction.axis;
    final since = direction.turningSince;
    final movement = direction.move(
      by,
      at: event.timeStamp,
      canMove: (axis, delta) {
        if (target case final _Lists lists) {
          // A native pan keeps the hit test from when it began. A different row can be under the mouse by now.
          lists.path = path ?? HitTestResult();
          if (path == null) {
            GestureBinding.instance.hitTestInView(lists.path, event.position, event.viewId);
          }
        }
        return target.canMove(axis, delta);
      },
    );
    final turned = before != null && before != direction.axis;
    if (_newTracker case final make?) {
      final at = event.timeStamp;
      final rested = stopped(at);
      _step = _local(by);
      final next = _distance + _step;

      // Count the first step of a turn. After a rest both histories start at the new position.
      VelocityTracker sample(VelocityTracker? previous) {
        if (rested) {
          return make(event)..addPosition(at, next);
        }
        final tracker = previous ?? (make(event)..addPosition(last, _distance));
        return tracker..addPosition(at, next);
      }

      _tracker = sample(turned ? _turn : _tracker);
      final pending = direction.turningSince;
      _turn = pending == null ? null : sample(pending == since ? _turn : null);
      _distance = next;
    }
    last = event.timeStamp;
    apply(movement, turned: turned);
  }

  Offset _local(Offset movement) => PointerEvent.transformDeltaViaPositions(
    untransformedEndPosition: place,
    untransformedDelta: movement,
    transform: transform,
  );

  void apply(Offset movement, {required bool turned}) {
    if (movement != Offset.zero) {
      target.move(_local(movement), turned: turned);
    }
  }

  Offset get speed {
    final estimate = _tracker?.getVelocityEstimate();
    if (estimate == null) {
      return Offset.zero;
    }
    double fling(double speed, double distance, double step) =>
        speed * step > 0 && speed.abs() > physics.minFlingVelocity && distance.abs() > physics.minFlingDistance
        ? speed.clamp(-physics.maxFlingVelocity, physics.maxFlingVelocity)
        : 0;
    final v = estimate.pixelsPerSecond;
    final d = estimate.offset;
    return direction.project(Offset(fling(v.dx, d.dx, _step.dx), fling(v.dy, d.dy, _step.dy)));
  }
}

class _Lists with TrackpadTarget {
  _Lists(this.path);

  HitTestResult path;
  final _held = <ScrollHoldController>{};
  Drag? _drag;
  Axis? _axis;

  static ScrollPosition? at(HitTestTarget hit) {
    final list = switch (hit) {
      RenderMetaData(metaData: final ScrollableState list) => list,
      // A single-line EditableText leaves out both scroll decorations.
      RenderEditable(offset: ScrollPosition(context: final ScrollableState list)) => list,
      _ => null,
    };
    if (list == null || !list.mounted) {
      return null;
    }
    final position = list.position;
    if (!position.hasContentDimensions || position.maxScrollExtent <= position.minScrollExtent) {
      return null;
    }
    // Flutter disables finger drags in a single line on iOS. A trackpad can still scroll the text.
    final isLine = hit is RenderEditable && hit.maxLines == 1 && defaultTargetPlatform == TargetPlatform.iOS;
    return isLine || position.physics.shouldAcceptUserOffset(position) ? position : null;
  }

  Iterable<ScrollPosition> get _positions sync* {
    for (final entry in path.path) {
      if (at(entry.target) case final position?) {
        yield position;
      }
    }
  }

  @override
  bool get mounted => true;

  @override
  bool canMove(Axis axis, double by) => _positions.any((position) {
    final forward = (by > 0) != axisDirectionIsReversed(position.axisDirection);
    return position.axis == axis && (forward ? position.extentAfter : position.extentBefore) > 0;
  });

  @override
  void begin() {
    for (final position in _positions) {
      if (position.isScrollingNotifier.value) {
        late final ScrollHoldController hold;
        hold = position.hold(() => _held.remove(hold));
        _held.add(hold);
      }
    }
  }

  void _release() {
    for (final hold in _held.toList()) {
      hold.cancel();
    }
  }

  @override
  void cancel() {
    _release();
    _drag?.cancel();
  }

  @override
  void move(Offset by, {required bool turned}) {
    if (turned) {
      _drag?.cancel();
      _axis = null;
    }
    if (_axis == null) {
      final axis = by.dy == 0 ? Axis.horizontal : Axis.vertical;
      final position = _positions.where((p) => p.axis == axis).firstOrNull;
      if (position == null) {
        return;
      }
      _axis = axis;
      _drag = position.drag(DragStartDetails(kind: PointerDeviceKind.trackpad), () => _drag = null);
      _release();
    }

    // A proxied drag with no timestamp skips the extra distance for starting a finger on Apple.
    final delta = -by;
    _drag?.update(
      DragUpdateDetails(
        globalPosition: Offset.zero,
        delta: delta,
        primaryDelta: _axis == Axis.horizontal ? delta.dx : delta.dy,
      ),
    );
  }

  @override
  void end(Offset speed) {
    _release();
    _drag?.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: -speed),
        primaryVelocity: _axis == Axis.horizontal ? -speed.dx : -speed.dy,
      ),
    );
  }
}
