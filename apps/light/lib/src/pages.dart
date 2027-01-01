import 'dart:async';
import 'dart:js_interop';
import 'dart:math' show max, min;

import 'package:core/about_words.dart';
import 'package:core/arrival_words.dart';
import 'package:core/captions.dart';
import 'package:core/core.dart';
import 'package:core/core.dart' as core show Place;
import 'package:core/device_words.dart';
import 'package:core/file_words.dart';
import 'package:core/group_words.dart';
import 'package:core/item_words.dart';
import 'package:core/library_words.dart';
import 'package:core/live_words.dart';
import 'package:core/photo_words.dart';
import 'package:core/playing_words.dart';
import 'package:core/quality_words.dart' show describeQuality;
import 'package:core/request_offers.dart';
import 'package:core/request_words.dart';
import 'package:core/season_ticks.dart';
import 'package:core/server_words.dart';
import 'package:core/simple_words.dart';
import 'package:core/title_words.dart';
import 'package:core/track_words.dart';
import 'package:core/web.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart' show PageEnd, WebSocketConnector;
import 'package:web/web.dart' as web;

import 'every_minute.dart';
import 'library_grid.dart';
import 'live_rules.dart';
import 'look.dart';
import 'missed_pictures.dart';
import 'music_rest.dart';
import 'network.dart' show WebLetterBoxes;
import 'outside.dart';
import 'platform.dart';
import 'player/av_player.dart';
import 'remote.dart';
import 'session.dart';
import 'stops.dart';
import 'words.dart';

part 'accounts.dart';
part 'album_page.dart';
part 'answers.dart';
part 'arrivals.dart';
part 'artist.dart';
part 'asking.dart';
part 'below_grid.dart';
part 'care.dart';
part 'care_page.dart';
part 'care_pick.dart';
part 'carried.dart';
part 'catalogue.dart';
part 'collection.dart';
part 'corner.dart';
part 'details.dart';
part 'details_outside.dart';
part 'digits.dart';
part 'discover.dart';
part 'entry.dart';
part 'failure.dart';
part 'favorites.dart';
part 'find_server.dart';
part 'home.dart';
part 'instead.dart';
part 'channel_page.dart';
part 'item_files.dart';
part 'item_lists.dart';
part 'latest.dart';
part 'item_menu.dart';
part 'library_page.dart';
part 'library_sections.dart';
part 'library_tools.dart';
part 'options.dart';
part 'live_actions.dart';
part 'live_dial.dart';
part 'live_guide.dart';
part 'live_menus.dart';
part 'live_places.dart';
part 'live_schedule.dart';
part 'live_strip.dart';
part 'live_tv.dart';
part 'moving_line.dart';
part 'music_library.dart';
part 'music_page.dart';
part 'music_strip.dart';
part 'narrowing.dart';
part 'now_playing.dart';
part 'offers.dart';
part 'other_devices.dart';
part 'outside_list.dart';
part 'outside_load.dart';
part 'outside_menu.dart';
part 'outside_rows.dart';
part 'outside_title.dart';
part 'people.dart';
part 'person_page.dart';
part 'place_library.dart';
part 'photo_list.dart';
part 'photo_pictures.dart';
part 'photo_viewer.dart';
part 'places.dart';
part 'playing_menus.dart';
part 'playing_options.dart';
part 'playlist.dart';
part 'playlist_access.dart';
part 'programme.dart';
part 'question.dart';
part 'recordings.dart';
part 'remote_controls.dart';
part 'remote_menus.dart';
part 'request_list.dart';
part 'request_page.dart';
part 'search_keys.dart';
part 'search_outside.dart';
part 'search_page.dart';
part 'season_page.dart';
part 'season_window.dart';
part 'settings.dart';
part 'settings_libraries.dart';
part 'settings_own.dart';
part 'settings_playback.dart';
part 'settings_requests.dart';
part 'settings_server.dart';
part 'shelf_rows.dart';
part 'screensaver.dart';
part 'simple_buttons.dart';
part 'simple_home.dart';
part 'simple_list.dart';
part 'simple_places.dart';
part 'simple_settings.dart';
part 'simple_stage.dart';
part 'simple_title.dart';
part 'simple_watch.dart';
part 'song_sign.dart';
part 'songs.dart';
part 'split_page.dart';
part 'spotlight.dart';
part 'stage.dart';
part 'stand.dart';
part 'story.dart';
part 'title_head.dart';
part 'title_page.dart';
part 'title_rows.dart';
part 'toasts.dart';
part 'together.dart';
part 'watch.dart';
part 'watch_controls.dart';
part 'watch_overlay.dart';
part 'while_seen.dart';
part 'who_else.dart';

