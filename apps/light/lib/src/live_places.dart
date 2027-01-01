part of 'pages.dart';

extension on LiveTvTab {
  String get label => switch (this) {
    LiveTvTab.guide => t('guide'),
    LiveTvTab.programmes => t('programmes'),
    LiveTvTab.channels => t('channels'),
    LiveTvTab.recordings => t('recordings'),
    LiveTvTab.schedule => t('schedule'),
    LiveTvTab.series => t('recording_series'),
  };
}

/// One visit to Live TV. Once visible, a tab keeps its place until the next visit.
class _LivePlaces {
  _LivePlaces(this.app, this.session, this.back);

  final App app;
  final Session session;
  final Action back;
  LiveTv get tv => session.liveTv;
  late final tabs = tv.tabs.toList();

  void start() {
    session.events.open();
    final tab = tv.settings.landing.value ?? LiveTvTab.guide;
    final preview = app.places!.preview || app.places!.down;
    unawaited(tv.findFilledTabs());
    show(tab, preview);
  }

  /// New parts follow the others, so the highlight and the next key stay where they were.
  Action follow(void Function(LiveTvTab) append) {
    if (tv.canRecord) return () {};
    final stop = tv.revision.listen((_) => unawaited(tv.findFilledTabs()));
    final filled = tv.filledTabs.listen((_) {
      for (final tab in tv.tabs) {
        if (!tabs.contains(tab)) {
          tabs.add(tab);
          append(tab);
        }
      }
    });
    return () {
      stop();
      filled();
    };
  }

