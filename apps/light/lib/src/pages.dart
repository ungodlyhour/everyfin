import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:core/web.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart' show PageEnd;
import 'package:web/web.dart' as web;

import 'library_grid.dart';
import 'live_rules.dart';
import 'music_rest.dart';
import 'platform.dart';
import 'player/av_player.dart';
import 'remote.dart';
import 'session.dart';
import 'words.dart';

part 'accounts.dart';
part 'catalogue.dart';
part 'library_page.dart';
part 'library_style.dart';
part 'live_dial.dart';
part 'live_guide.dart';
part 'live_strip.dart';
part 'live_tv.dart';
part 'music_page.dart';
part 'music_strip.dart';
part 'search_page.dart';
part 'watch.dart';
part 'watch_controls.dart';
part 'watch_overlay.dart';
part 'watch_style.dart';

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
  ServerUnreachable() => t('error_server_unreachable'),
  RequestRejected(isUnauthorized: true) => t('error_signed_out'),
  RequestRejected(statusCode: 403) => t('error_not_allowed'),
  _ => t('error_unexpected'),
};

class App {
  App(this.platform, this.screen);

  final LightPlatform platform;
  final web.HTMLElement screen;
  AccountStore get accounts => platform.accounts;
  Page? current;
  Session? session;
  MusicStrip? music;

  bool noticePress() {
    if (accounts.comeBack(Absence.idle, isPlaying: session?.isMoving ?? false)) {
      begin();
      return true;
    }
    accounts.leave(Absence.idle);
    return music?.wake() ?? false;
  }

  void start() {
    add(web.document.head!, '', libraryStyle, 'style');
    final keys = platform.playing.keys;
    keys.digits.listen((digit) {
      if (noticePress() || music?.selected == true) return;
      final page = current;
      if (page?.onDigit != null) {
        page!.onDigit!(digit);
      } else {
        page?.onOther?.call();
      }
    });
    keys.channels.listen((direction) {
      if (!noticePress() && music?.selected != true) current?.onChannel?.call(direction);
    });
    keys.presses.listen((request) {
      if (noticePress()) return;
      if (music case final strip? when strip.visible) {
        strip.control(request);
      } else {
        current?.control?.call(request);
      }
    });
    web.document.addEventListener(
      'keydown',
      ((web.KeyboardEvent event) {
        final code = event.keyCode;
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
        if (event.repeat && (key == Key.ok || key == Key.back)) return;
        if (music?.press(key) ?? false) return;
        (event.repeat ? page.repeat ?? page.press : page.press)(key);
      }).toJS,
    );
    web.document.addEventListener(
      'keyup',
      ((web.KeyboardEvent event) {
        if (music?.selected == true) return;
        if (Key.of(event.keyCode) case final key?) current?.release?.call(key);
      }).toJS,
    );
    web.document.addEventListener(
      'visibilitychange',
      ((web.Event _) {
        final hidden = web.document.hidden;
        session?.hidden = hidden;
        if (hidden) {
          accounts.leave(Absence.outOfSight);
          current?.onHide?.call();
          music?.hide();
        } else if (accounts.comeBack(Absence.outOfSight)) {
          begin();
        } else {
          current?.onShow?.call();
          music?.resume();
        }
      }).toJS,
    );
    begin();
  }

  Page open(String name, Action back) {
    current?.leave();
    screen.textContent = '';
    final root = add(screen, name);
    final page = current = Page(this, root, back);
    music?.attach(page);
    return page;
  }

  Menu menu(String name, String title, Action back) => Menu(open(name, back), title);

  void askExit() {
    if (!platform.canExit) return;
    final page = current!;
    final previous = page.press;
    final dialog = add(page.root, 'dialog');
    add(dialog, 'heading', t('exit_question', {'app': appName}));
    final cancel = add(dialog, 'button selected', t('cancel'));
    final exit = add(dialog, 'button', t('exit'));
    final focus = page.focus;
    page.select(null);
    page.press = (key) {
      if (key == Key.ok && exit.classList.contains('selected')) return platform.exit();
      if (key == Key.back || key == Key.ok) {
        dialog.remove();
        page.select(focus);
        page.press = previous;
      } else {
        final yes = key == Key.down || key == Key.right;
        exit.className = yes ? 'button selected' : 'button';
        cancel.className = yes ? 'button' : 'button selected';
      }
    };
  }

  Future<void> load<T>(Future<T> Function() ask, void Function(T) show, Action back) async {
    final page = open('loading', back);
    logo(page.root);
    try {
      final answer = await ask();
      if (page.active) show(answer);
    } on Object catch (error) {
      if (!page.active) return;
      final errorPage = menu('failure', problem(error), back);
      errorPage.button(t('try_again'), () => load(ask, show, back));
      errorPage.button(t('back'), back);
    }
  }
}

class Page {
  Page(this.app, this.root, this.back) {
    press = (key) {
      if (key == Key.back) back();
    };
    if (const String.fromEnvironment('MEASURE') != '' && root.className != 'loading') _mark('page');
  }

  final App app;
  final web.HTMLElement root;
  final Action back;
  bool get active => app.current == this;
  late void Function(Key) press;
  void Function(Key)? repeat, release;
  Action? onOther, onHome, onShow, onHide;
  void Function(ControlRequest)? control;
  void Function(int)? onChannel;
  void Function(String)? onDigit;
  void upToMusic() => app.music?.select();
  Action leave = () {};
  web.HTMLElement? focus;

  void select(web.HTMLElement? next) {
    if (app.music case final strip? when strip.selected) return strip.remember(next);
    highlight(next);
  }

  void highlight(web.HTMLElement? next) {
    if (next == focus) return;
    focus?.classList.remove('selected');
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

  void button(String text, Action action) => _choice(add(panel, 'button', text), action);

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
    page.select(_choices[index].element);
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

  Future<void> submit(Future<void> Function() work, {String Function(Object) describe = problem}) async {
    busy = true;
    message.textContent = '…';
    try {
      await work();
    } on Object catch (error) {
      if (page.active) message.textContent = describe(error);
    } finally {
      busy = false;
    }
  }
}
