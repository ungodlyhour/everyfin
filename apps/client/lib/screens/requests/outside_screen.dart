import 'dart:async';

import 'package:core/core.dart';
import 'package:core/request_words.dart';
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
import '../../components/steady_height.dart';
import '../../components/while_seen.dart';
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

/// The page of whatever is not in our library. Makes way for our own page when it is there after all.
class OutsideScreen extends StatefulWidget {
  const OutsideScreen({super.key, required this.item});

  final BaseItemDto item;

  @override
  State<OutsideScreen> createState() => _OutsideScreenState();
}

class _OutsideScreenState extends State<OutsideScreen> {
  late final Session _session = SessionScope.of(context);
  late final OutsideVisit _visit;
  void Function()? _stopCar;
  bool _isMakingWay = false;

  /// A new answer must not put another button under a finger.
  final _pointers = <int>{};
  Completer<void>? _released;

  void _lift(int pointer) {
    _pointers.remove(pointer);
    if (_pointers.isEmpty) {
      _released?.complete();
      _released = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _visit = OutsideVisit(
      widget.item,
      requests: _session.requests,
      connection: _session.seerr,
      onArrival: _makeWay,
      untilFree: () => _pointers.isEmpty ? null : (_released ??= Completer<void>()).future,
    );
    _stopCar = ServicesScope.of(context).platform.car?.state.listen((_) => setState(() {}));
  }

  @override
  void dispose() {
    _visit.close();
    _released?.complete();
    _stopCar?.call();
    super.dispose();
  }

  DateTime Function() get _now => ServicesScope.of(context).now;

  bool get _isInFront => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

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
              load: _visit.loadPerson,
              reloadOn: _visit.reload,
              onFailure: explainOutside,
              builder: (_, person) => _isMakingWay ? const LoadingPanel() : _buildPerson(person),
            )
          : LoadView(
              load: _visit.load,
              reloadOn: _visit.reload,
              onFailure: explainOutside,
              builder: (_, facts) => _isMakingWay
                  ? const LoadingPanel()
                  : WhileSeen(
                      every: _visit.pace,
                      onTurn: _visit.keepUp,
                      child: Listener(
                        onPointerDown: (event) => _pointers.add(event.pointer),
                        onPointerUp: (event) => _lift(event.pointer),
                        onPointerCancel: (event) => _lift(event.pointer),
                        child: _buildTitle(facts),
                      ),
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
        note: SteadyHeight(
          child: _Standing(
            describe: () => _describe(facts),
            download: _findDownload(facts.title),
            wasLoading: facts.title.normal.endedAt != null || facts.title.in4k.endedAt != null,
          ),
        ),
        onPlay: () => _onPlay(facts.title),
        actions: _actions(facts),
        sections: [
          if (facts.title.inLibrary == null) ...comingSections(context, facts.title.coming),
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

  String _describe(OutsideFacts facts) => describeStanding(
    facts.title,
    me: facts.me,
    allowance: facts.allowance,
    canAsk: _session.requests.canAsk(facts.title.item),
    today: _now(),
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
class _Standing extends StatefulWidget {
  const _Standing({required this.describe, required this.download, required this.wasLoading});

  final String Function() describe;
  final Download? download;
  final bool wasLoading;

  /// Only the numbers of a download go on by themselves. Whatever else changes is news.
  bool _isNewsAfter(_Standing old) =>
      download == null && !wasLoading || (download == null) != (old.download == null) || wasLoading != old.wasLoading;

  @override
  State<_Standing> createState() => _StandingState();

  /// With room for the line below two of text, so that nothing moves when a download begins.
  static const height = 70.0;
}

class _StandingState extends State<_Standing> {
  static const _width = 760.0;

  /// So that hardly any text needs a second line.
  static const _widthAbove = 1180.0;

  late final DateTime Function() _now = ServicesScope.of(context).now;
  late String _text;
  late String _spoken;

  /// A screen reader hears of numbers once a minute at most.
  late DateTime _quietUntil;

  @override
  void initState() {
    super.initState();
    _text = widget.describe();
    _speak();
  }

  void _speak() {
    _spoken = _text;
    _quietUntil = _now().add(const Duration(minutes: 1));
  }

  void _update() {
    _text = widget.describe();
    if (_text != _spoken && !_now().isBefore(_quietUntil)) {
      _speak();
    }
  }

  @override
  void didUpdateWidget(_Standing old) {
    super.didUpdateWidget(old);
    if (widget._isNewsAfter(old)) {
      _quietUntil = _now();
    }
    _update();
  }

  void _countDown() {
    final before = (_text, _spoken);
    _update();
    if ((_text, _spoken) != before) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.download?.progress;
    final Room(:isAmple) = Room.of(context);
    // Closer together, the line for the download has room below both.
    final isTight = isAmple && progress != null;
    final line = SizedBox(
      width: isTight ? _widthAbove : _width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: isTight ? 5 : 10,
        children: [
          Text(
            _text,
            style: isTight ? TextStyles.body.copyWith(height: 1.25) : TextStyles.body,
            maxLines: isAmple ? 2 : null,
            overflow: isAmple ? TextOverflow.ellipsis : null,
          ),
          if (progress != null)
            SizedBox(
              width: _width,
              child: ProgressLine(progress: progress),
            ),
        ],
      ),
    );
    final needsClock = _text != _spoken || widget.download?.firstArrival != null || widget.wasLoading;
    return Semantics(
      liveRegion: true,
      label: _spoken,
      excludeSemantics: true,
      child: needsClock ? WhileSeen(every: const Duration(seconds: 1), onTurn: _countDown, child: line) : line,
    );
  }
}
