part of 'pages.dart';

typedef _Step = ({String label, String? icon, Action choose});

/// A few buttons beside each other, one of which has the highlight: ButtonRow in the client.
class _Answers {
  _Answers(
    this.page,
    web.Element parent,
    this._steps, {
    this.isOpenEnded = false,
    void Function(web.HTMLElement?)? light,
  }) : _light = light ?? page.select {
    final line = add(parent, 'answers');
    _buttons = [for (final (:label, :icon, choose: _) in _steps) _signed(line, 'button', icon, label)];
  }

  final Page page;
  final List<_Step> _steps;

  /// Gives the highlight to something, where the page leaves that to whatever lies over it.
  final void Function(web.HTMLElement?) _light;

  /// Whether left and right at the ends are for what is behind the buttons.
  final bool isOpenEnded;
  late final List<web.HTMLElement> _buttons;
  int _at = 0;
  bool isIn = false;

  void enter() {
    isIn = true;
    _light(_buttons[_at]);
  }

  /// The highlight may have gone somewhere else already.
  void leave() {
    if (!isIn) return;
    isIn = false;
    if (page.focus == null || _buttons.contains(page.focus)) _light(null);
  }

  /// Returns whether there is something to do for this key here.
  bool press(Key key) {
    switch (key) {
      case Key.ok:
        _steps[_at].choose();
      case Key.left || Key.right:
        final next = _at + (key == Key.left ? -1 : 1);
        if (next < 0 || next >= _buttons.length) return !isOpenEnded;
        _at = next;
        enter();
      default:
        return false;
    }
    return true;
  }
}
