part of 'pages.dart';

List<Programme> _programmes(Iterable<TimerInfoDto> timers) => timers.map(Programme.ofTimer).nonNulls.toList();

/// The same rows serve the full schedule, a single series and the programmes on a channel.
class _Schedule {
  _Schedule(
    this.page,
    this.session, {
    this.shows = const [],
    this.rules = const [],
    this.items,
    this.channel,
    int index = 0,
  }) {
    this.index = index.clamp(0, count - 1);
  }

  final Page page;
  final Session session;
  final List<Programme> shows;
  final List<SeriesTimerInfoDto> rules;
  final PagedList<BaseItemDto>? items;

  /// The one that all of them are on, which the rows do not say again then.
  final BaseItemDto? channel;
  late int index;
  int get count => items?.total ?? (rules.isEmpty ? shows.length : rules.length);
  final rows = Window<web.HTMLElement>();
  late final track = add(add(page.root, 'agenda'), 'track');
  late final step = rules.isEmpty ? size('programmeRow') : size('ruleHeight') + size('rowExtra');
  late final height = heightOf('canvas') - size('topBar') - size('navHeight') - size('icon');

  Programme? _at(int i) {
    if (items == null) return shows[i];
    final item = items![i];
    return item == null ? null : Programme.of(item);
  }

  web.HTMLElement _row(int i) {
    final row = add(track, 'planned');
    row.style.top = '${i * step}px';
    row.style.height = '${step - size(rules.isEmpty ? 'lineInset' : 'gridTop')}px';
    if (rules.isNotEmpty) {
      final rule = rules[i];
      final art = add(row, 'cover');
      if (rule.wide case final pictureArt?) {
        picture(art, pictureArt, session, pixels(size('rulePicture')), pixels(size('ruleHeight')));
      } else {
        add(art, 'glyph recordSeries');
      }
      final words = add(row, 'what');
      add(words, 'type-label', rule.name);
      add(words, 'type-small', describeSeriesRule(rule));
      return row;
    }
    final show = _at(i);
    if (show == null) {
      final item = items![i];
      add(row, 'type-label', item?.name ?? (items!.failure == null ? '' : t('try_again')));
      return row;
    }
    final when = add(row, 'when');
    final before = i == 0 ? null : _at(i - 1);
    final tv = session.liveTv;
    if (before == null || dayOf(before.start) != dayOf(show.start)) {
      add(when, 'type-small accent', describeDay(show.start.toLocal(), today: tv.now()));
    }
    add(when, 'type-label', formatSpan(show.start, show.end));
    final what = add(row, 'what');
    add(what, 'type-label', show.name);
    final detail = add(what, 'type-small');
    if (badgeOf(show, tv.settings) case final badge?) add(detail, 'accent', '$badge   ', 'span');
    detail.appendChild(web.Text(episodeOf(show) ?? formatRuntime(show.end.difference(show.start))));
    if (show.plan != RecordingPlan.none) _planMark(add(row, 'plan'), show.plan);
    if (channel != null) return row;
    final logo = add(row, 'schedule-logo');
    if (show.channelLogo case final art?) {
      picture(logo, art, session, pixels(size('rulePicture')), pixels(size('navHeight')));
    } else {
      logo.textContent = show.channelName ?? '';
    }
    return row;
  }

  void draw({bool select = true, bool reload = false}) {
    if (reload) rows.clear((row) => row.remove());
    final strip = Strip(count: count, step: step, extent: height, focus: index);
    rows.show(strip.kept, _row, (row) => row.remove());
    track.style.transform = 'translateY(-${strip.offset}px)';
    if (select) page.select(rows[index]);
  }

  void jump(int by) => _move(by * (height ~/ step));

  void _move(int by) {
    index = (index + by).clamp(0, count - 1);
    draw();
    if (items != null) unawaited(items!.visit(index));
  }

  void open(Action resume) {
    if (rules.isNotEmpty) return page.app.seriesRule(session, rules[index].id!, resume);
    if (items case final list?) {
      final item = list[index];
      if (item == null) {
        unawaited(list.retry(index));
        return;
      }
      return page.app.title(session, item, resume);
    }
    final show = shows[index];
    if (!show.isSetByHand) return page.app.programme(session, show.id, resume);
    if (session.liveTv.canRecord) unawaited(_OnTv(page, session, resume)._openOptions(show.timerId!));
  }

  /// What can be done with it. A rule has a page for that.
  void hold(Action resume) {
    if (items?[index] case final item?) return page.app.itemMenu(session, item, resume);
    if (shows.isEmpty || shows[index].isSetByHand) return open(resume);
    _OnTv(page, session, resume).openShow(shows[index]);
  }

  void press(Key key, Action resume) {
    if (key == Key.ok) return open(resume);
    if (key == Key.up && index == 0) return page.upToMusic();
    if (key == Key.up || key == Key.down) _move(key == Key.up ? -1 : 1);
  }
}

extension SchedulePages on App {
  void coming(Session session, String name, PagedList<BaseItemDto> Function() find, Action back, {int at = 0}) {
    final items = find();
    load(
      () async {
        await items.visit(at);
        if (items.failure case final error?) throw error;
        return items.total;
      },
      (total) {
        final page = open('coming-list', back);
        _corner(page, session);
        add(page.root, 'list-name type-title', name);
        if (total == 0) {
          add(page.root, 'empty', t('programmes_empty'));
          return;
        }
        final list = _Schedule(page, session, items: items, index: at)..draw();
        void resume() => coming(session, name, find, back, at: list.index);
        page.resume = resume;
        page.leave = items.revision.listen((_) {
          if (page.active) list.draw(reload: true);
        });
        page.onChannel = list.jump;
        page.hold = () => list.hold(resume);
        page.press = (key) => key == Key.back ? back() : list.press(key, resume);
      },
      back,
    );
  }

