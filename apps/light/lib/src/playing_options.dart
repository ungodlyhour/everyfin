part of 'pages.dart';

/// A row in a menu or on a page of settings, as `Option` in the client. At its end stands what is [chosen], a switch that
/// is on or off, or an arrow where something opens.
typedef _Option = ({
  String name,
  Action choose,
  String? detail,
  String? icon,
  void Function(web.HTMLElement row)? picture,
  String? chosen,
  bool? isOn,
  bool leadsOn,
});

_Option _option(
  String name,
  Action choose, {
  String? detail,
  String? icon,
  void Function(web.HTMLElement row)? picture,
  String? chosen,
  bool? isOn,
  bool leadsOn = false,
}) => (
  name: name,
  choose: choose,
  detail: detail,
  icon: icon,
  picture: picture,
  chosen: chosen,
  isOn: isOn,
  leadsOn: leadsOn,
);

/// A button with a sign before its words.
web.HTMLElement _signed(web.Element parent, String style, String? icon, String label) {
  final button = add(parent, style);
  if (icon != null) add(button, 'glyph $icon');
  return button..appendChild(web.Text(label));
}

web.HTMLElement _optionRow(web.Element parent, _Option option, {String style = 'button'}) {
  final row = add(parent, style);
  option.picture?.call(row);
  if (option.icon case final icon?) add(row, 'glyph $icon');
  final words = add(row, 'option-words');
  add(words, 'option-label', option.name);
  if (option.detail case final detail?) add(words, 'option-detail type-small', detail);
  if (option.chosen case final chosen?) add(row, 'option-chosen type-small', chosen);
  if (option.isOn case final isOn?) add(row, isOn ? 'flag on' : 'flag');
  if (option.leadsOn) add(row, 'glyph chevron');
  return row;
}

/// What is chosen goes below the name where that would not keep its line.
void _tuckChosen(Iterable<web.HTMLElement> rows) {
  final crowded = [
    for (final row in rows)
      if (row.querySelector('.option-chosen') case final chosen?)
        if (row.querySelector('.option-label') case final label? when label.scrollWidth > label.clientWidth)
          (row: row, chosen: chosen),
  ];
  for (final (:row, :chosen) in crowded) {
    final words = row.querySelector('.option-words')!;
    final detail = words.querySelector('.option-detail') ?? add(words, 'option-detail type-small');
    detail.textContent = [
      chosen.textContent!,
      detail.textContent!,
    ].where((part) => part.isNotEmpty).join('\u{A0} · \u{A0}');
    chosen.remove();
    row.classList.add('crowded');
  }
}

/// Nested panels keep the position that opened each one. A change of title
/// cancels the entire stack, including any choice about the old file.
class _PlayingOptions extends _Options {
  _PlayingOptions(Page page, this.session, this.parent, this.done, {String style = ''})
    : super(page, 'library-options $style');

  @override
  final web.HTMLElement parent;
  final Session session;
  final Action done;
  QueuePlayer get player => session.player;
  Playback get playback => session.playback;
  PersonPreferences get person => session.preferences;
  web.HTMLElement? _offset;
  bool get adjusting => _offset != null;
  @override
  void highlight(web.HTMLElement row) => page.highlight(row);
  @override
  void closed() => done();

  void menu(String title, List<_Option> options, {int focus = 0, Action? onBack}) {
    show(
      title,
      [
        for (final (index, option) in options.indexed)
          (
            name: option.name,
            on: false,
            choose: () {
              option.choose();
              if (open) back ??= () => menu(title, options, focus: index, onBack: onBack);
            },
          ),
      ],
      focus: focus,
      onBack: onBack,
      look: (i) => options[i],
    );
  }

  void choose<T>(String title, Iterable<T> values, T current, String Function(T) describe, void Function(T) change) =>
      show(title, [
        for (final value in values) (name: describe(value), on: current == value, choose: () => change(value)),
      ]);

  _Option setting<T>(
    String name,
    Observable<T> setting,
    Iterable<T> values,
    String Function(T) describe, {
    String? icon,
    String? about,
  }) => _option(
    name,
    () => choose(name, values, setting.value, describe, (v) => setting.value = v),
    detail: about,
    chosen: describe(setting.value),
    leadsOn: true,
    icon: icon,
  );

