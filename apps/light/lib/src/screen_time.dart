import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'platform.dart';
import 'session.dart';

/// How long this person may watch today, and what the server orders about that. Nobody else costs it a question, and no
/// player is made for them.
class ScreenTime {
  ScreenTime(this._session);

  final Session _session;

  /// Null for whoever may watch for as long as they like, and until the server has said how it stands.
  final today = Observable<TimeToday?>(null);

  /// Hears when the server says that there is news, and in words that only matter while nobody knows more, for which there
  /// is no news.
  void Function(TimeNews? news, String words)? onNews;
  WatchTime? _watch;
  List<void Function()>? _stops;

  bool get isLimited => _watch?.isLimited ?? false;

  /// What somebody sees first is there, so that this is in nobody's way.
  void start() {
    if (_stops != null) return;
    final events = _session.events;
    _stops = [
      _session.plugin.answer.listen((_) => _follow()),
      events.on(SessionMessageType.generalCommand).listen((event) => unawaited(_hear(event))).cancel,
      events.on(SessionMessageType.playstate).listen((event) => unawaited(_stop(event))).cancel,
      // Somebody with the six places is not followed otherwise.
      _session.isHidden.listen((isHidden) {
        if (isLimited) isHidden ? unawaited(events.close()) : events.open();
      }),
    ];
    _follow();
  }

  void stop() {
    for (final stop in _stops ?? const <void Function()>[]) {
      stop();
    }
    _stops = const [];
  }

  /// Asks how it stands now.
  Future<void> ask() async => isLimited ? await _watch!.ask() : null;

  void _follow() => WatchTime.wasLimited(_session.plugin.answer.value) ? _begin() : null;

  WatchTime _begin() => _watch ??= _newWatch();

  WatchTime _newWatch() {
    final Session(:platform, :events, :account) = _session;
    final watch = WatchTime(
      client: _session.client,
      plugin: _session.plugin,
      events: events,
      player: _session.player,
      isOver: () => platform.accounts.find(account.id)?.token != account.token,
      now: platform.clock.steadyNow,
      logger: platform.log,
    );
    watch.today.listen((now) => today.value = now);
    watch.news.listen((news) => onNews?.call(news, ''));
    if (!_session.hidden) events.open();
    return watch..start();
  }

  Future<void> _hear(ServerEvent event) async {
    final GeneralCommand(:name, :arguments) = GeneralCommand(event.fields);
    if (name != GeneralCommandType.displayMessage || arguments?['Everyfin'] != 'time') return;
    final news = await _begin().hear();
    if (news != TimeNews.none) onNews?.call(news, '${arguments?['Text'] ?? ''}');
  }

  /// Ends what plays once the server has said so. Nobody else gives orders to this app.
  Future<void> _stop(ServerEvent event) async {
    final watch = _watch;
    if (watch == null || PlaystateRequest(event.fields).command != PlaystateCommand.stop) return;
    final player = _session.player;
    (String?, int) playing() => (player.queue.state.value.current?.id, player.asked.value);
    final meant = playing();
    // It was for what played before the server was asked. If this may not play either, the server says so again.
    if (await watch.isWhyToStop() && playing() == meant) await watch.obey();
  }
}

extension TimeOfOthers on LightPlatform {
  /// Asks the server of [account] in their name.
  JellyfinClient clientOf(Account account) => client(accounts.addressesOf(account.serverId)!, token: account.token);

  /// Those whose time somebody sets, by the [client] that asks in their name.
  Children childrenWith(JellyfinClient client) =>
      Children(client: client, now: clock.now, knowsPlace: () => !clock.isDeviceLost);
}
