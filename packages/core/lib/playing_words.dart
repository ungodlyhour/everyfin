import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

const sleepTimes = [Duration(minutes: 30), Duration(minutes: 60), Duration(minutes: 90)];

/// Null while there is none.
String? sleepDescription(QueuePlayer player) {
  final QueuePlayer(:sleep, :playback) = player;
  return switch (sleep.plan.value) {
    null => null,
    SleepAt() => t('sleep_ends', {'time': formatRuntime(sleep.left! + const Duration(seconds: 30))}),
    SleepAfterThis() => describeSleepEnd(playback.state.value.item!),
  };
}

String describeSleepEnd(BaseItemDto item) => switch (item.type) {
  BaseItemKind.episode => t('sleep_end_episode'),
  BaseItemKind.movie => t('sleep_end_movie'),
  BaseItemKind.audio => t('sleep_end_song'),
  _ => t('sleep_end_other'),
};

String describeSleepLeft(int seconds) => t('sleep_ends', {'time': formatClock(Duration(seconds: seconds))});

/// What stands above the next one. Without the [seconds] until it starts it waits to be asked.
String describeNext(int? seconds) =>
    seconds == null ? t('next_episode') : t('up_next', {'time': formatClock(Duration(seconds: seconds))});

/// The same between two videos, where somebody may have to say that they are still there.
String describeUpNext(QueuePlayerState state) =>
    state.isAskingToGoOn ? t('still_watching') : describeNext(state.secondsLeft);

/// How far one press moves the subtitles in time, and how far while the key is held.
const subtitleStep = Duration(milliseconds: 100);
const heldSubtitleStep = Duration(milliseconds: 500);

String describeSubtitleOffset(Duration offset) {
  final seconds = formatNumber(offset.inMilliseconds.abs() / 1000, decimals: 1);
  if (offset == Duration.zero) {
    return t('subtitles_as_written');
  }

  return offset.isNegative ? t('subtitles_later', {'seconds': seconds}) : t('subtitles_earlier', {'seconds': seconds});
}

String describeSkip(MediaSegmentType type) => switch (type) {
  MediaSegmentType.intro => t('skip_intro'),
  MediaSegmentType.outro => t('skip_credits'),
  MediaSegmentType.recap => t('skip_recap'),
  MediaSegmentType.preview => t('skip_preview'),
  MediaSegmentType.commercial => t('skip_commercial'),
  _ => t('skip'),
};

String describeSubtitleColor(SubtitleColor color) => switch (color) {
  SubtitleColor.original => t('color_original'),
  SubtitleColor.white => t('color_white'),
  SubtitleColor.grey => t('color_grey'),
  SubtitleColor.yellow => t('color_yellow'),
  SubtitleColor.green => t('color_green'),
  SubtitleColor.cyan => t('color_cyan'),
};

String describeSubtitleBackground(SubtitleBackground background) => switch (background) {
  SubtitleBackground.none => t('background_none'),
  SubtitleBackground.shaded => t('background_shaded'),
  SubtitleBackground.solid => t('background_solid'),
};

String describeSubtitleEdge(SubtitleEdge edge) => switch (edge) {
  SubtitleEdge.shadow => t('edge_shadow'),
  SubtitleEdge.outline => t('edge_outline'),
  SubtitleEdge.raised => t('edge_raised'),
  SubtitleEdge.depressed => t('edge_depressed'),
  SubtitleEdge.none => t('edge_none'),
};

String describeSubtitleHeight(int height) => switch (height) {
  0 => t('position_bottom'),
  50 => t('position_middle'),
  100 => t('position_top'),
  _ => t('position_higher', {'percent': height}),
};

const subtitleSizeChoices = [60, 80, 100, 120, 140, 170, 200];

const subtitleHeightChoices = [0, 5, 10, 15, 20, 30, 50, 100];

String describeHomeSection(HomeSection section) => switch (section) {
  HomeSection.libraries => t('home_row_tiles'),
  HomeSection.libraryButtons => t('home_row_buttons'),
  HomeSection.continueWatching => t('continue_watching'),
  HomeSection.continueListening => t('continue_listening'),
  HomeSection.continueReading => t('continue_reading'),
  HomeSection.onNow => t('on_now'),
  HomeSection.nextUp => t('next_up'),
  HomeSection.latest => t('home_row_latest'),
  HomeSection.recordings => t('recording_now'),
  HomeSection.none => t('home_row_none'),
};

String describeSubtitleMode(SubtitleChoice mode) => switch (mode) {
  SubtitleChoice.standard => t('subtitle_mode_default'),
  SubtitleChoice.smart => t('subtitle_mode_smart'),
  SubtitleChoice.onlyForced => t('subtitle_mode_forced'),
  SubtitleChoice.always => t('subtitle_mode_always'),
  SubtitleChoice.none => t('subtitle_mode_none'),
};

String describeDrawnIn(DrawnInSubtitles choice) => switch (choice) {
  DrawnInSubtitles.pictures => t('drawn_in_pictures'),
  DrawnInSubtitles.styled => t('drawn_in_styled'),
  DrawnInSubtitles.all => t('drawn_in_all'),
};

String describeSegmentType(MediaSegmentType type) => switch (type) {
  MediaSegmentType.intro => t('segment_intro'),
  MediaSegmentType.outro => t('segment_credits'),
  MediaSegmentType.recap => t('segment_recap'),
  MediaSegmentType.preview => t('segment_preview'),
  _ => t('segment_commercial'),
};
