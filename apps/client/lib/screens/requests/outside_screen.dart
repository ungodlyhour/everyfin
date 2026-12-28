import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/button_row.dart';
import '../../components/item_card.dart';
import '../../components/load_view.dart';
import '../../components/outside_gate.dart';
import '../../components/quiet_panel.dart';
import '../../components/request_mark.dart';
import '../../components/room.dart';
import '../../components/section_column.dart';
import '../../components/while_seen.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../details/about_page.dart';
import '../details/details_heading.dart';
import '../details/details_page.dart';
import '../details/person_screen.dart';
import '../details/related_sections.dart';
import '../open_item.dart';
import '../play_item.dart';
import '../settings/requests_page.dart';
import '../shelves_view.dart';
import 'coming_episodes.dart';
import 'missing_around.dart';
import 'request_actions.dart';
import 'request_texts.dart';

/// The page of whatever is not in our library. Makes way for our own page when it is there after all.
class OutsideScreen extends StatefulWidget {
  const OutsideScreen({super.key, required this.item});

  final BaseItemDto item;

  @override
  State<OutsideScreen> createState() => _OutsideScreenState();
}

class _OutsideScreenState extends State<OutsideScreen> {
  late final Session _session = SessionScope.of(context);
  final _reload = Observable(0);
  late final List<void Function()> _stops;

  /// What is on the page.
  OutsideFacts? _facts;

  /// Whether something has changed since then.
  bool _isOld = true;

  /// When the download has ended while the page was open.
  DateTime? _endedAt;
  bool _isMakingWay = false;

  /// Goes up whenever the page asks.
  int _question = 0;
  bool _isAsking = false;

