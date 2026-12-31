import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/desk_field.dart';
import '../../components/edges.dart';
import '../../components/ended_by_back.dart';
import '../../components/highlight.dart';
import '../../components/keyboard_room.dart';
import '../../components/kept_page.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/room.dart';
import '../../components/row_list.dart';
import '../../components/setting_list.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/front_screen.dart';
import '../../input/hands.dart';
import '../../input/remote.dart';
import '../../input/tab_stops.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../downloads/download_settings.dart';
import '../music/music_settings.dart';
import '../web_pages.dart';
import 'about_page.dart';
import 'display_page.dart';
import 'home_settings.dart';
import 'language_row.dart';
import 'launcher_page.dart';
import 'playback_settings.dart';
import 'plugin_rows.dart';
import 'profile_page.dart';
import 'requests_page.dart';
import 'screensaver_page.dart';
import 'server_page.dart';
import 'settings_page.dart';
import 'subtitle_settings.dart';

/// A page of settings, how it stands in the list of them, and what the search finds there: the settings themselves, as on
/// the page. Languages have the names given to it.
typedef _Subject = ({
  String name,
  String Function() detail,
  IconData icon,
  Widget page,
  List<SettingGroup> Function(BuildContext context, Map<String, String> names) groups,
});

/// The settings, as pages about one subject each. Where there is room, the page of the subject that is highlighted stands
/// beside the list already. Whoever has something to type with can search all of them.
class SettingsView extends StatefulWidget {
  const SettingsView({super.key, required this.focusNode, this.onSubject, this.selected});

  final String? selected;
  static String? choiceOf(BuildContext context) => context.findAncestorStateOfType<_SettingsViewState>()?._open;

  final void Function(Widget page, String? title)? onSubject;

  final FocusNode focusNode;

  @override
  State<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends State<SettingsView> {
  static const _listWidth = 300.0;
  static const _between = 56.0;

  /// The same where there is less room than on a TV, such as on a tablet that stands upright.
  static const _besideFrom = 740.0;
  static const _smallListWidth = 240.0;
  static const _smallBetween = 32.0;

  /// Whoever goes through the list sees each page once they stay there.
  static const _calm = Duration(milliseconds: 120);

  /// The name of the subject that is open, beside the list where it can be.
  late String? _open = widget.selected;

  /// The one that the highlight is on, until it is open.
  String? _next;
  Timer? _calmDown;

  /// It keeps its highlight when it goes from one form to the other.
  final _list = GlobalKey();
  final _typed = TextEditingController();
  final _field = FocusNode();
  final _side = FocusNode();

  /// Of the page beside the list.
  final _page = FocusScopeNode(debugLabel: 'settings', traversalEdgeBehavior: TraversalEdgeBehavior.parentScope);
  bool _isOnPage = false;

  /// Whether they chose that page, and did not only pass it.
  bool _isChosen = false;
  bool _wasBeside = false;

  /// Whether the page that they were on has no place beside the list any more, and is still to be opened by itself.
  bool _isLeftOver = false;

  /// Whether the page has something for the highlight.
  final _hasRows = Observable(true);

  /// Of the subjects, as they were last.
  late List<String> _names;
  late final List<void Function()> _stops;

  @override
  void initState() {
    super.initState();
    final Session(:plugin, :seerr) = SessionScope.of(context);
    _names = _listNames();
    _stops = [
      plugin.answer.listen((_) => _follow()),
      seerr.isUpToServer.listen((_) => _follow()),
      seerr.state.listen((_) => _follow()),
      _hasRows.listen((hasRows) => !hasRows && _isOnPage ? _goToList() : null),
    ];
  }

  /// The subjects may be others now. In place of a page that has gone comes the one that the highlight is on then, and
  /// whoever was on it is back on the list.
  void _follow() {
    final before = _names;
    _names = _listNames();
    setState(() {
      if (_open case final String open when !_names.contains(open) && before.contains(open)) {
        _open = _names[followHighlight(before.indexOf(open), from: before, to: _names)];
        if (_isOnPage) {
          _goToList();
        }
      }
    });
  }

  List<String> _listNames() => [
    for (final group in _listSubjects())
      for (final subject in group) subject.name,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isBeside = _isBeside;
    if (_wasBeside && !isBeside) {
      _isLeftOver = (_isChosen || _isOnPage) && !_isTyped;
      _isChosen = _isOnPage = false;
    } else if (isBeside && _isLeftOver) {
      _isLeftOver = false;
      _isChosen = true;
    }
    _wasBeside = isBeside;
    // What the page led to may be in front. It is still in its place once they come back from there.
    if (_isLeftOver && (ModalRoute.isCurrentOf(context) ?? true)) {
      _isLeftOver = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openAlone());
    }
  }

