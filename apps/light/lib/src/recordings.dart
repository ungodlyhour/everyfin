part of 'pages.dart';

extension Recordings on App {
  void watchRecording(Session session, BaseItemDto item, Action back) {
    watch(session, item, () {
      session.watched();
      back();
    }, position: Duration.zero);
  }
}
