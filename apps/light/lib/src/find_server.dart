part of 'pages.dart';

/// What helps where no server answers.
enum _Silence { again, address }

/// It answers at another address by now, or somebody else's does at the old one: find_server.dart in the client. A page on
/// a TV cannot look around in the network, so it tries the addresses that are known.
extension FindServer on App {
  /// For whoever is watching and cannot reach it. Leads [back] once it is there.
  Future<void> findServer(Session session, Action back) async {
    final server = await _findServer(session.account);
    if (server == null) return;
    server.id == session.account.serverId ? back() : signIn(server, back);
  }

  /// Lets somebody sign in on the server of [account], wherever that is now. [person] comes first there.
  Future<void> _signInOnServerOf(Account account, Action back, {Account? person}) async {
    final server = await _findServer(account);
    if (server != null) return signIn(server, back, person: person);
    // Nobody has left for the people after all.
    if (_below.lastOrNull?.page == current) _below.removeLast();
  }

  /// Null when they give up. Everybody on it moves along, once somebody here agrees.
  Future<ServerInfo?> _findServer(Account account) async {
    final page = current!;
    final addresses = accounts.addressesOf(account.serverId)!;
    final names = {'server': account.serverName, 'address': '${addresses.address}'};
    Future<ServerInfo> look() async => platform.connector.connect('${await addresses.find() ?? addresses.address}');

    Future<ServerInfo> move(ServerInfo server) async {
      await accounts.moveServer(server);
      return server;
    }

    while (true) {
      final found = await _holdFor(page, look, text: t('server_looking', names));
      if (found == null) return null;
      if (found.value case final server?) {
        final isSame = server.id == account.serverId;
        if (isSame && addresses.all.value.contains(server.baseUrl)) return server;
        final isWanted = await _isSure(
          page,
          isSame ? t('server_moved', names) : t('server_replaced'),
          detail: isSame
              ? t('server_moved_detail', {'address': '${server.baseUrl}'})
              : t('server_replaced_detail', {...names, 'other': server.name}),
          yes: isSame ? t('server_moved_use') : t('server_replaced_use'),
        );
        if (!isWanted) return null;
        return isSame ? move(server) : server;
      }

      final next = await _answer(
        page,
        t('server_silent', names),
        detail: t('server_silent_detail', {...names, 'device': t('device_on_tv')}),
        answers: [
          (t('try_again'), _Silence.again),
          (t('server_change_address'), _Silence.address),
          (t('cancel'), null),
        ],
      );
      if (next == _Silence.again) continue;
      final server = next == null ? null : await _askWhere(page, account);
      return server == null ? null : move(server);
    }
  }

  /// Asks for an address of the server of [account] until it answers there. Null when somebody went back.
  Future<ServerInfo?> _askWhere(Page page, Account account, {String? initial}) async {
    var typed = initial ?? '${accounts.addressesOf(account.serverId)!.address}';
    var detail = '';
    while (true) {
      final address = await _enterAddress(page, initial: typed, detail: detail);
      if (address == null) return null;
      typed = address;
      final answer = await _holdFor(page, () => platform.connector.connect(address));
      if (answer == null) return null;
      final server = answer.value;
      if (server?.id == account.serverId) return server;
      detail = server == null
          ? problem(answer.error!)
          : t('server_not_this_one', {'server': account.serverName, 'other': server.name});
    }
  }
}

Future<String?> _enterAddress(Page page, {String initial = '', String detail = ''}) =>
    _enterText(page, t('server_address'), detail: detail, initial: initial, parts: addressParts);
