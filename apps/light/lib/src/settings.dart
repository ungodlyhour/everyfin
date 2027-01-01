part of 'pages.dart';

extension Preferences on App {
  void settings(Session session, Action back) => _Settings(this, session, back).show();
}

/// Settings about one thing, and what that is.
typedef _Group = ({String? title, List<_Option> options});
typedef _Groups = List<_Group> Function(_PlayingOptions panel);

_Group _group(List<_Option> options, {String? title}) => (title: title, options: options);

/// Fills what stands above the settings of a page.
typedef _Head = void Function(web.HTMLElement head);

/// A page of settings, and how it stands in the list of them. The [head] goes up with the settings, and what is [still]
/// stays.
typedef _Subject = ({String name, String icon, _Groups groups, _Head? head, _Head? still});

/// Settings under each other, each group on a card of its own: OptionList on cards in the client.
class _SettingSheet {
  _SettingSheet(this.page, Session session, this.pane, this.groups, {this.head, this.still, this.at = 0}) {
    panel = _PlayingOptions(page, session, page.root, draw);
    draw();
  }

  final Page page;
  final web.HTMLElement pane;
  final _Groups groups;
  final _Head? head, still;
  late final _PlayingOptions panel;
  late web.HTMLElement _window, _sheet;
  List<({_Option option, web.HTMLElement element})> _rows = [];

  /// Which row the remote is on, or would come to.
  int at;

  /// Whether the remote is here, and not on the names beside it.
  bool isLit = false;
  bool get isEmpty => _rows.isEmpty;

  void draw() {
    if (!page.active) return;
    panel.session.updateReading();
    final held = _rows.elementAtOrNull(at)?.option.name;
    pane.textContent = '';
    if (still case final still?) still(add(pane, 'setting-head'));
    _window = add(pane, 'setting-window');
    _sheet = add(_window, 'setting-sheet');
    if (head case final head?) head(add(_sheet, 'setting-head'));
    _rows = [];
    for (final (:title, :options) in groups(panel)) {
      if (options.isEmpty) continue;
      if (title != null) add(_sheet, 'setting-title type-small', title);
      final card = add(_sheet, title == null ? 'setting-card plain' : 'setting-card');
      for (final option in options) {
        _rows.add((option: option, element: _optionRow(card, option, style: 'button setting')));
      }
    }
    if (_rows.isEmpty) return;
    _tuckChosen(_rows.map((row) => row.element));
    // A choice can bring rows above this one, or take them away.
    final same = _rows.indexWhere((row) => row.option.name == held);
    at = same < 0 ? at.clamp(0, _rows.length - 1) : same;
    if (isLit) _light();
  }

  void enter() {
    isLit = true;
    if (!isEmpty) _light();
  }

  void leave() => isLit = false;

  /// The row stays near the middle. On the first one, what is above it is in sight if it can be.
  void _light() {
    final row = _rows[at].element;
    page.select(row);
    final room = _window.clientHeight - size('cardsFoot');
    final top = row.offsetTop + (row.offsetParent! as web.HTMLElement).offsetTop;
    final wanted = at == 0 ? top + row.offsetHeight - room : top + row.offsetHeight ~/ 2 - room ~/ 2;
    final most = _sheet.offsetHeight - _window.clientHeight;
    _sheet.style.transform = 'translateY(-${most > 0 ? wanted.clamp(0, most) : 0}px)';
  }

  void press(Key key) {
    if (key == Key.up || key == Key.down) {
      final next = at + (key == Key.up ? -1 : 1);
      if (next < 0 || next >= _rows.length) return;
      at = next;
      _light();
    } else if (key == Key.ok && !isEmpty) {
      _rows[at].option.choose();
      if (!panel.open && page.active) draw();
    }
  }
}

/// The names of the pages at the left, with the one that is highlighted beside them: SettingsView in the client. What a
/// page leads to is a page by itself.
class _Settings {
  _Settings(this.app, this.session, this.back);
  final App app;
  final Session session;
  final Action back;
  PersonPreferences get person => session.preferences;
  Profile get profile => session.profile;
  DevicePreferences get device => app.platform.device;
  late final _requests = _RequestSettings(this);
  late final arrangement = LibraryArrangement(client: session.client, profile: profile);

