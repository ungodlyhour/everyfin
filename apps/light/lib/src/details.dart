part of 'pages.dart';

extension DetailsPage on App {
  void title(Session session, BaseItemDto item, Action back, {BaseItemDto? next, DetailPlace? place}) {
    if (item.isOutside) return outside(session, item, back);
    if (session.usesSimpleHome && openSimply(session, item, back)) return;
    fullTitle(session, item, back, next: next, place: place);
  }

  void fullTitle(Session session, BaseItemDto item, Action back, {BaseItemDto? next, DetailPlace? place}) {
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
    if (item.type == BaseItemKind.season) {
      load(() => session.details.loadSeason(item), (answer) {
        final episodes = answer.episodes.where(platform.canOpen).toList();
        _detail(session, answer.season, back, place: place, episodes: episodes, next: next);
      }, back);
      return;
    }
    load(() => session.details.load(item), (details) {
      _detail(session, details.item, back, details: details, place: place, next: next);
    }, back);
  }

  void _detail(
    Session session,
    BaseItemDto item,
    Action back, {
    ItemDetails? details,
    DetailPlace? place,
    BaseItemDto? next,
    List<BaseItemDto>? episodes,
  }) {
    final version = details?.version ?? item;
    final season = item.type == BaseItemKind.season;
    final series = item.type == BaseItemKind.series;
    final target = season
        ? null
        : item.isHolder
        ? details?.nextUp
        : version;
    final following = item.type == BaseItemKind.episode && next != null && next.id != item.id
        ? next
        : details?.following;
    final played = session.played;
    final revision = session.library.revision.value;
    Duration positionOf(BaseItemDto video) => played != null && played.upNext?.id == video.id && next?.id == video.id
        ? played.position
        : video.resumePosition;
    final rows = <Titles>[];
    var remote = Remote([1]);
    int seasonIndex = 0;
    List<BaseItemDto> seasons = [];
    bool loaded = season;
    final around = _DetailOutside(this, session, item);
    if (episodes != null) {
      if (around.showEpisodes(episodes, item.indexNumber) case final row?) rows.add(row);
    }
    void restore() {
      final previous = remote;
      remote = Remote([previous.lengths[0], for (final row in rows) row.items.length]);
      remote.remember(0, previous.at(0));
      for (var i = 1; i < previous.lengths.length && i < remote.lengths.length; i++) {
        remote.remember(i, previous.at(i));
      }
      remote.row = previous.row.clamp(0, rows.length);
      if (rows.isNotEmpty) {
        final focus = place?.row ?? (season ? 1 : 0);
        if (focus > 0 && focus <= rows.length) {
          remote.row = focus;
          final column = rows[focus - 1].items.indexWhere((i) => i.id == place?.id);
          remote.remember(focus, column < 0 ? place?.column ?? 0 : column);
        }
        if (seasons.isNotEmpty && remote.at(1) < seasons.length) remote.remember(1, seasonIndex);
        final at = rows.indexWhere((row) => row.episodes);
        if (at >= 0 && (season || previous.lengths.length == 1)) {
          final id = season ? place?.id ?? next?.id : target?.id;
          remote.remember(at + 1, rows[at].items.indexWhere((i) => i.id == id));
        }
      }
    }

    restore();
    void show() {
      if (played != session.played || revision != session.library.revision.value) {
        final last = played == session.played ? null : session.played;
        final lit = remote.row == 0 ? null : rows[remote.row - 1].items.elementAtOrNull(remote.column)?.id;
        final id = switch (item.type) {
          BaseItemKind.season => last?.item.id ?? lit,
          BaseItemKind.series =>
            last?.upNext?.seasonId ?? last?.item.seasonId ?? seasons.elementAtOrNull(seasonIndex)?.id,
          _ => lit,
        };
        title(
          session,
          item,
          back,
          next: last == null ? next : last.upNext,
          place: (row: remote.row, column: remote.column, id: id),
        );
        return;
      }
      final page = open('detail', back);
      final backdrop = Backdrop(page, session)..show(item.backdrop ?? item.wide);
      final face = add(page.root, 'corner');
      avatar(face, session, session.account);
      final hero = add(page.root, 'hero');
      final copy = add(hero, 'copy');
      _heading(copy, session, item, version, details?.source);
      final actions = add(hero, 'actions');
      final buttons = <web.HTMLElement>[];
      final commands = <Action>[];

      void button(String icon, String label, Action action, [String style = '']) {
        final button = add(actions, 'button $style');
        add(button, 'glyph $icon');
        button.appendChild(web.Text(label));
        buttons.add(button);
        commands.add(action);
      }

      void watched() {
        session.watched();
        show();
      }

      void mark(Future<UserItemDataDto> Function() work) {
        unawaited(_attempt(page, work).then((worked) => worked ? title(session, item, back, next: next) : null));
      }

      final canPlay = target != null && target.canPlay && session.profile.canPlayMedia;
      if (canPlay) {
        final resume = positionOf(target);
        final code = target.id != item.id ? target.episodeCode : null;
        final label = code != null
            ? resume > Duration.zero
                  ? t('resume_episode', {'episode': code})
                  : t('play_episode', {'episode': code})
            : resume > Duration.zero
            ? t('resume', {'position': formatClock(resume)})
            : t('play');
        button('play', label, () => watch(session, target, watched, position: resume), 'play');
        if (resume > Duration.zero) {
          button('replay', t('play_from_start'), () => watch(session, target, watched, position: Duration.zero));
        }
        if (following != null && platform.canOpen(following)) {
          final code = following.episodeCode;
          final position = positionOf(following);
          button(
            'next',
            code == null
                ? t('next_episode')
                : t(position > Duration.zero ? 'resume_episode' : 'play_episode', {'episode': code}),
            () => watch(session, following, watched, position: position),
            'following',
          );
        }
        if (item.isHolder) {
          button('shuffle', t('shuffle'), () {
            load(
              () => Lineups(client: session.client, library: session.library).shuffled(item),
              (lineup) {
                if (lineup.items.isEmpty) return show();
                watchAll(session, lineup, watched, shuffle: true);
              },
              show,
              describe: _explain,
            );
          });
        }
      }
      if (item.canMarkPlayed)
        button(
          version.isPlayed ? 'watched' : 'check',
          t('watched'),
          () => mark(() => session.library.setPlayed(version.id!, isPlayed: !version.isPlayed)),
        );
      if (item.canFavorite && !season)
        button(
          item.isFavorite ? 'favorite' : 'favoriteBorder',
          t('favorite'),
          () => mark(() => session.library.setFavorite(item.id!, isFavorite: !item.isFavorite)),
        );
      List<MenuChoice> special() => [if (season) favoriteChoice(session, item, show), ...around.choices];
      if (hasItemMenu(session, version, special: special())) {
        button('more', t('more'), () => itemMenu(session, version, show, pageId: version.id, special: special()));
      }
      if (buttons.isEmpty) button('replay', t('back'), back);
      remote.lengths[0] = buttons.length;
      if (following != null && next?.id == following.id) {
        final at = buttons.indexWhere((button) => button.classList.contains('following'));
        if (at >= 0) remote.remember(0, at);
      }

      Timer? change;
      Cards? cards;
      var request = 0;
      late Action draw;
      Future<void> selectSeason(int index, {bool enter = false}) async {
        change?.cancel();
        final turn = ++request;
        final selected = seasons[index];
        final entries = await session.library.getEpisodes(seriesId: item.id!, seasonId: selected.id!);
        if (turn != request || !page.active) return;
        seasonIndex = index;
        rows.removeWhere((row) => row.episodes);
        final items = entries.where(platform.canOpen).toList();
        final row = around.showEpisodes(items, selected.indexNumber);
        if (row != null) rows.insert(1, row);
        restore();
        if (row != null) {
          remote.remember(2, items.indexWhere((entry) => entry.id == target?.id));
          if (enter) remote.row = 2;
        }
        draw();
      }

      void update() {
        around.look();
        face.concealed = remote.row != 0;
        if (remote.row == 0) {
          final button = buttons[remote.column];
          final over = button.offsetLeft + button.offsetWidth - widthOf('canvas') + size('gutter');
          actions.style.transform = 'translateX(-${over < 0 ? 0 : over}px)';
        }
      }

      draw = () {
        cards?.dispose();
        final line = cards = Cards(page, session, remote, rows, buttons);
        line.track.appendChild(hero);
        line.onAction = () => commands[remote.column]();
        line.onTitle = (entry) {
          final row = rows[remote.row - 1];
          if (around.choose(row, entry)) return;
          if (row.shared case final shared?) {
            final group = shared[remote.column];
            return libraryPage(session, BaseItemDto.of(name: group.name), show, query: group.query);
          }
          title(session, entry, show, next: row.seasons ? target : null);
        };
        line.onHold = (entry) {
          final row = rows[remote.row - 1];
          if (row.shared != null || entry.id == null || entry.isComing) return line.onTitle(entry);
          itemMenu(session, entry, show, pageId: item.id);
        };
        page.press = (key) {
          final isOnSeason = remote.row == 1 && remote.column < seasons.length;
          if (isOnSeason && key == Key.down && remote.column != seasonIndex) {
            unawaited(selectSeason(remote.column, enter: true));
            return;
          }
          line.press(key);
          if (!page.active) return;
          update();
          if (remote.row == 1 && seasons.isNotEmpty && (key == Key.left || key == Key.right)) {
            change?.cancel();
            request++;
            final index = remote.column;
            if (index < seasons.length && index != seasonIndex)
              change = Timer(delay('backdropDelay'), () => selectSeason(index));
          }
        };
        page.leave = () {
          change?.cancel();
          around.close();
          line.dispose();
          backdrop.dispose();
        };
        page.control = (request) {
          if (request.isPlay) {
            if (remote.row != 0) return playCard(session, line.selected, show);
            if (canPlay) commands[buttons[remote.column].classList.contains('following') ? remote.column : 0]();
          }
        };
        line.draw();
        update();
      };
      around.open(page, () => cards!);
      draw();

      Future<void> related() async {
        final more = await session.details.loadRelated(
          item,
          hasLiveTv: session.profile.policy?.enableLiveTvAccess == true,
        );
        if (!page.active) return;
        seasons = series ? more.seasons.where(platform.canOpen).toList() : [];
        if (seasons.isNotEmpty) {
          around.showSeasons(seasons);
          rows.add(Titles('', seasons, seasons: true));
          final left = seasons.indexWhere((one) => one.id == place?.id);
          seasonIndex = left >= 0
              ? left
              : (target == null ? 0 : findSeason(seasons, target)).clamp(0, seasons.length - 1);
        }
        final credits = item.castAndCrew.where((credit) => credit.person.id != null).toList();
        if (credits.isNotEmpty)
          rows.add(Titles(t('cast_and_crew'), [for (final credit in credits) credit.item], credits: credits));
        final extras = more.extras.where(platform.canOpen).toList();
        if (extras.isNotEmpty) rows.add(Titles(t('extras'), extras, wide: true));
        if (more.programs.isNotEmpty) rows.add(Titles(t('on_tv'), more.programs, wide: true));
        final similar = more.similar.where(platform.canOpen).toList();
        if (similar.isNotEmpty) rows.add(Titles(t('more_like_this'), similar));
        if (seasons.isNotEmpty) {
          await selectSeason(seasonIndex);
        } else {
          restore();
          draw();
        }
        if (!page.active) return;
        loaded = true;
        place = null;
        around.ready();
        final shared = await session.library.getShared(item);
        if (!page.active || shared.isEmpty) return;
        cards!.append([
          Titles(t('explore'), [for (final group in shared) group.example!], wide: true, shared: shared),
        ]);
      }

      loaded ? around.ready() : unawaited(related().onError<Exception>((_, _) {}));
    }

    show();
  }
}

