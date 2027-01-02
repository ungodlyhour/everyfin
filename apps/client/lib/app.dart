import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import 'components/edges.dart';
import 'components/fold_page.dart';
import 'components/hdr_shade.dart';
import 'components/keyboard_room.dart';
import 'components/observe.dart';
import 'components/page_change.dart';
import 'components/parked_gate.dart';
import 'components/pull_back.dart';
import 'components/screensaver_host.dart';
import 'components/session_host.dart';
import 'components/title_strip.dart';
import 'components/toasts.dart';
import 'components/way_back.dart';
import 'components/zoom_host.dart';
import 'constants.dart';
import 'dev/timing.dart';
import 'i18n.dart';
import 'input/front_screen.dart';
import 'input/gamepad.dart';
import 'input/gamepad_input.dart';
import 'input/hands.dart';
import 'input/menus.dart';
import 'input/scrolling.dart';
import 'input/shortcuts.dart';
import 'platform/platform.dart';
import 'running.dart';
import 'scope.dart';
import 'screens/connect_screen.dart';
import 'screens/exit_dialog.dart';
import 'screens/home_shell.dart';
import 'screens/link_host.dart';
import 'screens/music/music_strip.dart';
import 'screens/people_screen.dart';
import 'screens/screen_corner.dart';
import 'screens/remote/remote_host.dart';
import 'screens/sign_in_screen.dart';
import 'theme.dart';

final rootBoundary = GlobalKey();

class ClientApp extends StatefulWidget {
  const ClientApp({super.key, required this.running});

  final Running running;

  @override
  State<ClientApp> createState() => _ClientAppState();
}

class _ClientAppState extends State<ClientApp> with WidgetsBindingObserver {
  late final Services _services = widget.running.services;
  late final List<void Function()> _stops;
  late LanguageTag _language;
  late Observable<int> _zoom;
  late Observable<Typeface> _typeface;
  late Session? _session;
  late GlobalKey<NavigatorState> _navigator;

  late final GamepadInput _pads;

  PadUse _padUse() {
    final session = _session;
    if (session == null || session.player.isIdle) {
      return PadUse.browsing;
    }
    if (session.watch.channel.value != null) {
      return PadUse.channel;
    }
    return session.player.hasVideo ? PadUse.video : PadUse.sound;
  }

  /// Whether something on the pages has a use for Back.
  bool _hasWayBack = false;

