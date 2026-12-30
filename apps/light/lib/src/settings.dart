part of 'pages.dart';

extension Preferences on App {
  void settings(Session session, Action back) => _Settings(this, session, back).show();
}

typedef _Rows = List<_Option> Function(_PlayingOptions);

class _Settings {
  _Settings(this.app, this.session, this.back);
  final App app;
  final Session session;
  final Action back;
  PersonPreferences get person => session.preferences;
  Profile get profile => session.profile;
  DevicePreferences get device => app.platform.device;
  late final arrangement = LibraryArrangement(client: session.client, profile: profile);
  late final about = "${t('about')} $appName";
  late final build = t('about_version', {'version': version, 'name': t('device_on_tv')});
  int subject = 0;

  void show() => _list(
    null,
    back,
    (_) => [
      _option(t('profile'), () => _list(t('profile'), show, _profile), icon: 'person', detail: t('profile_detail')),
      _option(t('display'), () => _list(t('display'), show, _display), icon: 'display', detail: t('display_detail')),
      _option(t('home'), () => _list(t('home'), show, _home), icon: 'home', detail: t('home_detail')),
      _option(t('playback'), () => _list(t('playback'), show, _playback), icon: 'play', detail: t('playback_detail')),
      _option(
        t('subtitles'),
        () => _list(t('subtitles'), show, _subtitles),
        icon: 'subtitles',
        detail: t('subtitles_detail'),
      ),
      _option(t('music'), () => _list(t('music'), show, (p) => p.musicRows), icon: 'music', detail: t('music_detail')),
      _option(
        t('screensaver'),
        () => _list(t('screensaver'), show, _saver),
        icon: 'screensaver',
        detail: t('screensaver_detail'),
      ),
      _option(t('server'), () => _server(), icon: 'server', detail: session.account.serverName),
      _option(about, _about, icon: 'star', detail: build),
    ],
    focus: subject,
  );

  void _list(String? title, Action previous, _Rows rows, {int focus = 0}) {
    final main = title == null;
    final page = app.open(main ? 'settings' : 'subject', previous);
    if (!main) {
      avatar(page.root, session, session.account);
      add(page.root, 'subject-name type-title', title);
    }
    final body = add(page.root, 'settings-list');
    final list = add(body, 'setting-rows');
    final step = size(main ? 'settingHeight' : 'optionHeight');
    var at = focus;
    late final _PlayingOptions panel;
    late List<_Option> options;
    final window = Window<web.HTMLElement>();
    void draw() {
      final strip = Strip(count: options.length, step: step, extent: body.clientHeight, focus: at);
      window.show(strip.kept, (i) {
        final option = options[i];
        final row = add(list, 'button setting');
        row.style.top = '${i * step}px';
        if (option.icon case final icon?) add(row, 'glyph $icon');
        add(row, 'option-label', option.name);
        if (option.detail case final text?) add(row, 'option-detail type-small', text);
        return row;
      }, (row) => row.remove());
      list.style.transform = 'translateY(-${strip.offset}px)';
      page.select(window[at]);
    }

    void refresh() {
      if (!page.active) return;
      session.updateReading();
      options = rows(panel);
      if (options.isEmpty) options = [_option(t('library_empty'), previous)];
      window.clear((row) => row.remove());
      at = at.clamp(0, options.length - 1);
      draw();
    }

    panel = _PlayingOptions(page, session, page.root, refresh);
    refresh();
    page.press = (key) {
      if (panel.open) return panel.press(key);
      if (page.handleBar(key)) return;
      if (key == Key.back) {
        return previous();
      }
      if (key == Key.up && at == 0 && main) return page.upToMusic();
      if (key == Key.up || key == Key.down) {
        at = (at + (key == Key.up ? -1 : 1)).clamp(0, options.length - 1);
        draw();
      }
      if (key == Key.ok) {
        if (main) subject = at;
        options[at].choose();
        if (!panel.open && page.active) refresh();
      }
    };
  }

  void _toProfile() => _list(t('profile'), show, _profile);

  List<_Option> _profile(_PlayingOptions panel) => [
    if (profile.canChange) _option(t('password_change'), () => _password(elsewhere: false), icon: 'password'),
    _option(
      t('approve_device'),
      () => app._approve(session, _toProfile),
      icon: 'devices',
      detail: t('approve_device_detail'),
    ),
    _option(t('manage_people'), () => app.people(_toProfile), icon: 'group'),
    if (app.accounts.all.value.length > 1) panel.flag(t('ask_who'), device.isAskingWho, icon: 'switchPerson'),
    if (profile.canChange) _option(t('sign_out_elsewhere'), () => _password(elsewhere: true), icon: 'signOutAll'),
    _option(
      t('sign_out'),
      () {
        final account = app.accounts.find(session.account.id);
        if (account != null) app._checked(account, _toProfile, () => app.begin(signOut: true));
      },
      icon: 'signOut',
      detail: session.account.userName,
    ),
  ];

