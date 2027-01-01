import 'dart:async';

import '../accounts/profile.dart';
import '../plugin/server_plugin.dart';
import 'simple_home.dart';
import 'simple_page.dart';

/// What stands on the six places while they are the first page. A change waits for a moment in which it is not in the way of
/// a press.
class SimpleBoard {
  SimpleBoard({
    required SimpleHome home,
    required ServerPlugin plugin,
    required Profile profile,
    required bool Function() isWanted,
    required bool Function() isPressing,
    required Duration pause,
  }) : _home = home,
       _plugin = plugin,
       _profile = profile,
       _isWanted = isWanted,
       _isPressing = isPressing,
       _pause = pause;

  final SimpleHome _home;
  final ServerPlugin _plugin;
  final Profile _profile;

  /// Whether this person has the simple page, and is still the one here.
  final bool Function() _isWanted;
  final bool Function() _isPressing;
  final Duration _pause;

  /// As the person has left it. The places in sight follow when they come to the front.
  SimplePage? page;

  /// Null until there is anything to see.
  SimplePage? get shown => _shown;
  SimplePage? _shown;

  /// Why there is nothing newer.
  Exception? get failure => _failure;
  Exception? _failure;

  /// Whether the server has said anything since the app started, and whether that was the page.
  bool get isAnswered => _isAnswered;
  bool _isAnswered = false;
  bool get isFresh => _isFresh;
  bool _isFresh = false;

  bool _isDue = true;
  bool _isReading = false;
  int _opened = 0;
  bool Function()? _isInFront;
  void Function()? _onChange;
  void Function()? _stopProfile;
  Timer? _later;
  Timer? _confirmation;

  /// Puts them on the screen. Nothing is asked for while they are not [isInFront]. Returns what takes them off it again, but
  /// not once they have been put there anew.
  void Function() open({required bool Function() isInFront, required void Function() onChange}) {
    close();
    final opened = _opened;
    _isInFront = isInFront;
    _onChange = onChange;
    _failure = null;
    _shown = page ??= _recall();
    var limit = _profile.policy?.limit;
    _stopProfile = _profile.user.listen((_) {
      final before = limit;
      limit = _profile.policy?.limit;
      if (limit == before) return;
      _shown = page = _recall();
      _onChange?.call();
      if (before != null) renew();
    });
    return () => opened == _opened ? close() : null;
  }

  void close() {
    _opened++;
    _stopProfile?.call();
    _stopProfile = _onChange = _isInFront = null;
    _later?.cancel();
    _confirmation?.cancel();
  }

  /// Something else was in front of them.
  void comeBack() {
    _shown = page ?? _shown;
    renew();
  }

  void renew() {
    _isDue = true;
    _tryRead();
  }

  SimplePage? _recall() {
    _confirmation?.cancel();
    final opened = _opened;
    late final SimplePage? bare;
    void show(SimplePage confirmed) {
      if (opened != _opened || !identical(page, bare) || !_isWanted()) return;
      if (_isPressing()) {
        _confirmation = Timer(_pause, () => show(confirmed));
        return;
      }
      _shown = page = confirmed;
      _onChange?.call();
    }

    return bare = _home.recall(confirmed: show);
  }

  void _tryRead() {
    if (!_isDue || _isReading || !(_isInFront?.call() ?? false) || !_isWanted() || !_home.available) return;
    _later?.cancel();
    if (_shown != null && _isPressing()) {
      _later = Timer(_pause, _tryRead);
      return;
    }
    _isDue = false;
    _isReading = true;
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      if (_profile.policy == null) {
        await _profile.load();
        if (_isInFront == null || !_isWanted() || !_home.available) return;
      }
      final limit = _profile.policy?.limit;
      final next = await _home.read();
      if (_isInFront == null) {
        _isDue = true;
        return;
      }
      if (_profile.policy?.limit != limit || !_isWanted() || !_home.isCurrent(next)) return;
      if (!next.on) return await _plugin.ask();
      if (_shown != null && (!_isInFront!() || _isPressing())) {
        _isDue = true;
        return;
      }
      _failure = null;
      _shown = page = next;
      _isFresh = true;
    } on Exception catch (error) {
      if (_isInFront != null) _failure = error;
    } finally {
      _isReading = false;
      if (_isInFront != null) {
        _isAnswered = true;
        _onChange?.call();
        _tryRead();
      }
    }
  }

  /// What somebody has put on [shown] is not new any longer, now that it was accepted. The words go once the six places are
  /// in front again.
  Future<void> noteOpened(SimplePage shown, int number) async {
    final place = shown.place(number);
    if (!place.isNew || !_home.available || !_noting.add((number, place.stamp))) return;
    try {
      final next = await _home.opened(shown, number);
      final isSame = !next.conflict && next.rev == shown.rev && identical(shown, _shown);
      if (_isWanted() && _home.isCurrent(next) && isSame) page = next;
      renew();
    } finally {
      _noting.remove((number, place.stamp));
    }
  }

  final _noting = <(int, int?)>{};
}
