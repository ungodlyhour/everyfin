part of 'pages.dart';

extension DetailsPage on App {
  void title(Session session, BaseItemDto item, Action back) {
    if (item.isOutside) return outside(session, item, back);
    if (session.usesSimpleHome && openSimply(session, item, back)) return;
    fullTitle(session, item, back);
  }

  void fullTitle(Session session, BaseItemDto item, Action back) {
    if (item.type == BaseItemKind.person) return personPage(session, item, back);
    if (item.type == BaseItemKind.playlist) return playlist(session, item, back);
    if (item.isRecordingNow && session.profile.canPlayMedia) return watchRecording(session, item, back);
    if (item.type == BaseItemKind.boxSet) return collection(session, item, back);
    if (item.type == BaseItemKind.studio || item.type == BaseItemKind.genre) {
      return libraryPage(session, item, back, query: ItemQuery.about(item));
    }
    if (item.type == BaseItemKind.photo) return photo(session, item, back);
    if (item.type == BaseItemKind.photoAlbum) return photoFolder(session, item, back);
    if (item.type == BaseItemKind.folder) return libraryPage(session, item, back, query: ItemQuery.inside(item));
    if (item.isProgramme) return onAir(session, item, back);
    if (canListen(item)) return musicPage(session, item, back);
    if (item.type == BaseItemKind.season) return season(session, item, back);
    final place = _TitlePage(this, session, item, back);
    load(() => session.details.load(item), place.arrive, back, meanwhile: place.wait);
  }
}
