import 'dart:async';

import '../../components/room.dart';
import '../../platform/platform.dart';
import 'video_hand.dart';

/// What a page that fills the screen, such as a video, wants of one that people hold, until [giveBack]. Nothing where the
/// device keeps that to itself.
class ScreenHold {
  ScreenHold(this._care) : _hasBars = _open.lastOrNull?._hasBars ?? true {
    if (_care != null) {
      _open.add(this);
    }
  }

  /// Of every page that wants something. The last one has its way with the bars, and once it is gone the one before it.
  static final _open = <ScreenHold>[];

  final ScreenCare? _care;
  bool _hasBars;
  ScreenTurn _wanted = ScreenTurn.free;
  bool _isBent = false;
  bool get isBent => _isBent;

  /// Once folded, neither orientation nor available height tells us whether the viewer left full screen.
  bool _hasFolded = false;
  bool get keepFullScreen => _hasFolded && isLaid && !_isBent;

  /// On a phone without a fold, turning it upright again leaves full screen.
  bool isLaid = false;
  bool _isLit = false;

  /// Whether the device turns when it is asked to. Others only fill the screen.
  bool get canTurn => _care?.canTurn.value ?? false;

  void turn({required bool isLying}) {
    isLaid = isLying;
    _wanted = isLying ? ScreenTurn.lying : ScreenTurn.upright;
    if (!_isBent) {
      unawaited(_care?.turn(_wanted));
    }
  }

  /// A phone held like a book must be free to turn onto its side to stand on a desk.
  void followFold(Posture posture) {
    if (posture != Posture.closed) _hasFolded = true;
    final isBent = posture == Posture.book || posture == Posture.table;
    if (_isBent == isBent) return;
    _isBent = isBent;
    if (_wanted != ScreenTurn.free) {
      if (isBent && _wanted == ScreenTurn.lying && !isLaid) _wanted = ScreenTurn.free;
      unawaited(_care?.turn(isBent ? ScreenTurn.free : _wanted));
    }
  }

  /// What the system has along the edges, which would stand on the picture.
  void showBars({required bool isOn}) {
    if (_care != null && _hasBars != isOn) {
      _hasBars = isOn;
      if (_open.lastOrNull == this) {
        unawaited(_care.showBars(isOn: isOn));
      }
    }
  }

  /// How bright it is meanwhile, from 0 to 1. Null where that is not for apps to say.
  HandLevel? get brightness => switch (_care) {
    final ScreenCare care => (
      get: care.getBrightness,
      set: (level) {
        _isLit = true;
        unawaited(care.setBrightness(level));
      },
    ),
    null => null,
  };

  void giveBack() {
    final hadItsWay = _open.lastOrNull == this;
    _open.remove(this);
    final hasBars = _open.lastOrNull?._hasBars ?? true;
    if (hadItsWay && hasBars != _hasBars) {
      unawaited(_care?.showBars(isOn: hasBars));
    }
    if (_wanted != ScreenTurn.free && !_isBent) {
      _wanted = ScreenTurn.free;
      unawaited(_care?.turn(ScreenTurn.free));
    }
    if (_isLit) {
      _isLit = false;
      unawaited(_care?.setBrightness(null));
    }
  }
}
