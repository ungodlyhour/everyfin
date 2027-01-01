part of 'pages.dart';

extension BroadcastMenus on App {
  /// The menu of something on TV that is shown among other things: showBroadcastMenu in the client. Returns whether
  /// [item] is that.
  bool broadcastMenu(Session session, BaseItemDto item, Action back) {
    final onTv = _OnTv(current!, session, back);
    final show = item.isProgramme ? Programme.of(item) : null;
    if (item.isTvChannel) {
      onTv.openChannel(item);
    } else if (show != null) {
      onTv.openShow(show);
    } else if (item.isRecordingNow && item.timerId != null) {
      unawaited(onTv._openRecording(item.timerId!));
    } else {
      return false;
    }
    return true;
  }
}

/// What can be done with what is on TV, in the order and the words of the client: live_tv_actions there. What leads to
/// another page goes [back] from there. [_onChange] hears of everything that is another way now.
class _OnTv {
  _OnTv(this.page, this.session, this.back, {Action? onChange, this.live}) : _onChange = onChange ?? back;

  final Page page;
  final Session session;
  final Action back;
  final Action _onChange;

  /// The page of Live TV, if [page] is that or lies over it. What is opened from here lies over it as well, because a
  /// channel may be on there.
  final _LivePage? live;
  App get app => page.app;
  LiveTv get tv => session.liveTv;
  bool get _canWatch => session.profile.canPlayMedia;

  _OnTv? get _over => live == null ? null : this;

  void watchLive(Programme show) {
    if (_uncoverLive() case final live?) return live.tune(session.guide.channelOf(show), liveOnly: true);
    app.watchShow(session, show, back, isAsking: false);
  }

  void watchChannel(BaseItemDto channel) {
    if (_uncoverLive() case final live?) return live.tune(channel);
    if (session.usesSimpleHome) return app.title(session, channel, back);
    _LivePage(app.open('live-tv', back), session, fromCard: true).tune(channel);
  }

  /// Takes away what lies over [live], for what is chosen here to come on there. Null if it has a page of its own instead,
  /// because nothing is on there.
  _LivePage? _uncoverLive() {
    final live = this.live;
    if (live == null || page != live.page && live.strip == null) return null;
    for (var over = app.current!; over != live.page; over = app.current!) {
      over.back();
    }
    return live;
  }

  void openDetails(Programme show) => app.programme(session, show.id, back, over: _over);

  void openProgrammes(String channelId) => app.channelPage(session, channelId, back, over: _over);

  void openShow(Programme show) => _ActionMenu(page, show.name).offer(ofShow(show));

  void openChannel(BaseItemDto channel) => _ActionMenu(page, channel.name ?? '').offer(ofChannel(channel));

  /// A recording in the making says little about itself. Its timer knows the programme and the channel.
  Future<void> _openRecording(String timerId) async {
    final timer = await _hold(page, () => tv.getTimer(timerId));
    if (timer == null) return;
    if (Programme.ofTimer(timer) case final show?) openShow(show);
  }

  /// As in the client, More has the whole menu, for what there is no room for here.
  List<_Option> ofOwnChannelPage(BaseItemDto channel) => [
    ...ofOwnChannel(channel),
    if (session.care.canPut(channel)) _option(t('more'), () => openChannel(channel), icon: 'more'),
  ];

  List<_Option> ofShow(Programme show) => [
    ...watching(show),
    ...recording(show),
    _option(t('open_details'), () => openDetails(show), icon: 'info'),
    ?_channelOf(show),
  ];

  /// The same on the page about it.
  List<_Option> ofOwnPage(Programme show) => [...watching(show), ...recording(show), ?_channelOf(show)];

  _Option? _channelOf(Programme show) =>
      show.channelId.isEmpty ? null : _option(t('channel_open'), () => openProgrammes(show.channelId), icon: 'liveTv');

  List<_Option> watching(Programme show) {
    if (!_canWatch || !show.isOnAt(tv.now())) return const [];
    void live() => watchLive(show);
    if (!show.isRecordingAt(tv.now())) return [_option(t('watch'), live, icon: 'play')];
    return [
      _option(t('watch_live'), live, icon: 'play'),
      _option(t('watch_from_start'), () => app.fromBeginning(session, show, back, live), icon: 'replay'),
    ];
  }

