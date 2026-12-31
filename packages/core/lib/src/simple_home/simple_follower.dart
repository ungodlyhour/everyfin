import 'dart:async';

import '../accounts/profile.dart';
import '../observable.dart';
import '../playback/queue_player.dart';
import '../plugin/plugin_answer.dart';
import '../plugin/server_plugin.dart';
import '../realtime/server_events.dart';
import 'simple_home.dart';
import 'simple_page.dart';

/// What the app knows of the person in front of it, and does for a helper from afar.
abstract interface class SimpleStage {
  bool get isInSight;

  /// Who is watching. Null while that is in question, and once nobody is.
  Object? get viewer;

  /// Whether something is on, or a press is not over yet.
  bool get isBusy;

  /// Has the other first page on the screen, wherever the person is.
  void changePage({required bool isSimple});

  /// Somebody has changed what is on the six places.
  void renew();

  /// Whether there is a page for what this place holds. Without one [open] only says so.
  bool canOpen(SimplePlace place);

  /// Starts it as a press on a place would, over whatever is on.
  Future<void> open(SimplePlace place);

  void dispose();
}

typedef EnterStage = SimpleStage Function({required void Function() onShow, required void Function() onHide});

/// Has what a helper does from afar reach the person at the right moment. They may ask from any page, also when the first
/// one is still the ordinary one. As long as the plugin offers nothing of this, nothing listens.
class SimpleFollower {
  SimpleFollower({
    required SimpleHome home,
    required ServerPlugin plugin,
    required ServerEvents events,
    required QueuePlayer Function() findPlayer,
    required Profile profile,
    required Duration pause,
  }) : _home = home,
       _plugin = plugin,
       _events = events,
       _findPlayer = findPlayer,
       _profile = profile,
       _pause = pause;

  final SimpleHome _home;
  final ServerPlugin _plugin;
  final ServerEvents _events;

  /// Nothing plays before somebody has asked for something.
  final QueuePlayer Function() _findPlayer;
  final Profile _profile;
  final Duration _pause;
  late EnterStage _enter;

  /// Which first page is on the screen. A change on the server waits until the person has finished watching.
  late final isSimple = Observable(_home.isOn);

  /// Stop can call off a helper's request before there is anything in the queue.
  bool get isAsked => _request != null;
  int? _request;
  int _turn = 0;

  SimpleStage? _stage;
  void Function()? _stopOffer;
  void Function()? _stopListening;
  void Function()? _stopWaiting;
  Timer? _later;

  /// Only [enter]s the stage once there is something to follow.
  void start(EnterStage enter) {
    _enter = enter;
    _stopOffer = _plugin.offer(PluginFeature.simple).listen((_) => _follow());
    _follow();
  }

  void stop() {
    _stopOffer?.call();
    _leave();
  }

  bool get _isInFront => _stage?.isInSight == true && _stage?.viewer != null;

  void _follow() {
    if (!_home.available && _stage == null && !isSimple.value) return;
    if (_stage == null) {
      _stage = _enter(onShow: _changePage, onHide: () => _turn++);
      _stopListening = _home.listen(
        _events,
        inFront: () => _isInFront,
        changed: () => isSimple.value ? _stage?.renew() : null,
        requested: (claim) => unawaited(_answer(claim)),
      );
    }
    _changePage();
  }

  void _leave() {
    _turn++;
    _later?.cancel();
    _stopWaiting?.call();
    _stopListening?.call();
    _stopWaiting = _stopListening = null;
    _stage?.dispose();
    _stage = null;
  }

  void _changePage() {
    _later?.cancel();
    _stopWaiting?.call();
    _stopWaiting = null;
    final stage = _stage!;
    final isWanted = _home.isOn;
    if (isSimple.value != isWanted) {
      if (!stage.isInSight) return;
      final player = _findPlayer();
      if (!player.isIdle) {
        _stopWaiting = player.state.listen((state) {
          if (state.phase == QueuePhase.idle) _later = Timer(_pause, _changePage);
        });
        return;
      }
      if (!_isInFront || stage.isBusy) {
        _later = Timer(_pause, _changePage);
        return;
      }
      isSimple.value = isWanted;
      stage.changePage(isSimple: isWanted);
    }
    if (!_home.available) _leave();
  }

  Future<void> _answer(Future<String?> claim) async {
    final stage = _stage;
    final viewer = stage?.viewer;
    final request = _request = ++_turn;
    final player = _findPlayer();
    var asked = player.askWithoutReplacing();
    bool isWanted() =>
        request == _turn && asked == player.asked.value && _isInFront && stage!.viewer == viewer && _home.available;
    try {
      final title = await claim;
      if (title == null || !isWanted()) return;
      final place = await _home.resolve(title);
      if (!isWanted() || place.action == SimpleAction.everythingElse) return;
      final needsPlayer = place.action != SimpleAction.photos && place.action != SimpleAction.book;
      if (needsPlayer && !_profile.canPlayMedia) return;
      if (!needsPlayer && stage!.canOpen(place)) {
        // A reader or viewer has no queue to replace even a pending playlist.
        final stopped = player.stop();
        asked = player.asked.value;
        await stopped;
        if (!isWanted()) return;
      }
      await stage!.open(place);
    } on Exception {
      // The title may have gone, or the server may have stopped answering.
    } finally {
      if (_request == request) _request = null;
    }
  }
}
