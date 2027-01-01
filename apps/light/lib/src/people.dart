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

  /// Offers somebody else and what is about whoever is watching, over [page]: openPersonMenu in the client.
  void offerPeople(Page page, Action back) {
    final session = this.session!;
    _WhoElse(this, session, page).offer(
      back,
      more: [
        if (session.canGoUnnoted)
          _option(
            t('unnoted'),
            () => _switchUnnoted(session, page),
            detail: session.isUnnoted.value ? t('on') : t('off'),
            icon: 'visibilityOff',
          ),
      ],
    );
  }

  /// Says what that means, too.
  void _switchUnnoted(Session session, Page page) {
    final isUnnoted = session.player.isUnnoted.value = !session.isUnnoted.value;
    page.corner.update();
    toasts.show(
      isUnnoted ? t('unnoted_on') : t('unnoted_off'),
      title: isUnnoted ? t('unnoted') : null,
      icon: isUnnoted ? 'visibilityOff' : 'visibility',
      subject: 'unnoted',
    );
  }

  void people(Action back, {String? initial}) {
    if (accounts.active.value?.pin != null) return lock();
    if (accounts.all.value.isEmpty) return address(askExit);
    final page = open('people', back);
    final root = page.root;
    final all = accounts.all.value;
    final multiple = all.map((account) => account.serverId).toSet().length > 1;
    final tools = <web.HTMLElement>[];
    final actions = <Action>[];
    add(root, 'heading', t('people_title'));
    final line = add(root, 'faces');
    if (multiple || all.any((person) => person.isSignedOut)) line.classList.add('details');
    final faces = <web.HTMLElement>[];
    for (final person in all) {
      final face = add(line, person.pin == null ? 'face' : 'face locked');
      faces.add(face);
      final portrait = add(face, 'portrait', String.fromCharCodes(person.userName.runes.take(1)));
      final route = accounts.addressesOf(person.serverId);
      if (route != null && person.imageTag != null)
        _portrait(platform, portrait, platform.client(route), person.userId, person.imageTag!);
      final name = add(face, 'name', person.userName);
      if (person.pin != null) add(name, 'glyph lock');
      if (person.isSignedOut || multiple) add(face, 'label', person.isSignedOut ? t('signed_out') : person.serverName);
    }
    final extra = add(line, 'face');
    faces.add(extra);
    add(extra, 'portrait glyph add');
    add(extra, 'name', t('add_person'));
    final first = all.indexWhere((p) => p.id == (initial ?? accounts.last?.id));
    final remote = Remote([faces.length], column: first < 0 ? 0 : first);
    final width = widthOf('canvas') - size('gutter') * 2;
    final below = add(root, 'face-actions');
    Account? person() => all.elementAtOrNull(remote.column);
    void again() => people(back, initial: person()?.id);
    void select() {
      page.select(faces[remote.column]);
      final strip = Strip(count: faces.length, step: size('faceSlot'), extent: width, focus: remote.column);
      line.style.transform = 'translateX(-${strip.offset}px)';
      tools.clear();
      actions.clear();
      below.textContent = '';
      final account = person();
      if (account == null) return;
      void button(String icon, String label, Action action) {
        final button = add(below, 'button $icon');
        add(button, 'glyph $icon');
        add(button, 'word', label);
        tools.add(button);
        actions.add(action);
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
    page.press = (key) {
      if (key == Key.back) return page.back();
      final index = tools.indexWhere((button) => button == page.focus);
      if (index >= 0) {
        if (key == Key.ok) return actions[index]();
        if (key == Key.up) return select();
        if (key == Key.left && index > 0) page.select(tools[index - 1]);
        if (key == Key.right && index < tools.length - 1) page.select(tools[index + 1]);
        return;
      }
      if (key == Key.up) return page.upToMusic();
      if (key == Key.down && tools.isNotEmpty) return page.select(tools.first);
      if (remote.move(key)) return select();
      if (key != Key.ok) return;
      final account = person();
      if (account == null) {
        address(again, all.isEmpty ? '' : accounts.addressesOf(all.first.serverId)!.address.toString());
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

  /// Goes [back] with a few words over what is there.
  void _tell(String message, Action back, {String? detail}) {
    back();
    _inform(current!, message, detail: detail);
  }

  void _approve(Session active, Action back) {
    load(active.own.canApproveDevices, (enabled) {
      if (!enabled) return _tell(t('approve_off'), back, detail: t('approve_off_detail'));
      void enter() => _digits(t('approve_help'), back, (code) {
        load(() => active.own.approveDevice(code), (answer) {
          if (answer != CodeAnswer.approved) return _tell(t('approve_unknown'), enter);
          _tell(t('approved'), back, detail: t('approved_detail', {'name': active.person.userName}));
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
