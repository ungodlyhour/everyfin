import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../components/sight_listener.dart';
import '../../scope.dart';
import 'title.dart';

/// The app around the six places, for what a helper asks of it.
class SimpleScreen implements SimpleStage {
  SimpleScreen(
    this._session,
    this._services, {
    required NavigatorState? Function() navigator,
    required VoidCallback uncoverVideo,
    required VoidCallback onShow,
    required VoidCallback onHide,
  }) : _navigator = navigator,
       _uncoverVideo = uncoverVideo,
       _sight = SightListener(_services.platform, onShow: onShow, onHide: onHide) {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  final Session _session;
  final Services _services;
  final NavigatorState? Function() _navigator;
  final VoidCallback _uncoverVideo;
  final SightListener _sight;

  @override
  bool get isInSight => _sight.isInSight;

  @override
  Object? get viewer => _session.isOver || _navigator() == null ? null : _services.viewerRevision;

  @override
  bool get isBusy => _session.isAnythingOn || _session.isPressing;

  @override
  void changePage({required bool isSimple}) {
    if (!isSimple) _session.board.page = null;
    _session.goTo(Place.home, _navigator()!);
  }

  @override
  void renew() => _session.board.renew();

  @override
  bool canOpen(SimplePlace place) => true;

  @override
  Future<void> open(SimplePlace place) async {
    final context = _navigator()?.overlay?.context;
    if (context == null) return;
    _services.noticePress(_session);
    if (_session.player.hasVideo) _uncoverVideo();
    await startPlace(context, place);
  }

  @override
  void dispose() {
    _sight.dispose();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _session.simplePointers.clear();
  }

  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _session.simplePointers.add(event.pointer);
    if (event is PointerUpEvent || event is PointerCancelEvent) _session.simplePointers.remove(event.pointer);
  }
}
