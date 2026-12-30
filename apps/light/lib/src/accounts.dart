part of 'pages.dart';

extension Accounts on App {
  Future<void> begin({bool signOut = false}) async {
    places = null;
    if (session case final old?) {
      final waiting = open('loading', () {});
      music?.dispose();
      music = null;
      if (signOut) {
        await old.signOut();
      } else {
        await old.close();
      }
      if (!waiting.active) return;
      session = null;
    }
    if (accounts.active.value case final Account account) {
      accounts.leave(Absence.idle);
      final next = session = Session(platform, account, begin);
      next.names.start(isBusy: () => next.hidden || next.hasVideo || current?.settling?.isActive == true);
      home(next);
    } else if (accounts.all.value.isNotEmpty) {
      people(askExit);
    } else {
      address(askExit);
    }
  }

  void address(Action back, [String initial = '']) {
    final form = menu('address', t('connect_title'), back);
    final field = form.input(t('server_address'), value: initial, hint: t('server_address_hint'));
    form.button(
      t('connect'),
      () => form.submit(() async {
        final input = field.value;
        final server = await platform.connector.connect(input);
        if (form.page.active) signIn(server, () => address(back, input));
      }),
    );
  }

  void signIn(ServerInfo server, Action back, {String name = '', bool byHand = false}) {
    final login = platform.signIn(server);
    load(
      () async {
        var enabled = false;
        List<UserDto> users = [];
        try {
          enabled = await login.isQuickConnectEnabled();
        } on ApiException {
          // Password sign-in is independent of Quick Connect.
        }
        if (!enabled && !byHand && name.isEmpty) {
          try {
            users = await login.getPublicUsers();
          } on ApiException {
            // The server may hide all names.
          }
        }
        return (enabled, users);
      },
      (answer) {
        final (enabled, users) = answer;
        if (users.isNotEmpty) {
          final form = menu('login-list', t('sign_in_title', {'server': server.name}), back);
          add(form.panel, 'name', t('sign_in_with_password'));
          final client = platform.client(OneAddress(server.baseUrl));
          void choose(String user) => signIn(server, () => signIn(server, back), name: user, byHand: true);
          for (final user in users) {
            final label = user.name;
            if (label == null) continue;
            final button = form.button(label, () => choose(label));
            final face = add(button, 'avatar')..setAttribute('data-initial', String.fromCharCodes(label.runes.take(1)));
            if (user.id != null && user.primaryImageTag != null) {
              _portrait(face, client, user.id!, user.primaryImageTag!);
            }
          }
          final other = form.button(t('another_person'), () => choose(''));
          add(other, 'glyph add');
          return;
        }
        final form = menu('sign-in', t('sign_in_title', {'server': server.name}), back);
        form.page.leave = login.cancel;
        if (enabled) {
          form.button(t('sign_in_code_title'), () => quick(server, () => signIn(server, back, name: name)));
        }
        final username = form.input(t('username'), value: name);
        final password = form.input(t('password_label'), secret: true);
        if (byHand && name.isNotEmpty) form.select(1);
        form.button(t('sign_in'), () {
          if (username.value.trim().isEmpty) {
            form.message.textContent = t('username_missing');
            form.select(enabled ? 1 : 0);
            return;
          }
          form.submit(
            () async {
              final account = await login.withPassword(username: username.value, password: password.value);
              if (account != null && form.page.active) begin();
            },
            describe: (error) {
              password.value = '';
              form.select(enabled ? 2 : 1);
              return switch (error) {
                RequestRejected(isUnauthorized: true) => t('sign_in_error_password'),
                RequestRejected(statusCode: 403) => t('sign_in_error_refused'),
                _ => problem(error),
              };
            },
          );
        });
      },
      back,
    );
  }

