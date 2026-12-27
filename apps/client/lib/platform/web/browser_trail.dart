import 'dart:async';
import 'dart:math';

import '../browser_page.dart';

/// What the app writes down with a page in the history of a tab. The [key] is that of nothing else, also after the page was
/// loaded anew.
typedef TrailMark = ({int place, String key});

/// The history of a tab, as far as a page may see and change it.
abstract interface class TabHistory {
  /// Null where the app has written nothing down, such as at the first page or at an address that somebody has typed.
  TrailMark? get mark;

  String get address;

  /// Takes the place of all that is ahead.
  void push(TrailMark mark, String address);

  void replace(TrailMark mark, String address);

  /// Leads to [onMove] a moment later.
  void go(int steps);

  /// Somebody has gone back, forward or to an address, or [go] is done.
  set onMove(void Function() onMove);
}

/// Has the history of a tab follow the pages of the app, and the app follow the buttons of the browser.
class BrowserTrail {
  /// [run] is something that no other start of the app has.
  BrowserTrail(this._history, {required String run, this.patience = const Duration(seconds: 2)}) : _run = run;

  /// As often as this a page may have another use for going back before it closes. Over a film, a finger may still be on the
  /// line, which lies over the picture, and that fills the screen.
  static const _uses = 4;

  final TabHistory _history;
  final String _run;

  /// How long the browser may take to go where it is told to.
  final Duration patience;

  final _names = Expando<String>();
  int _named = 0;

  /// By their place in the history, those that this start of the app has put there. More may be left from an earlier one.
  final _known = <int, String>{};
  late Future<void> Function() _goBack;
  late void Function(String address) _open;
  List<OpenPage> _pages = const [];
  int _place = 0;
  String? _written;

  /// How many steps lie between the first page and the ones over it that the app does not have open: the page was loaded anew
  /// since, or somebody has gone forward past them. Whoever goes back to one of them has it opened.
  int _older = 0;

  /// What somebody comes to, until it is there or they do something else.
  String? _awaited;

  /// Runs while the browser is on its way.
  Timer? _going;
  bool _isLeaving = false;

  /// Browsers pass over what a page has put into the history without any press since the last time, so that no page can keep
  /// people from leaving. What opens by itself is only written down with the next press.
  bool _isPressed = false;

  /// The place of the page in front.
  int get _front => _older + _pages.length - 1;

  void begin({required Future<void> Function() goBack, required void Function(String address) open}) {
    _goBack = goBack;
    _open = open;
    _place = _history.mark?.place ?? 0;
    _history.onMove = _onMove;
    final address = _history.address;
    if (address.isNotEmpty) {
      _awaited = address;
      _older = _place;
      open(address);
    }
  }

  void show(List<OpenPage> pages) {
    _pages = pages;
    if (pages.last.address == _awaited) {
      _awaited = null;
      _older = _older == 0 ? 0 : max(0, _place - pages.length + 1);
    }
    _settle();
  }

  /// Somebody has pressed something in the page. Whoever does that no longer waits.
  void notePress() {
    _isPressed = true;
    if (_awaited != null) {
      _awaited = null;
      _older = 0;
    }
    _settle();
  }

  String _nameOf(int place) => _names[_pages[place - _older].key] ??= '$_run:${_named++}';

  /// Has the tab show what is open in the app.
  void _settle() {
    if (_going != null || _isLeaving || _awaited != null || _pages.isEmpty) {
      return;
    }

    // Nothing lies below the first page.
    _older = _pages.length == 1 ? 0 : _older;
    if (_place > _front) {
      return _go(_front - _place);
    }

    // Pages that stay although somebody went back from them are still ahead.
    var kept = _place;
    while (kept < _front && _known[kept + 1] == _nameOf(kept + 1)) {
      kept++;
    }
    if (kept > _place) {
      return _go(kept - _place);
    }

    final isShort = _place < _front && !_isPressed;
    _write(isShort ? _pages.last.address : _pages[_place - _older].address);
    if (isShort) {
      return;
    }

    while (_place < _front) {
      _place++;
      final (name, address) = (_nameOf(_place), _pages[_place - _older].address);
      _known
        ..removeWhere((place, _) => place > _place)
        ..[_place] = name;
      _history.push((place: _place, key: name), _written = address);
      _isPressed = false;
    }
  }

  void _write(String address) {
    final name = _nameOf(_place);
    if (_known[_place] == name && _written == address) {
      return;
    }

    _known[_place] = name;
    _history.replace((place: _place, key: name), _written = address);
  }

  void _go(int steps) {
    final to = _place + steps;
    // It has never been told to go where nothing is, but one that lost its history would keep everything waiting.
    _going = Timer(patience, () => _arrive(to));
    _history.go(steps);
  }

  void _arrive(int place) {
    _going?.cancel();
    _going = null;
    _place = place;
    _written = null;
    _settle();
  }

  void _onMove() {
    final mark = _history.mark;
    if (_going != null && mark != null) {
      return _arrive(mark.place);
    }

    final from = _place;
    _written = null;
    // One without a mark was typed, and is the one after that where it was typed.
    _place = mark?.place ?? from + 1;
    if (mark == null) {
      _known.removeWhere((place, _) => place >= _place);
    }
    if (_place > from) {
      _comeTo(_history.address);
    } else if (_place < from && !_isLeaving) {
      // Such as the title below a film, which was only this page again after the film was gone.
      _older > 0 && _place > 0 && _history.address == _pages.last.address ? _history.go(-1) : unawaited(_leave());
    }
  }

  void _comeTo(String address) {
    if (_pages.isEmpty || _pages.last.address == address) {
      return _settle();
    }

    if (_place > _front + 1) {
      _older = _place;
    }
    _awaited = address;
    _open(address);
  }

  /// Until as many pages are left as the browser says. One that asks something first is answered, and one that lets nobody go
  /// stays. Somebody may go on meanwhile.
  Future<void> _leave() async {
    _isLeaving = true;
    _awaited = null;
    for (var uses = 0; uses < _uses && _front > _place && _pages.length > 1;) {
      final before = _pages.length;
      await _goBack();
      if (_pages.length > before) {
        break;
      }
      uses = _pages.length < before ? 0 : uses + 1;
    }
    _isLeaving = false;
    _older > 0 && _pages.length == 1 ? _comeTo(_history.address) : _settle();
  }
}
