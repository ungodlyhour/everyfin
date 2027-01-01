part of 'pages.dart';

extension PlaylistPage on App {
  void playlist(Session session, BaseItemDto card, Action back, {int at = 0}) {
    final lists = session.playlists;
    final id = card.id!;
    final entries = lists.entries(id);
    load(
      () async {
        await entries.visit(at);
        if (entries.failure case final error?) throw error;
        return (session.library.getItem(id), lists.getAccess(id)).wait;
      },
      (answer) {
        final (item, access) = answer;
        final page = open('playlist', back);
        avatar(add(page.root, 'corner'), session, session.account);
        final info = add(page.root, 'split-info');
        albumArt(add(info, 'cover'), item, session, pixels(size('splitCover')));
        add(info, 'label type-small', t('playlist'));
        add(info, 'name type-title', item.name);
        final total = entries.total ?? 0;
        add(
          info,
          'facts type-small',
          [
            plural('items', total),
            if (item.runtime case final duration? when duration > Duration.zero) formatRuntime(duration),
          ].join(' · '),
        );
        final panel = add(info, 'entry-actions');
        final buttons = <({web.HTMLElement button, Action invoke})>[];
        void button(String icon, String text, Action invoke) {
          final button = add(panel, 'button');
          add(button, 'glyph $icon');
          button.appendChild(web.Text(text));
          buttons.add((button: button, invoke: invoke));
        }

        final track = add(add(page.root, 'entries'), 'track');
        final musicList = item.isHeard;
        final height = size(musicList ? 'songCover' : 'entryHeight');
        final width = musicList ? height : size('entryWidth');
        final step = height + size('rowExtra');
        final rows = Window<web.HTMLElement>();
        var index = total == 0 ? 0 : at.clamp(0, total - 1);
        int? lifted;
        BaseItemDto? movingItem;
        var side = total == 0, action = 0;
        void resume() => playlist(session, card, back, at: index);
        void start(int from) {
          if (!session.profile.canPlayMedia) return;
          final entry = entries[from];
          if (musicList) {
            final strip = music ??= MusicStrip(this, session);
            unawaited(strip.playFrom(entries, from));
          } else if (entry != null || from == 0) {
            playList(session, item, resume, index: from, entry: entry);
          } else {
            unawaited(entries.retry(from));
          }
        }

        if (total > 0 && session.profile.canPlayMedia) {
          button('play', t('play'), () => start(0));
          button('shuffle', t('shuffle'), () => playList(session, item, resume, shuffle: true));
        }
        void rename() => _askForName(
          page,
          t('playlist_name'),
          (name) => name == item.name ? Future.value() : lists.rename(id, name),
          resume,
          initial: item.name ?? '',
        );
        List<MenuChoice> special() => [
          favoriteChoice(session, item, resume),
          if (access.canEdit) ...[
            (icon: 'edit', label: t('rename'), choose: rename),
            (icon: 'group', label: t('playlist_access'), choose: () => playlistAccess(session, item, resume)),
          ],
        ];
        button('more', t('more'), () => itemMenu(session, item, resume, pageId: id, special: special()));
        if (total == 0) add(track, 'type-heading', access.canEdit ? t('playlist_empty') : t('nothing_in_it'));

        BaseItemDto? entryAt(int i) {
          final from = lifted;
          if (from == null) return entries[i];
          if (i == index) return movingItem;
          if (from < index && i >= from && i < index) return entries[i + 1];
          if (index < from && i > index && i <= from) return entries[i - 1];
          return entries[i];
        }

        web.HTMLElement row(int i) {
          final entry = entryAt(i);
          final line = add(track, 'card entry');
          line.style.top = '${i * step}px';
          final cover = add(line, 'cover');
          cover.style.width = '${width}px';
          cover.style.height = '${height}px';
          if (entry == null) {
            add(line, 'type-label', entries.failure != null ? t('try_again') : '…');
            return line;
          }
          final art = musicList ? entry.poster : entry.wide;
          if (art != null) picture(cover, art, session, pixels(width), pixels(height));
          if (!musicList && entry.isPlayed) add(cover, 'badge glyph watched');
          if (entry.progress case final progress?)
            add(add(cover, 'progress'), 'done').style.width = '${progress * 100}%';
          final words = add(line, 'entry-text');
          final caption = captionAnywhere(entry);
          add(words, 'name type-label', entry.isSong ? entry.name : caption.title);
          final detail = entry.isSong ? [...entry.artists.take(2), ?entry.album].join(' · ') : caption.detail;
          final moving = lifted != null && index == i;
          if (moving) line.classList.add('lifted');
          add(words, 'note type-small', moving ? t('move_help') : detail);
          if (entry.runtime case final duration?)
            add(line, 'length type-small', musicList ? formatClock(duration) : formatRuntime(duration));
          return line;
        }

        void draw({bool renew = false}) {
          if (renew) rows.clear((line) => line.remove());
          final strip = Strip(count: total, step: step, extent: heightOf('canvas') - size('topBar'), focus: index);
          rows.show(strip.kept, row, (line) => line.remove());
          track.style.transform = 'translateY(-${strip.offset}px)';
          page.select(side ? buttons[action].button : rows[index]);
        }

        void move(int from, int to) {
          final entry = from == lifted ? movingItem! : entries[from]!;
          movingItem = null;
          index = to;
          if (from == to) {
            lifted = null;
            return draw(renew: true);
          }
          unawaited(
            _alter(page, () => lists.move(id, itemId: entry.id!, from: from, to: to), resume).then((_) {
              if (!page.active) return;
              index = from;
              draw(renew: true);
            }),
          );
        }

        void lift(BaseItemDto entry) {
          lifted = index;
          movingItem = entry;
          draw(renew: true);
        }

        List<MenuChoice> choicesFor(BaseItemDto entry) => [
          if (session.profile.canPlayMedia) (icon: 'playlist', label: t('play_from_here'), choose: () => start(index)),
          if (access.canEdit) ...[
            if (total > 1) (icon: 'move', label: t('move'), choose: () => lift(entry)),
            if (total > shortPlaylist) ...[
              if (index > 0) (icon: 'moveToTop', label: t('move_to_top'), choose: () => move(index, 0)),
              if (index < total - 1) (icon: 'moveToEnd', label: t('move_to_end'), choose: () => move(index, total - 1)),
            ],
            (
              icon: 'playlistRemove',
              label: t('remove_from_playlist'),
              choose: () => unawaited(_alter(page, () => lists.remove(id, itemId: entry.id!, index: index), resume)),
            ),
          ],
        ];

        page.hold = () {
          if (lifted != null) return;
          if (entries[index] case final entry?) itemMenu(session, entry, resume, special: choicesFor(entry));
        };
        page.press = (key) {
          if (key == Key.back) {
            if (lifted == null) return back();
            index = lifted!;
            movingItem = null;
            unawaited(entries.visit(index));
            lifted = null;
            return draw(renew: true);
          }
          if (side) {
            if (key == Key.ok) return buttons[action].invoke();
            if (key == Key.right && total > 0) side = false;
            if (key == Key.up && action > 0) action--;
            if (key == Key.down && action < buttons.length - 1) action++;
          } else {
            if (key == Key.ok) {
              if (lifted == null) return start(index);
              final from = lifted!;
              move(from, index);
              lifted = null;
              return;
            }
            if (key == Key.left && lifted == null) side = true;
            if (key == Key.up && index > 0) index--;
            if (key == Key.down && index < total - 1) index++;
            unawaited(entries.visit(index));
          }
          draw(renew: lifted != null);
        };
        page.control = (request) {
          if (request.isPlay && total > 0) start(side ? 0 : index);
        };
        page.leave = entries.revision.listen((_) => draw(renew: true));
        draw();
      },
      back,
    );
  }
}
