import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/button_row.dart';
import '../../components/observe.dart';
import '../../components/outside_gate.dart';
import '../../components/question.dart';
import '../../components/spinner.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../open_page.dart';

/// Offers the version that is newer than this one, and stays until it is there, or until someone has had enough of it. On the
/// screen of a car it goes away, and waits until the app is on the phone again.
Future<void> showNewVersion(BuildContext context) async {
  final Services(:versions, :platform) = ServicesScope.of(context);
  await showOver<void>(context, (_) => const _NewVersionPanel());
  platform.isInCar ? versions!.postpone() : await versions!.dismiss();
}

class _NewVersionPanel extends StatefulWidget {
  const _NewVersionPanel();

  @override
  State<_NewVersionPanel> createState() => _NewVersionPanelState();
}

class _NewVersionPanelState extends State<_NewVersionPanel> {
  late final Services _services = ServicesScope.of(context);
  late final NewVersions _versions = _services.versions!;
  late final Session _session = SessionScope.of(context);
  late final bool _wasInterrupted;
  late final AppLifecycleListener _lifecycle;
  late final List<void Function()> _stops;

  @override
  void initState() {
    super.initState();
    _wasInterrupted = _versions.wasInterrupted;
    // The settings of a TV lie beside the app, which never goes out of sight then.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_versions.comeBack()));
    _stops = [
      // Whoever said that they want it need not say so again, as long as they are still here.
      _versions.step.listen((step) => step is VersionReady && _isWaitedFor ? unawaited(_finish()) : null),
      ?_services.platform.car?.state.listen((state) => state.isInCar ? closePage(context) : null),
    ];
    if (_versions.step.value == null) {
      _versions.noteSaid();
    }
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _lifecycle.dispose();
    super.dispose();
  }

  bool get _restarts => _versions.state.value.way is VersionRestart;

  bool get _isFree =>
      _session.player.isIdle &&
      (!_restarts || !_session.devices.needsThisApp && _services.downloads?.isFetching != true);

  // A phone can already have asked for a film while the player still waits for its titles.
  int? _requestsAtPress;

  /// A film that was sent here meanwhile covers the offer. Music goes on beneath it.
  bool get _isWaitedFor =>
      mounted &&
      _isAppInFront &&
      ModalRoute.isCurrentOf(context)! &&
      _isFree &&
      (!_restarts || _requestsAtPress == _session.player.requests);

  bool get _isAppInFront =>
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;

  void _install() {
    if (_restarts) _requestsAtPress = _session.player.requests;
    unawaited(_versions.install());
  }

  void _restart() {
    _requestsAtPress = _session.player.requests;
    unawaited(_finish());
  }

  /// The system may ask about it in front of this app, or say no without a question.
  Future<void> _finish() async {
    if (_restarts) {
      if (_isWaitedFor) await _versions.finish(canRestart: () => _isWaitedFor);
      return;
    }
    _services.accounts.sendAway();
    await _versions.finish();
    if (_isAppInFront) {
      _services.accounts.keepHere();
    }
  }

  Future<void> _openPermitPage() async {
    _services.accounts.sendAway();
    if (!await _versions.openPermitPage()) {
      _services.accounts.keepHere();
    }
  }

  Future<void> _openDownloadPage() async {
    final navigator = Navigator.of(context);
    final page = Uri.parse('$releasesPage/latest');
    await openPage(context, page);
    navigator.pop();
  }

  void _leave() => Navigator.of(context).pop();

  /// Also what Back does.
  late final _later = RowAction(label: t('later'), onSelect: _leave);

  @override
  Widget build(BuildContext context) =>
      Observe(_versions.step, builder: (context, step) => step == null ? _buildOffer() : _buildStep(step));

  Widget _buildOffer() {
    final VersionState(:way, :newer) = _versions.state.value;
    // Someone may have looked again meanwhile, and there is none any longer.
    if (newer == null) {
      return const SizedBox.shrink();
    }

    final isInstalled = way is VersionInstalled;
    return _ask(
      t('new_version_offer', _names(newer)),
      detail: [
        if (_wasInterrupted) t('new_version_interrupted'),
        if (newer.news.isNotEmpty) newer.news,
        if (_restarts) t('new_version_restarts', {'app': appTitle}),
        isInstalled
            ? t('new_version_keeps', {'size': formatSize(newer.files[newer.nameOf(way.installer.ending)]!.size)})
            : t('new_version_by_hand', {'running': appVersion}),
      ].join('\n\n'),
      actions: [
        isInstalled
            ? RowAction(label: t('install'), onSelect: _install)
            : RowAction(label: t('new_version_page'), onSelect: () => unawaited(_openDownloadPage())),
        _later,
      ],
    );
  }

  Widget _buildStep(VersionStep step) => switch (step) {
    VersionWaiting(:final place) => _ask(
      t('new_version_permit', {'app': appTitle}),
      detail: t('new_version_permit_${keyOf(place)}', {'app': appTitle}),
      actions: [
        RowAction(label: t('open_settings'), onSelect: () => unawaited(_openPermitPage())),
        _later,
      ],
    ),
    VersionLoading(:final release, :final percent) => _ask(
      t('new_version_loading', _names(release)),
      detail: '$percent%',
      actions: [RowAction(label: t('new_version_meanwhile'), onSelect: _leave)],
    ),
    VersionReady(:final release) when _restarts => ObserveAll(
      [_session.player.state, _session.devices.current, _session.devices.coming, ?_services.downloads?.progress],
      builder: (_) => _ask(
        t('new_version_ready', _names(release)),
        detail: _isFree
            ? t('new_version_restarts', {'app': appTitle})
            : t(_session.devices.needsThisApp ? 'new_version_casting' : 'new_version_busy'),
        actions: [
          if (_isFree) RowAction(label: t('install'), onSelect: _restart),
          _later,
        ],
      ),
    ),
    VersionReady(:final release) => _ask(
      t('new_version_ready', _names(release)),
      detail: t('new_version_closes', {'app': appTitle}),
      actions: [
        RowAction(label: t('install'), onSelect: () => unawaited(_finish())),
        _later,
      ],
    ),
    VersionInstalling(:final release) => QuestionPanel(
      title: t('new_version_installing', _names(release)),
      detail: t(_restarts ? 'new_version_restarts' : 'new_version_closes', {'app': appTitle}),
      below: const Center(heightFactor: 1, child: Spinner()),
    ),
    VersionFailed(:final release, :final problem) => _ask(
      t('new_version_missing', _names(release)),
      detail: _restarts && problem == InstallProblem.otherKey
          ? t('new_version_other_signer')
          : t('new_version_${keyOf(problem)}', {'app': appTitle, 'address': sourceAddress}),
      actions: problem.isFinal || problem == InstallProblem.changed || !_versions.canHave
          ? [RowAction(label: t('ok'), onSelect: _leave)]
          : [RowAction(label: t('try_again'), onSelect: _install), _later],
    ),
  };

  static Map<String, String> _names(Release release) => {'app': appTitle, 'version': '${release.version}'};

  Widget _ask(String title, {required String detail, required List<RowAction> actions}) => QuestionPanel(
    title: title,
    detail: detail,
    below: ButtonRow(kind: RowKind.choices, isAutofocused: true, actions: actions),
  );
}