  /// The page that is open, and the row there that the remote is on. None while it is on the names. Whoever comes back from
  /// a page by itself finds both as they were.
  int subject = 0;
  int? row;
  String? _speed;
  String? _server;

  List<List<_Subject>> _subjects() {
    _Subject page(String name, String icon, _Groups groups, {String? title, _Head? head, _Head? still}) => (
      name: name,
      icon: icon,
      groups: groups,
      head: still != null ? head : head ?? (parent) => add(parent, 'type-title', name),
      still: still,
    );
    return [
      [page(t('profile'), 'person', _profile, head: _face)],
      [
        page(t('home'), 'home', _home),
        page(t('display'), 'display', _display),
        page(t('screensaver'), 'screensaver', _saver),
      ],
      [
        page(t('playback'), 'play', _playback),
        page(t('subtitles'), 'subtitles', _subtitles, still: _example),
        page(t('music'), 'music', (panel) => [_group(panel.musicRows)]),
      ],
      [if (_requests.isThere) _requests.subject, page(t('server'), 'server', _connection, head: _place)],
      [page("${t('about')} $appName", 'info', _help, head: _about)],
    ];
  }

  void show() {
    final page = app.open('settings', back);
    if (session.usesSimpleHome) add(page.root, 'settings-title type-title', t('settings'));
    final window = add(page.root, 'setting-names');
    final list = add(window, 'setting-list');
    final pane = add(page.root, 'setting-pane');
    final names = <web.HTMLElement>[];
    final subjects = <_Subject>[];
    for (final group in _subjects()) {
      for (final (index, each) in group.indexed) {
        final isApart = index == 0 && names.isNotEmpty;
        final name = add(list, isApart ? 'button setting-name apart' : 'button setting-name');
        add(name, 'glyph ${each.icon}');
        add(name, '', each.name);
        names.add(name);
        subjects.add(each);
      }
    }
    var place = subject;
    // All of them fit on a TV, but for one with everything larger.
    final hidden = list.offsetHeight + size('cardsFoot') - window.clientHeight;
    void light() {
      final name = names[place];
      page.select(name);
      final wanted = name.offsetTop + name.offsetHeight ~/ 2 - window.clientHeight ~/ 2;
      list.style.transform = 'translateY(-${hidden > 0 ? wanted.clamp(0, hidden) : 0}px)';
    }

    Timer? calm;
    late _SettingSheet sheet;
    void open() {
      calm?.cancel();
      names[subject].classList.remove('open');
      if (place != subject) row = null;
      subject = place;
      names[subject].classList.add('open');
      final (:groups, :head, :still, icon: _, name: _) = subjects[subject];
      sheet = _SettingSheet(page, session, pane, groups, head: head, still: still, at: row ?? 0);
    }

    void enter() {
      if (place != subject) open();
      if (sheet.isEmpty) return;
      sheet.enter();
      row = sheet.at;
    }

    open();
    void redraw(Object? _) => sheet.panel.open ? null : sheet.draw();
    final stops = [
      session.debugInformation.until.listen(redraw),
      session.plugin.offer(PluginFeature.simple).listen(redraw),
      session.plugin.offer(PluginFeature.care).listen(redraw),
    ];
    page.leave = () {
      calm?.cancel();
      for (final stop in stops) {
        stop();
      }
    };
    light();
    if (row != null) enter();
    page.press = (key) {
      if (sheet.panel.open) return sheet.panel.press(key);
      if (page.handleBar(key)) return;
      if (row != null) {
        if (key == Key.back || key == Key.left) {
          row = null;
          sheet.leave();
          return light();
        }
        // Whatever it leads to comes back to this row.
        if (key == Key.ok) row = sheet.at;
        sheet.press(key);
        if (sheet.isEmpty) {
          row = null;
          light();
        }
        return;
      }
      if (key == Key.back) return back();
      if (key == Key.up && place == 0) return page.upToMusic();
      if (key == Key.right || key == Key.ok) return enter();
      final next = place + (key == Key.up ? -1 : 1);
      if (key != Key.up && key != Key.down || next >= names.length) return;
      place = next;
      light();
      // Whoever goes through the names sees each page once they stay there.
      calm?.cancel();
      calm = Timer(delay('namesCalm'), () {
        if (page.active) open();
      });
    };
  }

