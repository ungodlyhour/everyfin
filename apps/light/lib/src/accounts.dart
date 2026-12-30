part of 'pages.dart';

extension Accounts on App {
  Future<void> begin({bool signOut = false}) async {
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
      next.names.start(isBusy: () => next.hidden || next.hasVideo);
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

  void signIn(ServerInfo server, Action back, {String name = ''}) {
    final login = platform.signIn(server);
    load(
      () async {
        try {
          return await login.isQuickConnectEnabled();
        } on Exception {
          return false;
        }
      },
      (enabled) {
        final form = menu('sign-in', t('sign_in_title', {'server': server.name}), back);
        form.page.leave = login.cancel;
        if (enabled) {
          form.button(t('sign_in_code_title'), () => quick(server, () => signIn(server, back, name: name)));
        }
        final username = form.input(t('username'), value: name);
        final password = form.input(t('password_label'), secret: true);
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
    add(help, 'instructions', t('sign_in_by_device_help', {'app': appName, 'action': t('approve_device')}));
    form.button(t('back'), back);
    final stop = request.codes.listen((codes) {
      number.textContent = codes.firstOrNull ?? '…';
      picture.hidden = codes.isEmpty.toJS;
      if (codes.isEmpty) return;
      final address = DeviceRequest.of(server, codes: codes, device: t('device_on_tv')).getAddress();
      final code = QrCode(address.toString());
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

  void people(Action back) {
    final page = open('people', back);
    logo(page.root);
    add(page.root, 'heading', t('people_title'));
    final line = add(page.root, 'faces');
    final all = accounts.all.value;
    final faces = <web.HTMLElement>[];
    for (final person in all) {
      final face = add(line, 'face');
      faces.add(face);
      add(face, 'portrait', String.fromCharCodes(person.userName.runes.take(1)));
      add(face, 'name', person.userName);
      add(face, 'label', person.isSignedOut ? t('sign_in_again') : person.serverName);
    }
    final extra = add(line, 'face');
    faces.add(extra);
    add(extra, 'portrait', '+');
    add(extra, 'name', t('add_person'));
    final remote = Remote([
      faces.length,
    ], column: all.indexWhere((p) => p.id == accounts.last?.id).clamp(0, all.length));
    void select() {
      page.select(faces[remote.column]);
      final strip = Strip(count: faces.length, step: 310, extent: 1752, focus: remote.column);
      line.style.transform = 'translateX(-${strip.offset}px)';
    }

    select();
    page.press = (key) async {
      if (key == Key.back) return back();
      if (key == Key.up) return page.upToMusic();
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
