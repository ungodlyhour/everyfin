import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:client/logger.dart';
import 'package:client/platform/webos/development_log.dart';
import 'package:client/platform/webos/film_plane.dart';
import 'package:client/platform/webos/player_library.dart';
import 'package:client/platform/webos/player_window.dart';
import 'package:client/platform/webos/service_films.dart';
import 'package:client/platform/webos/tv_services.dart';
import 'package:client/platform/webos/webos_links.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Writes down all that it hears from an LG TV and what is there to ask it, for `tool/test_webos.sh`. So that shows what the program
/// around the app hands on, whatever the app makes of it.
void main() => withDevelopmentLog(_hear);

/// A release knows none of these names.
final _names = {
  LogicalKeyboardKey.arrowUp: 'up',
  LogicalKeyboardKey.arrowDown: 'down',
  LogicalKeyboardKey.arrowLeft: 'left',
  LogicalKeyboardKey.arrowRight: 'right',
  LogicalKeyboardKey.enter: 'ok',
  LogicalKeyboardKey.escape: 'back',
  LogicalKeyboardKey.colorF0Red: 'red',
  LogicalKeyboardKey.colorF1Green: 'green',
  LogicalKeyboardKey.colorF2Yellow: 'yellow',
  LogicalKeyboardKey.colorF3Blue: 'blue',
  LogicalKeyboardKey.channelUp: 'channelup',
  LogicalKeyboardKey.channelDown: 'channeldown',
  LogicalKeyboardKey.guide: 'guide',
  LogicalKeyboardKey.mediaPlay: 'play',
  LogicalKeyboardKey.mediaPause: 'pause',
  LogicalKeyboardKey.mediaStop: 'stop',
  LogicalKeyboardKey.mediaRewind: 'rewind',
  LogicalKeyboardKey.mediaFastForward: 'forward',
};

/// Told to open the first, it plays a film, and with the second that has to go. Nobody has to fetch one: the pretended library takes any
/// name. In a real one is what signs somebody in, which nobody should find in a log.
const _film = 'everyfin://film';
const _noFilm = 'everyfin://nofilm';
const _signIn = '?ApiKey=not-for-a-log';

final _id = Platform.environment['FLUTTER_APP_ID']!;

void _say(String what) => debugPrint('heard: $what');

Future<void> _hear() async {
  WidgetsFlutterBinding.ensureInitialized();
  HardwareKeyboard.instance.addHandler((event) {
    final kind = switch (event) {
      KeyDownEvent() => 'down',
      KeyRepeatEvent() => 'again',
      _ => 'up',
    };
    final key = event.logicalKey;
    _say('button $kind ${_names[key] ?? (key.keyLabel.isEmpty ? key.keyId.toRadixString(16) : key.keyLabel)}');
    return true;
  });
  AppLifecycleListener(onStateChange: (state) => _say('state ${state.name}'));

  final dispatcher = PlatformDispatcher.instance;
  void sayLanguage() => _say('language ${dispatcher.locale.toLanguageTag()}');
  sayLanguage();
  dispatcher.onLocaleChanged = sayLanguage;
  runApp(const _Screen());
  final size = dispatcher.views.first.physicalSize;
  _say('size ${size.width.round()} x ${size.height.round()}');

  final logger = ClientLogger();
  final services = TvServices(logger);
  _say('answer ${await services.ask('com.palm.systemservice/time/getSystemTime')}');
  _say('no answer ${await services.ask('com.example.nobody/ask')}');
  const power = 'com.webos.service.tvpower/power2/getPowerState';
  _say('power, asked once: ${(await services.ask(power))?['state']}');
  services.follow(power, const {}, onAnswer: (answer) => _say('power ${answer['state']}'));
  final plane = FilmPlane(NativePlane(), appId: _id, logger: logger);
  final window = FilmWindow(logger: logger, plane: plane);
  _say('film window ${await window.open(isFree: true)}');
  await window.show(const Rect.fromLTWH(0, 0, 720, 576), place: const Rect.fromLTWH(320, 180, 1280, 720));
  // The real app has much to do before it gets there, and somebody may open it again meanwhile.
  await Future<void>.delayed(const Duration(seconds: 12));
  final service = ServiceFilms(services, appId: _id, plane: plane);
  final films = FilmLibrary(
    FilmsOfTv(library: NativeFilms(), service: service, logger: logger),
    logger: logger,
  );
  late int place;
  await WebosLinks().begin((address) async {
    _say('address $address');
    if (address == _film) {
      place = await _play(films, window);
    } else if (address == _noFilm) {
      await films.release(place);
      _say('film let go');
    }
  });
}

/// It has two hours, and whoever ends the app does so in the middle of it.
Future<int> _play(FilmLibrary films, FilmWindow window) async {
  final name = await window.open(isFree: true);
  final place = await films.take(name, (_) {});
  await films.ask(FilmCall.load, place: place, text: '$_film$_signIn', options: '{"option":{"windowId":"$name"}}');
  await films.ask(FilmCall.play, place: place);
  _say('film plays');
  return place;
}

/// The arrow goes with a button and comes with the pointer, as in `hands.dart`.
class _Screen extends StatefulWidget {
  const _Screen();

  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  bool _hasArrow = true;

  bool _onKey(KeyEvent event) {
    setState(() => _hasArrow = false);
    return true;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerHover: (event) {
      _say('pointer at ${event.position.dx.round()} ${event.position.dy.round()}');
      setState(() => _hasArrow = true);
    },
    onPointerDown: (event) => _say('press at ${event.position.dx.round()} ${event.position.dy.round()}'),
    onPointerSignal: (event) => event is PointerScrollEvent ? _say('wheel ${event.scrollDelta.dy.round()}') : null,
    child: MouseRegion(
      cursor: _hasArrow ? MouseCursor.defer : SystemMouseCursors.none,
      child: ColoredBox(
        color: _hasArrow ? const Color(0x00000000) : const Color(0x80402080),
        child: const SizedBox.expand(),
      ),
    ),
  );
}
