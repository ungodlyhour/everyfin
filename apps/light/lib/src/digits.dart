part of 'pages.dart';

/// A number of some [length], such as a PIN, and the keys it is typed with: DigitInput in the client. The digits of a
/// remote do the same.
class _Digits {
  _Digits(
    this._page, {
    required String title,
    String? help,
    required this.length,
    required this.show,
    required this.onFull,
  }) {
    final box = add(_page.root, 'digits');
    add(box, 'type-title', title);
    if (help != null) add(box, 'digits-help type-body', help);
    final line = add(box, 'digit-line');
    _cells = [for (var i = 0; i < length; i++) add(line, 'digit type-title')];
    _message = add(box, 'digits-message type-body');
    final keys = add(box, 'keyboard');
    for (final row in const ['123', '456', '789', '0<']) {
      final line = add(keys, 'key-row');
      for (final key in row.split('')) {
        final button = add(line, key == '<' ? 'button wide' : 'button');
        add(button, 'type-key', key == '<' ? t('delete') : key);
        _keys.add((key: key, button: button));
      }
    }
    below = add(box, 'digits-below');
    _page
      ..onDigit = _type
      ..press = press;
    light();
  }

  /// Three in a row, and below them the nought and the key that takes the last digit away.
  static const _nought = 9, _delete = 10;

  final Page _page;
  final int length;

  /// What stands in the place of a digit.
  final String Function(String digit) show;

  /// Goes on to something else, or has to [reject] what was typed.
  final void Function(String number) onFull;

  final _keys = <({String key, web.HTMLElement button})>[];
  late final List<web.HTMLElement> _cells;
  late final web.HTMLElement _message;
  late final web.HTMLElement below;
  var _number = '';
  var _at = 0;

  void reject(String message) {
    _number = '';
    _say(message);
    _draw();
  }

  void _say(String message) {
    _message.textContent = message;
    _message.classList.toggle('wrong', message.isNotEmpty);
  }

  void _draw() {
    for (final (index, cell) in _cells.indexed) {
      final digit = _number.length > index ? _number[index] : '';
      cell
        ..classList.toggle('typed', digit.isNotEmpty)
        ..textContent = digit.isEmpty ? '' : show(digit);
    }
  }

  void _type(String key) {
    if (!_page.active || _page.app.away) return;
    _say('');
    if (key == '<') {
      _number = _number.isEmpty ? '' : _number.substring(0, _number.length - 1);
    } else if (_number.length < length && int.tryParse(key) != null) {
      _number += key;
    }
    _draw();
    if (_number.length == length) onFull(_number);
  }

  void press(Key key) {
    switch (key) {
      case Key.back:
        return _page.back();
      case Key.ok:
        return _type(_keys[_at].key);
      case Key.left when _at % 3 > 0:
        _at--;
      case Key.right when _at % 3 < 2 && _at < _delete:
        _at++;
      case Key.up when _at >= 3:
        _at -= 3;
      case Key.up:
        return _page.upToMusic();
      case Key.down when _at < _nought - 3:
        _at += 3;
      case Key.down when _at < _nought:
        _at = _at == _nought - 3 ? _nought : _delete;
      case _:
        break;
    }
    light();
  }

  bool get isAtEnd => _at >= _nought;

  void light() => _page.select(_keys[_at].button);
}

extension Digits on App {
  /// Asks for a PIN until [accepts] agrees. Nothing that was typed is still there after the TV has shown something else.
  void _askPin(String title, Action back, void Function(String) complete, {bool Function(String)? accepts}) {
    final page = open('pin', back);
    page.onHide = page.backOnceThere;
    _typePin(page, title, complete, accepts: accepts);
  }

  void _typePin(Page page, String title, void Function(String) complete, {bool Function(String)? accepts}) {
    late final _Digits digits;
    digits = _Digits(
      page,
      title: title,
      length: size('pinLength'),
      show: (_) => '',
      onFull: (pin) => accepts?.call(pin) ?? true ? complete(pin) : digits.reject(t('pin_wrong')),
    );
  }

  /// Whether [typed] is the PIN of somebody who is still the one that is [known].
  bool _isPinOf(Account known, String typed) {
    accounts.reread();
    final current = accounts.find(known.id);
    return current?.token == known.token && current?.pin == typed;
  }

  /// Whether it is [account] who is there, asked over [page]: checkPin in the client.
  Future<bool> _isThem(Page page, Account account) {
    if (account.pin == null) return Future.value(true);
    final answer = Completer<bool>();
    var isThem = false;
    final over = _overlay(page, 'pin covering', onClose: () => answer.complete(isThem));
    over.onHide = () {
      over.backOnceThere();
      page.onHide?.call();
    };
    _typePin(over, t('pin_for', {'name': account.userName}), (_) {
      isThem = true;
      over.back();
    }, accepts: (typed) => _isPinOf(account, typed));
    return answer.future;
  }

  void _approve(Session active, Action back) => load(
    active.own.canApproveDevices,
    (isAllowed) => isAllowed ? _askCode(active, back) : _tell(t('approve_off'), back, detail: t('approve_off_detail')),
    back,
  );

  /// Signs in another device by the code it shows. Whoever looks after the server can let in somebody else.
  void _askCode(Session active, Action back) {
    final page = open('approval', back);
    var (id, name) = (active.account.userId, active.person.userName);
    late final _Digits digits;

    Future<void> letIn(String code) async {
      final problem = await _hold(page, () async {
        try {
          final answer = await active.own.approveDevice(code, userId: id);
          return answer == CodeAnswer.approved ? '' : t('approve_unknown');
        } on Exception catch (error) {
          platform.log.error('Could not approve the device', error);
          return _explain(error);
        }
      });
      if (!page.active) return;
      if (problem != '') return digits.reject(problem ?? '');
      _tell(t('approved'), back, detail: t('approved_detail', {'name': name}));
    }

    digits = _Digits(
      page,
      title: t('approve_device'),
      help: t('approve_help'),
      length: size('quickConnectLength'),
      show: (digit) => digit,
      onFull: (code) => unawaited(letIn(code)),
    );
    page.resume = () => _askCode(active, back);
    _corner(page, active);
    if (!active.profile.isAdministrator) return;

    final button = add(digits.below, 'button');
    void draw() {
      button.textContent = '';
      add(button, 'glyph person');
      add(button, '', t('approve_as', {'name': name}));
    }

    Future<void> choose() async {
      final people = await _hold(page, active.own.getPeople);
      if (people == null || !page.active) return;
      final now = people.indexWhere((person) => person.id == id);
      _Drawer(page).ask(
        t('approve_for'),
        [
          for (final person in people)
            _option(person.name ?? '', () {
              (id, name) = (person.id!, person.name ?? '');
              draw();
            }, icon: 'person'),
        ],
        chosen: {now},
        focus: max(0, now),
      );
    }

    draw();
    var isBelow = false;
    page.press = (key) {
      if (key == Key.ok && isBelow) return unawaited(choose());
      if (key == Key.down && digits.isAtEnd || isBelow && key != Key.up && key != Key.back) {
        isBelow = true;
        return page.select(button);
      }
      if (!isBelow) return digits.press(key);
      isBelow = false;
      key == Key.back ? back() : digits.light();
    };
  }
}