  /// What a page leads to stands by itself, in the middle.
  void _alone(String title, Action previous, _Groups groups, {String? text, int at = 0}) {
    final page = app.open('settings alone', previous);
    avatar(add(page.root, 'corner'), session, session.account);
    final sheet = _SettingSheet(
      page,
      session,
      add(page.root, 'setting-pane'),
      groups,
      still: (parent) {
        add(parent, 'type-title', title);
        if (text != null) add(parent, 'setting-text type-body', text);
      },
      at: at,
    );
    if (sheet.isEmpty) add(sheet.pane, 'type-heading', t('library_empty'));
    sheet.enter();
    page.press = (key) {
      if (sheet.panel.open) return sheet.panel.press(key);
      if (key == Key.back) return previous();
      sheet.press(key);
    };
  }

  void _face(web.HTMLElement parent) {
    parent.classList.add('profile');
    avatar(parent, session, session.account);
    final words = add(parent, '');
    add(words, 'type-title', session.account.userName);
    add(words, 'type-small', session.account.serverName);
  }

  List<_Group> _profile(_PlayingOptions panel) => [
    _group([
      if (profile.canChange) _option(t('password_change'), () => _password(elsewhere: false), leadsOn: true),
    ], title: t('profile_own')),
    _group([
      _option(t('manage_people'), () => app.people(show), detail: t('manage_people_about'), leadsOn: true),
      if (app.accounts.all.value.length > 1) panel.flag(t('ask_who'), device.isAskingWho),
    ], title: t('this_device')),
    _group([
      _option(
        t('approve_device'),
        () => app._approve(session, show),
        detail: t('approve_device_detail'),
        leadsOn: true,
      ),
      if (profile.canChange)
        _option(
          t('sign_out_elsewhere'),
          () => _password(elsewhere: true),
          detail: t('sign_out_elsewhere_about'),
          leadsOn: true,
        ),
    ], title: t('profile_elsewhere')),
    _group([
      _option(t('sign_out'), () {
        final account = app.accounts.find(session.account.id);
        if (account != null) app._checked(account, show, () => app.begin(signOut: true));
      }),
    ]),
  ];

