part of 'pages.dart';

extension PersonPages on App {
  /// Someone of a film or series, or who is in nothing of ours, and what they are in here and elsewhere.
  void personPage(Session session, BaseItemDto card, Action back) {
    if (card.isOutside) {
      final requests = session.outside.requests;
      return loadOutside(() => requests.getPerson(card), (person) {
        person.isOutside
            ? _PersonPage(this, session, _nothingOf(session, person), back).show()
            : personPage(session, person, back);
      }, back);
    }

    load(
      () => _Latest.load(session, () => _findPerson(session, card.id!)),
      (latest) => _PersonPage(this, session, latest, back).show(),
      back,
      meanwhile: _PersonPage(this, session, _nothingOf(session, card), back).wait,
    );
  }
}

typedef _Known = ({BaseItemDto person, List<Work> work});

Future<_Known> _findPerson(Session session, String id) async {
  final (person, work) = await (session.library.getItem(id), session.people.getWork(id)).wait;
  return (person: person, work: work);
}

/// Only who it is.
_Latest<_Known> _nothingOf(Session session, BaseItemDto person) {
  final _Known known = (person: person, work: const []);
  return _Latest(session, known, () async => known);
}

class _PersonPage {
  _PersonPage(this.app, this.session, this._latest, this.back);

  void _arrange() {
    final before = [..._rows];
    _rows.clear();
    _work.clear();
    for (final part in _latest.found.work) {
      final items = part.items.where((item) => app.platform.canOpen(item) || canListen(item)).toList();
      if (items.isEmpty) continue;
      final hasMore = part.total > part.items.length;
      final row = Titles(
        describeKind(part.kind),
        [...items, if (hasMore) BaseItemDto.of(name: t('show_all'))],
        wide: const {BaseItemKind.episode, BaseItemKind.video, BaseItemKind.musicVideo}.contains(part.kind),
        square: part.kind == BaseItemKind.audio,
        showAll: hasMore ? items.length : null,
      );
      _rows.add(row);
      _work[row] = part;
    }
    if (_around.missingRow case final row?) _rows.add(row);
    _remote = _keepPlaces(_remote, before, _rows, buttons: _remote.lengths[0]);
  }

  final App app;
  final Session session;
  final _Latest<_Known> _latest;
  final Action back;
  final _rows = <Titles>[];
  final _work = <Titles, Work>{};
  Remote _remote = Remote([1]);
  late final _around = _DetailOutside(app, session, person);

  BaseItemDto get person => _latest.found.person;

  Page wait() {
    final page = app.open('detail', back);
    _corner(page, session);
    final hero = add(page.root, 'hero');
    _describe(hero);
    _standAlone(page, hero, size('detailHeight') + size('buttonsHeight') + size('detailSpace'));
    return page;
  }

  void show() {
    _latest.found = _mark(_latest.found, session.library.change);
    _arrange();
    final page = app.open(person.isOutside ? 'detail outside' : 'detail', back);
    final backdrop = Backdrop(page, session);
    final face = _corner(page, session);
    final hero = add(page.root, 'hero');
    _describe(hero);
    final line = add(hero, 'actions');
    final actions = _actions(page);
    final buttons = [for (final _ in actions) add(line, 'button')];
    for (final (index, (:icon, :label, choose: _)) in actions.indexed) {
      add(buttons[index], 'glyph $icon');
      buttons[index].appendChild(web.Text(label));
    }
    _remote.change(0, buttons.length, _remote.at(0));
    late final Cards cards;

    void light() {
      final behind = _rows.expand((row) => row.items).map((item) => item.backdrop).nonNulls.firstOrNull;
      if (behind != null) backdrop.show(behind);
    }

    void update() {
      face.concealed = _remote.row != 0;
      _around.look();
    }

    final isBare = _work.isEmpty && !person.isOutside;
    cards = Cards(page, session, _remote, _rows, buttons, above: isBare ? size('emptyHeight') : 0)
      ..onAction = (() => actions[_remote.column].choose())
      ..onTitle = _open
      ..onHold = ((item) => item.id == null ? _open(item) : app.itemMenu(session, item, show));
    cards.track.appendChild(hero);
    if (isBare) add(cards.track, 'person-empty type-small', t('person_empty'));
    page.press = (key) {
      cards.press(key);
      if (page.active) update();
    };
    page.control = (request) {
      if (request.isPlay && _remote.row > 0) {
        if (cards.selected.id != null) app.playCard(session, cards.selected, show);
      }
    };
    final stop = _latest.follow(
      page,
      mark: _mark,
      say: (known) => [
        _visible(known.person),
        for (final work in known.work) ...[work.total, ...work.items.map(_visible)],
      ],
      show: show,
    );
    page.leave = () {
      stop();
      _around.close();
      cards.dispose();
      backdrop.dispose();
    };
    cards.draw();
    light();
    _around
      ..follow(
        page,
        isDown: () => _remote.row != 0 || _rows.isEmpty,
        onChange: () {
          _around.arrange(cards);
          light();
          update();
        },
        onRefresh: cards.refresh,
      )
      ..ready();
    update();
  }

  static _Known _mark(_Known known, LibraryChange change) => (
    person: change.applyTo(known.person),
    work: [
      for (final Work(:query, :items, :total) in known.work)
        Work(query: query, items: [...items.map(change.applyTo)], total: total),
    ],
  );

  void _describe(web.Element hero) {
    final copy = add(hero, 'copy person-copy');
    final portrait = add(copy, 'person-photo frame');
    add(portrait, 'placeholder glyph person');
    if (person.poster case final art?) {
      picture(portrait, art, session, pixels(widthOf('poster')), pixels(heightOf('poster')));
    }
    final words = add(copy, 'person-words');
    add(words, 'heading type-display', person.name);
    final below = add(words, 'person-below');
    final life = describeLife(person, session.platform.clock.now());
    for (final line in life) {
      add(below, 'person-life type-small', line);
    }
    if (person.overview case final overview? when overview.isNotEmpty) {
      add(below, life.length > 2 ? 'overview type-body' : 'overview longer type-body', plainText(overview));
    }
  }

  List<MenuChoice> _actions(Page page) => [
    if (!person.isOutside) ...[
      (icon: person.isFavorite ? 'favorite' : 'favoriteBorder', label: t('favorite'), choose: () => _favorite(page)),
      if (session.profile.canPlayMedia && _work.values.any((part) => part.isPlayedWithPerson))
        (icon: 'shuffle', label: t('shuffle'), choose: () => app.playList(session, person, show, shuffle: true)),
    ],
    if (person.isOutside || (person.overview ?? '').isNotEmpty)
      (icon: 'info', label: t('about_more'), choose: () => app.about(person, show)),
    if (!person.isOutside && app.hasItemMenu(session, person))
      (icon: 'more', label: t('more'), choose: () => app.itemMenu(session, person, show, pageId: person.id)),
  ];

  void _favorite(Page page) =>
      unawaited(_attempt(page, () => session.library.setFavorite(person.id!, isFavorite: !person.isFavorite)));

  void _open(BaseItemDto item) {
    if (item.id != null) return app.title(session, item, show);
    final row = _rows[_remote.row - 1];
    final name = BaseItemDto.of(name: '${person.name} · ${row.name}');
    app.libraryPage(session, name, show, query: _work[row]!.query);
  }
}
