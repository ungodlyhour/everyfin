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

void _confirm(Page page, String title, String detail, String yes, Action accept) {
  final form = _choices(page, title);
  add(form.panel, 'type-body', detail);
  form.button(t('cancel'), form.page.back);
  form.button(yes, () {
    form.page.back();
    accept();
  });
}

void _cancelRule(Page page, LiveTv tv, String id, String name, Action done) {
  _confirm(
    page,
    t('series_recording_cancel_question', {'name': name}),
    t('series_recording_cancel_detail'),
    t('series_recording_cancel'),
    () => _save(page, () => tv.cancelSeriesRule(id), done),
  );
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

  void programme(Session session, String id, Action back, {Page? guide}) =>
      _programme(session, id, back, _ProgrammeStay(), guide: guide);

  void _programme(Session session, String id, Action back, _ProgrammeStay stay, {Page? guide}) {
    final tv = session.liveTv;
    late Action refresh;
    Timer? boundary;
    late final Page page;
    final revision = tv.revision.listen((_) {
      if (page.active && !page.saving) refresh();
    });
    _HeadedPage? about;
    void dispose() {
      boundary?.cancel();
      revision();
      about?.dispose();
    }

    page = guide == null ? open('programme', back) : _overlay(guide, 'programme', onClose: dispose);
    page.root.classList.add('detail');
    final leave = page.leave;
    page.leave = () {
      dispose();
      leave();
    };
    final dismiss = page.back;

    void resume() => _programme(session, id, back, stay);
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
            if (page.active && !page.saving) refresh();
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

      void watchLive() => onAir(session, item, resume, liveOnly: true);
      if (show != null) {
        if (show.isOnAt(now) && session.profile.canPlayMedia) {
          final running = show.isRecordingAt(now);
          action('play', running ? t('watch_live') : t('watch'), watchLive);
          if (running) action('replay', t('watch_from_start'), () => fromBeginning(session, show, resume, watchLive));
        }
        void changed(String text) {
          _notice(page, text);
          refresh();
        }

        void cancel() => _save(page, () => tv.cancelTimer(show.timerId!), () => changed(t('recording_cancelled')));
        void stopNow() => _save(page, () => tv.cancelTimer(show.timerId!), () => changed(t('recording_stopped')));
        void stop() =>
            _confirm(page, t('recording_stop_question'), t('recording_stop_detail'), t('recording_stop'), stopNow);
        void checkTimer(void Function(TimerInfoDto) use) {
          late TimerInfoDto timer;
          _save(page, () async {
            timer = await tv.getTimer(show.timerId!);
          }, () => use(timer));
        }

        void checkCancel() => checkTimer((timer) => timer.status == RecordingStatus.inProgress ? stop() : cancel());
        void options(TimerInfoDto timer) {
          final menu = _choices(page, show.name);
          for (final (key, label) in _paddingOptions) {
            final seconds = (timer.json[key] as num?)?.toInt() ?? 0;
            menu.button('$label   ${_duration(seconds)}', () {
              _pick(menu.page, label, seconds, _seconds(seconds), _duration, (chosen) {
                menu.page.back();
                _save(page, () => tv.saveTimer(show.timerId!, key, chosen), () => checkTimer(options));
              });
            });
          }
          menu.button(t('recording_cancel'), () {
            menu.page.back();
            checkCancel();
          });
        }

        for (final option in recordingActions(show, now: now, canRecord: tv.canRecord)) {
          switch (option) {
            case RecordingAction.record:
              action(
                'record',
                t('record'),
                () => _save(
                  page,
                  () => tv.record(id),
                  () => changed(show.isOnAt(tv.now()) ? t('recording_started') : t('recording_planned')),
                ),
              );
            case RecordingAction.recordSeries:
              action(
                'recordSeries',
                t('record_series'),
                () => _save(page, () => tv.recordSeries(id), () => changed(t('series_recording_planned'))),
              );
            case RecordingAction.stop:
              action('stop', t('recording_stop'), stop);
            case RecordingAction.cancel:
              action('close', t('recording_cancel'), checkCancel);
            case RecordingAction.options:
              action('timer', t('recording_options'), () => checkTimer(options));
            case RecordingAction.seriesOptions:
              action(
                'recordSeries',
                t('series_recording_options'),
                () => seriesRule(session, show.seriesTimerId!, resume),
              );
            case RecordingAction.cancelSeries:
              action(
                'close',
                t('series_recording_cancel'),
                () => _cancelRule(
                  page,
                  tv,
                  show.seriesTimerId!,
                  show.name,
                  () => changed(t('series_recording_cancelled')),
                ),
              );
          }
        }
      }
      if (item.channelId case final channel? when channel.isNotEmpty) {
        action(
          'liveTv',
          t('channel_open'),
          () => coming(session, item.channelName ?? '', () => tv.listComing(channel), resume),
        );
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
        ..onTitle = ((entry) => title(session, entry, resume))
        ..onHold = ((entry) => itemMenu(session, entry, resume))
        ..draw();
      head
        ..onMove = (() => stay.stop = head.name ?? stay.stop)
        ..settle();
    }

    /// The server lets go of what is over.
    String explain(Object error) => error is RequestRejected ? t('programme_gone') : problem(error);
    void fail(Object error) {
      final face = add(page.root, 'corner');
      avatar(face, session, session.account);
      final note = add(page.root, 'empty');
      _offer(note, explain(error), t('try_again'));
      note.insertBefore(add(note, 'glyph error'), note.firstChild);
      page.highlight(_lit(note));
      page.press = (key) {
        if (key == Key.back) return dismiss();
        if (key != Key.ok) return;
        note.remove();
        face.remove();
        refresh();
      };
    }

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
    page.press = (key) {
      if (key == Key.back) dismiss();
      if (key == Key.ok) refresh();
    };
    if (stay.item case final item?) {
      draw(item);
      if (stay.similar == null) unawaited(findSimilar());
    }
    if (stay.revision != tv.revision.value) refresh();
  }
}
