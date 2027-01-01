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

  void _changePassword() {
    final form = app.menu('credentials', t('password_change'), show);
    final current = form.input(t('password_current'), secret: true, hint: t('password_none'));
    final next = form.input(t('password_new'), secret: true);
    final repeated = form.input(t('password_repeat'), secret: true);
    form.page.onHide = show;
    form.button(t('password_change'), () {
      if (next.value.isEmpty) {
        // Enter alone would lead here, so nobody loses theirs this way.
        return _refuse(form, profile.isAdministrator ? t('password_needed') : t('password_empty'), 1);
      }
      if (next.value != repeated.value) return _refuse(form, t('password_different'), 2);
      _send(
        form,
        current,
        () => session.own.changePassword(current: current.value, next: next.value),
        done: () => app._tell(t('password_changed'), show, detail: t('password_changed_detail')),
      );
    });
  }

  void _signOutElsewhere() {
    final form = app.menu('credentials', t('sign_out_elsewhere'), show);
    final current = form.input(t('password_current'), secret: true, hint: t('password_none'));
    form.page.onHide = show;
    form.button(
      t('sign_out_elsewhere'),
      () => _send(
        form,
        current,
        () => session.own.signOutElsewhere(password: current.value),
        done: () => app._tell(t('signed_out_elsewhere'), show),
      ),
    );
  }

  static void _refuse(Menu form, String text, int field) {
    form.message.textContent = text;
    form.select(field);
  }

  Future<void> _send(
    Menu form,
    web.HTMLInputElement current,
    Future<PasswordAnswer> Function() ask, {
    required Action done,
  }) async {
    late final PasswordAnswer answer;
    if (!await form.submit(() async => answer = await ask()) || !form.page.active) return;
    if (answer == PasswordAnswer.accepted) return done();
    current.value = '';
    _refuse(form, t('password_wrong'), 0);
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
