part of 'pages.dart';

/// The others who can take over here: choosePerson in the client.
class _WhoElse extends _Drawer {
  _WhoElse(this.app, this.session, Page source) : super(source, 'library-options who') {
    // Somebody can get here from the bar before the page below it has anything to show.
    if (source.bar != null) page.behind = source;
  }

  final App app;
  final Session session;
  late final _others = [
    for (final account in app.accounts.all.value)
      if (account.id != session.account.id) account,
  ];

  /// What comes next leads [back] from there. The others come before [more], because that is what this is for.
  void offer(Action back, {List<_Option> more = const []}) => ask(session.person.userName, [
    for (final account in _others)
      _option(
        account.userName,
        () => app._switchTo(account, back),
        detail: account.isSignedOut ? t('signed_out') : account.serverName,
      ),
    ...more,
    _option(
      t('add_person'),
      () => app.address(back, '${app.accounts.addressesOf(session.account.serverId)!.address}'),
      icon: 'add',
    ),
    _option(t('manage_people'), () => app.people(back), icon: 'person'),
  ]);

  @override
  void select(int index) {
    super.select(index);
    for (final (index, account) in _others.indexed) {
      if (!lines.has(index) || lines[index].querySelector('.avatar') != null) continue;
      final face = add(lines[index], 'avatar')
        ..setAttribute('data-initial', String.fromCharCodes(account.userName.runes.take(1)));
      face.style.background =
          'var(--people-${account.id.codeUnits.fold(0, (sum, unit) => sum + unit) % size('tones')})';
      final route = app.accounts.addressesOf(account.serverId);
      if (route != null && account.imageTag != null) {
        _portrait(app.platform, face, app.platform.client(route), account.userId, account.imageTag!);
      }
      lines[index].insertBefore(face, lines[index].firstChild);
    }
  }
}
