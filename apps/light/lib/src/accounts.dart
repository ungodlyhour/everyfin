part of 'pages.dart';

extension Accounts on App {
  void _showNews() {
    final page = current;
    if (_news.isEmpty || away || page == null || session?.hasVideo == true) return;
    if (page.root.classList.contains('watch') || page.root.classList.contains('loading')) return;
    _notice(page, _news.join(' · '));
    _news.clear();
  }

  Future<void> begin({bool signOut = false}) async {
    places = null;
    if (session case final old?) {
      final waiting = open('loading', () {});
      music?.dispose();
      music = null;
      _others = null;
      _stopArrivals();
      toasts.startOver();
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
      final next = session = Session(platform, account, () => unawaited(_onSignedOut(account)));
      next.followLibraries(() => places?.rearrange());
      next.followPerson();
      next.notices.all.listen((notice) {
        if (next == session) toasts.show(describeNotice(notice), icon: 'server', subject: 'server ${notice.name}');
      });
      next.updateReading();
      next.debugInformation.until.listen((end) {
        if (next != session) return;
        end == null ? _news.remove(t('debug_sharing')) : _news.add(t('debug_sharing'));
        _showNews();
      });
      next.debugInformation.start();
      next.names.start(isBusy: () => next.hidden || next.hasVideo || current?.settling?.isActive == true);
      follow(next);
      first(next);
    } else if (accounts.all.value.isNotEmpty) {
      people(askExit);
    } else {
      address(askExit);
    }
  }

  Future<void> _onSignedOut(Account account) async {
    await begin();
    toasts.show(t('signed_out_by_server', {'name': account.userName}), icon: 'signOut');
  }

  void address(Action back, [String initial = '']) {
    final form = menu('address', t('connect_title'), back);
    final field = form.input(t('server_address'), value: initial, hint: t('server_address_hint'));
    void again() => address(back, field.value);
    Future<void> connect([EntryPage? page]) async {
      late final ServerInfo server;
      final isThere = await form.submit(() async => server = await platform.connector.connect(field.value));
      if (isThere && form.page.active) signIn(server, again, page: page);
    }

    form.button(t('connect'), connect);
    _PhoneEntry(
      this,
      form,
      onAddress: (address, page) {
        field.value = address;
        return connect(page);
      },
      again: again,
    );
  }

  /// The [page] is where somebody has typed the address on a phone. It goes on to where the server lets this TV in.
  void signIn(ServerInfo server, Action back, {String name = '', bool byHand = false, EntryPage? page}) {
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
        if (enabled && page != null) return quick(server, () => signIn(server, back), page: page);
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
              _portrait(platform, face, client, user.id!, user.primaryImageTag!);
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
              if (account == null) return renewSession();
              if (form.page.active) signedIn();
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

  void quick(ServerInfo server, Action back, {EntryPage? page}) {
    final form = menu('quick', t('sign_in_code_title'), back);
    final login = platform.signIn(server);
    final request = login.quickConnect();
    final number = add(form.panel, 'number');
    waiting(number);
    final help = add(form.panel, 'help');
    final picture = add(help, 'qr', null, 'canvas') as web.HTMLCanvasElement;
    final instructions = add(help, 'instructions type-body');
    form.button(t('back'), back);
    var isLed = page == null;
    final stop = request.codes.listen((codes) {
      picture.hidden = codes.isEmpty.toJS;
      number.textContent = codes.firstOrNull ?? '';
      if (codes.isEmpty) {
        waiting(number);
        return;
      }

      final wish = DeviceRequest.of(server, codes: codes, device: t('device_on_tv'));
      if (!isLed) page?.leadOn(wish);
      isLed = true;
      if (!paintCode(picture, '${wish.getAddress()}')) {
        picture.hidden = true.toJS;
        instructions.textContent = t('sign_in_code_number');
        return;
      }
      instructions.textContent = t('sign_in_code_help', {'app': appName, 'action': t('sign_in_tv')});
    });
    final stopReading = saver.idle.leaveTime(readingLimit);
    form.page.leave = () {
      stopReading();
      stop();
      page?.stop();
      login.cancel();
    };
    request.run().then(
      (account) {
        if (account == null) return renewSession();
        if (form.page.active) signedIn();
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
  picture
    ..width = size
    ..height = size
    // A test has no camera.
    ..setAttribute('data-text', text);
  final context = picture.getContext('2d') as web.CanvasRenderingContext2D;
  for (var y = 0; y < code.size; y++) {
    for (var x = 0; x < code.size; x++) {
      if (code.isDark(x, y)) context.fillRect(x + QrCode.margin, y + QrCode.margin, 1, 1);
    }
  }
  return true;
}
