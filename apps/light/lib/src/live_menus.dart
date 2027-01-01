part of 'pages.dart';

/// A side panel leaves the guide and the playing channel in place.
class _LiveOptions extends _Options {
  _LiveOptions(this.live) : super(live.page, 'live-options');
  final _LivePage live;
  bool submitting = false;
  Timer? timeout;
  web.HTMLElement? notice;

  void dispose() {
    timeout?.cancel();
    clear();
  }

  Future<void> submit(Future<void> Function() work, {String? done}) async {
    if (submitting) return;
    submitting = true;
    try {
      await work();
    } on Exception catch (error) {
      done = _explain(error);
    } finally {
      submitting = false;
    }
    if (!live.page.active || done == null) return;
    timeout?.cancel();
    notice?.remove();
    notice = add(live.page.root, 'live-notice type-label', done);
    timeout = Timer(delay('noticeDuration'), () => notice?.remove());
  }

  void favorite(BaseItemDto item, bool wanted) => submit(() async {
    final data = await live.session.library.setFavorite(item.id!, isFavorite: wanted);
    if (!live.page.active) return;
    final strip = live.strip;
    if (strip != null && strip.channel.id == item.id) {
      strip.favorite = data.isFavorite == true;
      strip.draw();
    }
    live.guide.reloadChannels();
  });

  List<_Choice> recordings(Programme programme) {
    final tv = live.session.liveTv;
    final choices = recordingActions(programme, now: live.now, canRecord: tv.canRecord);
    void confirmStop() {
      show(t('recording_stop_question'), [
        (name: t('cancel'), on: false, choose: () {}),
        (
          name: t('recording_stop'),
          on: false,
          choose: () => submit(() => tv.cancelTimer(programme.timerId!), done: t('recording_stopped')),
        ),
      ]);
    }

    return [
      if (choices.contains(RecordingAction.record))
        (
          name: t('record'),
          on: false,
          choose: () => submit(
            () => tv.record(programme.id),
            done: programme.isOnAt(live.now) ? t('recording_started') : t('recording_planned'),
          ),
        ),
      if (choices.contains(RecordingAction.stop)) (name: t('recording_stop'), on: false, choose: confirmStop),
      if (choices.contains(RecordingAction.cancel))
        (
          name: t('recording_cancel'),
          on: false,
          choose: () => submit(() async {
            final timer = await tv.getTimer(programme.timerId!);
            if (timer.status == RecordingStatus.inProgress) {
              if (live.page.active) confirmStop();
            } else {
              await tv.cancelTimer(programme.timerId!);
            }
          }),
        ),
      if (choices.contains(RecordingAction.recordSeries))
        (
          name: t('record_series'),
          on: false,
          choose: () => submit(() => tv.recordSeries(programme.id), done: t('series_recording_planned')),
        ),
    ];
  }

  @override
  void closed() {
    live.listing?.draw();
    if (live.listing == null) live.strip?.show(select: live.strip?.button);
  }
}

extension _GuideSettings on _LivePage {
  void guideSettings([int focus = 0]) {
    final settings = session.liveTv.settings;
    final rows = <_Choice>[];
    void flag(Observable<bool> setting, String label) {
      final index = rows.length;
      rows.add((
        name: label,
        on: setting.value,
        choose: () {
          setting.value = !setting.value;
          guideSettings(index);
        },
      ));
    }

    void choice<T>(Observable<T> setting, String label, Map<T, String> names) {
      final index = rows.length;
      void again() => guideSettings(index);
      rows.add((
        name: '$label    ${names[setting.value] ?? names.values.first}',
        on: false,
        choose: () {
          options.show(label, [
            for (final entry in names.entries)
              (
                name: entry.value,
                on: (setting.value ?? names.keys.first) == entry.key,
                choose: () {
                  setting.value = entry.key;
                  again();
                },
              ),
          ], onBack: again);
        },
      ));
    }

    choice(settings.order, t('channel_order'), {
      ChannelOrder.number: t('channel_order_number'),
      ChannelOrder.recent: t('channel_order_recent'),
    });
    flag(settings.hasFavoritesFirst, t('channel_favorites_first'));
    flag(settings.isColored, t('guide_colors'));
    flag(settings.isLiveShown, t('guide_badge_live'));
    flag(settings.isNewShown, t('guide_badge_new'));
    flag(settings.isPremiereShown, t('guide_badge_premiere'));
    flag(settings.isRepeatShown, t('guide_badge_repeat'));
    flag(settings.isHdShown, t('guide_badge_hd'));
    choice(settings.landing, t('live_tv_opens_on'), {for (final tab in session.liveTv.tabs) tab: tab.label});
    options.show(t('guide_settings'), rows, focus: focus);
  }
}