  void _password({required bool elsewhere}) {
    final title = elsewhere ? t('sign_out_elsewhere') : t('password_change');
    final form = app.menu('credentials', title, _toProfile);
    final current = form.input(t('password_current'), secret: true);
    final next = elsewhere ? null : form.input(t('password_new'), secret: true);
    final confirm = elsewhere ? null : form.input(t('password_repeat'), secret: true);
    form.page.onHide = _toProfile;
    form.button(title, () {
      if ((next ?? current).value.isEmpty) {
        form.message.textContent = t('password_needed');
        form.select(elsewhere ? 0 : 1);
        return;
      }
      if (next?.value != confirm?.value) {
        form.message.textContent = t('password_different');
        form.select(2);
        return;
      }
      form.submit(() async {
        final result = elsewhere
            ? await session.own.signOutElsewhere(password: current.value)
            : await session.own.changePassword(current: current.value, next: next!.value);
        if (!form.page.active) return;
        if (result == PasswordAnswer.accepted)
          return app._tell(elsewhere ? t('done') : t('password_changed'), _toProfile);
        current.value = '';
        form.message.textContent = t('password_wrong');
        form.select(0);
      });
    });
  }

  List<_Option> _display(_PlayingOptions panel) => [
    panel.flag(t('clock_shown'), person.hasClock, icon: 'schedule'),
    panel.flag(t('backdrops'), person.hasBackdrops, icon: 'photo'),
    panel.flag(t('file_badges'), person.hasFileBadges, icon: 'quality'),
    panel.setting(
      t('clock_format'),
      person.reading.clock,
      ClockFormat.values,
      (format) => format == ClockFormat.automatic
          ? t('as_on_device')
          : formatTime(app.platform.clock.now(), is24Hour: format == ClockFormat.hours24),
      icon: 'timer',
    ),
    panel.setting(
      t('date_format'),
      person.reading.dates,
      DateOrder.values,
      (order) => order == DateOrder.automatic ? t('as_on_device') : formatDate(app.platform.clock.now(), order: order),
      icon: 'date',
    ),
    panel.flag(t('episode_pictures'), profile.showsEpisodePictures, icon: 'movie'),
  ];

  void _toHome({int at = 0}) => _list(t('home'), show, _home, focus: at);

  List<_Option> _home(_PlayingOptions panel) => [
    _option(t('home_rows'), () => _list(t('home_rows'), _toHome, _homeRows), icon: 'look'),
    _option(t('libraries'), _libraries, icon: 'folder', detail: t('libraries_detail')),
    panel.setting(
      t('next_up_days'),
      person.nextUpDays,
      [30, 90, 180, 365, 0],
      (days) => days == 0 ? t('next_up_always') : t('next_up_within', {'time': plural('days', days)}),
      icon: 'next',
    ),
    panel.flag(t('home_merged'), person.isNextUpMerged, icon: 'collection'),
    panel.flag(t('home_suggestions'), person.hasSuggestions, icon: 'star'),
    panel.flag(t('next_up_rewatching'), person.isRewatching, icon: 'replay'),
    if (profile.canChange) ...[
      panel.flag(t('latest_hides_watched'), profile.configured('HidePlayedInLatest', initial: true), icon: 'watched'),
      _option(t('libraries_combine'), _combine, icon: 'collection'),
    ],
  ];

  List<_Option> _homeRows(_PlayingOptions panel) {
    final home = session.home;
    return [
      for (final (slot, _) in home.slots.indexed)
        _option(
          t('home_row', {'number': slot + 1}),
          () => panel.choose(
            t('home_row', {'number': slot + 1}),
            HomeSection.values.where(
              (s) =>
                  s == home.sectionIn(slot) ||
                  !s.isLibraries &&
                      s != HomeSection.continueReading &&
                      (!s.isLiveTv || s == HomeSection.onNow && profile.policy?.enableLiveTvAccess == true),
            ),
            home.sectionIn(slot),
            describeHomeSection,
            (value) => home.place(slot, value),
          ),
          detail: describeHomeSection(home.sectionIn(slot)),
        ),
    ];
  }

  void _combine() {
    void again() => _toHome(at: 7);
    app.load(arrangement.getFolders, (folders) {
      _list(
        t('libraries_combine'),
        again,
        (panel) => [for (final folder in folders) panel.flag(folder.name, arrangement.isGrouped(folder))],
      );
    }, again);
  }

