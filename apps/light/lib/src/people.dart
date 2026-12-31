part of 'pages.dart';

extension People on App {
  /// Leave the old session before showing the faces. Back must no longer
  /// lead to the page, player or music of somebody who has a PIN.
  void lock() {
    unawaited(accounts.activate(null));
    unawaited(begin());
  }

  void signedIn() {
    if (accounts.active.value?.pin != null) return lock();
    unawaited(begin());
  }

  void people(Action back, {Page? over, String? initial}) {
    if (over == null && accounts.active.value?.pin != null) return lock();
    if (over == null && accounts.all.value.isEmpty) return address(askExit);
    final page = over ?? open('people', back);
    final previous = page.press;
    final bar = page.bar;
    final saved = bar?.under;
    final root = over == null ? page.root : add(page.root, 'people side');
    final all = accounts.all.value;
    final multiple = all.map((account) => account.serverId).toSet().length > 1;
    final tools = <web.HTMLElement>[];
    final actions = <Action>[];
    void tool(web.HTMLElement element, Action action) {
      tools.add(element);
      actions.add(action);
    }

    if (over != null) {
      final active = session!;
      bar?.focused = false;
      final head = add(root, 'person-head type-title', active.account.userName);
      tool(add(head, 'button glyph settings'), () => settings(active, back));
      final rows = add(root, 'person-actions');
      void row(String icon, String title, String detail, Action action) {
        final button = add(rows, 'button person-action');
        add(button, 'glyph $icon');
        add(button, 'option-label', title);
        add(button, 'option-detail type-small', detail);
        tool(button, action);
      }

      row('devices', t('sign_in_tv'), t('sign_in_tv_detail'), () => _approve(active, back));
      if (active.canGoUnnoted) {
        final flag = active.player.isUnnoted;
        String detail() => flag.value ? t('on') : t('off');
        row('visibilityOff', t('unnoted'), detail(), () {
          if (!active.canGoUnnoted) return;
          flag.value = !flag.value;
          page.focus!.querySelector('.option-detail')!.textContent = detail();
        });
      }
      final foot = add(root, 'person-foot type-heading', t('people_title'));
      tool(add(foot, 'button', t('manage')), () => people(back));
    } else {
      add(root, 'heading', t('people_title'));
    }
    final line = add(root, 'faces');
    if (multiple || all.any((person) => person.isSignedOut)) line.classList.add('details');
    final faces = <web.HTMLElement>[];
    for (final person in all) {
      final face = add(line, person.pin == null ? 'face' : 'face locked');
      if (over != null && person.id == accounts.active.value?.id) face.classList.add('present');
      faces.add(face);
      final portrait = add(face, 'portrait', String.fromCharCodes(person.userName.runes.take(1)));
      final route = accounts.addressesOf(person.serverId);
      if (route != null && person.imageTag != null)
        _portrait(portrait, platform.client(route), person.userId, person.imageTag!);
      final name = add(face, 'name', person.userName);
      if (person.pin != null) add(name, 'glyph lock');
      if (person.isSignedOut || multiple) add(face, 'label', person.isSignedOut ? t('signed_out') : person.serverName);
    }
    final extra = add(line, 'face');
    faces.add(extra);
    add(extra, 'portrait glyph add');
    add(extra, 'name', over == null ? t('add_person') : t('add'));
    final first = over == null
        ? all.indexWhere((p) => p.id == (initial ?? accounts.last?.id))
        : all.indexWhere((p) => p.id != accounts.active.value?.id);
    final remote = Remote([faces.length], column: first < 0 ? 0 : first);
    final width = over == null ? widthOf('canvas') - size('gutter') * 2 : size('panel') - 2 * size('tick');
    final count = size('faceCount');
    final step = over == null ? size('faceSlot') : (width / (faces.length > count ? count - 0.5 : count)).floor();
    if (over != null) line.style.setProperty('--slot', '${step}px');
    final below = over == null ? add(root, 'face-actions') : null;
    Account? person() => all.elementAtOrNull(remote.column);
    void again() => people(back, initial: person()?.id);
    void select() {
      page.select(faces[remote.column]);
      final strip = Strip(count: faces.length, step: step, extent: width, focus: remote.column);
      line.style.transform = 'translateX(-${strip.offset}px)';
      if (below == null) return;
      tools.clear();
      actions.clear();
      below.textContent = '';
      final account = person();
      if (account == null) return;
      void button(String icon, String label, Action action) {
        final button = add(below, 'button $icon');
        add(button, 'glyph $icon');
        add(button, 'word', label);
        tool(button, action);
      }

      button(
        'lock',
        account.pin == null ? t('pin_set') : t('pin_change'),
        () => _checked(account, again, () => _setPin(account, again)),
      );
      if (account.pin != null)
        button('lockOpen', t('pin_clear'), () => _checked(account, again, () => _keep(account, null, again)));
      button('signOut', t('remove_person'), () => _remove(account, again));
    }

    select();
    void close() {
      if (over == null) return back();
      root.remove();
      page.press = previous;
      if (bar != null) {
        bar.enter();
        bar.under = saved;
      }
      page.whenBrowsing?.call();
    }

    page.press = (key) {
      if (key == Key.back) return close();
      final index = tools.indexWhere((button) => button == page.focus);
      if (index >= 0) {
        if (key == Key.ok) return actions[index]();
        if (over == null && key == Key.up || over != null && key == Key.down && index == tools.length - 1)
          return select();
        final previous = over == null ? Key.left : Key.up;
        final next = over == null ? Key.right : Key.down;
        if (key == previous && index > 0) page.select(tools[index - 1]);
        if (key == next && index < tools.length - 1) page.select(tools[index + 1]);
        return;
      }
      if (key == Key.up) {
        if (over == null) return page.upToMusic();
        return page.select(tools.last);
      }
      if (key == Key.down && below != null && tools.isNotEmpty) return page.select(tools.first);
      if (remote.move(key)) return select();
      if (key != Key.ok) return;
      final account = person();
      if (account == null) {
        address(again, all.isEmpty ? '' : accounts.addressesOf(all.first.serverId)!.address.toString());
      } else if (over != null && account.id == accounts.active.value?.id) {
        close();
      } else {
        _switchTo(account, again);
      }
    };
  }

