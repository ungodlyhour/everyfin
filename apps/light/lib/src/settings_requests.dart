part of 'pages.dart';

/// The page of the settings about requests, where the server offers them: what this person can ask for, and a switch for
/// whoever does not want it.
class _RequestSettings {
  _RequestSettings(this._settings);

  final _Settings _settings;
  Session get _session => _settings.session;
  Outside get _outside => _session.outside;
  SeerrConnection get _seerr => _outside.seerr;

  /// What the page says of it, and for which state that is. The answer of the service comes later than the page.
  String? _text;
  SeerrState? _known;
  bool _hasFailed = false;

  bool get isThere => _outside.hasStarted && _seerr.isUpToServer.value;

  _Subject get subject => (
    name: t('requests'),
    icon: 'requests',
    groups: _groups,
    head: (parent) {
      add(parent, 'type-title', t('requests'));
      add(parent, 'setting-text type-body', _describe());
    },
    still: null,
  );

  String _describe() => switch (_seerr.state.value) {
    SeerrState.ageLimited => t('requests_age_limit_detail'),
    SeerrState.leftOut => t('requests_left_out_detail'),
    SeerrState.off => t('requests_by_server_off'),
    _ => _text ?? '${t('requests_by_server')}.',
  };

  Future<void> _ask(_PlayingOptions panel) async {
    _known = _seerr.state.value;
    final connected = '${t('requests_by_server')}.';
    try {
      await _seerr.refreshPerson();
      final rights = await describeRights(_seerr, _outside.requests);
      _text = [connected, t('requests_where'), ...rights].join('\n');
      _hasFailed = false;
    } on Exception catch (error) {
      _text = '$connected\n${problem(error)}.';
      _hasFailed = true;
    }
    if (!panel.open) panel.done();
  }

  List<_Group> _groups(_PlayingOptions panel) {
    final state = _seerr.state.value;
    if (const {SeerrState.ageLimited, SeerrState.leftOut}.contains(state)) return const [];
    final isOn = state != SeerrState.off;
    if (isOn && _known != state) unawaited(_ask(panel));
    return [
      _group([
        _option(
          t('discover_and_requests'),
          () => unawaited((isOn ? _seerr.disconnect() : _seerr.resume()).whenComplete(panel.done)),
          isOn: isOn,
        ),
        if (isOn && _hasFailed) _option(t('try_again'), () => unawaited(_ask(panel))),
        if (isOn && !_hasFailed) ...[
          _option(t('open_discover'), () => _settings.app.places?.go(Places.discover), leadsOn: true),
          _option(
            t('your_requests'),
            () => _settings.app.requestLists(_session, RequestFilter.own, _settings.show),
            leadsOn: true,
          ),
          panel.flag(t('arrival_messages'), _session.preferences.announcesArrivals),
        ],
      ]),
    ];
  }
}
