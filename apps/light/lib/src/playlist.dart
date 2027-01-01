part of 'pages.dart';

extension PlaylistPage on App {
  /// Starts [at] this entry, or on what there is to do with the list where that was the last [choice].
  void playlist(Session session, BaseItemDto card, Action back, {int at = 0, int? choice}) {
    final lists = Playlists(client: session.client, library: session.library, userId: session.account.userId);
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
        final page = open(item.isHeard ? 'playlist heard' : 'playlist', back);
        final total = entries.total ?? 0;
        final split = _Split(
          page,
          session,
          art: item.poster,
          icon: 'playlist',
          shape: 'splitSquare',
          kicker: t('playlist'),
          title: item.name,
          facts: [
            plural('items', total),
            if (item.runtime case final duration? when duration > Duration.zero) formatRuntime(duration),
          ].join(' · '),
        );
        final buttons = split.options;
        final musicList = item.isHeard;
        final height = size(musicList ? 'songCover' : 'entryHeight');
        final width = musicList ? height : size('entryWidth');
        final step = height + size('listExtra');
        final rows = Window<web.HTMLElement>();
        var index = total == 0 ? 0 : at.clamp(0, total - 1);
        int? lifted;
        BaseItemDto? movingItem;
        var side = total == 0 || choice != null;
        var action = choice ?? 0;
        void resume() => playlist(session, card, back, at: index, choice: side ? action : null);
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
          split
            ..option('play', t('play'), () => start(0))
            ..option('shuffle', t('shuffle'), () => playList(session, item, resume, shuffle: true));
        }
        void mark(Future<UserItemDataDto> Function() work) =>
            unawaited(_attempt(page, work).then((worked) => worked && page.active ? resume() : null));
        split.option(
          'more',
          t('more'),
          () => itemMenu(session, item, resume, pageId: id, special: [_favoriteChoice(session, item, mark)]),
        );
        if (total == 0) split.tell(access.canEdit ? t('playlist_empty') : t('nothing_in_it'));
        action = min(action, buttons.length - 1);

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
          final web.HTMLElement line;
          if (entry == null) {
            line = add(split.track, 'card entry waiting');
            if (entries.failure != null) add(line, 'type-label', t('try_again'));
          } else {
            final caption = entry.isSong
                ? (title: entry.name ?? '', detail: [...entry.artists.take(2), ?entry.album].join(' · '))
                : captionAnywhere(entry);
            final moving = lifted != null && index == i;
            line = split.row(
              entry,
              art: musicList ? entry.poster : entry.wide,
              shape: (width: width, height: height),
              title: caption.title,
              detail: moving ? t('move_help') : caption.detail,
              length: switch (entry.runtime) {
                final duration? => musicList ? formatClock(duration) : formatRuntime(duration),
                null => null,
              },
            );
            if (moving) line.classList.add('lifted');
          }
          return line..style.top = '${i * step}px';
        }

        void draw({bool renew = false, bool moving = false}) {
          if (renew) rows.clear((line) => line.remove());
          final strip = split.scroll(index, count: total, step: step);
          rows.show(strip.kept, row, (line) => line.remove());
          split.loadCovers(moving: moving);
          page.select(side ? split.reveal(action) : rows[index]);
        }

        void move(int from, int to) {
          final entry = from == lifted ? movingItem! : entries[from]!;
          movingItem = null;
          index = to;
          if (from == to) {
            lifted = null;
            return draw(renew: true);
          }
          load(
            () => lists.move(id, itemId: entry.id!, from: from, to: to),
            (_) => resume(),
            resume,
            describe: _explain,
          );
        }

        page.hold = () {
          if (lifted != null || page.saving) return;
          final entry = entries[index];
          if (entry == null) return;
          final form = _choices(page, entry.name ?? '');
          if (session.profile.canPlayMedia)
            form.button(t('play_from_here'), () {
              form.page.back();
              start(index);
            });
          if (access.canEdit) {
            if (total > 1)
              form.button(t('move'), () {
                form.page.back();
                lifted = index;
                movingItem = entry;
                draw(renew: true);
              });
            if (index > 0) form.button(t('move_to_top'), () => move(index, 0));
            if (index < total - 1) form.button(t('move_to_end'), () => move(index, total - 1));
            form.button(
              t('remove_from_playlist'),
              () => form.submit(() async {
                page.saving = true;
                try {
                  await lists.remove(id, itemId: entry.id!, index: index);
                  if (form.page.active || page.active) resume();
                } finally {
                  page.saving = false;
                }
              }, describe: _explain),
            );
          }
          form.button(t('more'), () {
            form.page.back();
            itemMenu(session, entry, resume);
          });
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
          if (page.saving) return;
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
          draw(renew: lifted != null, moving: true);
        };
        page.control = (request) {
          if (page.saving) return;
          if (request.isPlay && total > 0) start(side ? 0 : index);
        };
        page.leave = entries.revision.listen((_) => draw(renew: true));
        draw();
      },
      back,
    );
  }
}
