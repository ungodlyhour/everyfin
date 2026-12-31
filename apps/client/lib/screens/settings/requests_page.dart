import 'dart:async';

import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:flutter/widgets.dart';

import '../../components/button_row.dart';
import '../../components/dialog.dart';
import '../../components/load_view.dart';
import '../../components/outside_gate.dart';
import '../../components/question.dart';
import '../../components/setting_list.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../attempt.dart';
import '../find_server.dart';
import '../requests/request_list_screen.dart';
import '../text_entry_screen.dart';
import 'settings_page.dart';

/// From anywhere that finds someone signed out.
void openRequestsPage(BuildContext context) => unawaited(openSubject(context, const RequestsPage()));

/// Stands where something from outside could not be loaded. Whoever was signed out has the way back beside it, and need
/// not be told of it.
Widget explainOutside(BuildContext context, Object error, VoidCallback retry, {FocusNode? focusNode}) => ErrorPanel.of(
  error,
  message: _isSignedOut(error) ? t('requests_signed_out') : null,
  focusNode: focusNode,
  onRetry: retry,
  otherActions: [
    if (_isSignedOut(error)) RowAction(label: t('sign_in_again'), onSelect: () => openRequestsPage(context)),
  ],
);

bool _isSignedOut(Object error) => error is SeerrRefused && error.reason == Refusal.signedOut;

/// What stands on the page. The first of the [rows] is what most would do now.
typedef _Content = ({String? detail, String text, List<SettingRow> rows});

enum _Leaver { nobody, oneself, everyone }