  void _libraries() {
    void again() => _toHome(at: 1);
    app.load(arrangement.getLibraries, (all) {
      final libraries = all.toList();
      var index = 0;
      void list() => _list(
        t('libraries'),
        again,
        (panel) => [
          for (final (i, library) in libraries.indexed)
            _option(library.name ?? '', () {
              index = i;
              final sections = LibrarySection.of(library);
              _list(
                library.name ?? '',
                list,
                (panel) => [
                  if (profile.canChange) ...[
                    if (libraries.length > 1)
                      _option(
                        t('move'),
                        () => panel.choose(t('move'), libraries, library, (v) => v.name ?? '', (place) {
                          index = libraries.indexOf(place);
                          libraries.remove(library);
                          libraries.insert(index, library);
                          arrangement.saveOrder(libraries);
                        }),
                        icon: 'move',
                      ),
                    panel.flag(t('library_hide'), arrangement.isHidden(library), icon: 'hidePicture'),
                    if (hasNews(library))
                      panel.flag(t('library_leave_out'), arrangement.isLeftOut(library), icon: 'home'),
                  ],
                  if (sections.length > 1 && library.collectionType != CollectionType.music)
                    panel.setting(
                      t('library_start'),
                      profile.custom(LibrarySection.startSettingFor(library)),
                      ['', for (final section in sections.skip(1)) section.stored],
                      (value) => describeSection(
                        sections.where((s) => s.stored == value).firstOrNull ?? sections.first,
                        library,
                      ),
                      icon: 'look',
                    ),
                ],
              );
            }, icon: 'folder'),
        ],
        focus: index,
      );
      list();
    }, again);
  }

  final _names = <String, String>{};
  _Option _language(_PlayingOptions panel, Observable<String?> setting, {required bool audio}) {
    final title = audio ? t('audio_language') : t('subtitle_language');
    String name(String? value) => value == null
        ? t('no_preference')
        : value == originalLanguage
        ? t('original_language')
        : _names[value] ?? value;
    return _option(
      title,
      () async {
        final page = panel.page;
        panel.show(title, [(name: '…', on: false, choose: () {})]);
        final request = panel.root;
        try {
          final all = await session.languages.getAll(likely: {setting.value});
          if (!page.active || panel.root != request) return;
          for (final language in all) {
            final code = language.threeLetterISOLanguageName!;
            _names[code] = language.displayName ?? code;
          }
          panel.choose<String?>(
            title,
            [null, if (audio) originalLanguage, ..._names.keys],
            setting.value,
            name,
            (v) => setting.value = v,
          );
        } on Exception catch (error) {
          if (page.active && panel.root == request)
            panel.show(title, [(name: problem(error), on: false, choose: () {})]);
        }
      },
      detail: name(setting.value),
      icon: 'language',
    );
  }

  List<_Option> _playback(_PlayingOptions panel) {
    final qualities = [Quality.best, Quality.automatic, ...qualitySteps.map(Quality.upTo)];
    return [
      if (profile.policy?.enableVideoPlaybackTranscoding != false) ...[
        panel.setting(t('quality_home'), device.quality, qualities, describeQuality, icon: 'quality'),
        panel.setting(t('quality_away'), device.qualityAway, qualities, describeQuality, icon: 'quality'),
      ],
      if (profile.canChange) panel.flag(t('autoplay'), profile.isAutoplayOn, icon: 'play'),
      panel.flag(t('offer_next'), person.isNextOffered, icon: 'next'),
      panel.setting(
        t('ask_still_watching'),
        person.stillWatching,
        StillWatchingLimit.values,
        (limit) => limit == StillWatchingLimit.never
            ? t('never')
            : t('after_time', {'time': plural('minutes', limit.duration.inMinutes)}),
        icon: 'visibility',
      ),
      panel.flag(t('cinema_mode'), person.isCinemaModeOn, icon: 'movie'),
      _option(
        t('skipping'),
        () => panel.menu(t('skipping'), [
          for (final type in PersonPreferences.segmentTypes)
            panel.setting(
              describeSegmentType(type),
              person.segmentAction(type),
              [SegmentAction.ask, SegmentAction.skip, SegmentAction.none],
              (action) => switch (action) {
                SegmentAction.ask => t('segment_ask'),
                SegmentAction.skip => t('segment_skip'),
                SegmentAction.none => t('segment_nothing'),
              },
            ),
        ]),
        icon: 'schedule',
      ),
      if (profile.canChange) ...[
        _language(panel, profile.audioLanguage, audio: true),
        panel.flag(t('play_default_audio'), profile.isDefaultAudioPlayed, icon: 'audio'),
        panel.flag(t('remember_audio'), profile.isAudioRemembered, icon: 'audio'),
      ],
      for (final (label, setting) in [
        (t('skip_back'), profile.skipBackSetting),
        (t('skip_forward'), profile.skipForwardSetting),
      ])
        panel.setting(
          label,
          setting,
          [
            for (final seconds in [5, 10, 15, 20, 25, 30]) '${seconds * 1000}',
          ],
          (value) => plural('seconds', (int.tryParse(value) ?? 0) ~/ 1000),
          icon: 'schedule',
        ),
      panel.flag(t('pause_step_back'), person.isSteppingBack, icon: 'pause'),
      panel.setting(
        t('resume_step_back'),
        person.resumeStepBack,
        [0, 5, 10, 30],
        (seconds) => seconds == 0 ? t('off') : plural('seconds', seconds),
        icon: 'replay',
      ),
    ];
  }

