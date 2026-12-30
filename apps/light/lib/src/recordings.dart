part of 'pages.dart';

extension Recordings on App {
  void watchRecording(Session session, BaseItemDto item, Action back) {
    watch(session, item, () {
      session.watched();
      back();
    }, position: Duration.zero);
  }

  void playQuery(Session session, ItemQuery query, Action back) {
    load(() => session.library.getPlayable(query), (items) {
      if (items.isEmpty) return back();
      _Watch(
        open('watch', () {
          session.watched();
          back();
        }),
        session,
      ).start(items.first, position: Duration.zero, lineup: items);
    }, back);
  }
}

extension on _Controls {
  double _recordedShare(Duration position) {
    final span = TimelineSpan.of(playback, now: session.liveTv.now());
    if (playback.isComingIn) {
      recorded.style.transform = 'scaleX(${span.shareOf(playback.reach.value)})';
      recorded.concealed = false;
    } else {
      recorded.concealed = true;
    }
    return span.shareOf(position);
  }
}
