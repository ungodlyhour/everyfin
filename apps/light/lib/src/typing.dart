part of 'pages.dart';

typedef _Cap = ({String Function() text, Action use});

/// The column straight below or above [column], where a row has other keys than the next one.
int _nearestColumn(int column, {required int from, required int to}) {
  final centre = (column + 0.5) / from;
  double distance(int column) => ((column + 0.5) / to - centre).abs();
  return List.generate(to, (column) => column).reduce((a, b) => distance(a) <= distance(b) ? a : b);
}

/// Asks for one line of text, with the keys of a TV below it: enterText in the client. Null when somebody went back. The
/// [parts] are worth a key each.
Future<String?> _enterText(
  Page source,
  String title, {
  String detail = '',
  String initial = '',
  bool isSecret = false,
  List<String> parts = const [],
}) {
  final answer = Completer<String?>();
  String? typed;
  final page = _overlay(source, 'typing covering', onClose: () => answer.complete(typed));
  _TypingKeys(page, title, detail: detail, text: initial, isSecret: isSecret, parts: parts).onDone = (text) {
    typed = text;
    page.back();
  };
  return answer.future;
}

/// A line of text and what it is typed with: TextEntryScreen in the client. A real keyboard and the digits of a remote type
/// into it as well.
class _TypingKeys {
  _TypingKeys(
    this._page,
    String title, {
    required String detail,
    required this.text,
    required this.isSecret,
    required List<String> parts,
  }) : _parts = parts {
    final box = add(_page.root, 'typing-box');
    add(box, 'type-title', title);
    if (detail.isNotEmpty) add(box, 'typing-detail type-body', detail);
    final line = add(box, 'field');
    _line = add(add(line, 'typed'), '');
    add(line, 'caret');
    final keys = add(box, 'keyboard');
    _buttons = [
      for (final row in _rows)
        [
          if (add(keys, 'key-row') case final line)
            for (final _ in row) add(add(line, 'button'), 'type-key'),
        ],
    ];
    _page
      ..press = _press
      ..onDigit = _type
      ..onHeldOk = (() => _isOnDelete ? _delete() : null)
      ..onTyped = _onTyped;
    _draw();
    _light();
  }

  final Page _page;
  final bool isSecret;
  final List<String> _parts;
  late final void Function(String text) onDone;
  String text;
  late final web.HTMLElement _line;
  late final List<List<web.HTMLElement>> _buttons;
  bool _isShifted = false, _isSymbols = false;

  /// The first letter.
  int _row = 1, _column = 0;

  late final _rows = <List<_Cap>>[
    for (var row = 0; row < typedLetters.length; row++)
      [
        for (var i = 0; i < typedLetters[row].length; i++)
          (text: () => _characterAt(row, i), use: () => _type(_characterAt(row, i))),
      ],
    if (_parts.isNotEmpty) [for (final part in _parts) (text: () => part, use: () => _type(part))],
    [
      (text: () => t('shift'), use: () => _isShifted = !_isShifted),
      (text: () => _isSymbols ? 'abc' : '#+=', use: () => _isSymbols = !_isSymbols),
      (text: () => t('space'), use: () => _type(' ')),
      (text: () => t('delete'), use: _delete),
      (text: () => t('done'), use: () => onDone(text)),
    ],
  ];

  static const _shift = 0, _deletion = 3;
  bool get _isOnDelete => _row == _rows.length - 1 && _column == _deletion;

  String _characterAt(int row, int column) {
    final character = (_isSymbols ? typedSymbols : typedLetters)[row][column];
    return _isShifted ? character.toUpperCase() : character;
  }

  void _type(String part) {
    text += part;
    _isShifted = false;
    _draw();
  }

  void _delete() {
    text = String.fromCharCodes(text.runes.take(max(0, text.runes.length - 1)));
    _draw();
  }

  bool _onTyped(String key) {
    if (key == 'Backspace') {
      _delete();
      return true;
    }
    if (key.length != 1) return false;
    _type(key);
    return true;
  }

  void _draw() {
    _line.textContent = isSecret ? '•' * text.runes.length : text;
    for (final (row, caps) in _rows.indexed) {
      for (final (column, cap) in caps.indexed) {
        final button = _buttons[row][column];
        if (button.textContent != cap.text()) button.textContent = cap.text();
      }
    }
    _buttons.last[_shift].parentElement!.classList.toggle('shifted', _isShifted);
  }

  void _light() => _page.select(_buttons[_row][_column].parentElement! as web.HTMLElement);

  void _press(Key key) {
    switch (key) {
      case Key.back:
        return _page.back();
      case Key.ok:
        _rows[_row][_column].use();
        return _draw();
      case Key.up when _row > 0:
        _goTo(_row - 1);
      case Key.down when _row < _rows.length - 1:
        _goTo(_row + 1);
      case Key.left when _column > 0:
        _column--;
      case Key.right when _column < _rows[_row].length - 1:
        _column++;
      case _:
        return;
    }
    _light();
  }

  void _goTo(int row) {
    _column = _nearestColumn(_column, from: _rows[_row].length, to: _rows[row].length);
    _row = row;
  }
}