typedef Action = void Function();

web.HTMLElement add(web.Element parent, String style, [String? text, String tag = 'div']) {
  final element = web.document.createElement(tag) as web.HTMLElement;
  element.className = style;
  if (text != null) element.textContent = text;
  parent.appendChild(element);
  return element;
}

void logo(web.Element parent) {
  final brand = add(parent, 'brand');
  (add(brand, 'icon', null, 'img') as web.HTMLImageElement).src = 'icon.png';
  add(brand, '', appName);
}

/// The fins of the icon light up one after the other, once it takes long enough to wonder: Spinner in the client.
web.HTMLElement waiting(web.Element parent) => add(parent, 'fins');

String problem(Object error) => switch (error) {
  ConnectException(:final failure) => switch (failure) {
    ConnectFailure.invalidAddress => t('connect_error_invalid_address'),
    ConnectFailure.notJellyfin => t('connect_error_not_jellyfin'),
    ConnectFailure.notReady => t('connect_error_not_ready'),
    ConnectFailure.notSetUp => t('connect_error_not_set_up'),
    ConnectFailure.notTrusted => t('connect_error_not_trusted'),
    ConnectFailure.tooOld => t('connect_error_too_old'),
    ConnectFailure.unreachable => t('connect_error_unreachable'),
    ConnectFailure.clockUnset => t('error_clock_unset', {'device': t('device_on_tv')}),
  },
  SeerrRefused(:final reason) => describeRefusal(reason),
  SeerrUnreachable() => t('requests_away'),
  ServerUnreachable() => t('error_server_unreachable'),
  RequestRejected(isUnauthorized: true) => t('error_signed_out'),
  // It may also be what stands in front of the server that says so.
  RequestRejected(statusCode: 403) => t('error_server_forbids'),
  PlaybackNotAllowed() => t('player_error_not_allowed'),
  TimeIsOver() => t('time_over_note'),
  _ => t('error_unexpected'),
};

/// Why the server did not do something: explainFailure in the client.
String _explain(Object error) => switch (error) {
  RequestRejected(statusCode: 423, said: {'state': 'try_again'}) => t('try_again'),
  RequestRejected(statusCode: 401 || 403) => t('error_not_allowed'),
  ChangedMeanwhile() => t('error_changed'),
  _ => problem(error),
};

/// Why there is nothing to begin with. The server refuses everything outside the hours that somebody may use it.
String _explainStart(Object error) =>
    error is RequestRejected && error.statusCode == 403 ? t('error_refused') : problem(error);

/// What keeps the player from playing. [otherwise] is for what it gives no reason for.
String _explainPlayer(PlaybackProblem? problem, {required String otherwise}) => switch (problem) {
  PlaybackProblem.notAllowed => t('player_error_not_allowed'),
  PlaybackProblem.serverUnreachable => t('error_server_unreachable'),
  PlaybackProblem.noPlayer => t('player_error_missing', {'app': appName}),
  _ => otherwise,
};

class App {
  App(this.platform, this.screen);

  final LightPlatform platform;
  final web.HTMLElement screen;
  AccountStore get accounts => platform.accounts;
  Page? current;
  Session? session;

