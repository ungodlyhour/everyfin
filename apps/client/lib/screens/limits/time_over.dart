import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/button_row.dart';
import '../../components/detail_text.dart';
import '../../components/fold_page.dart';
import '../../components/item_card.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/sheet.dart';
import '../../components/while_in_front.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../../time_words.dart';
import 'more_time.dart';

/// In the place of a video when the time for today is over: that it is, when there is more, and what waits until then. It
/// goes on from here as soon as somebody has given more.
class TimeOver extends StatefulWidget {
  const TimeOver({super.key, required this.item, required this.isLeftHalfway, required this.onGoOn});

  final BaseItemDto item;

  /// Whether it was stopped in the middle, and goes on from there.
  final bool isLeftHalfway;
  final VoidCallback onGoOn;

  @override
  State<TimeOver> createState() => _TimeOverState();
}

class _TimeOverState extends State<TimeOver> {
  static const _picture = Size(368, 207);

  /// Above and below, in a small window.
  static const _least = 12.0;

  /// How much of the picture shows until then.
  static const _asleep = 0.45;

  /// Who can give more right here. Nobody until the server has said so.
  List<Account> _parents = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_findParents());
  }

  Future<void> _findParents() async {
    final services = ServicesScope.of(context);
    final parents = await findParents(
      SessionScope.of(context).account,
      services.accounts.all.value,
      clientOf: services.clientOf,
      logger: services.logger,
    );
    if (mounted && parents.isNotEmpty) {
      setState(() => _parents = parents);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Session(:time, :account) = SessionScope.of(context);
    return WhileInFront(
      // The next day begins without a word from the server.
      every: programmeTick,
      onTurn: () => unawaited(time.ask()),
      catchesUp: true,
      child: Observe(time.today, builder: (context, today) => _build(context, today, name: account.userName)),
    );
  }

  Widget _build(BuildContext context, TimeToday? today, {required String name}) {
    final isOver = today?.isOver ?? false;
    final TimeOver(:item, :isLeftHalfway, :onGoOn) = widget;
    final here = SessionScope.of(context).here;
    final needsServer = here != null && here.hasTitle(item.id!) && here.isHeld(item);
    final canGiveMore = isOver && _parents.isNotEmpty;
    final (:title, :detail) = captionAnywhere(item);
    final next = isOver ? describeNextTime(today!, now: ServicesScope.of(context).now()) : null;
    final compact = FoldPage.acrossOf(context) != null;
    final body = Container(
      alignment: Alignment.center,
      padding: Room.marginsOf(context, top: _least, bottom: _least),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: compact ? 5 : 14,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              isOver
                  ? t('time_over', {'name': name})
                  : needsServer
                  ? t('download_held')
                  : t('time_more', {'name': name}),
              style: compact ? TextStyles.heading : TextStyles.display,
              textAlign: TextAlign.center,
            ),
          ),
          Text(
            isOver ? [?next, if (isLeftHalfway) t('time_waits')].join(' ') : describeToday(today) ?? '',
            style: TextStyles.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          // In a low window it gives way to the words and the buttons.
          if (!compact)
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Opacity(
                  opacity: isOver ? _asleep : 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Sizes.radius),
                    child: SizedBox.fromSize(
                      size: _picture,
                      child: ArtworkImage(artwork: item.wide, width: _picture.width, icon: AppIcons.movie),
                    ),
                  ),
                ),
              ),
            ),
          Column(
            children: [
              Text(title, style: TextStyles.label, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (detail != null)
                DetailText(detail, style: TextStyles.small, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
          const SizedBox(height: 6),
          ButtonRow(
            // Whoever waits for more finds the highlight on what it is for.
            key: ValueKey((isOver, canGiveMore)),
            kind: RowKind.choices,
            isAutofocused: true,
            actions: [
              if (!isOver) RowAction(label: t('keep_watching'), icon: AppIcons.play, onSelect: onGoOn),
              if (canGiveMore)
                RowAction(
                  label: t('child_more', {'minutes': timeGift}),
                  icon: AppIcons.timer,
                  onSelect: () => unawaited(askForMore(context, _parents)),
                ),
              RowAction(label: t('back'), onSelect: () => Navigator.of(context).pop()),
            ],
          ),
        ],
      ),
    );
    return compact ? InMiddle.scrolling(child: body) : body;
  }
}