  @override
  void initState() {
    super.initState();
    _enter();
    _pads = GamepadInput(_services, _padUse);
    _stops = [
      widget.running.session.listen((_) => _change()),
      _services.accounts.question.listen((_) => _findSession() == _session ? null : _change()),
      reading.listen(_onReading),
      _services.idle.isIdle.listen((_) => _tellWayOut()),
    ];
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _pads.dispose();
    WidgetsBinding.instance.removeObserver(this);
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  /// Texts are part of the screens, so another language starts them over. What plays goes on.
  void _onReading(Reading now) {
    if (now.language != _language) {
      setState(() {
        _language = now.language;
        _navigator = GlobalKey();
      });
    }
  }

  /// Null while nobody may see anything of whoever is watching, or was a moment ago.
  Session? _findSession() {
    final session = widget.running.session.value;
    final isHidden = _services.accounts.question.value != null || (session?.isOver ?? false);
    return isHidden ? null : session;
  }

  void _change() {
    _services.toasts.startOver();
    if (_session != null) {
      _services.pages?.startOver();
    }
    setState(_enter);
  }

  /// Another person starts with a fresh stack of screens.
  void _enter() {
    final session = _session = _findSession();
    _navigator = GlobalKey();
    _language = reading.value.language;
    _zoom = _services.zoomOf(session);
    _typeface = session?.preferences.typeface ?? Observable(Typeface.ordinary);
  }

  /// What changes within a page.
  bool _onNavigation(NavigationNotification notification) {
    _setWayBack(notification.canHandlePop);
    return true;
  }

  /// Another person starts with pages of their own, which say this anew.
  void _setWayBack(bool hasWayBack) {
    _hasWayBack = hasWayBack;
    _tellWayOut();
  }

  /// The first press while the screensaver is there only ends that.
  void _tellWayOut() => _services.platform.wayOut?.value = !_hasWayBack && !_services.idle.isIdle.value;

  /// The Back key. Screens that want it for themselves use [PopScope].
  @override
  Future<bool> didPopRoute() async {
    if (_services.noticePress(_session)) {
      return true;
    }

    final navigator = _navigator.currentState!;
    if (!await navigator.maybePop() && navigator.mounted) {
      unawaited(leaveApp(navigator.context));
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return ServicesScope(
      services: _services,
      child: WidgetsApp(
        title: appTitle,
        color: Palette.background,
        textStyle: TextStyles.body,
        debugShowCheckedModeBanner: false,
        onNavigationNotification: _services.platform.wayOut == null ? null : _onNavigation,
        // Focus moves only where our own areas say.
        shortcuts: const {},
        builder: (context, _) => RepaintBoundary(
          key: rootBoundary,
          child: ScrollConfiguration(
            behavior: ListBehavior(hands: _services.platform.isNear ? _services.hands : null),
            child: Directionality(
              textDirection: _language.isRightToLeft ? TextDirection.rtl : TextDirection.ltr,
              child: HdrShade(
                session: session,
                child: Observe(
                  _typeface,
                  builder: (context, typeface) => TypefaceScope(
                    typeface: typeface,
                    child: ZoomHost(
                      level: _zoom,
                      child: _whenParked(
                        ToastHost(
                          toasts: _services.toasts,
                          child: ScreensaverHost(
                            session: session,
                            // Inside, because what ends the screensaver does nothing else.
                            child: HandsHost(
                              hands: _services.hands,
                              child: ShortcutHost(
                                services: _services,
                                session: session,
                                navigator: _navigator,
                                child: _inWindow(
                                  session == null
                                      ? _navigate(
                                          Observe(
                                            _services.accounts.all,
                                            builder: (context, people) {
                                              _services.showFirstPage(context);
                                              return people.isEmpty ? _connect() : const PeopleScreen();
                                            },
                                          ),
                                        )
                                      : SessionScope(
                                          session: session,
                                          child: SessionHost(
                                            key: ObjectKey(session),
                                            navigator: _navigator,
                                            child: RemoteHost(
                                              navigator: _navigator,
                                              child: _navigate(const HomeShell()),
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Nobody is asked for a server where there can only be one.
  Widget _connect() => switch (_services.platform.page?.server) {
    final ServerInfo server => SignInScreen(server: server),
    null => const ConnectScreen(),
  };

  Widget _whenParked(Widget child) => switch (_services.platform.car) {
    final Car car => ParkedGate(car: car.state, child: child),
    null => child,
  };

  /// What the window has around the page.
  Widget _inWindow(Widget page) {
    final child = switch (_services.platform) {
      final WithTitleBar platform => TitleStrip(onDoublePress: platform.pressTitleBar, child: page),
      _ => page,
    };
    return switch (_services.platform.menus) {
      final AppMenus menus => MenuHost(menus: menus, session: _session, navigator: _navigator, child: child),
      null => child,
    };
  }

  Widget _navigate(Widget first) => FrontScreen(
    navigator: _navigator,
    onPageChanged: _pads.pageChanged,
    child: LinkHost(
      navigator: _navigator,
      child: KeyboardRoom(
        child: PullBack(
          navigator: _navigator,
          child: Navigator(
            key: _navigator,
            observers: [
              if (devBridgeUrl.isNotEmpty) PageObserver(),
              if (_services.hands case final Hands hands) HandsOnPages(hands),
              _TopPage(_services, _services.platform.wayOut == null ? null : _setWayBack),
              ?_services.pages?.observe(),
            ],
            // What the first page has at its lower edge, it puts there itself.
            onGenerateRoute: (_) => screenRoute<void>(first, hasPerson: false, hasCast: true, hasStrip: false),
          ),
        ),
      ),
    ),
  );
}

/// Hears whether a page has a use for Back as soon as it is in front. [NavigationNotification] waits until it is drawn, and
/// someone may press Back before that. Nothing comes by itself any more over a page that somebody has opened.
class _TopPage extends NavigatorObserver {
  _TopPage(this._services, this._onChange);

  final Services _services;
  final ValueChanged<bool>? _onChange;

  @override
  void didChangeTop(Route<Object?> top, Route<Object?>? previous) {
    FrontScreen.pageChanged(navigator!.context);
    top.isFirst ? null : _services.findSession()?.comeback?.letGo();
    _onChange?.call(top.popDisposition != RoutePopDisposition.bubble);
  }
}

/// Every screen has a corner with who is watching, and the music that plays there or at its lower edge, except those that
/// fill the screen with something else. The person is left out where they are elsewhere on the screen, or where someone is
/// busy typing, and the strip with the music by a page that has its own. The way to other devices goes with the person,
/// unless a page says itself whether it [hasCast]: there is none where nothing can be played, see [settingsRoute].
///
/// Where it comes from is [way]. Without one, what fills the screen stays where it is. It has the way back at its corner,
/// unless it says itself when that [hasArrow]. All of it follows the language, unless it has a [direction] of its own.
///
/// A page about something on the server has its [itemId], which leads to it again. See [PageKeeper].
Route<T> screenRoute<T>(
  Widget screen, {
  bool hasCorner = true,
  bool hasPerson = true,
  bool? hasCast,
  bool hasStrip = true,
  bool hasArrow = true,
  FoldUse fold = FoldUse.one,
  PageWay? way,
  TextDirection? direction,
  String? itemId,
}) {
  final page = hasCorner ? ScreenCorner(hasPerson: hasPerson, hasCast: hasCast ?? hasPerson, child: screen) : screen;
  final withArrow = hasArrow ? WithWayBack(isPassing: !hasCorner, isDown: way == PageWay.below, child: page) : page;
  final whole = hasCorner
      ? WithinEdges.below(child: hasStrip ? WithMusicStrip(child: withArrow) : withArrow)
      : withArrow;
  return PageChange(
    settings: RouteSettings(name: itemId),
    way: way ?? (hasCorner ? PageWay.side : PageWay.none),
    page: FoldPage(
      use: fold,
      child: direction == null ? whole : Directionality(textDirection: direction, child: whole),
    ),
  );
}

/// The same for a page of the settings, or another one with nothing on it that could play.
Route<T> settingsRoute<T>(Widget screen, {bool hasPerson = true}) =>
    screenRoute(screen, hasPerson: hasPerson, hasCast: false);
