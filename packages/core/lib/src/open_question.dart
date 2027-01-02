import 'dart:async';
import 'dart:math';

/// Something that may have changed without anybody here knowing, until somebody has found it out.
class OpenQuestion {
  /// [_find] asks, and says with [settle] what it knows then. Where it does not, the question stays open.
  OpenQuestion(this._find, {required Duration limit}) : _limit = limit;

  final Future<void> Function() _find;
  final Duration _limit;
  int _raised = 0;
  int _settled = 0;
  Completer<void>? _patience;

  /// What is on its way. Null while nothing is.
  Object? _asking;

  bool get isOpen => _raised > _settled;

  /// Names all that is open by now, see [settle].
  int get number => _raised;

  void raise() => _raised++;

  /// What was raised after [number] stays open, because the answer may be older than that.
  void settle(int number) {
    _settled = max(_settled, number);
    if (!isOpen) {
      _endPatience();
    }
  }

  /// Whether somebody who asks now would wait.
  bool get isAwaited => _asking != null && !_patience!.isCompleted;

  /// Everybody who asks while the answer is on its way waits for that one, and nobody for longer than the limit after the
  /// first of them has asked.
  Future<void> ask() {
    if (_asking == null) {
      final asking = _asking = Object();
      final patience = _patience = Completer();
      final end = Timer(_limit, () => patience.isCompleted ? null : patience.complete());
      unawaited(
        _find().whenComplete(() {
          end.cancel();
          if (asking == _asking) {
            _asking = null;
            _endPatience();
          }
        }),
      );
    }
    return _patience!.future;
  }

  /// Nobody waits any longer for what is on its way, and whoever asks from now on begins anew.
  void drop() {
    _asking = null;
    _endPatience();
  }

  void _endPatience() {
    if (_patience case final Completer<void> patience when !patience.isCompleted) {
      patience.complete();
    }
  }
}
