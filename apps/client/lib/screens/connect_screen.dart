import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../components/button_row.dart';
import '../components/markable.dart';
import '../components/observe.dart';
import '../components/option_menu.dart';
import '../components/qr_view.dart';
import '../components/room.dart';
import '../components/sight_listener.dart';
import '../components/spinner.dart';
import '../components/stay_awake.dart';
import '../components/step_page.dart';
import '../components/toasts.dart';
import '../constants.dart';
import '../i18n.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../scope.dart';
import '../theme.dart';
import 'entry.dart';
import 'find_server.dart';
import 'form_screen.dart';
import 'sibling_sign_in.dart';

sealed class _Choice {
  const _Choice();
}

class _Known extends _Choice {
  const _Known(this.account);

  final Account account;
}

class _Found extends _Choice {
  const _Found(this.address);

  final String address;
}

class _Typed extends _Choice {
  const _Typed();
}

/// Letting the app look around at home, where the device does not.
class _Allowed extends _Choice {
  const _Allowed(this.refusal);

  final SearchRefused refusal;
}

/// Offers servers in use, servers found nearby, and typing an address.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  static const _codeSize = 230.0;

  /// Between the code and the words about it.
  static const _codeSpace = 28.0;

  /// By their ID.
  final _servers = <String, DiscoveredServer>{};
  late final Services _services = ServicesScope.of(context);
  final _list = GlobalKey();
  late final SightListener _sight;
  late StreamSubscription<DiscoveredServer> _search;
  Timer? _again;

  /// Null in a browser.
  late final EntryWait? _phone = switch (_services.letterBoxes) {
    final LetterBoxes boxes => EntryWait(
      deviceId: _services.identity.deviceId,
      device: _services.platform.deviceName,
      // A computer asks its owner before it lets anything in from outside.
      boxes: _services.platform.isNear ? null : boxes,
      meeting: _services.socketConnector,
      logger: _services.logger,
      now: _services.clock.steadyNow,
      onAnswer: (word, key) => unawaited(_enter(word, key)),
      onOutdated: () =>
          _services.toasts.show(Toast(t('entry_outdated_phone', {'app': appName}), subject: 'outdated phone')),
    ),
    _ => null,
  };
  late final List<void Function()> _stops;

  /// Whether there is room for a code, which only goes once it is clear that there is none.
  late bool _hasCode = _phone != null;

  /// Whether this page is in front and has a place for a code.
  bool _isShown = false;
  bool _isEntering = false;
  bool _isWaiting = false;
  bool _isSearching = true;
  SearchRefused? _refusal;
  bool _isConnecting = false;
  String? _message;
  String _lastTyped = '';

  /// Where somebody has typed an address on a phone without the app, and the key that this device shares with it.
  EntryPage? _page;
  LetterKey? _friend;

  /// Whether no server was there, and the page is to hear so with the next code.
  bool _isPageWrong = false;

  /// Whose row was pressed and is waited for, by the ID of the server.
  String? _awaited;

  @override
  void initState() {
    super.initState();
    _sight = SightListener(_services.platform, onHide: _rest, onShow: _look);
    _stops = [
      if (_phone case final EntryWait phone) ...[
        phone.code.listen(_onCode),
        phone.visitor.listen(_onVisitor),
        phone.hasWay.listen((hasWay) => setState(() => _hasCode = hasWay)),
      ],
    ];
    _askAround();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isShown = !StepPage.suits(context) && (ModalRoute.isCurrentOf(context) ?? true);
    _waitForPhone();
  }

  @override
  void dispose() {
    _sight.dispose();
    for (final stop in _stops) {
      stop();
    }
    _phone?.stop();
    _page?.stop();
    _restSearch();
    super.dispose();
  }

  /// Goes on until there is a server. A Mac lets no question out before its owner has allowed that, which can take a
  /// while, and a server or the network may still be on its way.
  void _look() {
    _waitForPhone();
    _askAround();
  }

  /// Only while somebody can read the code.
  void _waitForPhone() {
    final isWanted = _isShown && _sight.isInSight && !_isEntering;
    if (isWanted != _isWaiting) {
      _isWaiting = isWanted;
      isWanted ? unawaited(_phone?.start(friend: _isPageWrong ? _friend : null)) : _phone?.stop();
    }
  }

  void _onCode(EntryCode? code) {
    if (code != null && _isPageWrong) {
      _isPageWrong = false;
      _page?.askAgain(code.key);
    }
  }

  /// Somebody stands before this with a phone, and has to read the number.
  void _onVisitor(EntryVisitor? visitor) {
    if (visitor != null) {
      _services.idle.touch();
    }
  }

  void _askAround() {
    SearchRefused? refusal;
    _search = _services.platform.discovery.search().listen(
      (server) => setState(() => _servers[server.id] = server),
      onError: (Object error, StackTrace stack) =>
          error is SearchRefused ? refusal = error : _services.logger.error('Could not look for servers', error, stack),
      onDone: () {
        if (_isSearching || (refusal == null) != (_refusal == null)) {
          setState(() {
            _isSearching = false;
            _refusal = refusal;
          });
        }
        if (_servers.isEmpty) {
          _again = Timer(searchAgainDelay, _askAround);
        }
      },
    );
  }

  void _rest() {
    _waitForPhone();
    _restSearch();
  }

  void _restSearch() {
    _again?.cancel();
    unawaited(_search.cancel());
  }

  Future<void> _choose(_Choice choice) async {
    switch (choice) {
      case _Known(:final account):
        await signInOnServerOf(context, account, onOtherServer: _comeBack);
      case _Found(:final address):
        await _connect(address);
      case _Typed():
        final typed = await enterAddress(context, initial: _lastTyped);
        if (typed != null && typed.isNotEmpty) {
          _lastTyped = typed;
          await _connect(typed);
        }
      case _Allowed(:final refusal):
        await refusal.openSettings();
    }
  }

  /// The code was good for that one answer, so there is another one for whoever comes back to this page.
  Future<void> _enter(EntryWord word, LetterKey key) async {
    _isEntering = true;
    _waitForPhone();
    _comeBack();
    _page?.stop();
    _friend = key;
    _page = word is EntryAddress ? EntryPage(key, boxes: _services.letterBoxes!) : null;
    await switch (word) {
      EntryAddress(:final address) => _connect(_lastTyped = address, page: _page),
      final EntryAnswer answer => enterWithAnswer(context, answer),
      _ => Future<void>.value(),
    };
    if (!_isPageWrong) {
      _page?.stop();
    }
    _isEntering = false;
    if (mounted) {
      _waitForPhone();
    }
  }

  /// Whoever wants another server later on comes back to this page.
  void _comeBack() => Navigator.of(context).popUntil((route) => route == ModalRoute.of(context));

  Future<void> _connect(String address, {EntryPage? page}) async {
    if (_isConnecting) {
      return;
    }

    setState(() {
      _isConnecting = true;
      _message = null;
    });
    try {
      final server = await _services.connector.connect(address);
      if (!mounted) {
        return;
      }

      setState(() => _isConnecting = false);
      // Someone may be typing an address by now.
      if (ModalRoute.isCurrentOf(context) ?? false) {
        await openSignIn(context, server, onOtherServer: _comeBack, page: page);
      }
    } on ConnectException catch (error) {
      _services.logger.debug('$error');
      if (mounted) {
        setState(() {
          _isConnecting = false;
          _message = describeConnectFailure(error.failure);
          _isPageWrong = page != null;
        });
      }
    }
  }

  /// The page for that stays until a server answers.
  Future<void> _enterByHand() => enterServer(
    context,
    onFound: (server) async {
      await openSignIn(context, server, onOtherServer: _comeBack);
      return FormProblem.none;
    },
  );

  Future<void> _chooseByHand(DiscoveredServer server) async {
    setState(() => _awaited = server.id);
    await _connect(server.address);
    if (mounted) {
      setState(() => _awaited = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = _services.accounts.all.value;
    final known = {for (final account in accounts) account.serverId: account};
    final others = _servers.values.where((server) => !known.containsKey(server.id));
    return StepPage.suits(context) ? _buildByHand(known.values, others) : _buildFromAfar(known.values, others);
  }

  Widget _buildByHand(Iterable<Account> known, Iterable<DiscoveredServer> others) =>
      SiblingFinder(isMain: true, builder: (context, sibling) => _buildSteps(known, others, sibling));

  Widget _buildSteps(Iterable<Account> known, Iterable<DiscoveredServer> others, RowAction? sibling) => StepPage(
    title: t('connect_title'),
    belowTitle: isCarApp && _services.platform.isInCar
        ? Text(t('connect_in_car', {'app': appTitle}), style: TextStyles.body)
        : _status(whenFound: t('connect_found')),
    child: ButtonRow(
      kind: RowKind.steps,
      isAutofocused: true,
      actions: [
        ?sibling,
        for (final account in known)
          RowAction(
            id: account.serverId,
            label: account.serverName,
            detail: '${addressesOf(context, account).address}',
            icon: AppIcons.server,
            onSelect: () => unawaited(_choose(_Known(account))),
          ),
        for (final server in others)
          RowAction(
            id: server.id,
            label: server.name,
            detail: server.address,
            icon: AppIcons.server,
            picture: server.id == _awaited ? const Spinner(size: 20) : null,
            onSelect: () => unawaited(_chooseByHand(server)),
          ),
        if (_refusal case final SearchRefused refusal)
          RowAction(
            label: t('open_settings'),
            detail: t('open_settings_detail', {'app': appName}),
            icon: AppIcons.settings,
            onSelect: () => unawaited(_choose(_Allowed(refusal))),
          ),
        RowAction(
          label: t('connect_enter_address'),
          icon: AppIcons.edit,
          // Nobody can choose anything else then.
          isMain: !_isSearching && known.isEmpty && others.isEmpty && sibling == null,
          onSelect: () => unawaited(_enterByHand()),
        ),
      ],
    ),
  );

  Widget _buildFromAfar(Iterable<Account> known, Iterable<DiscoveredServer> others) => ColoredBox(
    color: Palette.background,
    child: _hasCode
        ? Padding(
            padding: Room.of(context).isWide
                ? const EdgeInsets.fromLTRB(110, 90, 110, 40)
                : Room.marginsOf(context, top: 90, bottom: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('connect_title'), style: TextStyles.display),
                const SizedBox(height: 44),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: StayAwake(limit: readingLimit, child: _buildCode()),
                      ),
                      const SizedBox(width: 70),
                      Expanded(flex: 5, child: _buildList(known, others)),
                    ],
                  ),
                ),
              ],
            ),
          )
        : PageColumn(
            width: 620,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 90),
                Text(t('connect_title'), style: TextStyles.display),
                const SizedBox(height: 10),
                Expanded(child: _buildList(known, others)),
              ],
            ),
          ),
  );

  /// The code gives way where there is little room, so that the words beside it always have as much.
  Widget _buildCode() => LayoutBuilder(
    builder: (context, room) {
      final size = min(_codeSize, (room.maxWidth - _codeSpace) / 2);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 26,
        children: [
          Text(t('entry_title'), style: TextStyles.heading),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _codeSpace,
            children: [
              SizedBox.square(
                dimension: size,
                child: Observe(
                  _phone!.code,
                  builder: (context, code) =>
                      code == null ? const SizedBox.shrink() : QrView('${code.getAddress()}', size: size),
                ),
              ),
              Expanded(
                child: Observe(
                  _phone.visitor,
                  builder: (context, visitor) => switch (visitor) {
                    null => Text(
                      t('entry_help', {'app': appName}),
                      style: TextStyles.body.copyWith(color: Palette.textMuted),
                    ),
                    (:final number, :final isSure) => Semantics(
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 14,
                        children: [
                          PairNumber(number),
                          Text(t(isSure ? 'entry_go_on' : 'entry_compare'), style: TextStyles.body),
                        ],
                      ),
                    ),
                  },
                ),
              ),
            ],
          ),
        ],
      );
    },
  );

  /// Keeps its focus when the code beside it comes or goes.
  Widget _buildList(Iterable<Account> known, Iterable<DiscoveredServer> others) => Column(
    key: _list,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(height: 34, child: _status()),
      const SizedBox(height: 18),
      Expanded(
        child: OptionList<_Choice>(
          isAutofocused: true,
          onSelect: (option) => unawaited(_choose(option.value)),
          options: [
            for (final account in known)
              Option(
                value: _Known(account),
                label: account.serverName,
                detail: '${addressesOf(context, account).address}',
                icon: AppIcons.server,
              ),
            for (final server in others)
              Option(value: _Found(server.address), label: server.name, detail: server.address, icon: AppIcons.server),
            if (_refusal case final SearchRefused refusal)
              Option(
                value: _Allowed(refusal),
                label: t('open_settings'),
                detail: t('open_settings_detail', {'app': appName}),
                icon: AppIcons.settings,
              ),
            Option(
              value: const _Typed(),
              label: t('connect_enter_address'),
              detail: t('connect_enter_address_detail'),
              icon: AppIcons.add,
            ),
          ],
        ),
      ),
    ],
  );

  String _describeProgress({required String whenFound}) {
    if (_isConnecting) {
      return t('connecting');
    }

    if (_isSearching) {
      return t('connect_searching');
    }

    if (_refusal != null) {
      return t('connect_refused', {'app': appName});
    }

    return _servers.isEmpty ? t('connect_none_found') : whenFound;
  }

  Widget _status({String whenFound = ''}) {
    if (_message case final String message) {
      return Markable(
        child: Text(message, style: TextStyles.body.copyWith(color: Palette.accent)),
      );
    }

    return Row(
      spacing: 14,
      children: [
        Flexible(
          child: Text(
            _describeProgress(whenFound: whenFound),
            style: TextStyles.body.copyWith(color: Palette.textMuted),
          ),
        ),
        if (_isConnecting || _isSearching) const Spinner(size: 22),
      ],
    );
  }
}
