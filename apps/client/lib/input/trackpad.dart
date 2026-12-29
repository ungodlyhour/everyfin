import 'package:flutter/widgets.dart';

import '../constants.dart';

/// One movement of two fingers, in screen pixels. Positive goes down the page and to the right.
class Trackpad {
  Trackpad({this.isFree = false, this.isBrowser = false});

  final bool isFree;
  final bool isBrowser;

  Axis? get axis => _axis;

  /// When the first report of a possible turn arrived, while we wait for the rest of it.
  Duration? get turningSince => _axis != null && _pending != Offset.zero ? _since : null;

  Axis? _axis;
  Offset _pending = Offset.zero;
  Duration _since = Duration.zero;
  Offset _recent = Offset.zero;
  bool _isFading = false;

  /// How far to move now, including what it took to decide.
  Offset move(Offset by, {Duration at = Duration.zero, bool Function(Axis, double)? canMove}) {
    if (by == Offset.zero) {
      return by;
    }

    if (_axis == null) {
      _pending += by;
      return _pending.distance < trackpadStart ? Offset.zero : _begin();
    }
    if (isFree) {
      return _free(by);
    }

    final other = flipAxis(_axis!);
    final across = _along(other, by);
    final continues = at - _since <= trackpadTurnTime && _along(other, _pending).sign == across.sign;
    if (isBrowser) {
      // There is no sign of lifting. A dwindling component can outlast the main one, even in equal steps.
      // Only a fresh movement can start a turn. Its second step may well be smaller.
      if (!continues) {
        final previous = _along(other, _recent);
        if (across != previous) {
          _isFading = across.abs() < previous.abs() && across.sign == previous.sign;
        } else if (by.distanceSquared < _recent.distanceSquared) {
          _isFading = true;
        }
      }
      _recent = by;
    }

    final isTurn = !_isFading && across.abs() > trackpadTurnLead * _along(_axis!, by).abs();
    if (!isTurn || !(canMove?.call(other, across) ?? true)) {
      return project(_take() + by);
    }

    if (!continues) {
      _since = at;
      final left = project(_take());
      _pending = by;
      return left;
    }
    _pending += by;
    if (_along(other, _pending).abs() < trackpadTurn) {
      return Offset.zero;
    }
    _axis = other;
    return project(_take());
  }

  /// A short pull can end before we know its way, or halfway through a possible turn.
  Offset finish() => _axis == null ? _begin() : project(_take());

  Offset _take() {
    final by = _pending;
    _pending = Offset.zero;
    return by;
  }

  Offset _begin() {
    final by = _take();
    _axis = by.dx.abs() > trackpadLead * by.dy.abs() ? Axis.horizontal : Axis.vertical;
    _recent = isFree ? Offset(by.dx.abs(), by.dy.abs()) : by;
    return project(by);
  }

  Offset _free(Offset by) {
    _recent = _recent * trackpadMemory + Offset(by.dx.abs(), by.dy.abs());
    return project(by);
  }

  /// The throw follows the same path as the last movement.
  Offset project(Offset by) {
    if (!isFree) {
      return _axis == Axis.horizontal ? Offset(by.dx, 0) : Offset(0, by.dy);
    }
    return Offset(
      _recent.dx <= trackpadDrift * _recent.dy ? 0 : by.dx,
      _recent.dy <= trackpadDrift * _recent.dx ? 0 : by.dy,
    );
  }

  static double _along(Axis axis, Offset by) => axis == Axis.horizontal ? by.dx : by.dy;
}