  /// Whoever is on a page stays there when a tablet is turned, a window gets smaller, or everything larger.
  void _openAlone() {
    if (mounted && KeptPage.isOpen(context)) {
      unawaited(openSubject(context, _findOpen().page));
    }
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _calmDown?.cancel();
    _typed.dispose();
    _field.dispose();
    _side.dispose();
    _page.dispose();
    super.dispose();
  }

  /// Whoever adds a page puts it where people would look: the person, what they see, what they play, then the server.
  List<List<_Subject>> _listSubjects() {
    final services = ServicesScope.of(context);
    final session = SessionScope.of(context);
    // A page that a server hands out can ask nobody else, so neither another address nor a service for requests. For those
    // the server can ask itself.
    final isServerChosen = services.platform.page?.server == null;
    return [
      [_subject('profile', AppIcons.person, const ProfilePage(), (context, _) => ProfilePage.groupsIn(context))],
      [
        _subject('home', AppIcons.home, const HomeSettings(), (context, _) => HomeSettings.groupsIn(context)),
        _subject('display', AppIcons.display, const DisplayPage(), (context, _) => DisplayPage.groupsIn(context)),
        if (services.platform.needsScreensaver || services.platform.fullScreen != null)
          _subject(
            'screensaver',
            AppIcons.screensaver,
            const ScreensaverPage(),
            (context, _) => ScreensaverPage.groupsIn(context),
          ),
        if (services.platform case WithLaunchers(launchers: final Launchers launchers))
          _subject('launchers', AppIcons.computer, LauncherPage(launchers: launchers), (_, _) => const []),
      ],
      [
        _subject('playback', AppIcons.play, const PlaybackSettings(), PlaybackSettings.groupsIn),
        _subject('subtitles', AppIcons.subtitles, const SubtitleSettings(), SubtitleSettings.groupsIn),
        _subject('music', AppIcons.music, const MusicSettings(), (context, _) => MusicSettings.groupsIn(context)),
        if (session.here != null)
          _subject(
            'downloads',
            AppIcons.download,
            const DownloadSettings(),
            (context, _) => DownloadSettings.groupsIn(context),
          ),
      ],
      [
        if (isServerChosen || session.seerr.isUpToServer.value)
          _subject(
            'requests',
            AppIcons.requests,
            const RequestsPage(),
            (_, _) => const [],
            detail: () => RequestsPage.describe(session),
          ),
        _subject(
          'server',
          AppIcons.server,
          const ServerPage(),
          (context, _) => _serverGroups(context, isServerChosen: isServerChosen),
          detail: () => session.account.serverName,
        ),
      ],
      [
        _subject(
          'about',
          AppIcons.info,
          const AboutPage(),
          (context, _) => AboutPage.groupsIn(context),
          name: '${t('about')} $appTitle',
          detail: () => describeVersion(services),
        ),
      ],
    ];
  }

  static _Subject _subject(
    String key,
    IconData icon,
    Widget page,
    List<SettingGroup> Function(BuildContext context, Map<String, String> names) groups, {
    String? name,
    String Function()? detail,
  }) => (name: name ?? t(key), detail: detail ?? () => t('${key}_detail'), icon: icon, page: page, groups: groups);

  /// They only make sense beside what the server says of itself.
  static List<SettingGroup> _serverGroups(BuildContext context, {required bool isServerChosen}) => [
    SettingGroup([
      for (final key in [
        'speed',
        if (isServerChosen) ...['server_address', 'address_add'],
      ])
        SettingRow(label: t(key), leadsOn: true, onSelect: (context) => openSubject(context, const ServerPage())),
    ]),
    SettingGroup([?keeperRow(context), ?ownPageRow(context)]),
    ...pluginGroups(SessionScope.of(context)),
  ];

  SettingRow _rowTo(_Subject subject, {bool hasDetail = true}) => SettingRow(
    label: subject.name,
    detail: hasDetail ? subject.detail : null,
    icon: subject.icon,
    leadsOn: hasDetail,
    onSelect: (context) => _choose(context, subject),
  );

  bool get _isTyped => _typed.text.trim().isNotEmpty;

  bool get _areKeys => (Hands.of(context)?.inUse.value ?? Hand.keys) == Hand.keys;

