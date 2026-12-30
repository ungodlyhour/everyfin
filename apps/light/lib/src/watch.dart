part of 'pages.dart';

extension Watch on App {
  void watch(Session session, BaseItemDto target, Action back) {
    final player = session.player;
    final playback = player.playback;
    final page = open('watch', back);
    final note = add(page.root, 'status', '…');
    var leaving = false;
    Future<void> stop() async {
      if (leaving || !page.active) return;
      leaving = true;
      await player.stop();
      await playback.reported.timeout(lastReportLimit, onTimeout: () {});
      if (page.active) back();
    }

    void update() {
      if (!page.active || leaving) return;
      if (player.isIdle) {
        unawaited(stop());
      } else if (player.hasFailed) {
        note.textContent = switch (playback.state.value.problem) {
          PlaybackProblem.notAllowed => t('player_error_not_allowed'),
          PlaybackProblem.serverUnreachable => t('error_server_unreachable'),
          _ => t('player_error_unplayable'),
        };
      } else if (player.state.value.phase == QueuePhase.upNext) {
        note.textContent = t('next_episode');
      } else {
        note.textContent = switch (playback.state.value.phase) {
          PlaybackPhase.paused => "${t('pause')}   ${timeOf(playback.position.value)}",
          PlaybackPhase.playing => '',
          _ => '…',
        };
      }
    }

    void answer(ControlRequest request) {
      if (leaving) return;
      switch (request) {
        case ControlPress(button: ControlButton.stop):
          stop();
        case ControlPress(button: ControlButton.play):
          player.unpause();
        case ControlPress(button: ControlButton.pause):
          player.pause();
        case ControlPress(button: ControlButton.playPause):
          player.togglePause();
        case ControlSkip(:final by):
          player.seekBy(by);
        default:
          break;
      }
    }

    final presses = platform.playing.presses.listen(answer);
    final ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => player.tick());
    final changes = player.state.listen((_) => update());
    final phases = playback.state.listen((_) => update());
    page.onHide = stop;
    page.leave = () {
      ticker.cancel();
      presses.cancel();
      changes();
      phases();
    };
    page.press = (key) {
      if (leaving) return;
      switch (key) {
        case Key.back:
          stop();
        case Key.ok when player.hasFailed:
          player.retry();
        case Key.ok when player.state.value.phase == QueuePhase.upNext:
          player.next();
        case Key.ok:
          player.togglePause();
        case Key.left:
          player.seekBy(-session.profile.skipBackLength);
        case Key.right:
          player.seekBy(session.profile.skipForwardLength);
        default:
          break;
      }
    };
    player.play(target, from: player.getResumePoint(target, target.resumePosition)).then((_) => update());
  }
}
