part of 'pages.dart';

/// It answers at another address by now, or somebody else's does at the old one: find_server.dart in the client. A page on
/// a TV cannot look around in the network, so it tries the addresses that are known.
extension FindServer on App {
  void findServer(Session session, Action back) {
    final account = session.account;
    final addresses = accounts.addressesOf(account.serverId)!;
    final names = {'server': account.serverName, 'address': '${addresses.address}'};
    Future<ServerInfo?> look() async {
      final address = await addresses.find() ?? addresses.address;
      try {
        return await platform.connector.connect('$address');
      } on ConnectException {
        return null;
      }
    }

    final page = open('loading', back);
    waiting(page.root);
    add(page.root, 'looking type-heading', t('server_looking', names));
    look().then((server) {
      if (!page.active) return;
      back();
      if (server == null) {
        return _ask(
          current!,
          t('server_silent', names),
          detail: t('server_silent_detail', {...names, 'device': t('device_on_tv')}),
          answers: [
            (t('try_again'), () => findServer(session, back)),
            (
              t('server_change_address'),
              () => _askWhere(session, back, onFound: (server) => unawaited(_moveTo(server, back))),
            ),
            (t('cancel'), () {}),
          ],
        );
      }
      if (server.id != account.serverId) {
        return _ask(
          current!,
          t('server_replaced'),
          detail: t('server_replaced_detail', {...names, 'other': server.name}),
          answers: [(t('server_replaced_use'), () => signIn(server, back)), (t('cancel'), () {})],
        );
      }
      if (addresses.all.value.contains(server.baseUrl)) return;
      _ask(
        current!,
        t('server_moved', names),
        detail: t('server_moved_detail', {'address': '${server.baseUrl}'}),
        answers: [(t('server_moved_use'), () => _moveTo(server, back)), (t('cancel'), () {})],
      );
    });
  }

  Future<void> _moveTo(ServerInfo server, Action back) async {
    final page = current;
    await accounts.moveServer(server);
    if (page == current) back();
  }

  /// Asks for an address of the server of this person until it answers there.
  void _askWhere(Session session, Action back, {String? initial, required void Function(ServerInfo server) onFound}) {
    final account = session.account;
    final form = menu('address', t('server_address'), back);
    final field = form.input(
      t('server_address'),
      value: initial ?? '${accounts.addressesOf(account.serverId)!.address}',
      hint: t('server_address_hint'),
    );
    form.button(t('connect'), () async {
      late final ServerInfo server;
      if (!await form.submit(() async => server = await platform.connector.connect(field.value))) return;
      if (!form.page.active) return;
      if (server.id == account.serverId) return onFound(server);
      form.message.textContent = t('server_not_this_one', {'server': account.serverName, 'other': server.name});
    });
  }
}
