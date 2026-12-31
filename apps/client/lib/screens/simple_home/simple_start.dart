import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/quiet_panel.dart';
import '../../components/setting_list.dart';
import '../../components/sight_listener.dart';
import '../../i18n.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../attempt.dart';
import '../car_app_notes.dart';
import '../exit_dialog.dart';
import '../home_shell.dart';
import '../music/music_strip.dart';
import '../new_version/new_version_host.dart';
import '../settings/launcher_page.dart';
import 'everything.dart';
import 'large_buttons.dart';
import 'places.dart';
import 'title.dart';

SettingRow simpleSwitch(Session session) => SettingRow(
  label: t('simple_home'),
  setting: session.plugin.offer(PluginFeature.simple),
  detail: () => t('simple_about'),
  isOn: () => session.usesSimpleHome,
  onSelect: (context) => attempt(context, () async {
    final wanted = !session.usesSimpleHome;
    final page = await session.simple.read();
    if (page.on == wanted) {
      await session.plugin.ask();
      throw const ChangedMeanwhile();
    }
    if (!session.simple.available || session.isOver) return;
    final next = await session.simple.setOn(page, wanted);
    if (next.conflict) {
      await session.plugin.ask();
      throw const ChangedMeanwhile();
    }
    await session.plugin.ask();
  }),
);

/// Owns the six places for as long as this is the first page. The route and the highlight survive a new answer.
class SimpleStart extends StatefulWidget {
  const SimpleStart({super.key, required this.isAway});

  final bool isAway;

  @override
  State<SimpleStart> createState() => _SimpleStartState();
}

class _SimpleStartState extends State<SimpleStart> {
  late final Session _session = SessionScope.of(context);
  late final Services _services = ServicesScope.of(context);
  late final SimpleBoard _board = _session.board;
  late final SightListener _app;
  late final List<void Function()> _stops;
  Timer? _offer;
  Timer? _minute;
  bool _front = false;

  @override
  void initState() {
    super.initState();
    _app = SightListener(_services.platform, onShow: _board.renew);
    _board.open(isInFront: () => _front && _app.isInSight && !widget.isAway, onChange: _onChange);
    _stops = [
      _board.close,
      _session.library.revision.listen((_) => _board.renew()),
      _session.places.stream.listen(_goTo).cancel,
      ?_services.platform.titles?.isAskedFor.listen((_) => _here()),
      ?_services.downloads?.revision.listen((_) => _here()),
    ];
    _here();
    if (_services.platform case WithLaunchers(launchers: final Launchers launchers) when launchers.mayAsk) {
      _offer = waitForHome(context, launchers, () => _board.shown != null && !widget.isAway);
    }
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      _board.renew();
      if (_front && _app.isInSight && !widget.isAway && _session.time.isLimited) unawaited(_session.time.ask());
    });
  }

  void _onChange() {
    setState(() {});
    // On the usual page this signal comes after its rows. Here there are no rows to wait for.
    if (_board.isAnswered) _session.home.isUp.value = true;
    if (_board.isFresh) _services.showFirstPage(context);
  }

  void _here() {
    final asked = _services.platform.titles?.isAskedFor;
    if (asked?.value != true || (_services.downloads?.revision.value ?? 0) == 0) return;
    asked!.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(_session.here?.hasAny ?? false)) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      if (!widget.isAway) unawaited(Navigator.of(context).push(screenRoute<void>(const LargeDownloads())));
    });
  }

  void _goTo(Place place) {
    switch (place) {
      case Place.search:
        openSimpleSearch(context);
      case Place.settings:
        openSimpleSettings(context);
      case Place.discover:
        openEverything(context);
      case Place.home || Place.guide:
        break;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final front = ModalRoute.isCurrentOf(context) ?? true;
    if (front != _front) {
      _front = front;
      if (front) _board.comeBack();
    }
  }

  @override
  void didUpdateWidget(SimpleStart old) {
    super.didUpdateWidget(old);
    if (old.isAway && !widget.isAway) _board.renew();
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _app.dispose();
    _minute?.cancel();
    _offer?.cancel();
    super.dispose();
  }

  void _open(int number) {
    final page = _board.shown!;
    if (page.action(number) == SimpleAction.everythingElse) return openEverything(context);
    unawaited(
      attempt(context, () async {
        final started = await startPlace(context, page.place(number));
        if (started && mounted) await _board.noteOpened(page, number);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isAway) _services.showFirstPage(context);
    return PopScope(
      canPop: _services.platform.backAtStart == BackAtStart.hides,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : unawaited(leaveApp(context)),
      child: NewVersionHost(
        isFree: _board.shown != null && !widget.isAway,
        child: CarAppNotes(
          isHome: true,
          child: WithMusicStrip(
            child: switch (_board.shown) {
              _ when widget.isAway => const LargeDownloads(atHome: true),
              final page when _board.failure != null && page?.isConfirmed != true => HomeShell.recovery(
                context,
                _board.failure!,
                _board.renew,
                buttons: (actions) => LargeButtons(actions: actions),
              ),
              final SimplePage page => SixPlaces(page: page, onSelect: _open),
              _ => const LoadingPanel(),
            },
          ),
        ),
      ),
    );
  }
}
