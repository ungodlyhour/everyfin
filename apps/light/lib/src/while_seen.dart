part of 'pages.dart';

/// Does something from time to time, as long as somebody can see the page: neither behind a menu or a question, nor
/// behind the screensaver, nor while the app is out of sight. What came due meanwhile is done once when they are back.
class _WhileSeen {
  /// [onSight] hears when the page comes into sight and when it goes.
  _WhileSeen(this._page, {required this.every, required this.onTurn, this.onSight}) {
    begin();
    _look = Timer.periodic(const Duration(seconds: 1), (_) => _notice());
  }

  final Page _page;
  final Duration Function() every;
  final Action onTurn;
  final Action? onSight;
  late final Timer _look;
  Timer? _next;
  bool _wasSeen = true, _isDue = false;

  /// Counts from now on, for a page that knows something new.
  void begin() {
    _next?.cancel();
    _isDue = false;
    _next = Timer(every(), _turn);
  }

  void stop() {
    _look.cancel();
    _next?.cancel();
  }

  void _turn() {
    _isDue = !_page.isSeen;
    if (_isDue) return;
    onTurn();
    begin();
  }

  void _notice() {
    if (!_page.root.isConnected) return stop();
    final isSeen = _page.isSeen;
    if (isSeen != _wasSeen) {
      _wasSeen = isSeen;
      onSight?.call();
    }
    if (isSeen && _isDue) _turn();
  }
}