  _Option flag(String name, Observable<bool> setting, {String? icon, String? about}) =>
      _option(name, () => setting.value = !setting.value, detail: about, isOn: setting.value, icon: icon);

  /// The same in a menu of many things, where it stands below the name.
  _Option wish(String name, Observable<bool> setting, {String? icon}) =>
      _option(name, () => setting.value = !setting.value, detail: setting.value ? t('on') : t('off'), icon: icon);

  _Option get sleep => _option(
    t('sleep_timer'),
    () {
      final sleep = player.sleep;
      show(t('sleep_timer'), [
        (name: t('off'), on: sleep.plan.value == null, choose: sleep.cancel),
        for (final time in sleepTimes)
          (name: plural('minutes', time.inMinutes), on: false, choose: () => sleep.stopIn(time)),
        if (playback.state.value.item case final item? when !playback.state.value.isLive)
          (name: describeSleepEnd(item), on: sleep.plan.value is SleepAfterThis, choose: sleep.stopAfterThis),
      ]);
    },
    detail: sleepDescription(player) ?? t('off'),
    icon: 'sleep',
  );

  void chapters() {
    final chapters = player.chapters.value;
    final here = chapters.indexAt(playback.place);
    show(t('chapters'), [
      for (final (index, chapter) in chapters.indexed)
        (name: chapter.name, on: here == index, choose: () => player.seekTo(chapter.start)),
    ], detail: (i) => formatClock(chapters[i].start));
  }

  void speed() => choose(
    t('speed'),
    session.platform.playing.capabilities.speeds,
    playback.state.value.speed,
    describeSpeed,
    player.setSpeed,
  );

  /// Everything else about the video or the channel that plays. What is not beside this menu comes [first].
  void more({List<_Option> first = const []}) {
    final state = playback.state.value;
    final queue = player.queue.state.value;
    final versions = state.item?.mediaSources.where((v) => v.id != null).toList() ?? [];
    final capabilities = session.platform.playing.capabilities;
    final shift = playback.subtitleOffset.value;
    String delivery(Delivery? way) => switch (way) {
      null => t('automatic'),
      Delivery.original => t('info_original'),
      Delivery.repackaged => t('info_repackaged'),
      Delivery.converted => t('music_converted'),
    };
    String repeat(RepeatMode mode) => switch (mode) {
      RepeatMode.repeatOne => t('repeat_this'),
      RepeatMode.repeatAll => t('repeat_queue'),
      _ => t('off'),
    };
    menu(t('more'), [
      ...first,
      if (state.item case final item? when item.overview?.isNotEmpty == true)
        _option(t('about_title'), () => story(item), icon: 'info'),
      if (!state.isLive && queue.entries.length > 1)
        _option(
          t('queue'),
          () => show(t('queue'), [
            for (final entry in queue.entries)
              (name: entry.item.name ?? '', on: entry == queue.current, choose: () => player.goTo(entry)),
          ], detail: (i) => queue.entries[i].item.episodeCode),
          icon: 'playlist',
          detail: t('queue_position', {'number': queue.index + 1, 'count': queue.entries.length}),
        ),
      if (versions.length > 1)
        _option(
          t('version'),
          () => show(t('version'), [
            for (final v in versions)
              (name: v.name ?? v.id!, on: state.source?.id == v.id, choose: () => player.selectVersion(v.id!)),
          ]),
          icon: 'movie',
          detail: state.source?.name,
        ),
      if (session.profile.policy?.enableVideoPlaybackTranscoding != false)
        _option(
          t('quality'),
          () => choose<Quality>(
            t('quality'),
            [
              Quality.best,
              Quality.automatic,
              for (final step in listQualities(
                chosen: state.custom == null ? state.maxBitrate : null,
                fileBitrate: state.source?.bitrate,
              ))
                Quality.upTo(step),
              if (person.customQuality.value case final custom?) Quality.custom(custom),
            ],
            state.quality,
            describeQuality,
            player.setQuality,
          ),
          detail: describeQuality(state.quality),
          icon: 'quality',
        ),
      if (capabilities.speeds.length > 1 && player.canSetSpeed)
        _option(t('speed'), speed, detail: describeSpeed(state.speed), icon: 'speed'),
      if (capabilities.pictureShapes.length > 1)
        _option(
          t('picture_size'),
          () => show(t('picture_size'), _pictureShapes(session)),
          detail: _pictureShapes(session).where((shape) => shape.on).firstOrNull?.name,
          icon: 'aspectRatio',
        ),
      _option(
        t('subtitle_look'),
        () => subtitles(timing: playback.canShiftSubtitles),
        detail: shift == Duration.zero ? null : describeSubtitleOffset(shift),
        icon: 'subtitles',
      ),
      if (!state.isLive)
        _option(
          t('repeat'),
          () => choose(
            t('repeat'),
            [RepeatMode.repeatNone, RepeatMode.repeatOne, RepeatMode.repeatAll],
            queue.repeat,
            repeat,
            player.queue.setRepeat,
          ),
          detail: repeat(queue.repeat),
          icon: 'repeat',
        ),
      sleep,
      _option(t('play_on'), () => unawaited(sendOn()), icon: 'cast'),
      _option(t('switch_person'), page.app.lock, icon: 'switchPerson', detail: session.account.userName),
      if (session.canGoUnnoted) wish(t('unnoted'), player.isUnnoted, icon: 'visibilityOff'),
      if (player.deliveries.isNotEmpty)
        _option(
          t('how_played'),
          () => choose<Delivery?>(
            t('how_played'),
            [null, ...player.deliveries],
            playback.chosenDelivery,
            delivery,
            player.selectDelivery,
          ),
          detail: delivery(playback.chosenDelivery),
          icon: 'server',
        ),
      wish(t('playback_info'), person.isInfoShown, icon: 'statistics'),
    ]);
  }

