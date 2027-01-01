part of 'pages.dart';

enum _TypingPart { words, keys, places }

/// [types] is what leads on with it, as far as somebody knows where that leads. Null for a key that is of use at any time.
typedef _KeyCap = ({String text, String letters, String? icon, String? types, Action enter});

/// Where somebody types what they look for: GuessedInput in the client, with the places to look in below it. With number
/// keys it says above those what can be meant.
class _SearchKeys {
  _SearchKeys({
    required this.onType,
    required this.onNumber,
    required this.onErase,
    required this.onTurn,
    required this.onWord,
    required this.onPlace,
  });

  final void Function(String) onType, onNumber, onWord;
  final Action onErase, onTurn;
  final void Function(int) onPlace;

  static const _digits = ['123', '456', '789'];

  late Page _page;
  late web.HTMLElement _line, _words, _keys, _places;
  List<List<({_KeyCap cap, web.HTMLElement button})>> _rows = [];
  List<web.HTMLElement> _wordButtons = [], _placeButtons = [];
  bool? _isPad;
  bool _isResting = false;
  var _part = _TypingPart.keys;
  int _row = 0, _column = 0, _word = 0, _place = 0;

  void open(Page page) {
    _page = page;
    final column = add(page.root, 'search-side');
    _line = add(column, 'field');
    _words = add(column, 'typed-words quiet-line');
    _keys = add(column, 'keyboard');
    _places = add(column, 'typed-places quiet-line');
    final isPad = _isPad;
    _isPad = null;
    _wordButtons = [];
    _placeButtons = [];
    if (isPad != null) _drawKeys(isPad: isPad);
  }

  /// Shows what was [typed] so far, always with its end in sight. While somebody types with the keys of the remote no key
  /// here is lit, and the keys rest.
  void draw(
    String typed, {
    required Guess? guess,
    required bool isPad,
    required bool isResting,
    List<String> places = const [],
    int place = 0,
  }) {
    _isResting = isResting;
    _write(typed, guess);
    final words = guess?.words ?? const <String>[];
    _wordButtons = _fillLine(_words, _wordButtons, words.length > 1 && hasNumberKeys(typed) ? words : const []);
    _word = min(_word, max(0, _wordButtons.length - 1));
    if (_wordButtons.isEmpty && _part == _TypingPart.words) _part = _TypingPart.keys;
    if (_isPad != isPad) {
      // From the middle nothing is far.
      if (_isPad != null || isPad) _row = _column = isPad ? 1 : 0;
      _drawKeys(isPad: isPad);
    }
    final next = typed.isEmpty ? null : guess?.next;
    for (final (:cap, :button) in _rows.expand((row) => row)) {
      final leadsOn = next == null || cap.types == null || cap.types!.split('').any(next.contains);
      button.classList.toggle('faint', !leadsOn);
    }
    _placeButtons = _fillLine(_places, _placeButtons, places);
    for (final (index, button) in _placeButtons.indexed) {
      button.classList.toggle('current', index == place);
    }
  }

  void _write(String typed, Guess? guess) {
    final text = hasNumberKeys(typed) ? guess?.reading ?? withDigits(typed) : typed;
    _line.textContent = '';
    add(add(_line, 'typed'), '', text);
    add(_line, 'caret');
    if (text.isEmpty) add(_line, 'typing-hint', t('search'));
  }

  List<web.HTMLElement> _fillLine(web.HTMLElement line, List<web.HTMLElement> buttons, List<String> names) {
    if (buttons.length == names.length && buttons.indexed.every((at) => at.$2.textContent == names[at.$1])) {
      return buttons;
    }

    line.textContent = '';
    final track = add(line, 'quiet-track');
    return [for (final name in names) add(track, 'button', name)];
  }

  void _drawKeys({required bool isPad}) {
    _isPad = isPad;
    _keys.textContent = '';
    _keys.classList.toggle('numbers', isPad);
    _words.classList.toggle('has-room', isPad);
    _KeyCap key(String text, Action enter, {String letters = '', String? icon, String? types}) =>
        (text: text, letters: letters, icon: icon, types: types, enter: enter);
    final delete = key(t('delete'), onErase);
    final caps = isPad
        ? [
            for (final row in _digits)
              [
                for (final digit in row.split(''))
                  key(digit, () => onNumber(digit), letters: lettersOn(digit), types: digit + lettersOn(digit)),
              ],
            [key(t('letters'), onTurn), key('0', () => onNumber('0')), delete],
          ]
        : [
            for (final row in letters)
              [for (final letter in row.split('')) key(letter, () => onType(letter), types: letter)],
            [key(t('number_keys'), onTurn, icon: 'numberKeys'), key(t('space'), () => onType(' ')), delete],
          ];
    _rows = [
      for (final row in caps)
        [
          if (add(_keys, 'key-row') case final line)
            for (final cap in row) (cap: cap, button: _newKey(line, cap)),
        ],
    ];
  }

