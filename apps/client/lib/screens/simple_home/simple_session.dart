import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../components/sight_listener.dart';
import '../../constants.dart';
import '../../scope.dart';
import 'title.dart';

/// A helper may ask from any page, even when the first page is still the ordinary one.
void Function() followSimple(
  Session session,
  Services services,
  NavigatorState? Function() navigator,
  VoidCallback uncoverVideo,
) {
  final offer = session.plugin.offer(PluginFeature.simple);
  SightListener? sight;
  void Function()? stop;
  void Function()? stopWaiting;
  Timer? later;
  var turn = 0;

  bool inFront() =>
      sight?.isInSight == true && !session.isOver && services.viewerRevision != null && navigator() != null;

  Future<void> start(Future<String?> claim) async {
    final viewer = services.viewerRevision;
    final request = ++turn;
    final player = session.player;
    var asked = player.askWithoutReplacing();
    session.simpleRequest = request;
    bool wanted() =>
        request == turn &&
        asked == player.asked.value &&
        inFront() &&
        services.viewerRevision == viewer &&
        session.simple.available;
    try {
      final title = await claim;
      if (title == null || !wanted()) return;
      final place = await session.simple.resolve(title);
      if (!wanted() || place.action == SimpleAction.everythingElse) return;
      if (place.action == SimpleAction.photos || place.action == SimpleAction.book) {
        // A reader or viewer has no queue to replace even a pending playlist.
        final stopped = player.stop();
        asked = player.asked.value;
        await stopped;
        if (!wanted()) return;
      } else if (!session.profile.canPlayMedia) {
        return;
      }
      final context = navigator()?.overlay?.context;
      if (context == null) return;
      services.noticePress(session);
      if (player.hasVideo) uncoverVideo();
      await startPlace(context, place);
    } on Exception {
      // The title may have gone, or the server may have stopped answering.
    } finally {
      if (session.simpleRequest == request) session.simpleRequest = null;
    }
  }

  void pointer(PointerEvent event) {
    if (event is PointerDownEvent) session.simplePointers.add(event.pointer);
    if (event is PointerUpEvent || event is PointerCancelEvent) session.simplePointers.remove(event.pointer);
  }

  void leave() {
    turn++;
    later?.cancel();
    stopWaiting?.call();
    stop?.call();
    stop = null;
    sight?.dispose();
    sight = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(pointer);
    session.simplePointers.clear();
  }

  void changePage() {
    later?.cancel();
    stopWaiting?.call();
    stopWaiting = null;
    final wanted = session.simple.isOn;
    if (session.usesSimpleHome != wanted) {
      if (sight?.isInSight != true) return;
      if (!session.player.isIdle) {
        stopWaiting = session.player.state.listen((state) {
          if (state.phase == QueuePhase.idle) later = Timer(reactionTime, changePage);
        });
        return;
      }
      if (!inFront() || session.isAnythingOn || session.isPressing) {
        later = Timer(reactionTime, changePage);
        return;
      }
      if (!wanted) session.simplePage = null;
      session.simpleEnabled.value = wanted;
      session.goTo(Place.home, navigator()!);
    }
    if (offer.value == null) leave();
  }

  void follow(FeatureOffer? value) {
    if (value == null && stop == null && !session.usesSimpleHome) return;
    if (sight == null) {
      sight = SightListener(services.platform, onShow: changePage, onHide: () => turn++);
      GestureBinding.instance.pointerRouter.addGlobalRoute(pointer);
      stop = session.simple.listen(
        session.events,
        inFront: inFront,
        changed: () {
          if (session.usesSimpleHome) session.simpleRevision.value++;
        },
        requested: (claim) => unawaited(start(claim)),
      );
    }
    changePage();
  }

  follow(offer.value);
  final end = offer.listen(follow);
  return () {
    end();
    if (sight != null) leave();
  };
}
