part of 'pages.dart';

String heading(Shelf shelf) => switch (shelf.kind) {
  ShelfKind.latest => t('latest_in', {'library': shelf.view?.name ?? ''}),
  ShelfKind.continueWatching || ShelfKind.keepWatching => t('continue_watching'),
  ShelfKind.nextUp => t('next_up'),
  ShelfKind.onNow => t('on_now'),
  ShelfKind.recordings => t('recording_now'),
  ShelfKind.continueListening => t('continue_listening'),
  _ => shelf.name ?? t('suggestions'),
};

extension HomePage on App {
  void home(Session session) {
    var rows = <Titles>[];
    Remote? previous;
    Iterable<Titles> titles(Iterable<Shelf> shelves) sync* {
      for (final shelf in shelves) {
        final live = shelf.kind == ShelfKind.onNow;
        final items = shelf.items.value
            ?.where(
              (item) => live
                  ? item.channelId != null && session.profile.canPlayMedia
                  : platform.canOpen(item) || canListen(item),
            )
            .toList();
        if (items == null || items.isEmpty) continue;
        yield Titles(
          heading(shelf),
          items,
          id: shelf.id,
          wide: shelf.isWatching || live || shelf.kind == ShelfKind.recordings,
          square:
              shelf.kind == ShelfKind.continueListening ||
              const {CollectionType.music, CollectionType.homevideos}.contains(shelf.view?.collectionType),
          seriesArt: shelf.isWatching && !session.profile.showsEpisodePictures.value,
          latest: shelf.kind == ShelfKind.latest,
        );
      }
    }

    void present(List<Shelf> shelves) {
      final before = rows;
      rows = titles(shelves).toList();
      final remote = Remote([1, for (final row in rows) row.items.length], row: rows.isEmpty ? 0 : 1);
      if (previous case final old?) {
        remote.row = old.row.clamp(1, rows.isEmpty ? 1 : rows.length);
        if (rows.isEmpty) remote.row = 0;
        for (final (i, row) in rows.indexed) {
          final j = before.indexWhere((earlier) => earlier.id == row.id);
          if (j < 0) continue;
          if (old.row == j + 1) remote.row = i + 1;
          final column = old.at(j + 1);
          final id = before[j].items[column].id;
          final heir = id == null ? null : session.played?.heirOf(id);
          final found = row.items.indexWhere((item) => item.id == (heir ?? id));
          remote.remember(i + 1, found < 0 ? column : found);
        }
      }
      previous = remote;
      final played = session.played;
      final home = session.home.shelves;
      var revision = home.revision.value;
      final shown = [for (final shelf in shelves) (shelf, shelf.items.value)];
      bool stillShown(List<Shelf> visible) {
        if (visible.length < shown.length) return false;
        for (final (i, old) in shown.indexed) {
          if (old != (visible[i], visible[i].items.value)) return false;
        }
        return true;
      }

      late final Places tabs;
      void show() {
        final pending = session.refreshingHome;
        if ((played != session.played || revision != home.revision.value) && pending == null)
          return present(session.home.shelves.visible.value ?? []);
        final page = open('home', askExit);
        final backdrop = Backdrop(page, session);
        final head = _Heading(page.root);
        if (rows.isEmpty) {
          add(page.root, 'empty', t('library_empty'));
          page.bar!.enter();
        }
        final cards = Cards(page, session, remote, rows, []);
        cards.onTitle = (item) => title(session, item, show);
        Timer? focus;
        var first = true;
        cards.onHighlight = (item) {
          focus?.cancel();
          void highlight() {
            head.update(item, session);
            backdrop.show(item.backdrop ?? item.wide);
          }

          void enlarge() {
            if (page.bar?.focused == false) page.focus?.classList.add('enlarged');
          }

          if (first) {
            first = false;
            highlight();
            enlarge();
          } else {
            backdrop.pause();
            focus = Timer(delay('focusDuration'), () {
              highlight();
              focus = Timer(delay('backdropDelay'), enlarge);
            });
          }
        };
        cards.onHold = (item) => itemMenu(session, item, show);
        if (rows.isNotEmpty) cards.draw();
        page.control = (request) {
          if (request case ControlPress(
            button: ControlButton.play || ControlButton.playPause,
          ) when page.bar?.focused == false && rows.isNotEmpty) {
            playCard(session, cards.selected, show);
          }
        };
        final tick = Timer.periodic(const Duration(minutes: 1), (_) => session.home.renew());
        Timer? refresh;
        final stop = home.revision.listen((_) {
          if (pending != null) return;
          refresh?.cancel();
          refresh = Timer(delay('restDelay'), () {
            final visible = home.visible.value;
            if (visible == null) return;
            // Core releases the initial rows in order. They can be added
            // together, even under a menu, without disturbing the first row.
            if (rows.isNotEmpty && stillShown(visible)) {
              final more = visible.skip(shown.length);
              cards.append(titles(more));
              for (final shelf in more) {
                shown.add((shelf, shelf.items.value));
              }
              revision = home.revision.value;
              return;
            }
            if (!page.active || rows.isNotEmpty && page.bar?.focused == true) return;
            tabs.preview = false;
            present(visible);
          });
        });
        page.leave = () {
          stop();
          refresh?.cancel();
          focus?.cancel();
          tick.cancel();
          cards.dispose();
          backdrop.dispose();
        };
        pending?.then((_) {
          if (page.active && page.bar?.focused == false && page.root.querySelector('.side') == null) {
            present(session.home.shelves.visible.value ?? []);
          }
        });
        if (!tabs.tabs.any((place) => place.name == t('live_tv'))) {
          offerLive(session, page, tabs.addLive);
        }
        if (const String.fromEnvironment('MEASURE') != '') _mark('home');
      }

      tabs = places = Places(this, session, show);
      tabs.preview = current?.bar?.focused ?? false;
      show();
    }

    load(session.loadHome, present, () => people(askExit));
  }
}

