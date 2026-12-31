import 'dart:async';

import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/button_row.dart';
import '../../components/observe.dart';
import '../../components/outside_gate.dart';
import '../../components/request_mark.dart';
import '../../components/room.dart';
import '../../components/section_column.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../details/about_page.dart';
import '../details/details_heading.dart';
import '../details/details_page.dart';
import '../open_item.dart';
import '../shelves_view.dart';
import 'quiet_load.dart';
import 'request_actions.dart';

/// What somebody asked for, for whoever decides: who it was, how much would come, and what it is about. All that matters
/// for a yes is known before it opens, so that nobody waits for the buttons.
class RequestScreen extends StatefulWidget {
  const RequestScreen({super.key, required this.card, required this.entry});

  final BaseItemDto card;
  final RequestEntry entry;

  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  late final Requests _requests = SessionScope.of(context).requests;

  late final _visit = RequestVisit(widget.card, widget.entry, _requests);

  Future<void> _decide(RequestEntry entry, {required bool isApproved}) async {
    _visit.isDeciding = true;
    final isDone = await decide(context, entry, isApproved: isApproved);
    if (!mounted) {
      return;
    }

    if (isDone && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    } else {
      setState(() => _visit.isDeciding = false);
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: OutsideGate(
      // Also after a no, when it may be decided all the same.
      child: Observe(
        _requests.acts,
        builder: (_, acts) => QuietLoad(load: _visit.load, about: acts, builder: (_, _) => _build()),
      ),
    ),
  );

  Widget _build() {
    final RequestVisit(:entry, :item, :isOver) = _visit;
    final request = entry.request;
    return DetailsPage(
      backdrop: item.backdrop ?? item.wide,
      heading: (node) => DetailsHeading(item: item, focusNode: node),
      canOpenHeading: hasAbout(item),
      noteHeight: _Wish.height,
      note: _Wish(
        wish: describeWish(request, today: ServicesScope.of(context).now()),
        amount: isOver ? t('request_error_decided') : describeAmount(_requests, request),
      ),
      actions: [
        if (!isOver) ...[
          RowAction(
            label: t('approve'),
            icon: AppIcons.check,
            isMain: true,
            onSelect: () => unawaited(_decide(entry, isApproved: true)),
          ),
          RowAction(
            label: t('decline'),
            icon: AppIcons.close,
            onSelect: () => unawaited(_decide(entry, isApproved: false)),
          ),
        ],
        // Everything can be done there as well, so Back leads out of both.
        RowAction(
          label: t('open_details'),
          icon: AppIcons.info,
          onSelect: () => openItem(context, item, isReplacing: true),
        ),
      ],
      sections: [if (_requests.seasonsOf(request).isNotEmpty) _seasonSection(item, entry)],
    );
  }

  /// Those that were asked for, how long each is, and what is there of them already.
  Section _seasonSection(BaseItemDto item, RequestEntry entry) {
    final (:request, :report) = entry;
    return buttonSection(
      context,
      id: 'seasons',
      title: t('requested_seasons'),
      actions: [
        for (final season in _requests.seasonsOf(request))
          RowAction(
            label: '${nameSeason(season)} · ${plural('episode_count', season.childCount!)}',
            icon: signOf(report.seasons[season.indexNumber] ?? Standing.waiting)?.icon,
            isNameKept: true,
            onSelect: () => openItem(context, item, isReplacing: true),
          ),
      ],
    );
  }
}

/// Who would like what, and below that how much it is.
class _Wish extends StatelessWidget {
  const _Wish({required this.wish, required this.amount});

  static const height = 70.0;

  final String wish;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final lines = Room.of(context).isAmple ? 1 : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(wish, style: TextStyles.heading, maxLines: lines, overflow: lines == null ? null : TextOverflow.ellipsis),
        if (amount.isNotEmpty)
          Text(
            amount,
            style: TextStyles.body.copyWith(color: Palette.textMuted),
            maxLines: lines,
          ),
      ],
    );
  }
}
