part of 'pages.dart';

void _planMark(web.Element element, RecordingPlan? plan) {
  if (plan == null || plan == RecordingPlan.none) {
    element.removeAttribute('data-plan');
  } else {
    element.setAttribute('data-plan', plan.name);
  }
}

void _notice(Page page, String text) {
  page.root.querySelector('.recording-notice')?.remove();
  final status = add(page.root, 'recording-notice type-label', text);
  Timer(delay('noticeDuration'), () => status.remove());
}

/// The server can take a while. Back still works, and a second OK cannot create a second timer.
Future<void> _save(Page page, Future<void> Function() work, Action done) async {
  if (page.saving) return;
  page.saving = true;
  final press = page.press;
  page.press = (key) {
    if (key == Key.back) page.back();
  };
  try {
    await work();
    page.saving = false;
    if (page.active) {
      page.press = press;
      done();
    }
  } on Exception catch (error) {
    page.saving = false;
    if (page.active) {
      page.press = press;
      _notice(page, problem(error));
    }
  }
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

extension ProgrammePages on App {
  void fromBeginning(Session session, Programme show, Action back, Action live) {
    final tv = session.liveTv;
    final page = current!;
    final before = absences;
    bool wanted() => page.active && !away && absences == before;
    BaseItemDto? recording;
    _save(
      page,
      () async {
        recording = await tv.findRunningRecording(show);
        if (recording == null && wanted()) {
          _notice(page, t('recording_starting'));
          recording = await tv.waitForRecording(show, isWanted: wanted);
        }
      },
      () {
        if (!wanted()) return;
        if (recording != null) return watchRecording(session, recording!, back);
        live();
        _notice(current!, t('recording_no_start'));
      },
    );
  }

  void programme(Session session, String id, Action back, {Page? guide}) {
    final tv = session.liveTv;
    late Action refresh;
    Timer? boundary;
    late final Page page;
    final revision = tv.revision.listen((_) {
      if (page.active && !page.saving) refresh();
    });
    late final Backdrop backdrop;
    void dispose() {
      boundary?.cancel();
      revision();
      backdrop.dispose();
    }

    page = guide == null ? open('programme', back) : _overlay(guide, 'programme', onClose: dispose);
    backdrop = Backdrop(page, session);
    final leave = page.leave;
    page.leave = () {
      dispose();
      leave();
    };
    final dismiss = page.back;

    void resume() => programme(session, id, back);
    final content = add(page.root, 'programme-info');
    avatar(add(page.root, 'corner'), session, session.account);
    var at = 0;
    void draw(BaseItemDto item) {
      content.textContent = '';
      backdrop.show(item.backdrop ?? item.wide);
      final copy = add(content, 'copy');
      final station = add(copy, 'programme-channel type-label');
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
      add(copy, 'heading', item.name);
      final show = Programme.of(item);
      final now = tv.now();
      boundary?.cancel();
      if (show != null) {
        if (episodeOf(show) case final episode?) add(copy, 'type-heading', episode);
        if (!show.isOverAt(now)) {
          final next = show.isOnAt(now) ? show.end : show.start;
          boundary = Timer(next.difference(now), () {
            if (page.active && !page.saving) refresh();
          });
        }
      }
      final facts = add(copy, 'programme-facts type-small');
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
      if (item.overview?.isNotEmpty == true) add(copy, 'overview', plainText(item.overview!));
      final line = add(content, 'actions');
      final buttons = <({web.HTMLElement button, Action press})>[];
      void action(String icon, String label, Action press) {
        final button = add(line, 'button');
        add(button, 'glyph $icon');
        button.appendChild(web.Text(label));
        buttons.add((button: button, press: press));
      }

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
      void focus() {
        at = at.clamp(0, buttons.length - 1);
        final button = buttons[at].button;
        page.select(button);
        final over = button.offsetLeft + button.offsetWidth - line.clientWidth;
        line.style.transform = 'translateX(-${over > 0 ? over : 0}px)';
      }

      page.press = (key) {
        if (key == Key.back) return dismiss();
        if (key == Key.ok) return buttons[at].press();
        if (key == Key.left || key == Key.right) {
          at += key == Key.left ? -1 : 1;
          focus();
        }
      };
      focus();
    }

    refresh = () {
      late BaseItemDto item;
      _save(page, () async {
        item = await tv.getProgramme(id);
      }, () => draw(item));
    };
    page.press = (key) {
      if (key == Key.back) dismiss();
      if (key == Key.ok) refresh();
    };
    refresh();
  }
}
