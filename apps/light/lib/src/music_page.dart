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
    load(() => session.music.getSongs(item), (songs) {
      final page = open('album', back);
      final info = add(page.root, 'album-info');
      albumArt(add(info, 'cover'), item, session, pixels(size('albumSize')));
      add(info, 'name', item.name);
      add(info, 'label', item.artistLine);
      final list = add(page.root, 'tracks');
      if (songs.isEmpty || !session.profile.canPlayMedia) {
        add(list, 'label', songs.isEmpty ? t('library_empty') : t('player_error_not_allowed'));
        page.select(add(list, 'button', t('back')));
        page.press = (key) {
          if (key == Key.ok || key == Key.back) back();
          if (key == Key.up) page.upToMusic();
        };
        return;
      }
      final player = music ??= MusicStrip(this, session);
      final tracks = Window<web.HTMLElement>();
      var index = 0;
      void draw() {
        final strip = Strip(
          count: songs.length,
          step: size('songHeight'),
          extent: heightOf('canvas') - size('gutter') * 2,
          focus: index,
        );
        tracks.show(strip.kept, (i) {
          final song = songs[i];
          final track = add(list, 'button song', '${i + 1}    ${song.name ?? ''}');
          track.style.top = '${i * size('songHeight')}px';
          if (song.runtime case final time?) add(track, 'length', formatClock(time), 'span');
          return track;
        }, (track) => track.remove());
        list.style.transform = 'translateY(-${strip.offset}px)';
        page.select(tracks[index]);
      }

      draw();
      page.press = (key) {
        if (key == Key.back) return back();
        if (key == Key.ok) {
          if (!session.profile.canPlayMedia) return;
          unawaited(session.listening.playAll(songs, start: index));
          return player.open();
        }
        if (key == Key.up && index == 0) return page.upToMusic();
        if (key == Key.up) index--;
        if (key == Key.down && index + 1 < songs.length) index++;
        draw();
      };
    }, back);
  }
}
