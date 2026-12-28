import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/button_row.dart';
import '../../components/detail_text.dart';
import '../../components/item_card.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/while_in_front.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../../time_words.dart';

/// In the place of a video when the time for today is over: that it is, when there is more, and what waits until then. It
/// goes on from here as soon as somebody has given more.
class TimeOver extends StatelessWidget {
  const TimeOver({super.key, required this.item, required this.isLeftHalfway, required this.onGoOn});

  static const _picture = Size(368, 207);

  /// Above and below, in a small window.
  static const _least = 12.0;

  final BaseItemDto item;

  /// Whether it was stopped in the middle, and goes on from there.
  final bool isLeftHalfway;
  final VoidCallback onGoOn;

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
    final (:title, :detail) = captionAnywhere(item);
    final next = isOver ? describeNextTime(today!, now: ServicesScope.of(context).now()) : null;
    return Container(
      alignment: Alignment.center,
      padding: Room.marginsOf(context, top: _least, bottom: _least),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              isOver ? t('time_over', {'name': name}) : t('time_more', {'name': name}),
              style: TextStyles.display,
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
            key: ValueKey(isOver),
            kind: RowKind.choices,
            isAutofocused: true,
            actions: [
              if (!isOver) RowAction(label: t('keep_watching'), icon: AppIcons.play, onSelect: onGoOn),
              RowAction(label: t('back'), onSelect: () => Navigator.of(context).pop()),
            ],
          ),
        ],
      ),
    );
  }

  /// How much of the picture shows until then.
  static const _asleep = 0.45;
}
