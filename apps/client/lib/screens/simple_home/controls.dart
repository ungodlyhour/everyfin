import 'dart:async';

import 'package:core/core.dart';
import 'package:core/simple_words.dart';
import 'package:flutter/widgets.dart';

import '../../components/button_row.dart';
import '../../components/clock.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import 'large_buttons.dart';

class SimpleControls extends StatelessWidget {
  const SimpleControls({
    super.key,
    required this.buttons,
    required this.onResume,
    required this.onHome,
    required this.onSubtitles,
    required this.live,
    required this.scrubber,
    required this.seeking,
  });

  final FocusNode buttons;
  final VoidCallback onResume;
  final VoidCallback onHome;
  final VoidCallback onSubtitles;
  final bool live;
  final Scrubber scrubber;
  final bool seeking;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final player = session.player;
    final playback = player.playback;
    final room = Room.of(context);
    final wide = room.isAmple;
    final title = session.watch.channel.value ?? player.state.value.item;
    final canCarryOn = !live || playback.state.value.phase == PlaybackPhase.paused;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99000000), Color(0x66000000), Color(0xEE000000)],
                stops: [0, .48, .94],
              ),
            ),
          ),
        ),
        Padding(
          padding: Room.marginsOf(context, top: wide ? 40 : 16, bottom: wide ? 52 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                spacing: 12,
                children: [
                  Expanded(child: line(title?.name ?? '', wide ? 46 : 26)),
                  EveryMinute(builder: (_, now) => line(formatTime(now), wide ? 40 : 22)),
                ],
              ),
              const Spacer(),
              if (!live)
                ObserveAll(
                  [playback.position, scrubber.target],
                  builder: (context) {
                    final total = playback.state.value.duration;
                    final at = scrubber.target.value ?? playback.position.value;
                    final fraction = total > Duration.zero
                        ? (at.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                        : 0.0;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: wide ? 14 : 6,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: ColoredBox(
                            color: const Color(0x59FFFFFF),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: fraction,
                                child: Container(height: wide ? 12 : 7, color: Palette.accent),
                              ),
                            ),
                          ),
                        ),
                        line(
                          total > Duration.zero ? timeLeft(total - at) : formatClock(at),
                          wide ? 28 : 18,
                          bold: false,
                        ),
                      ],
                    );
                  },
                ),
              if (!seeking) ...[
                SizedBox(height: wide ? 46 : 16),
                LargeButtons(
                  key: ValueKey(canCarryOn),
                  focusNode: buttons,
                  autofocus: false,
                  verticalKeys: !live,
                  actions: [
                    if (canCarryOn) RowAction(label: t('simple_carry'), icon: AppIcons.play, onSelect: onResume),
                    RowAction(label: t('subtitles'), onSelect: onSubtitles),
                    if (!live)
                      RowAction(
                        label: t('simple_again'),
                        onSelect: () {
                          unawaited(player.seekTo(Duration.zero));
                          onResume();
                        },
                      ),
                    RowAction(label: t('home'), icon: AppIcons.home, onSelect: onHome),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
