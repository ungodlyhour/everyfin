part of 'pages.dart';

typedef _Large = ({String name, String? icon, Action choose, bool isOn, bool isQuiet});

_Large _large(String name, Action choose, {String? icon, bool isOn = false, bool isQuiet = false}) =>
    (name: name, icon: icon, choose: choose, isOn: isOn, isQuiet: isQuiet);

enum _LargeKind { choices, tabs }

/// What there is to do, in one row: LargeButtons in the client. Libraries and seasons can run past its end.
class _LargeButtons {
  _LargeButtons(this.page, web.Element parent, {this.kind = _LargeKind.choices, this.trailing = 0, this.at})
    : root = add(parent, 'large-row ${kind.name}') {
    _clip = add(root, trailing == 0 ? 'large-clip' : 'large-clip closed');
    _line = add(_clip, 'large-line');
  }

  final Page page;
  final _LargeKind kind;

  /// So many of the last ones stay where they are.
  final int trailing;
  final web.HTMLElement root;
  late final web.HTMLElement _clip, _line;
  List<_Large> _actions = [];
  final _buttons = <web.HTMLElement>[];

  /// None while the first ones have yet to come.
  int? at;
  bool _isLit = false;
  int get _fixed => _actions.length - trailing;

  void draw(List<_Large> actions, {bool isWaiting = false}) {
    final before = _actions.isEmpty ? actions.length : _actions.length;
    final fromEnd = at == null || at! < before - trailing ? null : before - at!;
    _actions = actions;
    for (final button in _buttons) {
      button.remove();
    }
    _buttons.clear();
    final isCompact = kind == _LargeKind.choices && _clip.clientWidth < size('compactBelow');
    root.classList.toggle('compact', isCompact);
    for (final (index, action) in actions.indexed) {
      final button = add(index < _fixed ? _line : root, 'large-button large');
      if (action.isOn) button.classList.add('on');
      if (action.isQuiet) button.classList.add('quiet');
      if (action.icon case final icon?) add(button, 'glyph $icon');
      if (!action.isQuiet) add(button, 'word', action.name);
      _buttons.add(button);
    }
    at = switch (at) {
      null when isWaiting => null,
      null => max(0, actions.indexWhere((action) => action.isOn)),
      final last => (fromEnd == null ? last : actions.length - fromEnd).clamp(0, actions.length - 1),
    };
    _light();
  }

  void enter() {
    _isLit = true;
    _light();
  }

  void leave() {
    _isLit = false;
    _light();
  }

  void _light() {
    root.classList.toggle('lit', _isLit);
    final at = this.at;
    if (at == null) return;
    final button = _buttons[at];
    if (_isLit) page.select(button);
    if (at >= _fixed) return;
    final room = _clip.clientWidth;
    final wanted = button.offsetLeft + (button.offsetWidth - room) ~/ 2;
    _line.style.transform = 'translateX(-${wanted.clamp(0, max(0, _line.offsetWidth - room))}px)';
  }

  /// Returns whether there was anything to do for this key.
  bool press(Key key) {
    if (key == Key.ok) {
      _actions[at ?? 0].choose();
      return true;
    }
    final next = (at ?? -1) + (key == Key.left ? -1 : 1);
    if (key != Key.left && key != Key.right || next < 0 || next >= _actions.length) return false;
    at = next;
    root.classList.add('moving-row');
    _light();
    return true;
  }
}