  web.HTMLElement _newKey(web.HTMLElement line, _KeyCap cap) {
    final button = add(line, 'button')..title = cap.text;
    if (cap.icon case final icon?) {
      add(button, 'glyph $icon');
    } else {
      final isDigit = int.tryParse(cap.text) != null && _isPad!;
      add(button, isDigit ? 'type-digit' : 'type-key', cap.text);
      if (cap.letters.isNotEmpty) add(button, 'type-alphabet', cap.letters);
    }
    return button;
  }

  /// Has the highlight. Nothing is lit while the keys rest.
  void light() {
    final button = switch (_part) {
      _TypingPart.words => _wordButtons[_word],
      _TypingPart.places => _placeButtons[_place],
      _TypingPart.keys => _rows[_row][_column].button,
    };
    _page.select(_isResting ? null : button);
    if (_part != _TypingPart.keys) _reveal(button);
  }

  /// Goes to the letters, for whoever comes from elsewhere.
  void begin() => _part = _TypingPart.keys;

  /// Whether a key that is held down goes on with what it did. Only what deletes does.
  bool get isErasing =>
      !_isResting && _part == _TypingPart.keys && _row == _rows.length - 1 && _column == _rows.last.length - 1;

  void _reveal(web.HTMLElement button) {
    final track = button.parentElement! as web.HTMLElement;
    final room = track.parentElement!.clientWidth;
    final middle = button.offsetLeft - (room - button.offsetWidth) ~/ 2;
    track.style.transform = 'translateX(-${middle.clamp(0, max(0, track.offsetWidth - room))}px)';
  }

  /// Returns whether [key] did something here. Right at the edge leads to what was found, and Up away from here.
  bool press(Key key) {
    switch (_part) {
      case _TypingPart.keys:
        return _pressKeys(key);
      case _TypingPart.words:
        if (key == Key.down) return _go(_TypingPart.keys);
        if (key == Key.ok) {
          begin();
          onWord(_wordButtons[_word].textContent!);
          return true;
        }
        final next = _step(key, _word, _wordButtons.length);
        if (next == null) return key == Key.left;
        _word = next;
      case _TypingPart.places:
        if (key == Key.up) return _go(_TypingPart.keys);
        if (key == Key.down) return true;
        if (key == Key.ok) {
          onPlace(_place);
          return true;
        }
        final next = _step(key, _place, _placeButtons.length);
        if (next == null) return key == Key.left;
        _place = next;
    }
    light();
    return true;
  }

  static int? _step(Key key, int at, int count) => switch (key) {
    Key.left when at > 0 => at - 1,
    Key.right when at < count - 1 => at + 1,
    _ => null,
  };

  bool _go(_TypingPart part) {
    _part = part;
    light();
    return true;
  }

  bool _pressKeys(Key key) {
    switch (key) {
      case Key.ok:
        _rows[_row][_column].cap.enter();
        return true;
      case Key.up when _row > 0:
        _moveTo(_row - 1);
      case Key.up:
        return _wordButtons.isNotEmpty && _go(_TypingPart.words);
      case Key.down when _row < _rows.length - 1:
        _moveTo(_row + 1);
      case Key.down when _placeButtons.isNotEmpty:
        return _go(_TypingPart.places);
      case Key.left when _column > 0:
        _column--;
      case Key.right when _column < _rows[_row].length - 1:
        _column++;
      case Key.right || Key.back:
        return false;
      case Key.left || Key.down:
        return true;
    }
    light();
    return true;
  }

  /// Rows differ in how many keys they have, so this goes to the key straight above or below.
  void _moveTo(int row) {
    final centre = (_column + 0.5) / _rows[_row].length;
    final count = _rows[row].length;
    double distance(int column) => ((column + 0.5) / count - centre).abs();
    _row = row;
    _column = List.generate(count, (column) => column).reduce((a, b) => distance(a) <= distance(b) ? a : b);
  }
}
