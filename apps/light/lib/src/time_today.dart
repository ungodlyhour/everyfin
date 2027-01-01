part of 'pages.dart';

extension TimeNotes on App {
  /// Tells somebody with a limit what the server has said about it: tellTime in the client.
  void _tellTime(Session session, TimeNews? news, String words) {
    if (session != this.session) return;
    final QueuePlayer(:state, :hasVideo) = session.player;
    final text = switch (news) {
      null => words,
      TimeNews.little ||
      TimeNews.more when state.value.failure is! TimeIsOver => describeToday(session.time.today.value),
      TimeNews.finishing => t('time_finishing'),
      // Where there was a picture, a page of its own says so. Whoever only looks around finds it beside each title.
      TimeNews.over when !hasVideo && (state.value.item?.isSoundAlone ?? false) => t('time_over_note'),
      _ => null,
    };
    if (news == TimeNews.more) saver.touch();
    if (text == null || text.isEmpty) return;
    toasts.show(text, icon: 'timer', subject: 'time', time: 'timeNoticeDuration');
  }
}

/// Only when that is so little that it matters to somebody who is watching.
bool _isNearEnd(TimeToday today) => today.left <= littleTime;

/// Has [sign] on [page] say how much of today is left, [when] that is worth saying: TimeSign in the client. Nobody else
/// sees or asks anything. Returns what ends that.
Action _showTime(Page page, Session session, web.HTMLElement sign, {bool Function(TimeToday today)? when}) {
  final ScreenTime(:today) = session.time;
  _WhileSeen? seen;
  void draw() {
    final now = today.value;
    final words = now == null || when?.call(now) == false ? null : describeToday(now);
    _write(sign, words ?? '');
    sign.concealed = words == null;
    // Somebody may watch elsewhere meanwhile.
    if (session.time.isLimited && (when == null || words != null)) {
      seen ??= _WhileSeen(page, every: () => waitingLife, onTurn: () => unawaited(session.time.ask()));
    } else {
      seen?.stop();
      seen = null;
    }
  }

  draw();
  final stop = today.listen((_) => draw());
  return () {
    stop();
    seen?.stop();
  };
}
