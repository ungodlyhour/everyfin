part of 'pages.dart';

void _planMark(web.Element element, RecordingPlan? plan) {
  if (plan == null || plan == RecordingPlan.none) {
    element.removeAttribute('data-plan');
  } else {
    element.setAttribute('data-plan', plan.name);
  }
}

void _notice(Page page, String text) => page.app.toasts.show(text);

/// The server can take a while. Back still works, and a second OK cannot create a second timer.
Future<void> _save(Page page, Future<void> Function() work, Action done) async {
  if (await _attempt(page, work)) done();
}

/// What the page of a programme knows, and where somebody was on it, for when they come back.
class _ProgrammeStay {
  BaseItemDto? item;

  /// Null until they have come.
  List<BaseItemDto>? similar;
  int? revision;
  List<Titles> rows = const [];
  Remote remote = Remote([1]);
  String? stop;
  final stops = Stops<web.HTMLElement>();
}

/// These play something themselves, or begin anew.
const _insteadOfChannel = {'home', 'watch', 'live-tv', 'photo-page', 'playlist', 'album', 'artist'};

/// Whether a channel can go on below the page of this [name].
bool _isBesideChannel(String name) => !name.split(' ').any(_insteadOfChannel.contains);

extension ProgrammePages on App {
  void fromBeginning(Session session, Programme show, Action back, Action live) {
    final tv = session.liveTv;
    final page = current!;
    final before = absences;
    bool isHere() => !away && absences == before;
    BaseItemDto? recording;
    _save(
      page,
      () async {
        // It lies over the page for as long as somebody waits.
        final wait = current!;
        bool isWanted() => wait.active && isHere();
        recording = await tv.findRunningRecording(show);
        if (recording == null && isWanted()) {
          _notice(page, t('recording_starting'));
          recording = await tv.waitForRecording(show, isWanted: isWanted);
        }
      },
      () {
        if (!isHere()) return;
        if (recording != null) return watchRecording(session, recording!, back);
        live();
        _notice(current!, t('recording_no_start'));
      },
    );
  }

  void programme(Session session, String id, Action back, {_OnTv? over}) =>
      _programme(session, id, back, _ProgrammeStay(), over: over);