  /// Nothing, for those who may not.
  List<_Option> recording(Programme show) => [
    for (final action in recordingActions(show, now: tv.now(), canRecord: tv.canRecord))
      switch (action) {
        RecordingAction.record => _option(
          t('record'),
          () => _change(
            () => tv.record(show.id),
            show.isOnAt(tv.now()) ? t('recording_started') : t('recording_planned'),
          ),
          icon: 'record',
        ),
        RecordingAction.recordSeries => _option(
          t('record_series'),
          () => _change(() => tv.recordSeries(show.id), t('series_recording_planned')),
          icon: 'recordSeries',
        ),
        RecordingAction.stop => _option(t('recording_stop'), () => stop(show.timerId!), icon: 'stop'),
        RecordingAction.cancel => _option(
          t('recording_cancel'),
          () => unawaited(_cancel(show.timerId!)),
          icon: 'close',
        ),
        RecordingAction.options => _option(
          t('recording_options'),
          () => unawaited(_openOptions(show.timerId!)),
          icon: 'timer',
        ),
        RecordingAction.seriesOptions => _option(
          t('series_recording_options'),
          () => app.seriesRule(session, show.seriesTimerId!, back, over: _over),
          icon: 'recordSeries',
        ),
        RecordingAction.cancelSeries => _option(
          t('series_recording_cancel'),
          () => _cancelRule(page, tv, show.seriesTimerId!, show.name, _onChange),
          icon: 'close',
        ),
      },
  ];

  List<_Option> ofChannel(BaseItemDto channel) => [
    ...ofOwnChannel(channel),
    if (session.care.canPut(channel))
      _option(
        t('care_more'),
        () => unawaited(app.openCare(session, back, title: channel, over: live == null ? null : page)),
        icon: 'home',
      ),
    _option(t('channel_programmes'), () => openProgrammes(channel.id!), icon: 'guide'),
  ];

  List<_Option> ofOwnChannel(BaseItemDto channel) => [
    if (_canWatch) _option(t('watch'), () => watchChannel(channel), icon: 'play'),
    _option(
      channel.isFavorite ? t('favorite_remove') : t('favorite_add'),
      () => _change(() => session.library.setFavorite(channel.id!, isFavorite: !channel.isFavorite)),
      icon: channel.isFavorite ? 'favorite' : 'favoriteBorder',
    ),
  ];

  void _change(Future<void> Function() work, [String? done]) => unawaited(_alter(page, work, _onChange, done: done));

  /// Asks first, because what is missed cannot be recorded again.
  void stop(String timerId) => _confirm(
    page,
    t('recording_stop_question'),
    detail: t('recording_stop_detail'),
    yes: t('recording_stop'),
    onYes: () => _change(() => tv.cancelTimer(timerId), t('recording_stopped')),
  );

  /// A recording can begin long before its programme, and nobody is told when it does, so this asks the server whether
  /// there is something to lose.
  Future<void> _cancel(String timerId) async {
    final timer = await _hold(page, () => tv.getTimer(timerId));
    if (timer == null) return;
    if (timer.status == RecordingStatus.inProgress) return stop(timerId);
    _change(() => tv.cancelTimer(timerId), t('recording_cancelled'));
  }

  /// How much earlier to start and how much later to stop. Every choice is saved at once.
  Future<void> _openOptions(String timerId) async {
    final timer = await _hold(page, () => tv.getTimer(timerId));
    if (timer == null) return;
    final drawer = _Ticks(page);
    final latest = {...timer.json};
    late void Function(int focus) offer;

    _Option padding(int index, String key, String label) {
      final seconds = (latest[key] as num?)?.toInt() ?? 0;
      final all = _seconds(seconds);
      Future<void> save(int chosen) async {
        if (chosen != seconds && await _attempt(drawer.page, () => tv.saveTimer(timerId, key, chosen))) {
          latest[key] = chosen;
        }
        if (drawer.page.active) offer(index);
      }

      return _option(
        label,
        () => drawer.ask(
          label,
          [for (final choice in all) _option(_duration(choice), () => unawaited(save(choice)))],
          chosen: {all.indexOf(seconds)},
          focus: all.indexOf(seconds),
          onBack: () => offer(index),
        ),
        chosen: _duration(seconds),
        leadsOn: true,
      );
    }

    offer = (focus) => drawer.ask(timer.name ?? '', [
      for (final (index, (key, label)) in _paddingOptions.indexed) padding(index, key, label),
      _option(t('recording_cancel'), () {
        drawer.page.back();
        unawaited(_cancel(timerId));
      }, icon: 'close'),
    ], focus: focus);
    offer(0);
  }
}

/// Asks before doing what cannot be undone. The remote starts on the first answer, so a yes comes second.
void _confirm(Page page, String question, {required String detail, required String yes, required Action onYes}) =>
    _ask(page, question, detail: detail, answers: [(t('cancel'), () {}), (yes, onYes)]);

void _cancelRule(Page page, LiveTv tv, String id, String name, Action done) => _confirm(
  page,
  t('series_recording_cancel_question', {'name': name}),
  detail: t('series_recording_cancel_detail'),
  yes: t('series_recording_cancel'),
  onYes: () => unawaited(_alter(page, () => tv.cancelSeriesRule(id), done, done: t('series_recording_cancelled'))),
);