  void quick(ServerInfo server, Action back) {
    final form = menu('quick', t('sign_in_code_title'), back);
    final login = platform.signIn(server);
    final request = login.quickConnect();
    final number = add(form.panel, 'number', '…');
    final help = add(form.panel, 'help');
    final picture = add(help, 'qr', null, 'canvas') as web.HTMLCanvasElement;
    final instructions = add(help, 'instructions type-body');
    form.button(t('back'), back);
    final stop = request.codes.listen((codes) {
      number.textContent = codes.firstOrNull ?? '…';
      picture.hidden = codes.isEmpty.toJS;
      if (codes.isEmpty) return;
      final address = DeviceRequest.of(server, codes: codes, device: t('device_on_tv')).getAddress();
      final QrCode code;
      try {
        code = QrCode(address.toString());
      } on ArgumentError {
        picture.hidden = true.toJS;
        instructions.textContent = t('sign_in_code_number');
        return;
      }
      instructions.textContent = t('sign_in_code_help', {'app': appName, 'action': t('sign_in_tv')});
      final size = code.size + 2 * QrCode.margin;
      picture.width = picture.height = size;
      final context = picture.getContext('2d') as web.CanvasRenderingContext2D;
      for (var y = 0; y < code.size; y++) {
        for (var x = 0; x < code.size; x++) {
          if (code.isDark(x, y)) context.fillRect(x + QrCode.margin, y + QrCode.margin, 1, 1);
        }
      }
    });
    form.page.leave = () {
      stop();
      login.cancel();
    };
    request.run().then(
      (account) {
        if (account != null && form.page.active) begin();
      },
      onError: (Object error) {
        if (form.page.active) form.message.textContent = problem(error);
      },
    );
  }

  void people(Action back, {Page? over}) {
    final page = over ?? open('people', back);
    final previous = page.press;
    final bar = page.bar;
    final saved = bar?.under;
    final root = over == null ? page.root : add(page.root, 'people side');
    final all = accounts.all.value;
    final multiple = all.map((account) => account.serverId).toSet().length > 1;
    web.HTMLElement? manage, settings;
    if (over != null) {
      bar!.focused = false;
      final head = add(root, 'person-head type-title', session!.account.userName);
      settings = add(head, 'button glyph settings');
      final foot = add(root, 'person-foot type-heading', t('people_title'));
      manage = add(foot, 'button', t('manage'));
    } else {
      add(root, 'heading', t('people_title'));
    }
    final line = add(root, 'faces');
    final faces = <web.HTMLElement>[];
    for (final person in all) {
      final face = add(line, 'face');
      faces.add(face);
      final portrait = add(face, 'portrait', String.fromCharCodes(person.userName.runes.take(1)));
      final route = accounts.addressesOf(person.serverId);
      if (route != null && person.imageTag != null) {
        _portrait(portrait, platform.client(route), person.userId, person.imageTag!);
      }
      add(face, 'name', person.userName);
      if (person.isSignedOut || multiple) {
        add(face, 'label', person.isSignedOut ? t('sign_in_again') : person.serverName);
      }
    }
    final extra = add(line, 'face');
    faces.add(extra);
    add(extra, 'portrait glyph add');
    add(extra, 'name', over == null ? t('add_person') : t('add'));
    final remote = Remote([
      faces.length,
    ], column: all.indexWhere((p) => p.id == accounts.last?.id).clamp(0, all.length));
    void select() {
      page.select(faces[remote.column]);
      final width = over == null ? widthOf('canvas') - size('gutter') * 2 : size('panel') - 2 * size('tick');
      final step = over == null ? size('faceSlot') : width ~/ 5;
      final strip = Strip(count: faces.length, step: step, extent: width, focus: remote.column);
      line.style.transform = 'translateX(-${strip.offset}px)';
    }

    select();
    page.press = (key) async {
      if (key == Key.back) {
        if (over == null) return back();
        root.remove();
        page.press = previous;
        bar!.enter();
        bar.under = saved;
        return;
      }
      if (over != null) {
        if (key == Key.up) return page.select(page.focus == settings || page.focus == manage ? settings : manage);
        if (key == Key.down && page.focus == settings) return page.select(manage);
        if (key == Key.down) return select();
        if (key == Key.ok && page.focus == manage) return people(back);
        if (key == Key.ok && page.focus == settings) return this.settings(session!, back);
      } else if (key == Key.up) {
        return page.upToMusic();
      }
      if (remote.move(key)) select();
      if (key != Key.ok) return;
      void again() => people(back);
      final person = all.elementAtOrNull(remote.column);
      if (person == null) {
        address(again, all.isEmpty ? '' : platform.accounts.addressesOf(all.first.serverId)!.address.toString());
      } else if (person.isSignedOut || person.pin != null) {
        final url = accounts.addressesOf(person.serverId)!.address;
        load(
          () => platform.connector.connect(url.toString()),
          (server) => signIn(server, again, name: person.userName),
          again,
        );
      } else {
        await accounts.activate(person);
        if (page.active) begin();
      }
    };
  }

  void settings(Session session, Action back) {
    final form = menu('settings', t('settings'), back);
    add(form.panel, 'name', session.account.userName);
    add(form.panel, 'label', session.account.serverName);
    form.button(t('sign_out'), () => begin(signOut: true));
    add(form.panel, 'label', "${t('version')}  $version");
  }
}
