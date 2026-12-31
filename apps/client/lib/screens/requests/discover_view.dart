import 'dart:async';

import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:flutter/widgets.dart';

import '../../components/button_row.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/section_column.dart';
import '../../components/shelves_with_heading.dart';
import '../../components/while_seen.dart';
import '../../i18n.dart';
import '../../input/hands.dart';
import '../../scope.dart';
import '../settings/requests_page.dart';
import '../shelves_view.dart';
import 'request_list_screen.dart';

/// What there is beyond the library: what waits for approval, what someone asked for, and the rows that whoever runs the
/// server set up.
class DiscoverView extends StatefulWidget {
  const DiscoverView({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  State<DiscoverView> createState() => _DiscoverViewState();
}

class _DiscoverViewState extends State<DiscoverView> {
  late final Session _session = SessionScope.of(context);
  bool? _visible;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = (ModalRoute.isCurrentOf(context) ?? true) && TickerMode.valuesOf(context).enabled;
    _session.requests.own.watch(this, visible: visible);
    if (visible && _visible == false) {
      _session.discover.revisit();
    }
    _visible = visible;
  }

  @override
  void dispose() {
    _session.requests.own.watch(this, visible: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Observe(
    _session.seerr.state,
    builder: (context, state) {
      if (state != SeerrState.on) {
        final reason = state == SeerrState.signedOut ? Refusal.signedOut : Refusal.noAccount;
        return explainOutside(
          context,
          SeerrRefused(reason),
          () => unawaited(_session.seerr.refreshPerson().onError<Exception>((_, _) {})),
          focusNode: widget.focusNode,
        );
      }

      return Observe(
        _session.seerr.moves,
        builder: (context, moves) => WhileSeen(
          key: ValueKey(moves),
          every: waitingLife,
          onTurn: _session.discover.revisit,
          child: Observe(_session.seerr.rights, builder: (_, _) => _buildRows()),
        ),
      );
    },
  );

  Widget _buildRows() => LoadView(
    load: _session.discover.load,
    focusNode: widget.focusNode,
    onFailure: (context, error, retry) => explainOutside(context, error, retry, focusNode: widget.focusNode),
    builder: (context, _) => Hands.canTouch(context) || Room.of(context).isTight
        ? Padding(
            padding: EdgeInsets.only(top: Room.of(context).headTop),
            child: ShelvesView(
              shelves: _session.discover.shelves,
              renewAbove: _session.discover.renewSuggestions,
              focusNode: widget.focusNode,
              emptyMessage: t('discover_empty'),
              below: [_requestsSection(context)],
            ),
          )
        : ShelvesWithHeading(
            shelves: _session.discover.shelves,
            renewAbove: _session.discover.renewSuggestions,
            focusNode: widget.focusNode,
            emptyMessage: t('discover_empty'),
            below: [_requestsSection(context)],
          ),
  );

  /// The rows of requests are only there while they have something new. This leads to the lists at any time.
  Section _requestsSection(BuildContext context) {
    final filters = RequestFilter.of(_session.seerr.person);
    final isOnlyOwn = filters.length == 1;
    return buttonSection(
      context,
      id: 'requests',
      title: t(isOnlyOwn ? 'your_requests' : 'requests'),
      actions: [
        for (final filter in filters)
          RowAction(
            label: isOnlyOwn ? t('show_all') : describeFilter(filter),
            onSelect: () => openRequests(context, filter: filter),
          ),
      ],
    );
  }
}
