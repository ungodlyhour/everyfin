part of 'pages.dart';

extension Accounts on App {
  void _showDebugNotice() {
    final page = current;
    if (!_debugNotice || away || page == null || session?.hasVideo == true) return;
    if (page.root.classList.contains('watch') || page.root.classList.contains('loading')) return;
    _debugNotice = false;
    _notice(page, t('debug_sharing'));
  }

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
      next.followLibraries(() => places?.rearrange());
      next.updateReading();
      next.debugInformation.until.listen((end) {
        if (next != session) return;
        _debugNotice = end != null;
        _showDebugNotice();
      });
      next.debugInformation.start();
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
              if (account != null && form.page.active) signedIn();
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
      if (!paintCode(picture, address.toString())) {
        picture.hidden = true.toJS;
        instructions.textContent = t('sign_in_code_number');
        return;
      }
      instructions.textContent = t('sign_in_code_help', {'app': appName, 'action': t('sign_in_tv')});
    });
    form.page.leave = () {
      stop();
      login.cancel();
    };
    request.run().then(
      (account) {
        if (account != null && form.page.active) signedIn();
      },
      onError: (Object error) {
        if (form.page.active) form.message.textContent = problem(error);
      },
    );
  }
}

/// Returns whether that much fits into a code.
bool paintCode(web.HTMLCanvasElement picture, String text) {
  final QrCode code;
  try {
    code = QrCode(text);
  } on ArgumentError {
    return false;
  }
  final size = code.size + 2 * QrCode.margin;
  picture.width = picture.height = size;
  final context = picture.getContext('2d') as web.CanvasRenderingContext2D;
  for (var y = 0; y < code.size; y++) {
    for (var x = 0; x < code.size; x++) {
      if (code.isDark(x, y)) context.fillRect(x + QrCode.margin, y + QrCode.margin, 1, 1);
    }
  }
  return true;
}