/// The service for requests: finding it, signing in there, and leaving it. Where our server asks it for everybody there is
/// nothing to connect, and this only has a switch for whoever does not want it.
class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key});

  /// How it stands with it, in a few words.
  static String describe(Session session) {
    final SeerrConnection(:state, :isUpToServer) = session.seerr;
    return switch (state.value) {
      SeerrState.off => isUpToServer.value ? t('off') : t('requests_detail'),
      SeerrState.ageLimited => t('requests_age_limit'),
      SeerrState.leftOut => t('requests_left_out'),
      SeerrState.signedOut => t('sign_in_again'),
      SeerrState.on || SeerrState.noAccount when isUpToServer.value => t('requests_by_server'),
      SeerrState.on ||
      SeerrState.noAccount => t('on_as', {'name': session.profile.user.value?.name ?? session.account.userName}),
    };
  }

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  late final Session _session = SessionScope.of(context);
  late final SeerrConnection _seerr = _session.seerr;
  late final List<void Function()> _stops;
  String? _typed;

  /// Goes up whenever the page has something else to say.
  int _turn = 0;

  /// Whether something about connecting is in front of the page.
  bool _isSettingUp = false;

  /// A page that a server hands out can ask nobody else.
  late final bool _hasOnlyServer = ServicesScope.of(context).platform.page?.server != null;

  @override
  void initState() {
    super.initState();
    _stops = [_seerr.state.listen((_) => _follow()), _seerr.isUpToServer.listen((_) => _follow())];
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  void _follow() {
    if (!mounted) {
      return;
    }

    if (_seerr.isUpToServer.value || _isNotForThem) {
      _endSetUp();
    } else if (_hasOnlyServer) {
      // Beside the list this page goes with its name there.
      return BesideSettings.isIn(context) ? null : closePage(context);
    }
    _renew();
  }

  Future<void> _setUp(Future<void> Function() steps) {
    _isSettingUp = true;
    return steps().whenComplete(() => _isSettingUp = false);
  }

  bool get _isNotForThem => const {SeerrState.ageLimited, SeerrState.leftOut}.contains(_seerr.state.value);

  /// What is asked there is of no use once our server does it, or somebody has decided that this person may not.
  void _endSetUp() {
    final own = ModalRoute.of(context);
    if (_isSettingUp && (own?.isActive ?? false)) {
      Navigator.of(context).popUntil((route) => route == own);
    }
  }

  void _renew() => mounted ? setState(() => _turn++) : null;

  String get _name => _session.profile.user.value?.name ?? _session.account.userName;

  /// What it is. Whoever runs the server hears that it can be there for everybody.
  String get _about => [
    t('requests_about'),
    if (_session.profile.isAdministrator && _session.plugin.answer.value?.isOn(PluginFeature.requests) == false)
      t('requests_for_everybody', {'app': appName}),
  ].join('\n');

  Future<_Content> _load() async => switch ((_seerr.state.value, _seerr.address)) {
    (SeerrState.ageLimited, _) => (
      detail: t('requests_age_limit'),
      text: t('requests_age_limit_detail'),
      rows: const <SettingRow>[],
    ),
    (SeerrState.leftOut, _) => (
      detail: t('requests_left_out'),
      text: t('requests_left_out_detail'),
      rows: const <SettingRow>[],
    ),
    (SeerrState.off, _) when _seerr.isUpToServer.value => (
      detail: null,
      text: t('requests_by_server_off'),
      rows: [_switchRow],
    ),
    _ when _seerr.isUpToServer.value => await _describeConnection('${t('requests_by_server')}.', before: [_switchRow]),
    (SeerrState.on, final url?) => await _describeConnection(
      t('requests_connected', {'name': _name, 'address': _describeAddress(url)}),
      whileAway: [_addressRow],
      after: [_leaveRow],
    ),
    (SeerrState.signedOut, final url?) => (
      detail: null,
      text: _about,
      rows: [
        _connectRow(url, label: t('sign_in_again')),
        _addressRow,
        _leaveRow,
      ],
    ),
    (_, final url?) => (
      detail: null,
      text: _about,
      rows: [
        _connectRow(url, label: t('connect_as', {'name': _name})),
        _addressRow,
      ],
    ),
    (_, null) => await _search(),
  };

  Future<_Content> _search() async {
    final found = await _seerr.find();
    return (
      detail: found == null ? t('requests_none_found') : null,
      text: _about,
      rows: [
        if (found != null) _connectRow(found.baseUrl, label: found.name),
        _addressRow,
      ],
    );
  }

  /// For someone who is [connected], in the words of that. The other rows are those of the way there.
  Future<_Content> _describeConnection(
    String connected, {
    List<SettingRow> before = const [],
    List<SettingRow> whileAway = const [],
    List<SettingRow> after = const [],
  }) async {
    // Whoever asked may have left by the time it does not answer.
    final logger = ServicesScope.of(context).logger;
    try {
      await _seerr.refreshPerson();
      return (
        detail: null,
        text: [connected, t('requests_where'), ...await _describeRights()].join('\n'),
        rows: [
          ...before,
          SettingRow(label: t('open_discover'), leadsOn: true, onSelect: (_) => _openDiscover()),
          SettingRow(
            label: t('your_requests'),
            leadsOn: true,
            onSelect: (_) => openRequests(context, filter: RequestFilter.own),
          ),
          SettingRow.flag(_session.preferences.announcesArrivals, label: t('arrival_messages')),
          ...after,
        ],
      );
    } on Exception catch (error) {
      logger.debug('Requests do not answer: $error');
      return (
        detail: null,
        text: '$connected\n${describeError(error)}.',
        rows: [
          ...before,
          SettingRow(label: t('try_again'), onSelect: (_) => _renew()),
          ...whileAway,
          ...after,
        ],
      );
    }
  }

  void _openDiscover() => _session.goTo(Place.discover, Navigator.of(context));

  Future<List<String>> _describeRights() async {
    final me = _seerr.person!;
    final kinds = [
      ...const [OutsideKind.film, OutsideKind.series].where(me.canAsk),
    ];
    final prepared = _seerr.prepare();
    final allowances = await Future.wait(kinds.map(_session.requests.getAllowance));
    await prepared;
    return [
      if (kinds.isEmpty) t('requests_look_only'),
      for (final (index, kind) in kinds.indexed)
        ?_describeLimit(allowances[index], isSeries: kind == OutsideKind.series),
      if (me.canDecide && _seerr.pictureWay == PictureWay.internet) t('requests_pictures_outside'),
    ];
  }

  /// Null for someone without a limit.
  static String? _describeLimit(Allowance allowance, {required bool isSeries}) =>
      switch ((describeAllowance(allowance, isSeries: isSeries), allowance.days)) {
        (final left?, final days?) => t('requests_counted', {'left': left, 'days': plural('days', days)}),
        (final left?, null) => '$left.',
        _ => null,
      };

  static String _describeAddress(Uri url) => '${url.authority}${url.path}';

  SettingRow _connectRow(Uri url, {required String label}) => SettingRow(
    label: label,
    detail: () => _describeAddress(url),
    leadsOn: true,
    onSelect: (_) => _setUp(() => _connect(url)),
  );

  /// First on the page, so that the highlight stays on it when it is pressed.
  SettingRow get _switchRow {
    bool isOn() => _seerr.state.value != SeerrState.off;
    return SettingRow(
      label: t('discover_and_requests'),
      isOn: isOn,
      setting: _seerr.state,
      onSelect: (_) => isOn() ? _seerr.disconnect() : _seerr.resume(),
    );
  }

  SettingRow get _addressRow => SettingRow(
    label: t('connect_enter_address'),
    detail: () => t('requests_address_detail'),
    leadsOn: true,
    onSelect: (_) => _setUp(_enterAddress),
  );

  SettingRow get _leaveRow => SettingRow(label: t('disconnect'), onSelect: (_) => _setUp(_leave));

  /// Asks for the address until the service is there, and connects.
  Future<void> _enterAddress() async {
    var detail = '';
    while (mounted && !_seerr.isUpToServer.value) {
      final entered = await enterAddress(
        context,
        title: t('requests_address'),
        initial: _typed ?? '${_seerr.address ?? ''}',
        detail: detail,
        port: seerrPort,
      );
      if (entered == null || !mounted) {
        return;
      }

      _typed = entered;
      try {
        final found = await holdWhile(context, _seerr.look(entered));
        return mounted ? await _connect(found.baseUrl) : null;
      } on SeerrRefused catch (error) {
        detail = describeRefusal(error.reason);
      }
    }
  }

  /// Without a [password] nobody sees a code. Where that is not possible, they enter their password once.
  Future<void> _connect(Uri url, {String? password}) async {
    final wasOn = _seerr.state.value == SeerrState.on;
    Refusal? withPassword;
    Future<void> connect() async {
      try {
        await _seerr.connect(url, password: password);
      } on SeerrRefused catch (error) {
        if (_seerr.isUpToServer.value) {
          return;
        }

        if (error.reason != Refusal.quickConnectOff && error.reason != Refusal.quickConnectUnknown) {
          rethrow;
        }

        withPassword = error.reason;
      }
      if (wasOn) {
        _renew();
      }
    }

    await holdWhile(context, attempt(context, connect), text: t('connecting'), onBack: () => false);
    if (withPassword == null || !mounted) {
      return;
    }

    final entered = await enterText(
      context,
      title: t('password', {'name': _name}),
      detail: '${describeRefusal(withPassword!)} ${t('password_none')}',
      isSecret: true,
    );
    if (entered != null && mounted) {
      await _connect(url, password: entered);
    }
  }

  /// With only one person here, the address goes too.
  Future<void> _leave() async {
    final accounts = ServicesScope.of(context).accounts;
    final people = [...accounts.all.value.where((other) => other.serverId == _session.account.serverId)];
    final answer = await askQuestion(
      context,
      title: t('requests_disconnect_question'),
      detail: t('requests_disconnect_detail'),
      answers: [
        (t('keep'), _Leaver.nobody),
        if (people.length > 1) ...[
          (t('only_for', {'name': _name}), _Leaver.oneself),
          (t('for_everyone_here'), _Leaver.everyone),
        ] else
          (t('disconnect'), _Leaver.everyone),
      ],
    );
    await switch (answer) {
      _Leaver.oneself => _seerr.disconnect(),
      _Leaver.everyone => _seerr.disconnectAll(people),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: LoadView(
      key: ValueKey(_turn),
      load: _load,
      builder: (context, content) =>
          SettingsPage(title: t('requests'), detail: content.detail, text: content.text, rows: content.rows),
    ),
  );
}