  List<_Option> _subtitles(_PlayingOptions panel) => [
    if (profile.canChange) ...[
      panel.setting(
        t('subtitle_mode'),
        profile.subtitleMode,
        [for (final mode in SubtitleChoice.values) mode.value],
        (mode) => describeSubtitleMode(SubtitleChoice.of(mode)),
        icon: 'subtitles',
      ),
      _language(panel, profile.subtitleLanguage, audio: false),
      panel.flag(t('remember_subtitles'), profile.areSubtitlesRemembered, icon: 'replay'),
    ],
    ...panel.subtitleRows(),
    if (profile.policy?.enableVideoPlaybackTranscoding != false)
      panel.setting(
        t('drawn_in_subtitles'),
        device.drawnInSubtitles,
        DrawnInSubtitles.values,
        describeDrawnIn,
        icon: 'server',
      ),
  ];

  List<_Option> _saver(_PlayingOptions panel) => [
    panel.setting(
      t('screensaver_kind'),
      device.screensaver,
      ScreensaverKind.values,
      (kind) => switch (kind) {
        ScreensaverKind.pictures => t('screensaver_pictures'),
        ScreensaverKind.clock => t('screensaver_clock'),
        ScreensaverKind.black => t('screensaver_black'),
        ScreensaverKind.off => t('screensaver_off'),
      },
      icon: 'screensaver',
    ),
    if (device.screensaver.value != ScreensaverKind.off) ...[
      panel.setting(
        t('screensaver_after'),
        device.screensaverMinutes,
        [1, 2, 5, 10, 20, 30],
        (m) => plural('minutes', m),
        icon: 'timer',
      ),
      if (device.screensaver.value != ScreensaverKind.black)
        panel.setting(t('brightness'), device.screensaverBrightness, [100, 60, 30], (v) => '$v %', icon: 'brightness'),
      if (device.screensaver.value == ScreensaverKind.pictures) ...[
        panel.setting(
          t('screensaver_every'),
          device.screensaverSeconds,
          [10, 30, 60, 300],
          (seconds) => seconds < 60 ? plural('seconds', seconds) : plural('minutes', seconds ~/ 60),
          icon: 'slideshow',
        ),
        panel.flag(t('screensaver_all_ages'), device.isScreensaverForAllAges, icon: 'group'),
      ],
      _option(t('screensaver_now'), app.saver.rest, icon: 'play'),
    ],
  ];

  void _server({String? speed}) {
    _list(
      t('server'),
      show,
      (panel) => [
        _option(
          t('speed'),
          () => app.load(
            session.connection.measureSpeed,
            (measured) => _server(speed: measured == null ? t('error_server_unreachable') : formatBitrate(measured)),
            _server,
          ),
          detail: speed ?? t('speed_measure'),
          icon: 'speed',
        ),
        _option(
          t('server_address'),
          () => panel.show(t('server_address'), [
            for (final address in app.accounts.addressesOf(session.account.serverId)!.all.value)
              (name: address.toString(), on: false, choose: () {}),
          ]),
          detail: session.account.serverName,
          icon: 'server',
        ),
      ],
    );
  }

  void _about() {
    final page = app.open('subject', show);
    add(page.root, 'subject-name type-title', about);
    final text = add(page.root, 'settings-list');
    add(text, 'type-heading', build);
    final debug = session.debugInformation;
    final sharing = add(text, '');
    void showDebug(DateTime? end) {
      sharing.textContent = '';
      if (end == null) return;
      add(sharing, 'label', t('debug_until', {'time': formatDateTime(end)}));
      add(sharing, 'button selected', t('debug_off_here'));
    }

    showDebug(debug.until.value);
    page.leave = debug.until.listen(showDebug);
    add(text, 'label', t('about_text', {'app': appName, 'address': const String.fromEnvironment('SOURCE')}));
    add(text, 'label', t('about_tmdb'));
    page.press = (key) {
      if (key == Key.ok && debug.until.value != null) {
        debug.turnOff();
      } else if (key == Key.back || key == Key.ok) {
        show();
      }
    };
  }
}