  void seriesRule(Session session, String id, Action back, {_OnTv? over, int at = 0, int? timer}) {
    final tv = session.liveTv;
    Future<(SeriesTimerInfoDto, List<TimerInfoDto>)> find() =>
        _both(tv.getSeriesRule(id), tv.getSchedule(seriesTimerId: id));
    void show((SeriesTimerInfoDto, List<TimerInfoDto>) found) {
      final (rule, timers) = found;
      late final Action stop;
      final page = over == null ? open('rule', back) : _overlay(over.page, 'rule covering', onClose: () => stop());
      _corner(page, session);
      add(page.root, 'list-name type-title', rule.name);
      final shows = _programmes(timers);
      final schedule = shows.isEmpty ? null : _Schedule(page, session, shows: shows, index: timer ?? 0);
      if (schedule == null) add(page.root, 'agenda type-body', t('rule_nothing_planned'));
      final panel = add(page.root, 'rule-options');
      var onList = (timer != null || !tv.canRecord) && schedule != null;
      page.resume = () => seriesRule(session, id, back, at: at, timer: onList ? schedule?.index : null);
      void resume() {
        if (over == null) return page.resume();
        timer = onList ? schedule?.index : null;
        unawaited(
          _hold(page, find).then((latest) {
            if (latest == null) return;
            page.back();
            show(latest);
          }),
        );
      }

      // What lies over this page changes it as well.
      stop = over == null ? () {} : tv.revision.listen((_) => page.whenInFront(resume));
      final leave = page.leave;
      page.leave = () {
        stop();
        leave();
      };
      final onTv = _OnTv(page, session, resume, live: over?.live);
      final choices = <({web.HTMLElement button, Action press})>[];
      void change(String key, Object value) {
        _save(page, () => tv.saveSeriesRule(id, key, value), over == null ? resume : () {});
      }

      void option<T extends Object>(String key, String label, T value, List<T> values, String Function(T) describe) {
        final button = add(panel, 'rule-option');
        add(button, 'type-label', label);
        add(button, 'type-small', describe(value));
        choices.add((
          button: button,
          press: () {
            if (key == 'SkipEpisodesInLibrary') return change(key, value != true);
            _pick(page, label, value, values, describe, (v) => change(key, v));
          },
        ));
      }

      option('RecordNewOnly', t('rule_episodes'), rule.recordNewOnly ?? false, [
        true,
        false,
      ], (v) => describeEpisodes(isNewOnly: v));
      if (tv.canRecord)
        option('SkipEpisodesInLibrary', t('rule_skip_library'), rule.skipEpisodesInLibrary ?? false, [
          true,
          false,
        ], (v) => v ? t('on') : t('off'));
      option('RecordAnyChannel', t('channel'), rule.recordAnyChannel ?? false, [
        false,
        true,
      ], (v) => describeRuleChannel(rule, isAny: v));
      option('RecordAnyTime', t('rule_time'), rule.recordAnyTime ?? false, [
        false,
        true,
      ], (v) => describeRuleTime(rule, isAny: v));
      if (tv.canRecord) {
        final count = rule.keepUpTo ?? 0;
        option(
          'KeepUpTo',
          t('rule_keep'),
          count,
          {...episodeLimits, count}.toList()..sort(),
          (n) => n == 0 ? t('rule_keep_all') : plural('episode_count', n),
        );
        for (final (key, label) in _paddingOptions) {
          final seconds = (rule.json[key] as num?)?.toInt() ?? 0;
          option(key, label, seconds, _seconds(seconds), _duration);
        }
        final button = add(panel, 'button rule-option');
        add(button, 'glyph close');
        button.appendChild(web.Text(t('series_recording_cancel')));
        choices.add((button: button, press: () => _cancelRule(page, tv, id, rule.name ?? '', page.back)));
      }
      void draw() {
        schedule?.draw(select: onList);
        if (!onList && tv.canRecord) page.select(choices[at].button);
      }

      page.press = (key) {
        if (key == Key.back) return page.back();
        if (onList) {
          if (key == Key.ok && over != null) return onTv.openDetails(shows[schedule!.index]);
          if (key != Key.left || !tv.canRecord) return schedule!.press(key, resume);
          onList = false;
        } else if (tv.canRecord) {
          if (key == Key.ok) return choices[at].press();
          if (key == Key.right && schedule != null) onList = true;
          if (key == Key.up && at == 0) return page.upToMusic();
          if (key == Key.up || key == Key.down) at = (at + (key == Key.up ? -1 : 1)).clamp(0, choices.length - 1);
        }
        draw();
      };
      draw();
    }

    if (over == null) return unawaited(load(find, show, back));
    unawaited(_hold(over.page, find).then((found) => found == null ? null : show(found)));
  }
}

void _pick<T>(Page page, String label, T value, List<T> options, String Function(T) describe, void Function(T) change) {
  final chosen = options.indexOf(value);
  _Drawer(page).ask(
    label,
    [for (final choice in options) _option(describe(choice), () => choice == value ? null : change(choice))],
    chosen: {chosen},
    focus: chosen,
  );
}

List<(String, String)> get _paddingOptions => [
  ('PrePaddingSeconds', t('recording_start_early')),
  ('PostPaddingSeconds', t('recording_stop_late')),
];
List<int> _seconds(int seconds) =>
    {for (final n in recordingMinutes) n * Duration.secondsPerMinute, seconds}.toList()..sort();
String _duration(int seconds) =>
    seconds == 0 ? t('recording_on_time') : plural('minutes', seconds ~/ Duration.secondsPerMinute);
