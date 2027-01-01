part of 'pages.dart';

/// The server someone is signed in to, and the way there.
extension _ServerSettings on _Settings {
  /// Which version it has, and how it is reached.
  void _place(web.HTMLElement parent) {
    add(parent, 'type-title', session.account.serverName);
    final facts = add(parent, 'type-small', _server ?? '\u{A0}');
    if (_server == null) unawaited(_askServer(facts));
  }

  Future<void> _askServer(web.HTMLElement facts) async {
    try {
      final info = await session.client.system.getPublicSystemInfo();
      final isAtHome = await session.connection.isAtHome();
      _server = [
        t('server_version', {'version': info.version ?? ''}),
        isAtHome ? t('server_at_home') : t('server_away'),
      ].join(' · ');
      facts.textContent = _server;
    } on Exception catch (error) {
      facts.textContent = problem(error);
    }
  }

  List<_Group> _connection(_PlayingOptions panel) {
    final all = _addresses.all.value;
    return [
      _group([
        _option(t('speed'), () => unawaited(_measure(panel)), detail: t('speed_measure'), chosen: _speed),
        if (all.length == 1)
          _option(t('server_address'), () => _changeAddress(all.single), detail: '${all.single}', leadsOn: true)
        else
          for (final address in all)
            _option('$address', () => _removeAddress(address), detail: _describeUse(address), leadsOn: true),
        _option(t('address_add'), _addAddress, detail: t('address_add_detail'), leadsOn: true),
      ], title: t('server_connection')),
      _group(_pluginRows(), title: t('plugin_here', {'app': appName})),
    ];
  }

  Future<void> _measure(_PlayingOptions panel) async {
    final measured = await _hold(
      panel.page,
      () async => (speed: await session.connection.measureSpeed()),
      text: t('speed_measuring'),
    );
    if (measured == null) return;
    final speed = measured.speed;
    _speed = speed == null ? t('error_server_unreachable') : formatBitrate(speed);
    panel.done();
  }

  KnownAddresses get _addresses => app.accounts.addressesOf(session.account.serverId)!;

  String _describeUse(Uri address) => switch (address) {
    _ when address == _addresses.address => t('address_in_use'),
    _ when isHomeAddress(address) => t('address_at_home'),
    _ => t('address_away'),
  };

  /// The way there can be another one now.
  void _showPlace() {
    _server = null;
    show();
  }

  Future<void> _changeAddress(Uri address) async {
    final server = await app._askWhere(app.current!, _account);
    if (server == null) return;
    if (server.baseUrl != address) {
      _addresses
        ..add(server.baseUrl)
        ..remove(address);
    }
    _showPlace();
  }

  Future<void> _addAddress() async {
    final page = app.current!;
    final server = await app._askWhere(page, _account, initial: '');
    if (server == null) return;
    final replaced = _addresses.onHostOf(server.baseUrl);
    if (replaced != null && replaced != server.baseUrl) {
      final isSure = await _isSure(
        page,
        t('address_replace', {'address': '$replaced'}),
        detail: t('address_replace_detail'),
        yes: t('server_moved_use'),
      );
      if (!isSure) return;
    }
    _addresses.add(server.baseUrl);
    _showPlace();
  }

  void _removeAddress(Uri address) => _ask(
    app.current!,
    t('address_remove'),
    detail: '$address',
    answers: [
      (
        t('remove'),
        () {
          _addresses.remove(address);
          _showPlace();
        },
      ),
      (t('cancel'), () {}),
    ],
  );

  /// What our plugin does here, for whoever can change that. A TV has nothing to change it with, so each of them says where.
  List<_Option> _pluginRows() {
    final answer = session.plugin.answer.value;
    if (answer == null || !profile.isAdministrator) return const [];
    final where = t('plugin_change', {'app': appName});
    void tell() => _inform(app.current!, t('plugin_here', {'app': appName}), detail: where);
    return [
      for (final (:feature, :label, :about, :state) in describeFeatures(answer))
        _option(
          label,
          // Whoever is told how many children have a limit may set it from here.
          feature == PluginFeature.limits && answer.countOf(feature) != null
              ? () => _ChildrenPage(app.current!, session)
              : tell,
          detail: about,
          chosen: state,
          leadsOn: true,
        ),
      _option(t('plugin_settings'), tell, detail: where, chosen: answer.version, leadsOn: true),
    ];
  }
}
