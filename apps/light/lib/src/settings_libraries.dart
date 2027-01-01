part of 'pages.dart';

/// All libraries in their order, hidden ones too, each with what can be set about it: LibrariesPage in the client.
class _LibraryRows {
  _LibraryRows(this._settings, this._libraries);

  final _Settings _settings;
  List<BaseItemDto> _libraries;
  int _index = 0;

  /// How it was before one was lifted. Null while none is being moved.
  List<BaseItemDto>? _before;
  late Page _page;
  late web.HTMLElement _area, _track;
  final _rows = <String, ({web.HTMLElement root, web.HTMLElement note})>{};

  int get _step => size('libraryHeight') + size('rowExtra');
  BaseItemDto get _here => _libraries[_index];

  void show() {
    _page = _settings.app.open('settings alone', _settings.show)
      ..resume = show
      ..press = _press;
    _corner(_page, _settings.session);
    final pane = add(_page.root, 'setting-pane');
    add(add(pane, 'setting-head'), 'type-title', t('libraries'));
    _area = add(pane, 'library-rows');
    _track = add(_area, 'track');
    if (_libraries.isEmpty) {
      add(_track, 'type-heading', t('library_empty'));
      return;
    }

    _rows.clear();
    for (final library in _libraries) {
      _rows[library.id!] = _newRow(library);
    }
    _page.leave = _settings.arrangement.listen(_libraries, _draw);
    _draw();
  }

  ({web.HTMLElement root, web.HTMLElement note}) _newRow(BaseItemDto library) {
    final row = add(_track, 'card entry');
    final cover = add(row, 'cover');
    final (width, height) = (size('libraryWidth'), size('libraryHeight'));
    cover.style
      ..width = '${width}px'
      ..height = '${height}px';
    if (library.wide case final art?) {
      picture(cover, art, _settings.session, pixels(width), pixels(height));
    } else {
      add(cover, 'glyph ${_iconOf(library)}');
    }
    final words = add(row, 'entry-text');
    add(words, 'type-label', library.name);
    return (root: row, note: add(words, 'note type-small'));
  }

  void _draw() {
    for (final (index, library) in _libraries.indexed) {
      final (:root, :note) = _rows[library.id!]!;
      final isLifted = _before != null && index == _index;
      root
        ..style.top = '${index * _step}px'
        ..classList.toggle('lifted', isLifted);
      note.textContent = isLifted ? t('move_help') : _settings._describeLibrary(library) ?? '';
    }
    final end = _libraries.length * _step + 2 * size('titleTop') - _area.clientHeight;
    final offset = ((_index + 0.5) * _step - _area.clientHeight / 2).round().clamp(0, max(0, end));
    _track.style.transform = 'translateY(-${offset}px)';
    _page.select(_rows[_here.id!]!.root);
  }

  void _press(Key key) {
    final before = _before;
    if (before == null && (key == Key.back || _libraries.isEmpty)) return _settings.show();
    switch (key) {
      case Key.back:
        _index = before!.indexOf(_here);
        _libraries = before;
        _before = null;
      case Key.ok when before == null:
        return _open(_here);
      case Key.ok:
        _settings.arrangement.saveOrder(_libraries);
        _before = null;
      case Key.up when _index == 0:
        return before == null ? _page.upToMusic() : null;
      case Key.up:
        _go(-1);
      case Key.down when _index + 1 < _libraries.length:
        _go(1);
      default:
        return;
    }
    _draw();
  }

  /// The one that is being moved comes along.
  void _go(int by) {
    if (_before != null) {
      final lifted = _here;
      _libraries = [..._libraries]
        ..removeAt(_index)
        ..insert(_index + by, lifted);
    }
    _index += by;
  }

  void _open(BaseItemDto library) {
    final _Settings(:arrangement, :profile) = _settings;
    if (!profile.canChange && _settings._tabsOf(library).length < 2) return;
    _settings._alone(
      library.name ?? '',
      show,
      (panel) => [
        _group([
          if (profile.canChange) ...[
            if (_libraries.length > 1)
              _option(t('move'), () {
                _before = _libraries;
                show();
              }, detail: t('library_move_about')),
            panel.flag(t('library_hide'), arrangement.isHidden(library)),
            if (hasNews(library)) panel.flag(t('library_leave_out'), arrangement.isLeftOut(library)),
          ],
          ?_settings._start(panel, library),
        ]),
      ],
    );
  }
}

/// Where each library opens.
extension on _Settings {
  /// By what a setting remembers them by.
  Map<String, String> _tabsOf(BaseItemDto library) => switch (library.collectionType) {
    CollectionType.livetv => {for (final tab in session.liveTv.tabs) tab.id: tab.label},
    CollectionType.homevideos => {for (final tab in describePhotoTabs()) tab.id: tab.label},
    CollectionType.music => describeMusicTabs(),
    _ => {for (final section in LibrarySection.of(library)) section.stored: describeSection(section, library)},
  };

  Observable<String> _startOf(BaseItemDto library) => profile.custom(LibrarySection.startSettingFor(library));

  /// The first one is written as nothing, as in the official apps.
  _Option? _start(_PlayingOptions panel, BaseItemDto library) {
    final tabs = _tabsOf(library);
    if (tabs.length < 2) return null;
    if (library.collectionType != CollectionType.livetv) {
      return panel.setting(t('library_start'), _startOf(library), [
        '',
        ...tabs.keys.skip(1),
      ], (id) => tabs[id] ?? tabs.values.first);
    }

    final landing = session.liveTv.settings.landing;
    final parts = session.liveTv.tabs.toList();
    final now = landing.value ?? parts.first;
    return _option(
      t('library_start'),
      () => panel.choose(t('library_start'), parts, now, (tab) => tab.label, (tab) => landing.value = tab),
      chosen: now.label,
      leadsOn: true,
    );
  }

  String? _describeLibrary(BaseItemDto library) {
    if (arrangement.isHidden(library).value) return t('library_hidden');
    final tabs = _tabsOf(library);
    final start = tabs[_startOf(library).value];
    final said = [
      if (start != null && start != tabs.values.first) t('library_starts_on', {'tab': start}),
      if (arrangement.isLeftOut(library).value) t('library_left_out'),
    ];
    return said.isEmpty ? null : said.join(' · ');
  }
}