  void _programme(Session session, String id, Action back, _ProgrammeStay stay, {_OnTv? over}) {
    final tv = session.liveTv;
    late final Page page;
    late final Action refresh, renew, mark;
    Timer? boundary;
    final revision = tv.revision.listen((_) => renew());
    _HeadedPage? about;
    void dispose() {
      boundary?.cancel();
      revision();
      about?.dispose();
      _below.removeWhere((one) => one.page == page);
    }

    page = over == null ? open('programme', back) : _overlay(over.page, 'programme', onClose: dispose);
    page.root.classList.add('detail');
    final leave = page.leave;
    page.leave = () {
      dispose();
      leave();
    };
    final dismiss = page.back;

    void resume() => _isBelow(page) ? _comeBack(page) : _programme(session, id, back, stay);
    page.resume = resume;
    void goOn(Action open) {
      if (over?.live?.strip != null) _stay(page, _isBesideChannel);
      open();
    }

    Titles? similarRow() => switch (stay.similar) {
      final similar? when similar.isNotEmpty => Titles(t('more_like_this'), similar),
      _ => null,
    };
    Future<void> findSimilar() async {
      try {
        final similar = await session.library.getSimilar(id);
        if (!page.root.isConnected) return;
        stay.similar = similar;
        about!.cards.append([?similarRow()]);
      } on Exception catch (error) {
        session.platform.log.error('Similar programmes failed', error);
      }
    }

    void draw(BaseItemDto item) {
      final before = about;
      before?.cards.dispose();
      final head = about = before ?? _HeadedPage(page, session, item.backdrop ?? item.wide, stops: stay.stops);
      head.clear();
      final lines = add(head.copy, 'copy-lines');
      final station = add(lines, 'programme-channel type-label');
      if (item.channelLogo case final art?) {
        picture(
          add(station, 'programme-logo'),
          art,
          session,
          pixels(size('programmeLogo')),
          pixels(size('programmeLogoHeight')),
        );
      }
      station.appendChild(web.Text([?item.channelNumber, ?item.channelName].join('   ')));
      add(lines, 'heading', item.name);
      final show = Programme.of(item);
      final now = tv.now();
      boundary?.cancel();
      if (show != null) {
        if (episodeOf(show) case final episode?) add(lines, 'type-heading', episode);
        if (!show.isOverAt(now)) {
          final next = show.isOnAt(now) ? show.end : show.start;
          boundary = Timer(next.difference(now), () {
            page.whenFree(() => draw(item));
            renew();
          });
        }
      }
      final facts = add(lines, 'programme-facts type-small');
      if (show != null) {
        if (describePlan(show, now: now) case final plan?)
          add(facts, show.plan == RecordingPlan.skipped ? '' : 'red', '$plan   ', 'span');
        if (badgeOf(show, tv.settings) case final badge?) add(facts, 'accent', '$badge   ', 'span');
      }
      facts.appendChild(
        web.Text(
          [
            if (show != null) ...[
              describeDay(show.start.toLocal(), today: now),
              formatSpan(show.start, show.end),
              formatRuntime(show.end.difference(show.start)),
            ],
            ?item.officialRating,
            if (item.genres.isNotEmpty) item.genres.take(2).join(', '),
          ].join('   '),
        ),
      );
      final place = add(head.copy, 'story-place');
      if (item.overview case final overview? when overview.isNotEmpty) {
        head.tell(
          _storyIn(place, overview, lines: size('programmeLines')),
          () => this.about(
            item,
            resume,
            over: over == null ? null : page,
            facts: [
              if (item.genres.isNotEmpty) (label: t('filter_genres'), value: item.genres.join(', ')),
              if (item.officialRating case final rating?) (label: t('filter_ratings'), value: rating),
              if (item.productionYear case final year?) (label: t('year'), value: '$year'),
            ],
          ),
        );
      }
      final buttons = head.buttons;
      void action(String icon, String label, Action press) => head.button(icon, label, press, id: label);

      final onTv = _OnTv(page, session, resume, onChange: () {}, live: over?.live);
      if (show != null) {
        for (final option in onTv.ofOwnPage(show)) {
          action(option.icon!, option.name, option.choose);
        }
      } else if (item.channelId case final channel? when channel.isNotEmpty) {
        action('liveTv', t('channel_open'), () => onTv.openProgrammes(channel));
      }
      if (buttons.isEmpty) action('back', t('back'), dismiss);
      final rows = [
        if (item.castAndCrew case final credits when credits.isNotEmpty) Titles.credits(t('cast_and_crew'), credits),
        ?similarRow(),
      ];
      stay
        ..remote = _keepPlaces(stay.remote, stay.rows, rows, buttons: stay.remote.lengths.first)
        ..rows = rows;
      head.show(rows, stay.remote, name: stay.stop ?? head.stops.nameAt(head.first))
        ..onTitle = ((entry) => goOn(() => title(session, entry, resume)))
        ..onHold = ((entry) => goOn(() => itemMenu(session, entry, resume, onChange: mark)))
        ..draw();
      head
        ..onMove = (() => stay.stop = head.name ?? stay.stop)
        ..settle();
    }

    /// The server lets go of what is over.
    String explain(Object error) => error is RequestRejected ? t('programme_gone') : problem(error);
    void fail(Object error) {
      final face = _corner(page, session);
      final note = add(page.root, 'empty');
      _offer(note, explain(error), t('try_again'));
      note.insertBefore(add(note, 'glyph error'), note.firstChild);
      page.highlight(_lit(note));
      page.press = (key) {
        if (key == Key.back) return dismiss();
        if (key == Key.up) return page.upToMusic();
        if (key != Key.ok) return;
        note.remove();
        face.remove();
        refresh();
      };
    }

    mark = () {
      stay.similar = stay.similar?.map(session.library.change.applyTo).toList();
      if (stay.item case final item?) page.whenFree(() => draw(item));
    };
    refresh = () {
      late BaseItemDto item;
      Object? failure;
      final revision = tv.revision.value;
      _hold(page, () async {
        try {
          item = await tv.getProgramme(id);
        } on Exception catch (error) {
          failure = error;
          if (about != null) rethrow;
        }
        return true;
      }, describe: explain).then((worked) {
        if (worked == null) return;
        if (failure case final error?) return fail(error);
        final isFirst = stay.item == null;
        stay
          ..item = item
          ..revision = revision;
        draw(item);
        if (isFirst) unawaited(findSimilar());
      });
    };
    var turn = 0;

    /// What changes by itself, or somewhere else. Nobody waits for that, and the page stays as it is without it.
    renew = () async {
      if (stay.item == null) return;
      final (request, revision) = (++turn, tv.revision.value);
      try {
        final item = await tv.getProgramme(id);
        if (request != turn) return;
        stay
          ..item = item
          ..revision = revision;
        page.whenFree(() => draw(item));
      } on Exception catch (error) {
        session.platform.log.debug('Could not renew the page of a programme: $error');
      }
    };
    page.press = (key) {
      if (key == Key.back) dismiss();
      if (key == Key.ok) refresh();
    };
    if (stay.item case final item?) {
      draw(item);
      if (stay.similar == null) unawaited(findSimilar());
      if (stay.revision != tv.revision.value) renew();
    } else {
      refresh();
    }
  }
}