void _heading(web.Element parent, Session session, BaseItemDto item, BaseItemDto version, MediaSourceInfo? source) {
  final name = (item.type == BaseItemKind.episode ? item.seriesName : null) ?? item.name ?? '';
  final title = add(parent, 'heading', name);
  if (item.logo case final logo?) {
    title.classList.add('logo');
    final image = picture(title, logo, session, pixels(size('logoWidth')), pixels(size('logoHeight')));
    image.onload = ((web.Event _) => title.classList.add('pictured')).toJS;
  }
  if (item.type == BaseItemKind.episode) add(parent, 'type-heading', item.name);
  if (item.type == BaseItemKind.musicVideo && item.artists.isNotEmpty) {
    add(parent, 'type-heading', item.artists.join(', '));
  }
  if (item.taglines.firstOrNull case final tagline? when tagline.isNotEmpty) add(parent, 'tagline', tagline);
  final badges = session.preferences.hasFileBadges.value && item.hasFile && source != null;
  factsLine(parent, describeFacts(item, version: version, now: session.platform.clock.now(), hasPicture: !badges));
  if (badges) {
    final line = add(parent, 'file');
    final audio = source.audioStreams;
    final sound = audio.where((s) => s.index == source.defaultAudioStreamIndex).firstOrNull ?? audio.firstOrNull;
    for (final badge in describeFile(source, sound: sound, is3D: version.video3DFormat != null)) {
      add(line, badge.isSpecial ? 'special ${badge.kind.name}' : '', badge.text);
    }
  }
  add(parent, 'credits type-small', describeCredits(item));
  add(parent, 'overview', plainText(item.overview ?? ''));
}