  /// What people here should know, for the next page that is not busy with something else.
  final _news = <String>{};
  MusicStrip? music;
  _OtherDevices? _others;
  _Together? _together;

  /// Where what plays is to be seen.
  _Stage? _stage;
  late final saver = _Saver(this);
  Places? places;
  _SimpleStart? simpleStart;
  final toasts = _Toasts();
  _Arrivals? arrivals;

  bool away = false;

  /// Whether the key that is at work comes again because somebody holds it down.
  bool isKeyHeld = false;
  int absences = 0;
  bool noticePress() {
    if (away) return true;
    if (accounts.comeBack(Absence.idle, isPlaying: (session?.isMoving ?? false) || saver.idle.isHeldBack)) {
      begin();
      return true;
    }
    accounts.leave(Absence.idle);
    final woke = saver.touch();
    return (music?.wake() ?? false) || woke;
  }

  void start() {
    platform.start();
    final keys = platform.playing.keys;
    keys.digits.listen((digit) {
      if (noticePress() || _isOnBar) return;
      final page = current;
      if (page?.onDigit != null) {
        page!.onDigit!(digit);
      } else {
        page?.onOther?.call();
      }
    });
    keys.channels.listen((direction) {
      if (noticePress()) return;
      if (music?._playing case final playing? when music!.selected) {
        playing.channel(direction);
      } else if (!_isOnBar) {
        current?.onChannel?.call(direction);
      }
    });
    keys.presses.listen((request) {
      if (noticePress()) return;
      final isCalledOff = session?.callOff(request) ?? false;
      if (music case final strip? when strip.visible) {
        strip.control(request);
      } else if (!isCalledOff && (_others?.answer(request) ?? false)) {
        return;
      } else if (current case Page(control: null, :final controlBelow)) {
        controlBelow?.call(request);
      } else if (!request.isPlay || !_isOnBar) {
        current?.control?.call(request);
      }
    });
    web.document.addEventListener(
      'keydown',
      ((web.KeyboardEvent event) {
        final code = event.keyCode;
        platform.presses.down(code);
        final key = Key.of(code);
        final typing = web.document.activeElement?.tagName == 'INPUT';
        if (key == null && !typing) {
          // The TV intercepts registered keys. Plain keyboards use the same handlers.
          final name = switch (code) {
            >= 48 && <= 57 => '${code - 48}',
            >= 96 && <= 105 => '${code - 96}',
            33 => 'ChannelUp',
            34 => 'ChannelDown',
            _ when event.key == '.' || event.key == '-' => 'Minus',
            _ => event.key,
          };
          if (keys.press(name, repeat: event.repeat)) return event.preventDefault();
        }
        if (noticePress()) return event.preventDefault();
        isKeyHeld = event.repeat;
        final page = current;
        if (page == null) return;
        if (key == null) {
          if (music?.selected == true) return;
          if (code == 36 && page.onHome != null) {
            event.preventDefault();
            return page.onHome!();
          }
          return page.onOther?.call();
        }
        if (typing && (key == Key.left || key == Key.right)) return;
        event.preventDefault();
        if (event.repeat && key == Key.back) return;
        if (event.repeat && key == Key.ok) {
          if (!_isOnBar) page.onHeldOk?.call();
          return;
        }
        if (music?.press(key, repeat: event.repeat) ?? false) return;
        if (page.handleBar(key) || page.corner.press(key)) return;
        if (key == Key.back && page.bar != null && page.isBegun?.call() != true) return page.bar!.enter();
        if (key == Key.ok &&
            page.hold != null &&
            page.focus?.matches('.card, .large-card, .live-row, .live-cell, .station, .planned, .stage') == true) {
          page.beginHold();
          return;
        }
        page.cancelHold();
        (event.repeat ? page.repeat ?? page.press : page.press)(key);
      }).toJS,
    );
    web.document.addEventListener(
      'keyup',
      ((web.KeyboardEvent event) {
        platform.presses.up(event.keyCode);
        if (Key.of(event.keyCode) case final key?) {
          if (music?.selected == true) {
            music?._playing?.release(key);
            return;
          }
          final page = current;
          if (key != Key.ok) return page?.release?.call(key);
          if (page?.finishHold() != true) page?.release?.call(key);
          // What came while it was down.
          if (page?.hold != null && page == current) page!.goOn();
        }
      }).toJS,
    );
    final end = PageEnd.instance;

    void visibility() {
      final hidden = web.document.hidden || end.isGone;
      if (hidden == away) return;
      away = hidden;
      saver.idle.isInSight = !hidden;
      platform.presses.forget();
      session?.isHidden.value = hidden;
      if (hidden) {
        absences++;
        accounts.leave(Absence.outOfSight);
        arrivals?.hide();
        current?.cancelHold();
        final below = [for (final (:page, holds: _) in _below) page];
        current?.onHide?.call();
        for (final page in below) {
          page.onHide?.call();
        }
        music?.hide();
      } else if (accounts.comeBack(Absence.outOfSight)) {
        begin();
      } else {
        if (session case final active?) unawaited(active.syncSettings());
        current?.onShow?.call();
        for (final (:page, holds: _) in _below) {
          page.onShow?.call();
        }
        _showNews();
        arrivals?.show();
        music?.resume();
      }
    }

    web.document.addEventListener('visibilitychange', ((web.Event _) => visibility()).toJS);
    end.ends.listen((_) => visibility());
    end.returns.listen((_) => visibility());
    platform.store.changes.listen((key) {
      if (key != null && key != AccountStore.accountsKey) return;
      final before = accounts.active.value;
      accounts.reread();
      final after = accounts.active.value;
      if (before?.pin != after?.pin || before?.token != after?.token || current?.isA('pin') == true) {
        lock();
      } else if (current case final page? when page.isA('people')) {
        people(page.back);
      }
    });
    begin();
  }

