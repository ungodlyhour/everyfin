part of 'pages.dart';

extension Favorites on App {
  /// Everything that somebody marked as a favourite, with a row for each kind: FavoritesView in the client.
  void favorites(Session session, Action back) {
    late final _ShelfRows rows;
    void show() {
      final page = open('favorites', back);
      page
        ..press = (key) {
          if (key == Key.back) return back();
          if (!rows.press(key) && key == Key.up) page.upToMusic();
        }
        ..hold = rows.hold
        ..control = rows.control
        ..leave = rows.close;
      rows.open(page);
    }

    rows = _ShelfRows(
      session,
      ask: () async => session.library.browse.getFavorites(),
      describeEmpty: () => t('favorites_hint'),
      resume: show,
    );
    show();
  }
}
