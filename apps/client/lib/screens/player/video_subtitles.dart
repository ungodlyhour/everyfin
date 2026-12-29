import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/observe.dart';
import '../../scope.dart';
import 'pgs_view.dart';
import 'styled_view.dart';
import 'subtitle_view.dart';

/// The subtitles that are on, of whatever kind they are, over all of the picture.
class VideoSubtitles extends StatelessWidget {
  const VideoSubtitles({
    super.key,
    required this.playback,
    required this.insets,
    required this.isSmallerWithPicture,
    required this.bar,
    this.simple,
  });

  final Playback playback;
  final SimpleSubtitles? simple;

  /// See [SubtitleView.insets].
  final EdgeInsets insets;

  /// See [SubtitleView.isSmallerWithPicture].
  final bool isSmallerWithPicture;

  /// See [SubtitleView.bar].
  final double bar;

  @override
  Widget build(BuildContext context) {
    final scale = simple == SimpleSubtitles.large ? largeSubtitleScale : 1.0;
    final shape = ServicesScope.of(context).preferences.pictureShape;
    final source = playback.state.value.source;
    return Stack(
      fit: StackFit.expand,
      children: [
        Observe(
          playback.subtitle,
          builder: (context, text) => SubtitleView(
            text: text,
            simple: simple,
            preferences: SessionScope.of(context).preferences,
            insets: insets,
            isSmallerWithPicture: isSmallerWithPicture,
            bar: bar,
          ),
        ),
        ObserveAll(
          [playback.subtitlePictures, shape],
          builder: (context) => PgsView(
            scale: scale,
            cue: playback.subtitlePictures.value,
            source: source,
            shape: shape.value,
            insets: insets,
          ),
        ),
        Observe(
          playback.styledSubtitles,
          builder: (context, subtitles) => switch (subtitles) {
            null => const SizedBox.shrink(),
            // Each new position is a frame for the device to draw over the video, so only these subtitles follow it.
            final StyledSubtitles subtitles => ObserveAll(
              [playback.position, playback.subtitleOffset, shape],
              builder: (context) => StyledView(
                scale: scale,
                subtitles: subtitles,
                clock: playback.clock,
                offset: playback.subtitleOffset.value,
                source: source,
                shape: shape.value,
                insets: insets,
              ),
            ),
          },
        ),
      ],
    );
  }
}
