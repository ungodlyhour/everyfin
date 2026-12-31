import 'dart:async';

import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../app.dart';
import '../../components/artwork_image.dart';
import '../../components/clock.dart';
import '../../components/item_card.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/outside_gate.dart';
import '../../components/pull_to_load.dart';
import '../../components/quiet_panel.dart';
import '../../components/request_mark.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/row_list.dart';
import '../../components/tabbed_view.dart';
import '../../components/while_seen.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../item_menu.dart';
import '../open_item.dart';
import '../play_item.dart';
import '../settings/requests_page.dart';
import '../under_title.dart';
import 'request_actions.dart';

/// Opens what this person asked for, and what others did for whoever may see that. It starts with those of [filter].
void openRequests(BuildContext context, {required RequestFilter filter}) =>
    unawaited(Navigator.of(context).push(screenRoute<void>(RequestListScreen(filter: filter))));

/// The lists there are for someone.
List<RequestFilter> requestFiltersOf(SeerrPerson? person) => [
  for (final filter in RequestFilter.values)
    if (filter.allows(person)) filter,
];

String describeFilter(RequestFilter filter) => switch (filter) {
  RequestFilter.waiting => t('waiting'),
  RequestFilter.all => t('all'),
  RequestFilter.own => t('yours'),
};

/// Requests under each other, with who asked and what became of it.
class RequestListScreen extends StatefulWidget {
  const RequestListScreen({super.key, required this.filter});

  final RequestFilter filter;