  @override
  void initState() {
    super.initState();
    _stops = [
      _session.requests.revision.listen((_) => _compare()),
      _session.seerr.state.listen((state) => state == SeerrState.on ? _askAgain() : null),
      // It can end long after someone stopped waiting for it. After a no the page may have been behind.
      if (widget.item.type != BaseItemKind.person) _session.requests.acts.listen((_) => _askAgain()),
      ?ServicesScope.of(context).platform.car?.state.listen((_) => setState(() {})),
    ];
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  void _askAgain() {
    _isOld = true;
    _reload.value++;
  }

  void _keepUp() {
    if (_facts case final facts? when _isUnderWay(facts.title)) {
      _askAgain();
    }
  }

  /// Something else may know better by now, such as the menu of a card, or a request that was still on its way when
  /// the page asked.
  void _compare() {
    final shown = _facts?.title;
    if (shown != null &&
        !_isAsking &&
        summarize(shown.normal, shown.in4k).standing != _session.requests.reportOf(widget.item).standing) {
      _askAgain();
    }
  }

  DateTime Function() get _now => ServicesScope.of(context).now;

  bool get _isInFront => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  static Download? _loadingIn(OutsideFacts? facts) => switch (facts?.title.normal) {
    Report(standing: Standing.loading, :final download) => download,
    _ => null,
  };

  static bool _isUnderWay(OutsideTitle title) => title.normal.standing.isUnderWay || title.in4k.standing.isUnderWay;

  Future<OutsideFacts> _loadTitle() async {
    final shown = _facts;
    if (shown != null && !_isOld && !_isUnderWay(shown.title)) {
      return shown;
    }

    final question = ++_question;
    _isAsking = true;
    final OutsideFacts facts;
    try {
      facts = await loadOutside(context, widget.item, shown: shown?.title);
    } finally {
      if (question == _question) {
        _isAsking = false;
      }
    }
    // The page is gone, or has asked again since then.
    if (!mounted || question != _question) {
      return facts;
    }

    if (shown == null) {
      _makeWay(facts.title.inLibrary);
    }
    final hasEnded = _loadingIn(shown)?.canBeOver(_now()) ?? false;
    _endedAt = facts.title.normal.standing == Standing.approved ? (hasEnded ? _now() : _endedAt) : null;
    _isOld = false;
    _facts = facts;
    _compare();
    return facts;
  }

  Future<BaseItemDto> _loadPerson() async {
    final person = await _session.requests.getPerson(widget.item);
    _makeWay(person.isOutside ? null : person);
    return person;
  }

  /// For something of ours, unless someone has gone on already.
  void _makeWay(BaseItemDto? ours) {
    if (ours != null && !_isMakingWay && _isInFront) {
      _isMakingWay = true;
      openItem(context, ours, isReplacing: true);
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: OutsideGate(
      child: widget.item.type == BaseItemKind.person
          ? LoadView(
              load: _loadPerson,
              reloadOn: _reload,
              onFailure: explainOutside,
              builder: (_, person) => _isMakingWay ? const LoadingPanel() : _buildPerson(person),
            )
          : WhileSeen(
              every: titleRefresh,
              onTurn: _keepUp,
              child: LoadView(
                load: _loadTitle,
                reloadOn: _reload,
                onFailure: explainOutside,
                builder: (_, facts) => _isMakingWay ? const LoadingPanel() : _buildTitle(facts),
              ),
            ),
    ),
  );

  Widget _buildPerson(BaseItemDto person) => MissingAround(
    item: person,
    isOnlyRow: true,
    builder: (_, missing) => PersonView(person: person, missing: missing),
  );

  Widget _buildTitle(OutsideFacts facts) {
    final item = facts.title.item;
    return MissingAround(
      item: item,
      isOnlyRow: facts.title.seasons.isEmpty && item.castAndCrew.isEmpty,
      builder: (context, missing) => DetailsPage(
        backdrop: item.backdrop ?? item.wide,
        heading: (node) => DetailsHeading(item: item, focusNode: node),
        canOpenHeading: hasAbout(item),
        noteHeight: _Standing.height,
        note: _Standing(text: _describe(facts), progress: _findDownload(facts.title)?.progress),
        onPlay: () => _onPlay(facts.title),
        actions: _actions(facts),
        sections: [
          ...comingSections(context, _findComing(facts.title)),
          if (facts.title.seasons.isNotEmpty) _seasonSection(facts),
          if (item.castAndCrew.isNotEmpty)
            creditSection(context, id: 'cast', title: t('cast_and_crew'), credits: item.castAndCrew),
          if (missing.isNotEmpty) missingSection(context, missing),
        ],
      ),
    );
  }

  /// What the line is about: the ordinary version, or else the one in 4K.
  static Download? _findDownload(OutsideTitle title) => title.inLibrary == null
      ? [
          for (final Report(:standing, :download) in [title.normal, title.in4k])
            if (standing == Standing.loading) download,
        ].firstOrNull
      : null;

  /// The same with what is new of a title that is there in part. What nobody wants any more can still be loading.
  static Download? _findComing(OutsideTitle title) => title.inLibrary == null
      ? [
          for (final Report(:standing, :isThere, :download) in [title.normal, title.in4k])
            if (standing.isUnderWay || isThere) ?download,
        ].firstOrNull
      : null;

  String _describe(OutsideFacts facts) => describeStanding(
    facts.title,
    me: facts.me,
    allowance: facts.allowance,
    canAsk: _session.requests.canAsk(facts.title.item),
    today: _now(),
    // It was rather taken back when it is not there after that.
    wasLoading: _endedAt != null && _now().difference(_endedAt!) <= importLimit,
  );

  /// There always is one, so that the highlight has a place.
  List<RowAction> _actions(OutsideFacts facts) {
    final item = facts.title.item;
    final ours = facts.title.inLibrary;
    final possible = outsideActions(context, facts);
    final main = possible.where((action) => action.isMain).firstOrNull;
    final actions = [
      if (ours != null)
        RowAction(
          label: t('open'),
          icon: iconOf(ours),
          isMain: true,
          onSelect: () => openItem(context, ours, isReplacing: true),
        ),
      for (final action in possible)
        RowAction(label: action.label, icon: action.icon, isMain: action == main, onSelect: action.onSelect),
    ];
    return [
      ...actions,
      if (actions.isEmpty)
        hasAbout(item)
            ? RowAction(label: t('about_more'), icon: AppIcons.info, onSelect: () => openAbout(context, item))
            : RowAction(label: t('back'), icon: AppIcons.back, onSelect: () => Navigator.of(context).pop()),
    ];
  }

  /// The title itself, once it is there. Otherwise its trailer.
  bool _onPlay(OutsideTitle title) {
    if (title.inLibrary case final BaseItemDto ours) {
      return playWithKey(context, ours);
    }

    final trailer = _session.isAnythingOn ? null : outsideTrailer(context, title.item);
    trailer?.call();
    return trailer != null;
  }

  Section _seasonSection(OutsideFacts facts) => buttonSection(
    context,
    id: 'seasons',
    title: t('seasons'),
    actions: [
      for (final season in facts.title.seasons)
        RowAction(
          label: nameSeason(season),
          icon: signOf(
            facts.title.normal.seasons[season.indexNumber] ?? Standing.free,
            isKept: facts.title.isSeasonKept(season.indexNumber, is4k: false),
          )?.icon,
          isNameKept: true,
          onSelect: () => unawaited(requestTitle(context, facts, ticked: [season.indexNumber!])),
        ),
    ],
  );
}

/// How it stands in a sentence or two, with a line for a download. On a TV it has two lines of text and no more.
class _Standing extends StatelessWidget {
  const _Standing({required this.text, required this.progress});

  /// With room for the line below two of text, so that nothing moves when a download begins.
  static const height = 70.0;
  static const _width = 760.0;

  /// So that hardly any text needs a second line.
  static const _widthAbove = 1180.0;

  final String text;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final Room(:isAmple) = Room.of(context);
    // Closer together, the line for the download has room below both.
    final isTight = isAmple && progress != null;
    return SizedBox(
      width: isTight ? _widthAbove : _width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: isTight ? 5 : 10,
        children: [
          Text(
            text,
            style: isTight ? TextStyles.body.copyWith(height: 1.25) : TextStyles.body,
            maxLines: isAmple ? 2 : null,
            overflow: isAmple ? TextOverflow.ellipsis : null,
          ),
          if (progress case final double progress)
            SizedBox(
              width: _width,
              child: ProgressLine(progress: progress),
            ),
        ],
      ),
    );
  }
}