class _Heading {
  _Heading(web.Element page) : root = add(page, 'spotlight');
  final web.HTMLElement root;
  late final title = add(root, 'heading type-display');
  late final subtitle = add(root, 'second type-heading');
  late final line = add(root, 'facts type-fact');
  late final overview = add(root, 'overview type-body');

  void update(BaseItemDto item, Session session) {
    final episode = item.type == BaseItemKind.episode;
    final name = (episode ? item.seriesName : null) ?? item.name ?? '';
    title.textContent = name;
    final second = episode
        ? item.name
        : item.isMusic
        ? [item.artistLine, if (item.isSong) ?item.album].where((s) => s.isNotEmpty).join('  ·  ')
        : item.episodeTitle;
    subtitle.textContent = second ?? '';
    line.textContent = '';
    _writeFacts(line, [
      if (item.isProgramme) ...[
        if (formatAiring(item, now: session.liveTv.now()) case final time?) ShortFact(time),
        if (item.channelName case final name?) ShortFact(name),
      ],
      ...formatFacts(item),
    ]);
    overview.textContent = plainText(item.overview ?? '');
  }
}

void factsLine(web.Element head, List<ShortFact> facts) {
  if (facts.isEmpty) return;
  _writeFacts(add(head, 'facts type-fact'), facts);
}

void _writeFacts(web.HTMLElement line, List<ShortFact> facts) {
  for (final (i, fact) in facts.indexed) {
    if (i != 0) line.appendChild(web.Text('     '));
    if (fact.isRating) add(line, 'glyph star');
    line.appendChild(web.Text(fact.text));
  }
}

/// Decode at most one image at a time. If the highlight moved while it
/// decoded, only the last settled choice can replace the current picture.
class Backdrop {
  Backdrop(this.page, this.session) : root = add(page.root, 'backdrop');

  final Page page;
  final Session session;
  final web.HTMLElement root;
  Timer? _rest;
  Artwork? _wanted, _shown;
  web.HTMLImageElement? _pending, _image;

  void pause() {
    _rest?.cancel();
    _wanted = _shown;
  }

  void show(Artwork? art) {
    if (_wanted == art || !session.preferences.hasBackdrops.value) return;
    _wanted = art;
    _rest?.cancel();
    _rest = Timer(delay('backdropDelay'), _load);
  }

  Future<void> _load() async {
    final art = _wanted;
    if (art == _shown || _pending != null || !page.active) return;
    if (art == null) {
      _image?.remove();
      _image?.removeAttribute('src');
      _shown = null;
      return;
    }
    final image = _pending = web.HTMLImageElement();
    image.className = 'art';
    image.src = art
        .uriWithin(session.client, width: pixels(widthOf('backdrop')), height: pixels(heightOf('backdrop')))
        .toString();
    try {
      await image.decode().toDart;
      if (page.active && art == _wanted) {
        _image?.remove();
        _image?.removeAttribute('src');
        _image = image;
        _shown = art;
        root.appendChild(image);
      }
    } catch (_) {
      // A missing backdrop must not hide the rows.
    } finally {
      if (_image != image) image.removeAttribute('src');
      _pending = null;
      if (page.active && art != _wanted && _rest?.isActive != true) unawaited(_load());
    }
  }

  void dispose() {
    _rest?.cancel();
    _pending?.removeAttribute('src');
    _image?.removeAttribute('src');
    root.remove();
  }
}