  /// Whether the highlight is above the page, or on the song below it.
  bool get _isOnBar =>
      (current?.bar?.focused ?? false) || current?.corner.isSelected == true || music?.selected == true;

  /// The pages that stay as they are below the ones that somebody went on to from there, as long as those [holds] them.
  final _below = <({Page page, bool Function(String name) holds})>[];
  final _aside = <web.Element>[];

  bool _isBelow(Page page) => _below.any((one) => one.page == page);

  /// What comes next lies over [page].
  void _stay(Page page, bool Function(String name) holds) {
    if (!_isBelow(page)) _below.add((page: page, holds: holds));
  }

  /// What is out of sight for as long as a picture is over this page. It is on the layer below the app, so whatever lies
  /// under it would be seen.
  final _concealed = <Page, List<web.HTMLElement>>{};

  List<web.HTMLElement> _conceal() {
    final layers = [
      for (var layer = screen.firstElementChild; layer != null; layer = layer.nextElementSibling)
        if (layer case final web.HTMLElement layer when !layer.concealed && layer != toasts.root) layer,
    ];
    for (final layer in layers) {
      layer.concealed = true;
    }
    return layers;
  }

  Page _openAside(Page below, String name, Action back) {
    if (current == below) {
      below.cover();
    } else {
      current!.leave();
      _aside.removeLast().remove();
    }
    final isStage = _isStage(name);
    if (isStage) _concealed[below] ??= _conceal();
    final root = add(screen, '$name covering');
    _aside.add(root);
    toasts.over(screen);
    final page = current = Page(this, root, back)..controlBelow = below.controlBelow;
    if (isStage) music?.attach(page);
    return page;
  }

