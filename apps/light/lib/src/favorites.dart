part of 'pages.dart';

extension Favorites on App {
  void favorites(Session session, Action back, {DetailPlace? at}) {
    final shelves = session.library.browse.getFavorites();
    load(() => _loadRows(session, shelves), (rows) {
      final page = open('favorites', back);
      if (rows.isEmpty) {
        add(page.root, 'empty type-body', t('favorites_hint'));
        page.bar!.enter();
        return;
      }
      final remote = Remote([1, for (final row in rows) row.items.length], row: (at?.row ?? 1).clamp(1, rows.length));
      if (at != null) {
        final found = rows[remote.row - 1].items.indexWhere((item) => item.id == at.id);
        remote.remember(remote.row, found < 0 ? at.column : found);
      }
      final cards = Cards(page, session, remote, rows, []);
      cards.viewport.style.top = 'calc(var(--topBar) + var(--headGap))';
      void resume() => favorites(session, back, at: (row: remote.row, column: remote.column, id: cards.selected.id));
      cards.onTitle = (item) {
        if (item.isTvChannel) {
          _LivePage(open('live-tv', resume), session, fromCard: true).tune(item);
        } else if (item.id == null) {
          final row = rows[remote.row - 1];
          final query = shelves.firstWhere((s) => s.id == row.id).all!;
          libraryPage(session, BaseItemDto.of(name: row.name), resume, query: query);
        } else {
          title(session, item, resume);
        }
      };
      cards.onHold = (item) {
        if (item.id != null) itemMenu(session, item, resume);
      };
      page.control = (request) {
        if (request case ControlPress(
          button: ControlButton.play || ControlButton.playPause,
        ) when page.bar?.focused == false) {
          final item = cards.selected;
          if (item.id == null || item.isTvChannel) {
            cards.onTitle(item);
          } else {
            playCard(session, item, resume);
          }
        }
      };
      cards.draw();
    }, back);
  }

  Future<List<Titles>> _loadRows(Session session, List<Shelf> shelves) async {
    await Future.wait(shelves.map((s) => s.ensure()));
    final rows = <Titles>[];
    for (final shelf in shelves) {
      final kind = shelf.all!.kinds.first;
      final name = switch (kind) {
        BaseItemKind.season => t('seasons'),
        BaseItemKind.boxSet => t('collections'),
        BaseItemKind.liveTvChannel => t('channels'),
        _ => _kindName(kind),
      };
      if (name == null) continue;
      final items = shelf.items.value
          ?.where(
            (item) =>
                platform.canOpen(item) ||
                canListen(item) ||
                item.isTvChannel && session.profile.policy?.enableLiveTvAccess == true && session.profile.canPlayMedia,
          )
          .toList();
      if (items == null || items.isEmpty) continue;
      if (shelf.hasMore) items.add(BaseItemDto.of(name: t('show_all')));
      rows.add(
        Titles(
          name,
          items,
          id: shelf.id,
          square: items.first.isMusic || kind == BaseItemKind.playlist || kind == BaseItemKind.liveTvChannel,
          wide: kind == BaseItemKind.episode || kind == BaseItemKind.video,
        ),
      );
    }
    if (rows.isEmpty && shelves.every((s) => s.failure.value != null)) throw shelves.first.failure.value!;
    return rows;
  }
}
