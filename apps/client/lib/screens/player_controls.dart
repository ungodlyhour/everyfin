import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/button_row.dart';
import '../components/item_card.dart';
import '../components/observe.dart';
import '../components/room.dart';
import '../components/volume.dart';
import '../i18n.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../scope.dart';
import '../theme.dart';
import 'limits/time_sign.dart';
import 'player/timeline.dart';
import 'player/video_clock.dart';
import 'unnoted.dart';

/// Title, timeline and buttons over the video.
class PlayerControls extends StatelessWidget {
  const PlayerControls({
    super.key,
    required this.item,
    required this.player,
    required this.scrubber,
    required this.actions,
    required this.timelineNode,
    required this.buttonsNode,
    required this.isReady,
    this.heading,
    this.programme,
    this.line,
    this.note,
    required this.onPoint,
    this.onSmall,
  });

  /// Room they take at the bottom of the screen.
  static const height = 230.0;

  /// Above the title, where the shade begins.
  static const _headRoom = 90.0;
  static const _noteGap = 5.0;
  static const _timelineRoom = 42.0;
  static const _buttonsRoom = 45.0;

  final BaseItemDto item;
  final QueuePlayer player;
  final Scrubber scrubber;
  final List<RowAction> actions;
  final FocusNode timelineNode;
  final FocusNode buttonsNode;

  /// Until then there is only a title to show.
  final bool isReady;

  /// Stands where the title does otherwise.
  final Widget? heading;

  /// See [Timeline.programme].
  final ProgrammeTimes? programme;

  /// Stands where the timeline does while there is none.
  final Widget? line;

  /// A quiet word above everything else. It has its room also while there is none.
  final Widget? note;

  /// See [Timeline.onPoint].
  final ValueChanged<bool> onPoint;

  /// Takes the picture to a small window. Null where there is none.
  final VoidCallback? onSmall;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: Stack(
      children: [
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Palette.clear, Palette.scrim],
                  stops: [0, 0.55],
                ),
              ),
            ),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A click up here is for the picture, and one that just misses a button is for nothing.
            IgnorePointer(
              child: Padding(
                padding: Room.marginsOf(context),
                // The preview above the timeline takes its place.
                child: ObserveWhat(
                  [scrubber.target],
                  read: () => scrubber.target.value == null,
                  builder: (context, isShown) => Visibility.maintain(
                    visible: isShown,
                    child: Column(children: [_buildNote(), _buildTitle(context)]),
                  ),
                ),
              ),
            ),
            Listener(
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: Room.marginsOf(context, bottom: 34),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: _timelineRoom,
                      child: isReady && player.canSeek
                          ? Timeline(
                              player: player,
                              scrubber: scrubber,
                              focusNode: timelineNode,
                              programme: programme,
                              onPoint: onPoint,
                            )
                          : line,
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: _buttonsRoom,
                      child: isReady
                          ? _Buttons(player: player, focusNode: buttonsNode, actions: actions, onSmall: onSmall)
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _buildNote() => Container(
    height: _headRoom,
    alignment: AlignmentDirectional.bottomStart,
    padding: const EdgeInsets.only(bottom: _noteGap),
    child: note,
  );

  Widget _buildTitle(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 24,
    children: [
      Expanded(child: heading ?? _buildName()),
      const UnnotedSign(padding: EdgeInsets.only(bottom: 10)),
      if (isReady && SessionScope.of(context).time.isLimited)
        TimeSign.nearEnd(padding: const EdgeInsets.only(bottom: 10), style: TextStyles.label),
      if (isReady)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: VideoClock(playback: player.playback),
        ),
    ],
  );

  Widget _buildName() {
    final (:title, :detail) = captionAnywhere(item);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyles.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (item.episodeCode case final String code)
          Text(detail ?? code, style: TextStyles.body, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// What there is to do about the video, and at the other end of the line what there is for a window: how loud it is, a
/// small one and full screen.
class _Buttons extends StatelessWidget {
  const _Buttons({required this.player, required this.focusNode, required this.actions, required this.onSmall});

  final QueuePlayer player;
  final FocusNode focusNode;
  final List<RowAction> actions;
  final VoidCallback? onSmall;

  @override
  Widget build(BuildContext context) {
    final platform = ServicesScope.of(context).platform;
    final volume = platform.hasVolume ? player.playback.volume : null;
    final isFull = platform.fullScreen?.isOn;
    return ObserveAll(
      [?volume, ?isFull],
      builder: (context) {
        final forWindow = [
          if (volume != null)
            RowAction(
              id: 'volume',
              label: t(volume.value.isMuted ? 'unmute' : 'mute'),
              icon: volumeIcon(volume.value),
              isIconOnly: true,
              beside: VolumeSlider(player: player),
              onSelect: player.toggleMute,
            ),
          if (onSmall case final VoidCallback open)
            RowAction(
              id: 'small_window',
              label: t('small_window'),
              icon: AppIcons.smallWindow,
              isIconOnly: true,
              onSelect: open,
            ),
          if (isFull != null)
            RowAction(
              id: 'full_screen',
              label: t(isFull.value ? 'full_screen_leave' : 'full_screen'),
              icon: isFull.value ? AppIcons.leaveFullScreen : AppIcons.fullScreen,
              isIconOnly: true,
              onSelect: platform.fullScreen!.toggle,
            ),
        ];
        return ButtonRow(
          focusNode: focusNode,
          actions: [...actions, ...forWindow],
          trailing: forWindow.length,
          isQuiet: true,
        );
      },
    );
  }
}