  /// Leads back to [page], as it was. Without that page, to the one before it.
  void _comeBack(Page page) {
    if (!_isBelow(page)) return page.back();
    var over = current!;
    while (_isBelow(page)) {
      if (over != page) {
        over.leave();
        _aside.removeLast().remove();
      }
      over = _below.removeLast().page;
      for (final layer in _concealed.remove(over) ?? const <web.HTMLElement>[]) {
        layer.concealed = false;
      }
    }
    _uncover(page);
  }

  /// Somebody else can be here next, or another page comes.
  void _letGoBelow() {
    final below = [..._below.reversed];
    _below.clear();
    _aside.clear();
    _concealed.clear();
    for (final (:page, holds: _) in below) {
      if (page == current) continue;
      page.bar?.dispose();
      page.leave();
    }
  }

  Page open(String name, Action back) {
    current?.cancelHold();
    saver.touch();
    if (_below.lastOrNull case (:final page, :final holds)? when holds(name)) return _openAside(page, name, back);
    current?.bar?.dispose();
    _carried.take(screen);
    _letGoBelow();
    current?.leave();
    screen.textContent = '';
    enlarge(session?.preferences.zoom.value ?? DisplayZoom.usual);
    unawaited(write(session?.preferences.typeface.value ?? Typeface.ordinary));
    final root = add(screen, name);
    final page = current = Page(this, root, back);
    if (places case final tabs? when name == 'home' || !_whoPages.contains(name) && back == tabs.returnHome) {
      page.bar = tabs.mount(page);
    }
    toasts.over(screen);
    music?.attach(page);
    _arrive();
    // Requests can have been taken from somebody while another page was in front of this one, or this was on its way.
    if (page.isA('outside')) scheduleMicrotask(_closeLost);
    return page;
  }

  /// Says what has waited for a page like this.
  void _arrive() {
    _showNews();
    arrivals?.check();
  }

  /// The server keeps one sign-in of a person for each device. A newer one that was given up has ended the one in use.
  void renewSession() {
    final now = accounts.active.value;
    if (session?.account case final open? when now?.id == open.id && now!.token != open.token) unawaited(begin());
  }

  Menu menu(String name, String title, Action back) => Menu(open(name, back), title);

  void askExit() {
    if (!platform.canExit) return;
    _ask(current!, t('exit_question', {'app': appName}), answers: [(t('exit'), platform.exit), (t('stay'), () {})]);
  }

  /// [onFailure] hears of the page that says what went wrong, and [steps] are what helps besides another attempt. That
  /// comes by itself as often as [every] says. [meanwhile] opens a page with what is known already, which [show] can go on
  /// with. Otherwise there are only the fins.
  Future<void> load<T>(
    Future<T> Function() ask,
    void Function(T) show,
    Action back, {
    String Function(Object) describe = problem,
    List<_Step> Function(Object)? steps,
    void Function(Page page)? onFailure,
    _Again every = _onceThere,
    Page Function()? meanwhile,
  }) async {
    final page = meanwhile?.call() ?? _openWaiting(back);
    page.isOnWay = true;
    void again() => load(
      ask,
      show,
      back,
      describe: describe,
      steps: steps,
      onFailure: onFailure,
      every: every,
      meanwhile: meanwhile,
    );
    try {
      final answer = await ask();
      page.whenInFront(() => _show(page, () => show(answer)));
    } on Object catch (error, stack) {
      platform.log.error('Loading failed', error, stack);
      page.whenInFront(
        () => _show(page, () {
          final failed = _Failure(this, back, describe, [
            (label: t('try_again'), icon: null, choose: again),
            ...?steps?.call(error),
            if (session != null && describe(error) == t('error_unexpected'))
              (label: t('report_send'), icon: null, choose: () => unawaited(_report(current!))),
          ])..follow(error, every, ask, show);
          onFailure?.call(failed.page);
        }),
      );
    }
  }

  Page _openWaiting(Action back) {
    final page = open('loading', back);
    _cornerOnWay(page);
    waiting(page.root);
    return page;
  }
}

