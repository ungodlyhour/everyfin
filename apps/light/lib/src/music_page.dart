part of 'pages.dart';

void albumArt(web.HTMLElement parent, BaseItemDto item, Session session, int size) {
  parent.textContent = '';
  if (item.poster case final art?) picture(parent, art, session, size, size);
}

extension Listening on App {
  void musicSuggestions(Session session, BaseItemDto view, Action back) {
    load(() => session.music.getSuggestions(view.id!), (shelves) {
      final rows = [
        for (final shelf in shelves) Titles(musicHeading(shelf), shelf.items.where(canListen).toList(), square: true),
      ]..removeWhere((row) => row.items.isEmpty);
      if (rows.isEmpty) return libraryPage(session, view, back);
      const kinds = [MusicKind.albums, MusicKind.artists, MusicKind.playlists];
      final remote = Remote([
        kinds.length + 1,
        for (final row in rows) row.items.length,
      ], row: places?.preview == true ? 0 : 1);
      void show() {
        rows.mark(session.library.change);
        final page = open('suggestions', back);
        final tabs = add(page.root, 'sub-bar');
        final buttons = [
          for (final name in [t('suggestions'), t('albums'), t('artists'), t('playlists')]) add(tabs, 'button', name),
        ];
        buttons.first.classList.add('current');
        final cards = Cards(page, session, remote, rows, buttons);
        cards.onTitle = (item) => musicPage(session, item, show);
        cards.onHold = (item) => itemMenu(session, item, show, onGone: () => musicSuggestions(session, view, back));
        cards.onAction = () {
          if (remote.column == 0) return cards.press(Key.down);
          libraryPage(session, view, back, initial: kinds[remote.column - 1]);
        };
        page.press = (key) {
          if (remote.row == 0 && remote.column != 0 && key == Key.down) return cards.onAction();
          cards.press(key);
        };
        cards.draw();
      }

      show();
    }, back);
  }

  void musicPage(Session session, BaseItemDto item, Action back) {
    if (item.type == BaseItemKind.musicArtist) return artist(session, item, back);
    if (item.isSong) {
      if (!session.profile.canPlayMedia) return;
      final strip = music ??= MusicStrip(this, session);
      unawaited(strip.playMix(item));
      return;
    }
    album(session, item, back);
  }
}