  @override
  State<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends State<RequestListScreen> {
  /// Focus waits here until there are requests.
  final _content = FocusNode()..requestFocus();
  late final Session _session = SessionScope.of(context);

  /// They stay while someone looks at another.
  late Map<RequestFilter, PagedList<RequestEntry>> _lists;
  late final List<void Function()> _stops;

  @override
  void initState() {
    super.initState();
    _openLists();
    _stops = [
      _session.seerr.moves.listen((_) => setState(_openLists)),
      _session.seerr.rights.listen((_) {
        if (RequestFilter.values.any((filter) => _lists.containsKey(filter) != filter.allows(_session.seerr.person))) {
          setState(_openLists);
        }
      }),
      _session.requests.acts.listen((_) => _lists.forEach(_renew)),
      // Someone who was signed out is back.
      _session.seerr.state.listen((state) {
        if (SeerrState.connected.contains(state)) {
          setState(_openLists);
        }
      }),
    ];
  }

  void _openLists() {
    _lists = {for (final filter in requestFiltersOf(_session.seerr.person)) filter: _session.discover.openList(filter)};
  }

  void _renew(RequestFilter filter, PagedList<RequestEntry> list) {
    if (filter != RequestFilter.own) {
      _session.requests.renewList(list, filter);
    }
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OutsideGate(
    child: ColoredBox(
      color: Palette.background,
      child: Stack(
        key: ObjectKey(_lists),
        children: [
          Positioned.fill(
            child: _lists.length == 1
                ? Padding(
                    padding: EdgeInsets.only(top: Room.of(context).topBar),
                    child: _list(RequestFilter.own, _content),
                  )
                : Observe(
                    _session.requests.waiting,
                    builder: (context, waiting) => TabbedView(
                      initialId: widget.filter.name,
                      focusNode: _content,
                      tabs: [
                        for (final filter in _lists.keys)
                          ViewTab(
                            id: filter.name,
                            label: describeFilter(filter),
                            count: filter == RequestFilter.waiting ? waiting : 0,
                            builder: (node) => _list(filter, node),
                          ),
                      ],
                    ),
                  ),
          ),
          TitleAbove(t(_lists.length == 1 ? 'your_requests' : 'requests')),
        ],
      ),
    ),
  );

  Widget _list(RequestFilter filter, FocusNode node) {
    final list = _lists[filter]!;
    return LoadView(
      load: () => _open(list),
      retries: filter != RequestFilter.own,
      reloadOn: filter == RequestFilter.own ? _session.requests.own.revision : null,
      focusNode: node,
      onFailure: (context, error, retry) => explainOutside(context, error, retry, focusNode: node),
      builder: (_, _) => _RequestLines(list: list, filter: filter, focusNode: node),
    );
  }

  /// What is there already shows at once.
  static Future<void> _open(PagedList<RequestEntry> list) async {
    if (list.total != null) {
      return;
    }

    await list.retry(0);
    if (list.failure case final Exception failure) {
      throw failure;
    }
  }
}

class _RequestLines extends StatefulWidget {
  const _RequestLines({required this.list, required this.filter, required this.focusNode});

  final PagedList<RequestEntry> list;
  final RequestFilter filter;
  final FocusNode focusNode;

  @override
  State<_RequestLines> createState() => _RequestLinesState();
}

class _RequestLinesState extends State<_RequestLines> {
  static const _rowHeight = 106.0;

  /// How many lines there can be in sight on one side of the highlight.
  static const _reach = 8;

  late final Session _session = SessionScope.of(context);
  late final TitleCards _cards = _session.requests.cards;
  late final List<void Function()> _stops;
  int _index = 0;

  /// The highlighted request, to find it again when others come or go around it.
  int? _id;

  int get _count => widget.list.total ?? 0;

  @override
  void initState() {
    super.initState();
    _stops = [widget.list.revision.listen((_) => setState(_follow)), _cards.revision.listen((_) => setState(() {}))];
    _cards.retry(_titlesInSight);
    _follow();
  }

  @override
  void dispose() {
    _session.requests.own.watch(this, visible: false);
    for (final stop in _stops) {
      stop();
    }
    _cards.want(this, const []);
    super.dispose();
  }

  Size get _picture => Room.of(context).isNarrow ? const Size(56, 84) : const Size(48, 72);

  /// Nearest to the highlight first.
  Iterable<OutsideRef> get _titlesInSight => [
    for (var distance = 0; distance <= _reach; distance++)
      for (final index in {_index + distance, _index - distance}) ?widget.list[index]?.request.title,
  ];

  /// The highlight stays on its request. When that is gone, the next one has it.
  void _follow() {
    final near = _index.clamp(0, _count == 0 ? 0 : _count - 1);
    _index = _id == null ? near : widget.list.find((entry) => entry.request.id == _id, near: near) ?? near;
    _id = widget.list[_index]?.request.id;
    // Without lines nothing else would ask.
    unawaited(widget.list.ensure(_index));
    _cards.want(this, _titlesInSight);
  }

  void _highlight(int index) {
    setState(() => _index = index);
    final entry = widget.list[index];
    _id = entry?.request.id;
    // Moving on is also a reason to ask again for what failed.
    unawaited(widget.list.retry(index));
    _cards
      ..retry([?entry?.request.title])
      ..want(this, _titlesInSight);
  }

  /// The fastest changing request in the pages around the highlight sets the pace.
  Duration? get _refreshAfter {
    final now = ServicesScope.of(context).now();
    for (final after in [titleRefresh, requestRefresh, searchRefresh]) {
      if (widget.list.find((entry) => entry.refreshAfter(now) == after, near: _index) != null) {
        return after;
      }
    }
    return null;
  }

  BaseItemDto? _cardAt(int index) => switch (widget.list[index]) {
    final entry? => _cards[entry.request.title] ?? newNameless(entry.request.title),
    null => null,
  };

  void _onSelect(int index) {
    final entry = widget.list[index];
    if (entry == null) {
      return unawaited(widget.list.retry(index));
    }

    final canDecide = _session.seerr.person?.canDecide ?? false;
    // A film that is there already can still wait for a yes.
    final isWaiting = entry.request.status == RequestStatus.waiting && !_session.requests.isSettled(entry.request);
    canDecide && isWaiting
        ? unawaited(openRequest(context, _cardAt(index)!, entry))
        : openItem(context, _cardAt(index)!);
  }

  void _onHold(int index) {
    if (_cardAt(index) case final BaseItemDto card) {
      unawaited(showItemMenu(context, card));
    }
  }

  bool _onPlay(int index) => switch (_cardAt(index)) {
    final BaseItemDto card => playWithKey(context, card),
    null => false,
  };

  @override
  Widget build(BuildContext context) {
    final lines = _count == 0 ? _buildEmpty() : _buildLines(context);
    if (widget.filter == RequestFilter.own) {
      final visible = (ModalRoute.isCurrentOf(context) ?? true) && TickerMode.valuesOf(context).enabled;
      _session.requests.own.watch(this, visible: visible, pace: visible ? _refreshAfter : null);
      return lines;
    }

    final after = _refreshAfter;
    return WhileSeen(
      every: after ?? requestRefresh,
      onTurn: () {
        if (after != null) {
          _session.requests.renewList(widget.list, widget.filter);
        }
      },
      child: lines,
    );
  }

  Widget _buildEmpty() => QuietPanel(
    focusNode: widget.focusNode,
    message: switch (widget.filter) {
      RequestFilter.waiting => t('requests_none_waiting'),
      RequestFilter.all => t('library_empty'),
      RequestFilter.own => t('requests_none'),
    },
  );

  Widget _buildLines(BuildContext context) => Padding(
    padding: Room.marginsOf(context, inset: 12),
    child: PullToLoad(
      onLoad: widget.filter == RequestFilter.own ? _session.requests.own.refresh : widget.list.renew,
      child: RowList(
        count: _count,
        index: _index,
        extent: _rowHeight,
        top: Sizes.listTop,
        focusNode: widget.focusNode,
        isAutofocused: true,
        onMove: _highlight,
        onSelect: _onSelect,
        onHold: _onHold,
        onPlay: _onPlay,
        builder: (context, index, {required isFocused}) {
          unawaited(widget.list.ensure(index));
          return switch (widget.list[index]) {
            final entry? => _line(entry, isFocused: isFocused),
            null => null,
          };
        },
      ),
    ),
  );

  Widget _line(RequestEntry entry, {required bool isFocused}) {
    final TitleRequest(:title, :seasons, :is4k, :askedAt) = entry.request;
    final card = _cards[title];
    final today = ServicesScope.of(context).now();
    return PictureRow(
      picture: card == null
          ? const ColoredBox(color: Palette.surface)
          : ArtworkImage(artwork: card.poster, width: _picture.width, icon: iconOf(card)),
      pictureSize: _picture,
      title: card == null ? '' : nameOutside(card),
      isLoading: card == null,
      detail: [
        if (seasons.isEmpty) ?card?.years else describeSeasons(seasons),
        if (_session.requests.episodesOf(entry.request) case final int count) plural('episode_count', count),
        if (is4k) t('in_4k'),
      ].join(' · '),
      beside: _State(
        standing: _session.requests.standingOf(entry),
        download: entry.download,
        nextDay: _session.requests.nextDayOf(entry.request),
        asker: widget.filter == RequestFilter.own
            ? t('request_own', {'when': describeWhen(askedAt, today: today)})
            : describeAsker(entry.request, today: today, isShort: Room.of(context).isNarrow),
      ),
      isFocused: isFocused,
    );
  }
}

/// What became of a request, and who asked for it.
class _State extends StatelessWidget {
  const _State({required this.standing, required this.download, required this.nextDay, required this.asker});

  final Standing? standing;
  final Download? download;

  /// On which it comes out.
  final DateTime? nextDay;
  final String asker;

  @override
  Widget build(BuildContext context) {
    final now = ServicesScope.of(context).now();
    return standing == Standing.loading
        ? EveryMinute(builder: (context, now) => _build(context, now: now))
        : _build(context, now: now);
  }

  Widget _build(BuildContext context, {required DateTime now}) {
    final Room(:isNarrow) = Room.of(context);
    final coming = isNarrow ? describeComingBriefly(download, now: now) : describeComing(download, now: now);
    // Large texts have room for the time alone, and the line says how far it is.
    final shown = isNarrow && RoomText.isLarge(context) ? captionComing(download, now: now) : coming;
    final unsaid = standing == Standing.loading ? describeUnsaid(download, said: shown) : null;
    final progress = standing == Standing.loading ? download?.progress : null;
    final sign = switch (standing) {
      Standing.failed => (icon: AppIcons.error, color: Palette.text),
      Standing.there => (icon: AppIcons.check, color: Palette.text),
      final standing? => signOf(standing),
      null => null,
    };
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: isNarrow ? 2 : 3,
      children: [
        Row(
          spacing: 8,
          children: [
            if (sign case (:final icon, :final color)) Icon(icon, size: 20, color: color, semanticLabel: unsaid),
            Expanded(
              child: Text(
                describeRequest(standing, coming: shown, nextDay: nextDay, today: now),
                style: TextStyles.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (progress case final double progress)
          Padding(
            padding: isNarrow ? EdgeInsets.zero : const EdgeInsets.symmetric(vertical: 3),
            child: ProgressLine(progress: progress, height: isNarrow ? 3 : 5),
          ),
        Text(
          asker,
          style: TextStyles.small,
          maxLines: isNarrow || progress != null ? 1 : 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
