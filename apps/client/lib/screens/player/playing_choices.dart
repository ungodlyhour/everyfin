import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/option_menu.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';

// What someone can choose about videos and audiobooks alike.

Future<void> chooseChapter(BuildContext context) async {
  final Session(:player) = SessionScope.of(context);
  final chapters = player.chapters.value;
  final start = await showPanel<Duration>(
    context,
    title: t('chapters'),
    builder: (context) => ChapterList(
      chapters: chapters,
      place: player.playback.place,
      onSelect: (start) => Navigator.of(context).pop(start),
    ),
  );
  if (start != null) await player.seekTo(start);
}

class ChapterList extends StatelessWidget {
  const ChapterList({super.key, required this.chapters, required this.place, required this.onSelect});

  final List<Chapter> chapters;
  final Duration place;
  final ValueChanged<Duration> onSelect;

  @override
  Widget build(BuildContext context) {
    final hasPictures = chapters.any((chapter) => chapter.picture != null);
    const picture = Size(120, 68);
    return OptionList<int>(
      isAutofocused: true,
      rowHeight: hasPictures ? 84 : OptionList.defaultRowHeight,
      selected: chapters.indexAt(place),
      onSelect: (option) => onSelect(chapters[option.value].start),
      options: [
        for (final (index, chapter) in chapters.indexed)
          Option(
            value: index,
            label: chapter.name,
            detail: formatClock(chapter.start),
            picture: hasPictures
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(Sizes.radius / 2),
                    child: SizedBox.fromSize(
                      size: picture,
                      child: ArtworkImage(artwork: chapter.picture, width: picture.width, icon: AppIcons.movie),
                    ),
                  )
                : null,
          ),
      ],
    );
  }
}

bool canChooseSpeed(BuildContext context) =>
    ServicesScope.of(context).platform.capabilities.speeds.length > 1 && SessionScope.of(context).player.canSetSpeed;

Future<void> chooseSpeed(BuildContext context) async {
  final Session(:player) = SessionScope.of(context);
  final choice = await showOptions(
    context,
    title: t('speed'),
    selected: player.playback.state.value.speed,
    options: [
      for (final speed in ServicesScope.of(context).platform.capabilities.speeds)
        Option(value: speed, label: describeSpeed(speed)),
    ],
  );
  if (choice != null) {
    unawaited(player.setSpeed(choice.value));
  }
}

const _sleepTimes = [Duration(minutes: 30), Duration(minutes: 60), Duration(minutes: 90)];

/// For people who fall asleep over it.
Future<void> chooseSleep(BuildContext context) async {
  final QueuePlayer(:sleep, :playback) = SessionScope.of(context).player;
  final PlaybackState(:item, :isLive) = playback.state.value;
  final choice = await showOptions<VoidCallback>(
    context,
    title: t('sleep_timer'),
    selected: switch (sleep.plan.value) {
      null => sleep.cancel,
      SleepAfterThis() => sleep.stopAfterThis,
      SleepAt() => null,
    },
    options: [
      Option(value: sleep.cancel, label: t('off')),
      for (final time in _sleepTimes) Option(value: () => sleep.stopIn(time), label: plural('minutes', time.inMinutes)),
      if (item != null && !isLive) Option(value: sleep.stopAfterThis, label: _describeEnd(item)),
    ],
  );
  choice?.value();
}

/// Null while there is none.
String? describeSleep(BuildContext context) {
  final QueuePlayer(:sleep, :playback) = SessionScope.of(context).player;
  return switch (sleep.plan.value) {
    null => null,
    SleepAt() => t('sleep_ends', {'time': formatRuntime(sleep.left! + const Duration(seconds: 30))}),
    SleepAfterThis() => _describeEnd(playback.state.value.item!),
  };
}

String _describeEnd(BaseItemDto item) => switch (item.type) {
  BaseItemKind.episode => t('sleep_end_episode'),
  BaseItemKind.movie => t('sleep_end_movie'),
  BaseItemKind.audio => t('sleep_end_song'),
  _ => t('sleep_end_other'),
};