class Page {
  Page(this.app, this.root, this.back) {
    press = (key) {
      if (key == Key.back) back();
      if (key == Key.up) upToMusic();
    };
    if (const String.fromEnvironment('MEASURE') != '' && root.className != 'loading') _mark('page');
  }

  final App app;
  final web.HTMLElement root;
  final Action back;

  /// The page that goes on with what it does as if this were not in front of it. It has no keys meanwhile.
  Page? behind;

  /// What it lies over, for one that is no page of its own.
  Page? source;
  Page get ground => source?.ground ?? this;
  bool get active => app.current == this || app.current?.behind == this;
  bool isA(String name) => root.classList.contains(name);
  bool get isSeen => active && !app.away && !app.saver.idle.isIdle.value;
  late void Function(Key) press;
  void Function(Key)? repeat, release;
  Action? onOther, onHome, onShow, onHide;

  /// Hears each time that OK comes again because somebody holds it down.
  Action? onHeldOk;

  /// Whether Back ends something on the page first. Otherwise it leads to the places above it, where there are any.
  bool Function()? isBegun;
  void Function(ControlRequest)? control;

  /// The same while something lies over this page that has no use for them, which is for what plays here.
  void Function(ControlRequest)? controlBelow;

  /// Whether [control] is for all keys for playing, also while another device plays.
  bool hasOwnKeys = false;

  /// What Play would start, where that can be something on TV.
  BaseItemDto? Function()? lit;
  void Function(int)? onChannel;
  void Function(String)? onDigit;
  _Bar? bar;
  bool handleBar(Key key) => bar?.press(key) ?? false;
  late final corner = _CornerStop(this);
  void upToMusic() {
    if (bar != null && !bar!.focused) return bar!.enter();
    // Whoever holds the key to get to the top of a list wants to stop there.
    if (app.isKeyHeld) return;
    song != null ? song!.select() : corner.enter();
  }

  /// What plays, where its sign is on this page. Something at the side of a page leaves it to that.
  MusicStrip? get song => app.music?.visible == true && app.music!.page == this ? app.music : null;

  bool saving = false;
  Action? hold, enterContent, whenBrowsing;

  /// What waits until somebody is on the page again, besides [whenBrowsing].
  final _waiting = <Action>[];

  /// Somebody is on the page again, or is done with what was over it or at its side.
  void goOn() {
    final works = [..._waiting];
    _waiting.clear();
    for (final work in works) {
      work();
    }
    if (app.current == this) whenBrowsing?.call();
  }

  /// Nor is the screensaver, which only somebody who is back may end.
  bool get _isInFront => app.current == this && !app.saver.idle.isIdle.value;

  /// Does [work], which opens another page in place of this one, as soon as nothing is in front of it. Nobody needs that
  /// any more once somebody has left.
  void whenInFront(Action work) => _isInFront ? work() : _later(() => whenInFront(work));

  /// The same for what makes this page anew while somebody is on it. It waits as well for whoever chooses something at the
  /// side of it, holds OK down, or is with the song that plays.
  void whenFree(Action work) => _isInFront && _held == null && isBegun?.call() != true && app.music?.isBusy != true
      ? work()
      : _later(() => whenFree(work));

  void _later(Action work) {
    if (root.isConnected) _waiting.add(work);
  }

  Timer? _held;
  void beginHold() {
    cancelHold();
    _held = Timer(delay('holdDelay'), () {
      _held = null;
      if (active) hold?.call();
    });
  }

  void cancelHold() {
    _held?.cancel();
    _held = null;
  }

  bool finishHold() {
    if (_held == null) return false;
    cancelHold();
    press(Key.ok);
    return true;
  }

  Action leave = () {};
  web.HTMLElement? focus;
  Timer? settling;
  web.Element? _activeRow;

