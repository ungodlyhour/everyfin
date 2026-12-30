part of 'pages.dart';

bool canListen(BaseItemDto item) => item.id != null && item.isMusic && !item.isMissing;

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
        final page = open('suggestions', back);
        final tabs = add(page.root, 'sub-bar');
        final buttons = [
          for (final name in [t('suggestions'), t('albums'), t('artists'), t('playlists')]) add(tabs, 'button', name),
        ];
        buttons.first.classList.add('current');
        final cards = Cards(page, session, remote, rows, buttons);
        cards.onTitle = (item) => musicPage(session, item, show);
        cards.onHold = (item) => itemMenu(session, item, show);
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
    if (item.type == BaseItemKind.musicArtist) return libraryPage(session, item, back, artist: item);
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

/// The listening page covers the current page. Back uncovers it in place.
class NowPlaying {
  NowPlaying(this.strip) {
    glow = add(root, 'glow', null, 'img') as web.HTMLImageElement;
    final timeline = add(root, 'song-timeline type-label');
    clock = add(timeline, 'song-time');
    fill = add(add(timeline, 'rail'), 'elapsed');
    left = add(timeline, 'song-left');
    final buttons = add(root, 'controls');
    void button(String name, ControlButton action) {
      actions.add(action);
      controls.add(add(buttons, 'button glyph ${action.name}', name));
    }

    button(t('previous'), ControlButton.previous);
    button(t('pause'), ControlButton.playPause);
    button(t('next'), ControlButton.next);
    button(t('shuffle'), ControlButton.shuffle);
    button(t('stop'), ControlButton.stop);
    lyricsButton = add(buttons, 'button glyph lyrics', t('lyrics'));
    controls.add(lyricsButton);
    page.highlight(controls[index]);
    update();
  }

  final MusicStrip strip;
  Page get page => strip.page;
  Session get session => strip.session;
  late final root = add(strip.app.screen, 'listening');
  late final cover = add(root, 'cover');
  late final info = add(root, 'record');
  late final name = add(info, 'heading');
  late final artist = add(info, 'type-title');
  late final album = add(info, 'type-heading');
  late final sound = add(info, 'type-small');
  late final web.HTMLElement clock, fill, left;
  late final web.HTMLImageElement glow;
  late final words = add(info, 'verses');
  late final web.HTMLElement lyricsButton;
  final actions = <ControlButton>[];
  final controls = <web.HTMLElement>[];
  int index = 1;
  String? songId;
  int? reading;
  Duration? follow;
  (Lyrics?, int?, int, int)? _shown;
  bool get showWords => session.preferences.isShowingLyrics.value;

  void update() {
    final song = strip.song;
    if (song == null) return;
    if (song.id != songId) {
      songId = song.id;
      reading = null;
      albumArt(cover, song, session, pixels(size('playingCover')));
      name.textContent = song.name;
      artist.textContent = song.artistLine;
      album.textContent = song.albumLine;
      final art = song.poster;
      if (art == null) {
        glow.removeAttribute('src');
      } else {
        glow.src = art.uri(session.client, width: size('glowWidth'), blur: size('glowBlur')).toString();
      }
    }
    final player = session.player;
    final paused = session.playback.state.value.phase == PlaybackPhase.paused;
    controls[1].textContent = player.hasFailed
        ? t('try_again')
        : paused
        ? t('play')
        : t('pause');
    controls[1].classList.toggle('play', paused);
    controls[1].classList.toggle('pause', !paused);
    controls[3].classList.toggle('on', player.queue.state.value.isShuffled);
    final position = session.playback.position.value;
    final duration = song.runtime ?? Duration.zero;
    _write(sound, player.hasFailed ? t('music_error_unplayable') : playingSound(session.playback.state.value));
    _write(clock, formatClock(position));
    _write(left, '-${formatClock(duration - position)}');
    final fraction = duration == Duration.zero ? 0 : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);
    fill.style.transform = 'scaleX($fraction)';
    final lyrics = session.listening.lyrics.value;
    lyricsButton.textContent = lyrics == null ? t('lyrics_none_word') : t('lyrics');
    lyricsButton.classList.toggle('on', lyrics != null && showWords);
    for (final button in controls) {
      button.setAttribute('data-label', button.textContent ?? '');
    }
    if (lyrics != null && lyrics.isTimed && follow != null && strip.now >= follow!) reading = null;
    final sung = lyrics?.indexAt(position) ?? -1;
    final cut = sung < 0 ? 0 : lyrics!.verses[sung].sungAt(position);
    final state = (showWords ? lyrics : null, reading, sung, cut);
    if (_shown == state) return;
    _shown = state;
    words.textContent = '';
    if (!showWords || lyrics == null) return;
    final middle = reading ?? (lyrics.isTimed ? sung : 0);
    final first = lyrics.isTimed
        ? middle - 2
        : middle.clamp(0, (lyrics.verses.length - 7).clamp(0, lyrics.verses.length));
    for (var i = first; i < first + 7; i++) {
      final verse = i < 0 ? null : lyrics.verses.elementAtOrNull(i);
      final line = add(words, i == reading ? 'verse reading' : 'verse');
      if (verse == null) continue;
      if (i == sung) {
        add(line, 'sung', verse.text.substring(0, cut), 'span');
        add(line, '', verse.text.substring(cut), 'span');
      } else {
        line.textContent = verse.text;
      }
    }
  }

  void press(Key key) {
    final lyrics = session.listening.lyrics.value;
    if (key == Key.back) return strip.dismiss();
    if (key == Key.up || key == Key.down) {
      if (!showWords || lyrics == null || (!lyrics.isTimed && lyrics.verses.length <= 7)) return;
      final line = reading ?? (lyrics.isTimed ? lyrics.indexAt(session.playback.position.value) : 0);
      reading = (line + (key == Key.up ? -1 : 1)).clamp(0, lyrics.verses.length - (lyrics.isTimed ? 1 : 7));
      follow = strip.now + delay('lyricsReturnDelay');
    }
    if (key == Key.ok) {
      if (reading != null && lyrics != null && lyrics.isTimed) {
        session.player.seekTo(lyrics.verses[reading!].start!);
        reading = null;
      } else if (index == actions.length) {
        if (lyrics == null) return;
        session.preferences.isShowingLyrics.value = !showWords;
        reading = null;
      } else {
        strip.control(ControlPress(actions[index]));
      }
    }
    if (key == Key.left || key == Key.right) {
      reading = null;
      index = (index + (key == Key.left ? -1 : 1)).clamp(0, controls.length - 1);
      page.highlight(controls[index]);
    }
    update();
  }
}
