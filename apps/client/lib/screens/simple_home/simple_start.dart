import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/quiet_panel.dart';
import '../../components/setting_list.dart';
import '../../components/sight_listener.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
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
  icon: AppIcons.home,
  setting: session.plugin.offer(PluginFeature.simple),
  detail: () => SettingRow.describeFlag(isOn: session.usesSimpleHome, about: t('simple_about')),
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
  late final SightListener _app;
  late final List<void Function()> _stops;
  SimplePage? _shown;
  Object? _failure;
  Timer? _offer;
  Timer? _later;
  Timer? _minute;
  bool _front = false;
  bool _reading = false;
  bool _due = true;
  Timer? _confirmation;
  final _opening = <(int, int?)>{};

  @override
  void initState() {
    super.initState();
    _shown = _session.simplePage ?? _recall();
    _session.simplePage = _shown;
    _app = SightListener(_services.platform, onShow: _renew);
    var limit = _session.profile.policy?.limit;
    _stops = [
      _session.simpleRevision.listen((_) => _renew()),
      _session.library.revision.listen((_) => _renew()),
      _session.profile.user.listen((_) {
        final before = limit;
        limit = _session.profile.policy?.limit;
        if (mounted && limit != before) {
          setState(() => _session.simplePage = _shown = _recall());
          if (before != null) _renew();
        }
      }),
      _session.places.stream.listen(_goTo).cancel,
      ?_services.platform.titles?.isAskedFor.listen((_) => _here()),
      ?_services.downloads?.revision.listen((_) => _here()),
    ];
    _here();
    if (_services.platform case WithLaunchers(launchers: final Launchers launchers) when launchers.mayAsk) {
      _offer = waitForHome(context, launchers, () => _shown != null && !widget.isAway);
    }
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      _renew();
      if (_front && _app.isInSight && !widget.isAway && _session.time.isLimited) unawaited(_session.time.ask());
    });
  }

  SimplePage? _recall() {
    _confirmation?.cancel();
    late final SimplePage? bare;
    void show(SimplePage page) {
      if (!mounted || !identical(_session.simplePage, bare) || !_session.usesSimpleHome || widget.isAway) return;
      if (_session.isPressing) {
        _confirmation = Timer(reactionTime, () => show(page));
      } else {
        setState(() => _session.simplePage = _shown = page);
      }
    }

    bare = _session.simple.recall(confirmed: show);
    return bare;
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
      if (front) {
        _shown = _session.simplePage ?? _shown;
        _renew();
      }
    }
  }

  @override
  void didUpdateWidget(SimpleStart old) {
    super.didUpdateWidget(old);
    if (old.isAway && !widget.isAway) _renew();
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _app.dispose();
    _minute?.cancel();
    _later?.cancel();
    _offer?.cancel();
    _confirmation?.cancel();
    super.dispose();
  }

  void _renew() {
    _due = true;
    _tryRead();
  }

  void _tryRead() {
    if (!_due || !_front || !_app.isInSight || _reading || widget.isAway) return;
    if (!_session.usesSimpleHome || !_session.simple.available || _session.isOver) return;
    _later?.cancel();
    if (_shown != null && _session.isPressing) {
      _later = Timer(reactionTime, _tryRead);
      return;
    }
    _due = false;
    _reading = true;
    unawaited(_read());
  }

  Future<void> _read() async {
    try {
      if (_session.profile.policy == null) {
        await _session.profile.load();
        if (!mounted || !_session.simple.available || _session.isOver || !_session.usesSimpleHome || widget.isAway)
          return;
      }
      final limit = _session.profile.policy?.limit;
      final next = await _session.simple.read();
      if (_session.profile.policy?.limit != limit) return;
      if (!mounted || !_session.usesSimpleHome || !_session.simple.isCurrent(next)) return;
      if (!next.on) {
        await _session.plugin.ask();
        return;
      }
      if (widget.isAway || _shown != null && (!_front || _session.isPressing || !_app.isInSight)) {
        _due = true;
        return;
      }
      setState(() {
        _failure = null;
        _session.simplePage = _shown = next;
      });
      _services.showFirstPage(context);
    } on Exception catch (failure) {
      if (mounted) {
        setState(() => _failure = failure);
      }
    } finally {
      _reading = false;
      if (mounted) {
        // On the usual page this signal comes after its rows. Here there are no rows to wait for.
        _session.home.isUp.value = true;
        _tryRead();
      }
    }
  }

  void _open(int number) {
    final page = _shown!;
    if (page.action(number) == SimpleAction.everythingElse) return openEverything(context);
    final place = page.place(number);
    unawaited(
      attempt(context, () async {
        final started = await startPlace(context, place);
        if (!started || !mounted || !place.isNew || !_session.simple.available) return;
        final key = (number, place.stamp);
        if (!_opening.add(key)) return;
        try {
          final next = await _session.simple.opened(page, number);
          if (mounted &&
              _session.usesSimpleHome &&
              _session.simple.isCurrent(next) &&
              !next.conflict &&
              next.rev == page.rev &&
              identical(page, _shown)) {
            _session.simplePage = next;
          }
          if (mounted) _renew();
        } finally {
          _opening.remove(key);
        }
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
        isFree: _shown != null && !widget.isAway,
        child: CarAppNotes(
          isHome: true,
          child: WithMusicStrip(
            child: switch (_shown) {
              _ when widget.isAway => const LargeDownloads(atHome: true),
              _ when _failure != null && _shown?.isConfirmed != true => HomeShell.recovery(
                context,
                _failure!,
                _renew,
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