  void select(web.HTMLElement? next) {
    if (bar case final tabs? when tabs.focused) {
      tabs.under = next;
      return;
    }
    if (app.music case final strip? when strip.isOver(this)) return strip.remember(next);
    corner.isSelected ? corner.remember(next) : highlight(next);
  }

  web.HTMLElement? _covered;

  void cover() {
    final lit = focus;
    highlight(null);
    _covered = lit;
  }

  void uncover() => relight(_covered);

  /// Gives the highlight back to what had it. On Home that has grown by then.
  void relight(web.HTMLElement? lit) {
    highlight(lit);
    if (isA('home')) focus?.classList.add('enlarged');
  }

  /// Whether what it is for has not come yet.
  bool isOnWay = false;

  /// Under something else it is what has the highlight once that is gone.
  void highlight(web.HTMLElement? next) {
    if (app.current != this) {
      _covered = next;
      return;
    }
    if (next == focus) return;
    final row = next?.closest('.row');
    if (row != _activeRow) {
      _activeRow?.classList.remove('active');
      row?.classList.add('active');
      _activeRow = row;
    }
    focus?.classList.remove('selected');
    focus?.classList.remove('enlarged');
    if (focus?.tagName == 'INPUT') focus?.blur();
    focus = next;
    next?.classList.add('selected');
    if (next?.tagName == 'INPUT') next?.focus();
    if (const String.fromEnvironment('MEASURE') != '' && next != null) _mark('focus');
  }
}

@JS('lightMark')
external void _mark(String event);

class Menu {
  Menu(this.page, String title) {
    logo(page.root);
    panel = add(page.root, 'panel');
    add(panel, 'heading', title);
    page.press = _press;
  }

  final Page page;
  late final web.HTMLElement panel;
  final _choices = <({web.HTMLElement element, Action action})>[];
  late final message = add(panel, 'message');
  int _index = 0;
  bool busy = false;

  void _choice(web.HTMLElement element, Action action) {
    _choices.add((element: element, action: action));
    if (_choices.length == 1) select(0);
  }

  web.HTMLElement button(String text, Action action) {
    final button = add(panel, 'button', text);
    _choice(button, action);
    return button;
  }

  web.HTMLInputElement input(String label, {String value = '', String hint = '', bool secret = false}) {
    add(panel, 'label', label);
    final field = add(panel, 'field', null, 'input') as web.HTMLInputElement;
    field.type = secret ? 'password' : 'text';
    field.autocomplete = 'off';
    field.value = value;
    field.placeholder = hint;
    final index = _choices.length;
    _choice(field, () => select(index + 1));
    return field;
  }

  void select(int index) {
    if (index < 0 || index >= _choices.length) return;
    _index = index;
    final button = _choices[index].element;
    page.select(button);
    if (page.root.className == 'login-list') {
      final bottom = button.offsetTop + button.offsetHeight + size('gutter') + size('signInTop');
      final over = bottom - heightOf('canvas');
      panel.style.transform = 'translateY(-${over > 0 ? over : 0}px)';
    }
  }

  void _press(Key key) {
    if (key == Key.back) return page.back();
    if (busy) return;
    switch (key) {
      case Key.up:
        if (_index == 0) page.upToMusic();
        select(_index - 1);
      case Key.down:
        select(_index + 1);
      case Key.ok:
        _choices[_index].action();
      default:
        break;
    }
  }

  int _tries = 0;

  /// Returns whether that went well, and nothing newer has taken its place since.
  Future<bool> submit(Future<void> Function() work, {String Function(Object) describe = problem}) async {
    final number = ++_tries;
    bool isNewest() => number == _tries;
    busy = true;
    message.textContent = '';
    final fins = waiting(message);
    try {
      await work();
      return isNewest();
    } on Object catch (error) {
      if (page.active && isNewest()) message.textContent = describe(error);
      return false;
    } finally {
      fins.remove();
      if (isNewest()) busy = false;
    }
  }
}