  /// Whether pages stand beside the list. On the two halves of a folded phone they do without this one's doing.
  bool get _isBeside =>
      widget.onSubject == null && !Room.of(context).isLow && MediaQuery.widthOf(context) >= _besideFrom;

  _Subject _findOpen() {
    final subjects = _listSubjects().expand((group) => group);
    return subjects.where((subject) => subject.name == _open).firstOrNull ?? subjects.first;
  }

  void _choose(BuildContext context, _Subject subject) {
    _isChosen = _isBeside;
    _show(subject.name);
    if (!_isBeside) {
      unawaited(openSubject(context, subject.page));
    } else if (_areKeys) {
      _goToPage();
      // The second half of a double press is not for the first setting there.
      if (_page.context case final BuildContext page) {
        FrontScreen.noteChange(page, (at) => at == null);
      }
    }
  }

  void _show(String name) {
    _calmDown?.cancel();
    _next = null;
    if (name != _open || _isTyped) {
      _hasRows.value = true;
    }
    setState(() {
      _open = name;
      if (_isBeside) {
        _typed.clear();
      }
    });
  }

  void _onHighlight(String name, {required bool isPointed}) {
    _calmDown?.cancel();
    _next = name;
    if (!isPointed) {
      _calmDown = Timer(_calm, () => _show(name));
    }
  }

  void _goToList() {
    _isChosen = false;
    widget.focusNode.requestFocus();
  }

  void _goToPage() {
    if (_next case final String next) {
      _show(next);
    }
    if (_hasRows.value) {
      _isChosen = true;
      _page.requestFocus();
    }
  }

  bool _onPress(RemotePress press) {
    final isOnList = widget.focusNode.hasFocus;
    switch (press.key) {
      case RemoteKey.right when _isBeside && isOnList:
        _goToPage();
      case RemoteKey.left when _isOnPage:
        _goToList();
      case RemoteKey.up when isOnList && _hasField:
        _field.requestFocus();
      case RemoteKey.down when _field.hasFocus:
        _goBelowField();
      case _:
        return false;
    }
    return true;
  }

  void _goBelowField() => _isBeside && _isTyped ? _goToPage() : widget.focusNode.requestFocus();

  /// A remote has better ways to go to one of ten pages.
  bool get _hasField => ServicesScope.of(context).platform.isNear;