  void _password({required bool elsewhere}) {
    final title = elsewhere ? t('sign_out_elsewhere') : t('password_change');
    final form = app.menu('credentials', title, show);
    final current = form.input(t('password_current'), secret: true);
    final next = elsewhere ? null : form.input(t('password_new'), secret: true);
    final confirm = elsewhere ? null : form.input(t('password_repeat'), secret: true);
    form.page.onHide = show;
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
        if (result == PasswordAnswer.accepted) return app._tell(elsewhere ? t('done') : t('password_changed'), show);
        current.value = '';
        form.message.textContent = t('password_wrong');
        form.select(0);
      });
    });
  }

  static String _describeTypeface(Typeface typeface) => switch (typeface) {
    Typeface.ordinary => t('typeface_ordinary'),
    Typeface.readable => t('typeface_readable'),
  };

  static String _percent(int level) => t('percent', {'number': level});

  List<_Group> _display(_PlayingOptions panel) => [
    _group([
      _option(
        t('display_size'),
        () => panel.choose(t('display_size'), displayZoom.choices(person.zoom.value), person.zoom.value, _percent, (
          level,
        ) {
          person.zoom.value = level;
          show();
        }),
        chosen: _percent(person.zoom.value),
        leadsOn: true,
      ),
      _option(
        t('typeface'),
        () => panel.choose(t('typeface'), Typeface.values, person.typeface.value, _describeTypeface, (typeface) async {
          person.typeface.value = typeface;
          final page = panel.page;
          await write(typeface);
          if (page.active) show();
        }),
        chosen: _describeTypeface(person.typeface.value),
        leadsOn: true,
      ),
    ], title: t('display_text')),
    _group([
      panel.setting(
        t('clock_format'),
        person.reading.clock,
        ClockFormat.values,
        (format) => format == ClockFormat.automatic
            ? t('as_on_device')
            : formatTime(app.platform.clock.now(), is24Hour: format == ClockFormat.hours24),
      ),
      panel.setting(
        t('date_format'),
        person.reading.dates,
        DateOrder.values,
        (order) =>
            order == DateOrder.automatic ? t('as_on_device') : formatDate(app.platform.clock.now(), order: order),
      ),
      panel.flag(t('clock_shown'), person.hasClock),
    ], title: t('display_time')),
    _group([
      panel.flag(t('backdrops'), person.hasBackdrops, about: t('backdrops_about')),
      panel.flag(t('file_badges'), person.hasFileBadges, about: t('file_badges_about')),
    ], title: t('display_titles')),
    _group([
      panel.flag(t('episode_pictures'), profile.showsEpisodePictures, about: t('episode_pictures_about')),
    ], title: t('episodes')),
  ];

  List<_Group> _home(_PlayingOptions panel) => [
    _group(_simpleOptions(this)),
    _group([
      _option(
        t('home_rows'),
        () => _alone(t('home_rows'), show, _homeRows, text: t('home_rows_text')),
        detail: t('home_rows_about'),
        leadsOn: true,
      ),
      panel.flag(t('home_suggestions'), person.hasSuggestions, about: t('home_suggestions_about')),
      if (profile.canChange)
        panel.flag(t('latest_hides_watched'), profile.configured('HidePlayedInLatest', initial: true)),
    ], title: t('home_screen')),
    _group([
      panel.flag(t('home_merged'), person.isNextUpMerged),
      panel.setting(t('next_up_days'), person.nextUpDays, [
        30,
        90,
        180,
        365,
        0,
      ], (days) => days == 0 ? t('next_up_always') : t('next_up_within', {'time': plural('days', days)})),
      panel.flag(t('next_up_rewatching'), person.isRewatching, about: t('next_up_rewatching_about')),
    ], title: t('home_going_on')),
    _group([
      _option(t('libraries_arrange'), _libraries, detail: t('libraries_detail'), leadsOn: true),
      if (profile.canChange)
        _option(t('libraries_combine'), _combine, detail: t('libraries_combine_about'), leadsOn: true),
    ], title: t('libraries')),
  ];

  List<_Group> _homeRows(_PlayingOptions panel) {
    final home = session.home;
    return [
      _group([
        for (final row in home.rows.all)
          if (row case HomeSlot(index: final slot))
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
              chosen: describeHomeSection(home.sectionIn(slot)),
              leadsOn: true,
            )
          else if (row is RequestsRow)
            _option(
              t('your_requests'),
              () => _moveRequests(panel, row),
              chosen: person.hasHomeRequests.value ? t('on') : t('off'),
              leadsOn: true,
            ),
      ]),
    ];
  }

  /// Offers every place under a row with something in it.
  void _moveRequests(_PlayingOptions panel, RequestsRow row) {
    final Home(:rows, :sectionIn) = session.home;
    final enabled = person.hasHomeRequests;
    void move(HomeRow? under) {
      rows.move(row, under: under);
      enabled.value = true;
    }

    String? nameOf(HomeRow other) => switch (other) {
      RequestsRow() => null,
      PinnedRow(:final name) => name,
      HomeSlot(:final index) => switch (sectionIn(index)) {
        HomeSection.none => null,
        final section => describeHomeSection(section),
      },
    };
    panel.menu(t('your_requests'), [
      _option(t('home_place_top'), () => move(null)),
      for (final other in rows.all)
        if (nameOf(other) case final name?) _option(t('home_place', {'row': name}), () => move(other)),
      _option(enabled.value ? t('off') : t('on'), () => enabled.value = !enabled.value),
    ]);
  }

  void _combine() => app.load(
    arrangement.getFolders,
    (folders) => _alone(
      t('libraries_combine'),
      show,
      (panel) => [
        _group([for (final folder in folders) panel.flag(folder.name, arrangement.isGrouped(folder))]),
      ],
      text: t('libraries_combine_text'),
    ),
    show,
  );

  void _libraries() => app.load(arrangement.getLibraries, (all) {
    final libraries = all.toList();
    var index = 0;
    void list() => _alone(
      t('libraries_arrange'),
      show,
      (panel) => [
        _group([
          for (final (i, library) in libraries.indexed)
            _option(library.name ?? '', () {
              index = i;
              _alone(
                library.name ?? '',
                list,
                (panel) => [_group(_library(panel, library, libraries, (i) => index = i))],
              );
            }, leadsOn: true),
        ]),
      ],
      at: index,
    );
    list();
  }, show);

  List<_Option> _library(
    _PlayingOptions panel,
    BaseItemDto library,
    List<BaseItemDto> libraries,
    void Function(int) onMove,
  ) {
    final sections = LibrarySection.of(library);
    return [
      if (profile.canChange) ...[
        if (libraries.length > 1)
          _option(
            t('move'),
            () => panel.choose(t('move'), libraries, library, (v) => v.name ?? '', (place) {
              final index = libraries.indexOf(place);
              libraries.remove(library);
              libraries.insert(index, library);
              arrangement.saveOrder(libraries);
              onMove(index);
            }),
            detail: t('library_move_about'),
            leadsOn: true,
          ),
        panel.flag(t('library_hide'), arrangement.isHidden(library)),
        if (hasNews(library)) panel.flag(t('library_leave_out'), arrangement.isLeftOut(library)),
      ],
      if (sections.length > 1 && library.collectionType != CollectionType.music)
        panel.setting(t('library_start'), profile.custom(LibrarySection.startSettingFor(library)), [
          '',
          for (final section in sections.skip(1)) section.stored,
        ], (value) => describeSection(sections.where((s) => s.stored == value).firstOrNull ?? sections.first, library)),
    ];
  }

  final _names = <String, String>{};
  _Option _language(_PlayingOptions panel, Observable<String?> setting, {required bool audio}) {
    final title = audio ? t('audio_language') : t('subtitle_language');
    String name(String? value) => value == null || value.isEmpty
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
      chosen: name(setting.value),
      leadsOn: true,
    );
  }

  List<_Group> _playback(_PlayingOptions panel) {
    final qualities = [Quality.best, Quality.automatic, ...qualitySteps.map(Quality.upTo)];
    return [
      _group([
        if (profile.policy?.enableVideoPlaybackTranscoding != false) ...[
          panel.setting(t('quality_home'), device.quality, qualities, describeQuality),
          panel.setting(t('quality_away'), device.qualityAway, qualities, describeQuality),
        ],
      ], title: t('quality')),
      _group([
        if (profile.canChange) panel.flag(t('autoplay'), profile.isAutoplayOn),
        panel.flag(t('offer_next'), person.isNextOffered, about: t('offer_next_about')),
        panel.setting(
          t('ask_still_watching'),
          person.stillWatching,
          StillWatchingLimit.values,
          (limit) => limit == StillWatchingLimit.never
              ? t('never')
              : t('after_time', {'time': plural('minutes', limit.duration.inMinutes)}),
          about: t('ask_still_watching_about'),
        ),
      ], title: t('next_episode')),
      _group([
        if (profile.canChange) ...[
          _language(panel, profile.audioLanguage, audio: true),
          panel.flag(t('play_default_audio'), profile.isDefaultAudioPlayed, about: t('play_default_audio_about')),
          panel.flag(t('remember_audio'), profile.isAudioRemembered),
        ],
      ], title: t('audio')),
      _group([
        panel.flag(t('cinema_mode'), person.isCinemaModeOn, about: t('cinema_mode_about')),
        _option(
          t('skipping'),
          () => _alone(t('skipping'), show, _skipping),
          detail: t('skipping_about'),
          leadsOn: true,
        ),
        for (final (label, setting) in [
          (t('skip_back'), profile.skipBackSetting),
          (t('skip_forward'), profile.skipForwardSetting),
        ])
          panel.setting(label, setting, [
            for (final seconds in [5, 10, 15, 20, 25, 30]) '${seconds * 1000}',
          ], (value) => plural('seconds', (int.tryParse(value) ?? 0) ~/ 1000)),
      ], title: t('playback_skipping')),
      _group([
        panel.flag(
          t('pause_step_back'),
          person.isSteppingBack,
          about: t('pause_step_back_about', {'time': plural('seconds', pauseStepBacks.last.back.inSeconds)}),
        ),
        panel.setting(t('resume_step_back'), person.resumeStepBack, [
          0,
          5,
          10,
          30,
        ], (seconds) => seconds == 0 ? t('off') : plural('seconds', seconds)),
      ], title: t('playback_resuming')),
    ];
  }

  List<_Group> _skipping(_PlayingOptions panel) => [
    _group([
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
  ];

  /// A small screen with a line of subtitles, just as they will be on the large one.
  void _example(web.HTMLElement parent) {
    add(parent, 'type-title', t('subtitles'));
    final screen = add(add(parent, 'subtitle-example'), '');
    _Captions(screen, person).show(SubtitleText(main: SubtitleWords.read(t('subtitle_example'))));
  }

  List<_Group> _subtitles(_PlayingOptions panel) => [
    _group([
      if (profile.canChange) ...[
        panel.setting(t('subtitle_mode'), profile.subtitleMode, [
          for (final mode in SubtitleChoice.values) mode.value,
        ], (mode) => describeSubtitleMode(SubtitleChoice.of(mode))),
        _language(panel, profile.subtitleLanguage, audio: false),
        panel.flag(t('remember_subtitles'), profile.areSubtitlesRemembered),
      ],
    ], title: t('subtitles_when')),
    _group(panel.subtitleRows(), title: t('subtitles_look')),
    _group([
      if (profile.policy?.enableVideoPlaybackTranscoding != false)
        panel.setting(
          t('drawn_in_subtitles'),
          device.drawnInSubtitles,
          DrawnInSubtitles.values,
          describeDrawnIn,
          about: t('drawn_in_subtitles_about'),
        ),
    ], title: t('from_server')),
  ];

  List<_Group> _saver(_PlayingOptions panel) {
    final kind = device.screensaver.value;
    return [
      _group([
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
        ),
        if (kind != ScreensaverKind.off)
          panel.setting(t('screensaver_after'), device.screensaverMinutes, [
            1,
            2,
            5,
            10,
            20,
            30,
          ], (minutes) => plural('minutes', minutes)),
        if (kind == ScreensaverKind.pictures || kind == ScreensaverKind.clock)
          panel.setting(t('brightness'), device.screensaverBrightness, [100, 60, 30], (value) => '$value %'),
      ]),
      _group([
        if (kind == ScreensaverKind.pictures) ...[
          panel.setting(t('screensaver_every'), device.screensaverSeconds, [
            10,
            30,
            60,
            300,
          ], (seconds) => seconds < 60 ? plural('seconds', seconds) : plural('minutes', seconds ~/ 60)),
          panel.flag(t('screensaver_all_ages'), device.isScreensaverForAllAges, about: t('screensaver_all_ages_about')),
        ],
      ], title: t('pictures')),
      _group([if (kind != ScreensaverKind.off) _option(t('screensaver_now'), app.saver.rest)]),
    ];
  }

  /// Which version it has, and how it is reached.
  void _place(web.HTMLElement parent) {
    add(parent, 'type-title', session.account.serverName);
    final facts = add(parent, 'type-small', _server ?? '\u{A0}');
    if (_server == null) unawaited(_askServer(facts));
  }

  Future<void> _askServer(web.HTMLElement facts) async {
    try {
      final info = await session.client.system.getPublicSystemInfo();
      final isAtHome = await session.connection.isAtHome();
      _server = [
        t('server_version', {'version': info.version ?? ''}),
        isAtHome ? t('server_at_home') : t('server_away'),
      ].join(' · ');
      facts.textContent = _server;
    } on Exception catch (error) {
      facts.textContent = problem(error);
    }
  }

  List<_Group> _connection(_PlayingOptions panel) {
    final addresses = app.accounts.addressesOf(session.account.serverId)!;
    final all = addresses.all.value;
    return [
      _group([
        _option(
          t('speed'),
          () => app.load(session.connection.measureSpeed, (measured) {
            _speed = measured == null ? t('error_server_unreachable') : formatBitrate(measured);
            show();
          }, show),
          detail: t('speed_measure'),
          chosen: _speed,
        ),
        for (final address in all)
          _option(
            all.length == 1 ? t('server_address') : '$address',
            () {},
            detail: switch (address) {
              _ when all.length == 1 => '$address',
              _ when address == addresses.address => t('address_in_use'),
              _ when isHomeAddress(address) => t('address_at_home'),
              _ => t('address_away'),
            },
          ),
      ], title: t('server_connection')),
    ];
  }

  void _about(web.HTMLElement parent) {
    const source = String.fromEnvironment('SOURCE');
    final hasHdr = session.platform.playing.capabilities.hdr.isNotEmpty;
    add(parent, 'type-title', appName);
    add(parent, 'type-small', t('about_version', {'version': version, 'name': t('device_on_tv')}));
    add(parent, 'type-small', hasHdr ? t('about_hdr', {'kinds': 'HDR10'}) : t('no_hdr'));
    final both = add(parent, 'about-text');
    add(both, 'type-body', t('about_text', {'app': appName, 'address': source}));
    paintCode(add(both, 'qr', null, 'canvas') as web.HTMLCanvasElement, 'https://$source');
    add(parent, 'tmdb-logo');
    add(parent, 'type-small', t('about_tmdb'));
  }

  List<_Group> _help(_PlayingOptions panel) => [
    _group([
      if (session.debugInformation.until.value case final DateTime end)
        _option(
          t('debug_until', {'time': formatDateTime(end)}),
          session.debugInformation.turnOff,
          detail: t('debug_off_here'),
        ),
      _option(
        t('report_send'),
        () => app.load(
          session.report,
          (file) => _read(file == null ? t('report_refused') : t('report_sent'), show, (page) {
            add(page, 'type-body', file == null ? t('report_refused_detail') : t('report_sent_detail', {'file': file}));
          }),
          show,
        ),
        detail: t('report_send_detail'),
      ),
    ], title: t('about_help')),
    _group([
      _option(t('privacy'), _privacy, detail: _privacyAddress, leadsOn: true),
      _option(
        t('licences'),
        () => app.load(_findLicences, _licences, show),
        detail: t('licences_detail'),
        leadsOn: true,
      ),
    ], title: t('about_papers')),
  ];

  static const _privacyAddress = String.fromEnvironment('PRIVACY');

  void _privacy() => _read(t('privacy'), show, (page) {
    final both = add(page, 'about-text');
    add(both, 'type-body', t('privacy_text', {'app': appName, 'address': _privacyAddress}));
    paintCode(add(both, 'qr', null, 'canvas') as web.HTMLCanvasElement, 'https://$_privacyAddress');
  });

  /// Nobody needs them for anything else, so they are in a file of their own.
  Future<List<_Licence>> _findLicences() async {
    if (_allLicences == null) {
      final script = web.document.createElement('script') as web.HTMLScriptElement..src = 'licences.js';
      final loaded = Completer<void>();
      script
        ..onload = ((web.Event _) => loaded.complete()).toJS
        ..onerror = ((web.Event _) => loaded.completeError(const FormatException('No licences'))).toJS;
      web.document.head!.appendChild(script);
      await loaded.future;
    }
    return _allLicences!.toDart;
  }

  void _licences(List<_Licence> licences, {int at = 0}) => _alone(
    t('licences'),
    show,
    (panel) => [
      _group([
        for (final (index, licence) in licences.indexed)
          _option(
            licence.name,
            () => _read(licence.name, () => _licences(licences, at: index), (page) {
              add(page, 'type-small licence', licence.text);
            }),
            leadsOn: true,
          ),
      ]),
    ],
    at: at,
  );

  /// Words by themselves. Up and Down go through what doesn't fit on the screen.
  void _read(String title, Action previous, void Function(web.HTMLElement page) write) {
    final page = app.open('settings alone', previous);
    final pane = add(page.root, 'setting-pane');
    add(add(pane, 'setting-head'), 'type-title', title);
    final window = add(pane, 'setting-window');
    final sheet = add(window, 'setting-sheet');
    write(sheet);
    var offset = 0;
    page.press = (key) {
      if (key == Key.back) return previous();
      if (key != Key.up && key != Key.down) return;
      final most = max(0, sheet.offsetHeight - window.clientHeight);
      offset = (offset + (key == Key.up ? -1 : 1) * window.clientHeight ~/ 2).clamp(0, most);
      sheet.style.transform = 'translateY(-${offset}px)';
    };
  }
}

extension type _Licence(JSObject _) implements JSObject {
  external String get name;
  external String get text;
}

@JS('licences')
external JSArray<_Licence>? get _allLicences;