  Future<void> sendOn() => page.app.othersFor(session).open();

  void story(BaseItemDto item) {
    show(t('about_title'), [(name: item.overview!, on: false, choose: more)]);
    root!.classList.add('story');
  }

  void musicSettings() => menu(t('music_settings'), musicRows);

  List<_Option> get musicRows => [
    if (session.profile.policy?.enableAudioPlaybackTranscoding != false)
      setting(t('music_quality'), session.platform.device.musicQuality, [
        Quality.best,
        Quality.automatic,
        ...musicQualitySteps.map(Quality.upTo),
      ], describeQuality),
    flag(t('lyrics_shown'), person.isShowingLyrics),
  ];

  void subtitles({bool timing = false}) => menu(t('subtitle_look'), subtitleRows(timing: timing));
  List<_Option> subtitleRows({bool timing = false}) => [
    if (timing)
      _option(
        t('subtitle_timing'),
        () {
          show(t('subtitle_timing'), [
            (name: describeSubtitleOffset(playback.subtitleOffset.value), on: false, choose: () {}),
          ], detail: (_) => t('subtitle_timing_help'));
          _offset = lines[0].querySelector('.option-label') as web.HTMLElement;
        },
        detail: describeSubtitleOffset(playback.subtitleOffset.value),
        icon: 'schedule',
      ),
    setting(t('subtitle_size'), person.subtitleSize, subtitleSizeChoices, (size) => '$size %'),
    setting(t('subtitle_color'), person.subtitleColor, SubtitleColor.values, describeSubtitleColor),
    setting(t('subtitle_background'), person.subtitleBackground, SubtitleBackground.values, describeSubtitleBackground),
    setting(t('subtitle_edge'), person.subtitleEdge, SubtitleEdge.values, describeSubtitleEdge),
    flag(t('subtitle_bold'), person.isSubtitleBold),
    setting(t('subtitle_position'), person.subtitleHeight, subtitleHeightChoices, describeSubtitleHeight),
  ];

  @override
  void press(Key key) => adjusting && (key == Key.left || key == Key.right) ? _shift(key) : super.press(key);

  void _shift(Key key) {
    final step = page.app.isKeyHeld ? heldSubtitleStep : subtitleStep;
    playback.setSubtitleOffset(playback.subtitleOffset.value + (key == Key.left ? step : -step));
    _offset!.textContent = describeSubtitleOffset(playback.subtitleOffset.value);
  }

  @override
  void clear() {
    _offset = null;
    super.clear();
  }
}