  /// Whoever looks through what was found has typed enough.
  bool _onScroll(ScrollStartNotification scroll) {
    if (scroll.dragDetails != null && Hands.areFingers(context)) {
      _field.unfocus();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => _hasField
      ? AboveKeyboard(
          child: NotificationListener<ScrollStartNotification>(
            onNotification: _onScroll,
            child: Builder(builder: _buildParts),
          ),
        )
      : _buildParts(context);

  Widget _buildParts(BuildContext context) =>
      RemoteArea(canFocus: false, onPress: _onPress, child: _isBeside ? _buildBeside(context) : _buildAlone(context));

  Widget _buildBeside(BuildContext context) {
    final groups = _listSubjects();
    final open = _findOpen();
    final room = Room.of(context);
    return Padding(
      padding: Room.marginsOf(context, inset: OptionRow.inset).copyWith(top: room.isAmple ? room.topBar : room.headTop),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: room.isAmple ? _between : _smallBetween,
        children: [
          SizedBox(
            width: room.isAmple ? _listWidth : _smallListWidth,
            // Tab goes through the field and the list before the page.
            child: RemoteArea(
              focusNode: _side,
              onPress: (_) => false,
              onTab: (press) => goAmongTabStops(_side, press),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  if (_hasField) _buildField(),
                  Expanded(
                    child: EndsAboveFoot(child: _buildList(groups, open: _isTyped ? null : open.name)),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: SettingsPage.width),
                child: _buildPage(open),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<List<_Subject>> groups, {required String? open}) => SettingList.names(
    key: _list,
    focusNode: widget.focusNode,
    open: open,
    onHighlight: _onHighlight,
    groups: [
      for (final group in groups) SettingGroup([for (final subject in group) _rowTo(subject, hasDetail: false)]),
    ],
  );

  Widget _buildPage(_Subject open) {
    Widget build({required bool isLeftByBack}) => EndedByBack(
      isBegun: _isOnPage && isLeftByBack,
      onEnd: _goToList,
      child: FocusScope(
        node: _page,
        onFocusChange: (isOnPage) => setState(() => _isOnPage = isOnPage),
        child: FocusGate(
          isOpen: _isOnPage,
          child: BesideSettings(
            hasRows: _hasRows,
            child: _isTyped
                ? _buildFound(
                    (found) => SettingsPage(
                      title: t('search'),
                      text: found.isEmpty ? _describeNothing() : null,
                      groups: found,
                      search: _typed.text,
                    ),
                  )
                : KeyedSubtree(key: ValueKey(open.name), child: open.page),
          ),
        ),
      ),
    );
    // With the mouse or a finger nobody went from the list to the page.
    return switch (Hands.of(context)) {
      final Hands hands => Observe(hands.inUse, builder: (_, hand) => build(isLeftByBack: hand == Hand.keys)),
      null => build(isLeftByBack: true),
    };
  }

  Widget _buildAlone(BuildContext context) {
    final all = [
      for (final group in _listSubjects()) SettingGroup([for (final subject in group) _rowTo(subject)]),
    ];
    Widget buildList(List<SettingGroup> groups) => SettingList.grouped(
      key: _list,
      focusNode: widget.focusNode,
      groups: groups,
      search: _isTyped ? _typed.text : null,
      open: widget.selected,
    );
    return Container(
      alignment: Alignment.topCenter,
      padding: Room.marginsOf(context).copyWith(top: widget.onSubject == null ? Room.of(context).headTop : 0),
      child: SizedBox(
        width: SettingsPage.width,
        child: EndsAboveFoot(
          child: !_hasField
              ? buildList(all)
              : _buildFound(
                  (found) => ListHead(
                    head: Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 24,
                        children: [
                          _buildField(),
                          if (_isTyped && found.isEmpty)
                            Text(_describeNothing(), style: TextStyles.body.copyWith(color: Palette.textMuted)),
                        ],
                      ),
                    ),
                    child: buildList(_isTyped ? found : all),
                  ),
                ),
        ),
      ),
    );
  }

  String _describeNothing() => t('search_empty', {'term': _typed.text.trim()});

  Widget _buildField() => DeskField(
    controller: _typed,
    label: t('settings_search'),
    hint: t('settings_search'),
    focusNode: _field,
    isAutofocused: false,
    isSearch: true,
    onChanged: (_) => setState(() {}),
    onDone: () => _areKeys && _isTyped ? _goBelowField() : _field.unfocus(),
  );

  Widget _buildFound(Widget Function(List<SettingGroup> found) build) {
    final Services(:preferences, :versions) = ServicesScope.of(context);
    final Session(:profile, preferences: person, :debugInformation) = SessionScope.of(context);
    return LanguageNames(
      isShown: _isTyped,
      settings: [
        profile.audioLanguage,
        profile.subtitleLanguage,
        ...person.otherAudioLanguages,
        ...person.otherSubtitleLanguages,
        ...ProfilePage.observedIn(context),
        preferences.screensaver,
        ?versions?.state,
        debugInformation.until,
      ],
      builder: (context, names) => build(_isTyped ? _find(context, names) : const []),
    );
  }

  /// First the pages whose name has the words that were typed, then their settings under the name of the page they are on:
  /// those whose own name has them, all of a page or a group whose name has them, and last those that say them elsewhere.
  List<SettingGroup> _find(BuildContext context, Map<String, String> names) {
    final subjects = _listSubjects().expand((group) => group).toList();
    final pages = [
      for (final subject in subjects) (name: subject.name, groups: subject.groups(context, names)),
      (name: t('skipping'), groups: PlaybackSettings.skippingIn(context)),
      (name: t('converting'), groups: PlaybackSettings.convertingIn(context)),
    ];
    bool isWanted(Iterable<String> texts) => hasWords(texts, _typed.text);
    final byName = <SettingGroup>[];
    final others = <SettingGroup>[];
    for (final (:name, :groups) in pages) {
      final settings = [
        for (final SettingGroup(:title, :rows) in groups)
          for (final row in rows) (row: row, around: [name, ?title, row.label], detail: row.detail?.call()),
      ];
      final called = [
        for (final (:row, around: _, detail: _) in settings)
          if (isWanted([row.label])) row,
      ];
      final rest = [
        for (final (:row, :around, :detail) in settings)
          if (!called.contains(row) && (isWanted(around) || isWanted([...around, ?detail]))) row,
      ];
      if (called.isNotEmpty) {
        byName.add(SettingGroup([...called, ...rest], title: name));
      } else if (rest.isNotEmpty) {
        others.add(SettingGroup(rest, title: name));
      }
    }
    final named = [
      for (final subject in subjects)
        if (isWanted([subject.name])) _rowTo(subject),
    ];
    return [if (named.isNotEmpty) SettingGroup(named), ...byName, ...others];
  }
}
