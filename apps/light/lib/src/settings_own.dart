part of 'pages.dart';

/// Someone's own account: their password, their other devices, and leaving.
extension _OwnSettings on _Settings {
  /// As it is now. Name and face can have changed since this person came here.
  Account get _account => session.person;

  void _face(web.HTMLElement parent) {
    parent.classList.add('profile');
    avatar(parent, session, session.account);
    final words = add(parent, '');
    add(words, 'type-title', _account.userName);
    add(words, 'type-small', session.account.serverName);
  }

  List<_Group> _profile(_PlayingOptions panel) => [
    _group([
      if (profile.canChange) ...[
        _option(t('password_change'), _changePassword, leadsOn: true),
        // The server never lets an administrator go without one.
        if (!profile.isAdministrator) _option(t('password_remove'), _removePassword),
        if (_account.imageTag != null) _option(t('picture_remove'), _removePicture),
      ],
    ], title: t('profile_own')),
    _group([
      _option(t('manage_people'), () => app.people(show), detail: t('manage_people_about'), leadsOn: true),
      if (app.accounts.all.value.length > 1) panel.flag(t('ask_who'), device.isAskingWho),
    ], title: t('this_device')),
    _group([
      _option(
        t('approve_device'),
        () => app._approve(session, show),
        detail: t('approve_device_detail'),
        leadsOn: true,
      ),
      if (profile.canChange)
        _option(t('sign_out_elsewhere'), _signOutElsewhere, detail: t('sign_out_elsewhere_about'), leadsOn: true),
    ], title: t('profile_elsewhere')),
    _group([_option(t('sign_out'), _signOut)]),
  ];

  void _signOut() => _ask(
    app.current!,
    t('sign_out_question', {'name': _account.userName}),
    answers: [(t('sign_out'), () => app.begin(signOut: true)), (t('cancel'), () {})],
  );

  Future<void> _changePassword() async {
    final page = app.current!;
    final current = await _enterText(page, t('password_current'), detail: t('password_none'), isSecret: true);
    final next = current == null ? null : await _choosePassword(page);
    if (next == null) return;
    await _prove(
      page,
      current,
      (current) => session.own.changePassword(current: current, next: next),
      done: t('password_changed'),
      detail: t('password_changed_detail'),
    );
  }

  /// Asks until both are the same. Null when somebody went back.
  Future<String?> _choosePassword(Page page) async {
    var detail = '';
    while (true) {
      final next = await _enterText(page, t('password_new'), detail: detail, isSecret: true);
      if (next == null) return null;
      if (next.isEmpty) {
        // Nobody loses theirs by going on too soon.
        detail = profile.isAdministrator ? t('password_needed') : t('password_empty');
        continue;
      }

      final repeated = await _enterText(page, t('password_repeat'), isSecret: true);
      if (repeated == null || repeated == next) return repeated;
      detail = t('password_different');
    }
  }

  Future<void> _signOutElsewhere() async {
    final page = app.current!;
    final password = await _enterText(
      page,
      t('sign_out_elsewhere'),
      detail: t('sign_out_elsewhere_detail'),
      isSecret: true,
    );
    await _prove(
      page,
      password,
      (password) => session.own.signOutElsewhere(password: password),
      done: t('signed_out_elsewhere'),
    );
  }

  /// Asks for the [password] again until the server takes it for that.
  Future<void> _prove(
    Page page,
    String? password,
    Future<PasswordAnswer> Function(String password) act, {
    required String done,
    String? detail,
  }) async {
    while (password != null) {
      final typed = password;
      switch (await _hold(page, () => act(typed))) {
        case PasswordAnswer.accepted:
          return _inform(page, done, detail: detail);
        case PasswordAnswer.wrongPassword:
          password = await _enterText(page, t('password_current'), detail: t('password_wrong'), isSecret: true);
        case _:
          return;
      }
    }
  }

  void _removePassword() => _removeOwn(
    t('password_remove_question'),
    detail: t('password_remove_detail'),
    yes: t('password_remove'),
    act: session.own.removePassword,
    done: () => app._tell(t('password_removed'), show),
  );

  void _removePicture() => _removeOwn(
    t('picture_remove_question'),
    yes: t('picture_remove'),
    act: () async {
      await session.own.removePicture();
      await profile.reload();
    },
    done: show,
  );

  /// The remote starts on the answer that changes nothing.
  void _removeOwn(
    String question, {
    String? detail,
    required String yes,
    required Future<void> Function() act,
    required Action done,
  }) {
    final page = app.current!;
    Future<void> remove() async => await _attempt(page, act) ? done() : null;
    _ask(page, question, detail: detail, answers: [(t('cancel'), () {}), (yes, () => unawaited(remove()))]);
  }
}