  /// The remote goes to the [line] of a list, or stays on what it was on in the rows of [before].
  void show(LiveTvTab tab, bool preview, {int line = 0, ({Remote remote, List<Titles> rows})? before}) {
    for (final section in tv.tabs) {
      if (!tabs.contains(section)) tabs.add(section);
    }
    if (tab == LiveTvTab.guide || tab == LiveTvTab.channels) {
      return app._channels(session, back, this, tab, preview);
    }
    final page = app.open('live-section ${tab.name}', back);
    final bar = _Sections(
      page,
      [for (final t in tabs) t.label],
      tabs.indexOf(tab),
      (index, preview) => show(tabs[index], preview),
      focused: preview,
    );
    final note = add(page.root, 'empty');
    _await(note);
    final unfollow = follow((tab) => bar.buttons.add(add(bar.buttons.first.parentElement!, 'button', tab.label)));
    Action remove = () {};
    void refresh() => show(tab, bar.focused, line: line, before: before);
    void resume() => show(tab, false, line: line, before: before);
    final stop = tv.revision.listen((_) => page.whenInFront(() => app._show(page, refresh)));
    _WhileSeen? attempts, minutes;
    page.leave = () {
      stop();
      attempts?.stop();
      minutes?.stop();
      unfollow();
      bar.dispose();
      remove();
    };

    /// The remote goes on to what stands in the place of a list, where OK does [act].
    void stand([Action? act]) {
      bar.enter = () => page.select(_lit(note));
      page.press = (key) {
        if (bar.focused) return bar.press(key);
        if (key == Key.back) return back();
        if (key == Key.up) return bar.focus();
        if (key == Key.ok) act?.call();
      };
      if (!bar.focused) bar.enter();
    }

    void empty(String text) {
      _say(note, text);
      stand();
    }

    stand();

    Future<void> rows() async {
      final programmes = tab == LiveTvTab.programmes;
      final shelves = programmes ? tv.getProgrammeShelves() : tv.getRecordingShelves();
      await Future.wait(shelves.map((s) => s.ensure()));
      if (!page.root.isConnected) return;
      List<Titles> read() => [
        for (final shelf in shelves)
          if (shelf.items.value case final items? when items.isNotEmpty)
            Titles.fromShelf(session, shelf, items, showAll: shelf.hasMore),
      ];
      final titles = read();
      if (titles.isEmpty) {
        final error = shelves.map((s) => s.failure.value).nonNulls.firstOrNull;
        if (error != null) throw error;
        return empty(programmes ? t('programmes_empty') : describeNoRecordings(tv));
      }
      note.remove();
      final stay = before ?? (remote: Remote([1]), rows: const <Titles>[]);
      final remote = _keepPlaces(stay.remote, stay.rows, titles, buttons: 1);
      remote.row = max(1, remote.row);
      before = (remote: remote, rows: titles);
      final cards = Cards(page, session, remote, titles, [], bind: false)..isLit = () => !bar.focused;
      remove = cards.dispose;
      bar.enter = () => cards.draw();
      cards.onTitle = (item) {
        final title = titles[remote.row - 1];
        if (item.id == null) {
          final shelf = title.shelf!;
          return app.coming(
            session,
            title.name,
            () => programmes ? tv.listProgrammes(ProgrammeQuery(shelf: shelf.programmes!)) : tv.listRecordings(),
            resume,
          );
        }
        if (title.shelf?.kind == ShelfKind.recordingFolders) {
          return app.libraryPage(session, item, resume);
        }
        app.title(session, item, resume);
      };
      page.hold = () {
        if (cards.selected.id != null && titles[remote.row - 1].shelf?.kind != ShelfKind.recordingFolders)
          app.itemMenu(session, cards.selected, resume);
      };
      page.lit = () => cards.lit;
      page.control = (request) {
        if (request.isPlay && !bar.focused) {
          if (cards.selected.id == null || titles[remote.row - 1].shelf?.kind == ShelfKind.recordingFolders)
            return cards.onTitle(cards.selected);
          app.playCard(session, cards.selected, resume);
        }
      };
      page.press = (key) {
        if (bar.focused) return bar.press(key);
        if (key == Key.up && remote.row == 1) return bar.focus();
        cards.press(key);
      };
      cards.draw();

      /// Programmes end while nobody touches anything.
      Future<void> follow() async {
        final now = tv.now();
        await Future.wait([
          for (final shelf in shelves)
            if (shelf.isOutdatedAt(now)) shelf.retry(),
        ]);
        if (!page.root.isConnected) return;
        final latest = read();
        if (latest.map((row) => row.name).join('\n') != titles.map((row) => row.name).join('\n')) {
          return page.whenFree(() => app._show(page, refresh));
        }
        for (final (i, row) in latest.indexed) {
          if (titles[i].isLike(row)) continue;
          cards.replace(i, row);
        }
        cards.refresh();
      }

      minutes = _WhileSeen(page, every: () => programmeTick, onTurn: () => unawaited(follow()));
    }

    Future<void> schedule() async {
      final series = tab == LiveTvTab.series;
      final rules = series ? await tv.getSeriesRules() : const <SeriesTimerInfoDto>[];
      final shows = series
          ? const <Programme>[]
          : _programmes((await Future.wait([tv.getRunningTimers(), tv.getSchedule()])).expand((list) => list));
      if (!page.root.isConnected) return;
      if (series && rules.isEmpty) return empty(tv.canRecord ? t('rules_empty') : t('rules_none'));
      if (!series && shows.isEmpty) return empty(tv.canRecord ? t('schedule_empty') : t('schedule_none'));
      note.remove();
      final list = _Schedule(page, session, shows: shows, rules: rules, index: line);
      bar.enter = () => list.draw();
      page.onChannel = (by) {
        if (!bar.focused) list.jump(by);
        line = list.index;
      };
      page.press = (key) {
        if (bar.focused) return bar.press(key);
        if (key == Key.up && list.index == 0) return bar.focus();
        if (key == Key.back) return back();
        list.press(key, resume);
        line = list.index;
      };
      page.hold = () => list.hold(resume);
      list.draw(select: !bar.focused);
    }

    var isAsking = false;
    Future<void> ask() async {
      if (isAsking) return;
      isAsking = true;
      try {
        await (tab == LiveTvTab.schedule || tab == LiveTvTab.series ? schedule() : rows());
        if (page.root.isConnected) attempts?.stop();
      } on Exception catch (error) {
        if (!page.root.isConnected) return;
        _sign(note, error);
        stand(refresh);
        attempts?.stop();
        attempts = error is ServerUnreachable
            ? _WhileSeen(page, every: () => retryDelay, onTurn: () => unawaited(ask()))
            : null;
      } finally {
        isAsking = false;
      }
    }

    unawaited(ask());
  }
}
