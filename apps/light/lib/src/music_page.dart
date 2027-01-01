part of 'pages.dart';

void albumArt(web.HTMLElement parent, BaseItemDto item, Session session, int size) {
  parent.textContent = '';
  if (item.poster case final art?) picture(parent, art, session, size, size);
}

extension Listening on App {
  void musicPage(Session session, BaseItemDto item, Action back) {
    if (item.type == BaseItemKind.musicArtist) return artist(session, item, back);
    if (item.type == BaseItemKind.musicGenre) return _MusicList.about(this, session, item, back).open();
    if (item.isSong) {
      if (!session.profile.canPlayMedia) return;
      final strip = music ??= MusicStrip(this, session);
      unawaited(strip.playMix(item));
      return;
    }
    album(session, item, back);
  }
}