  void _switchTo(Account account, Action back) {
    if (account.isSignedOut) {
      final url = accounts.addressesOf(account.serverId)!.address;
      unawaited(
        load(
          () => platform.connector.connect(url.toString()),
          (server) => signIn(server, back, name: account.userName),
          back,
        ),
      );
      return;
    }
    _checked(account, back, () async {
      final waiting = open('loading', () {});
      await accounts.activate(account);
      if (waiting.active) await begin();
    });
  }

  void _checked(Account account, Action back, Action proceed) {
    final known = accounts.find(account.id);
    if (known == null || known.pin != account.pin || known.token != account.token) return lock();
    if (known.pin == null) return proceed();
    _digits(
      t('pin_for', {'name': known.userName}),
      back,
      (_) => proceed(),
      accepts: (typed) {
        accounts.reread();
        final current = accounts.find(known.id);
        return current?.token == known.token && current?.pin == typed;
      },
    );
  }

  void _setPin(Account account, Action back) {
    _digits(t('pin_choose', {'name': account.userName}), back, (pin) {
      _digits(t('pin_repeat'), back, (_) => _keep(account, pin, back), accepts: (second) => second == pin);
    });
  }

  Future<void> _keep(Account account, String? pin, Action back) async {
    final waiting = open('loading', () {});
    try {
      await accounts.guard(account, (known) => known.copyWith(pin: () => pin, isPinAlwaysAsked: false));
      if (waiting.active) back();
    } on Object {
      if (waiting.active) _tell(t('pin_not_kept'), back);
    }
  }

  void _remove(Account account, Action back) {
    Future<void> remove(Account account) async {
      if (session?.account.id == account.id) return begin(signOut: true);
      final waiting = open('loading', () {});
      await Session.forget(platform, account);
      if (!waiting.active) return;
      if (accounts.all.value.isEmpty) return begin();
      back();
    }

    if (account.pin != null && !account.isSignedOut) return _checked(account, back, () => remove(account));
    final form = menu('remove-person', t('remove_question', {'name': account.userName}), back);
    form.button(t('cancel'), back);
    form.button(t('remove'), () {
      accounts.reread();
      final current = accounts.find(account.id);
      if (current == null || current.token != account.token) return lock();
      if (current.isSignedOut) {
        unawaited(remove(current));
        return;
      }
      _checked(current, back, () => remove(current));
    });
  }

  void _tell(String message, Action back) {
    menu('notice', message, back).button(t('back'), back);
  }

  void _approve(Session active, Action back) {
    load(active.own.canApproveDevices, (enabled) {
      if (!enabled) return _tell(t('approve_off'), back);
      void enter() => _digits(t('approve_help'), back, (code) {
        load(() => active.own.approveDevice(code), (answer) {
          if (answer != CodeAnswer.approved) return _tell(t('approve_unknown'), enter);
          _tell(t('approved_detail', {'name': active.account.userName}), back);
        }, back);
      }, secret: false);
      enter();
    }, back);
  }

  /// Digits from a remote and the on-screen keys go through one completion
  /// check. A partial PIN or a successful first entry never survives hiding.
  void _digits(
    String title,
    Action back,
    void Function(String) complete, {
    bool secret = true,
    bool Function(String)? accepts,
  }) {
    final page = open(secret ? 'pin' : 'approval', back);
    final box = add(page.root, 'digits');
    add(box, 'type-title', title);
    final shown = add(box, 'type-display');
    final error = add(box, 'type-label');
    final length = size(secret ? 'pinLength' : 'quickConnectLength');
    var value = '';
    final buttons = <web.HTMLElement>[];
    for (final line in ['123', '456', '789', '0<']) {
      final row = add(box, 'key-row');
      for (final c in line.split('')) {
        buttons.add(c == '<' ? add(row, 'button glyph delete') : add(row, 'button', c));
      }
    }
    var at = 0;
    void paint() {
      shown.textContent = (secret ? '•' * value.length : value).padRight(length, '–');
      page.select(buttons[at]);
    }

    void type(String digit) {
      if (!page.active || away) return;
      error.textContent = '';
      error.classList.remove('wrong');
      if (digit == '<') {
        if (value.isNotEmpty) value = value.substring(0, value.length - 1);
      } else if (int.tryParse(digit) != null) {
        value += digit;
      }
      if (value.length == length) {
        if (accepts?.call(value) ?? true) return complete(value);
        value = '';
        error.classList.add('wrong');
        error.textContent = t('pin_wrong');
      }
      paint();
    }

    paint();
    page.onHide = back;
    page.onDigit = type;
    page.press = (key) {
      if (key == Key.back) return back();
      if (key == Key.ok) return type('1234567890<'[at]);
      if (key == Key.left && at % 3 > 0) at--;
      if (key == Key.right && at % 3 < 2 && at < buttons.length - 1) at++;
      if (key == Key.up && at >= 3) at -= 3;
      if (key == Key.down && at < 9) at = (at + 3).clamp(0, buttons.length - 1);
      paint();
    };
  }
}
