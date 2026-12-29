import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/fold_page.dart';
import '../../components/line_mouse.dart';
import '../../components/mark_label.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import 'seek_preview.dart';

/// What there is at a place in the video: its picture, the time, and what the part there is called.
class SeekBubble extends StatelessWidget {
  const SeekBubble({
    super.key,
    required this.player,
    required this.place,
    required this.isLive,
    this.programme,
    this.rest = Duration.zero,
    this.sign,
    this.isRunning = false,
    this.isForFingers = false,
  });

  /// Under fingers, which hold screens where the picture itself is not much larger.
  static const width = 224.0;

  final QueuePlayer player;
  final Duration place;

  /// Whether that is what is broadcast now.
  final bool isLive;

  /// See [Timeline.programme].
  final ProgrammeTimes? programme;

  /// See [SeekPreviewImage.rest].
  final Duration rest;

  /// How the hand moves the mark right now, beside the time.
  final String? sign;

  /// See [SeekPreviewImage.isRunning]. What is there has no name meanwhile.
  final bool isRunning;

  /// Whether it has no edges of its own, and says how far behind a broadcast that is.
  final bool isForFingers;

  Playback get _playback => player.playback;

  double get _width => isForFingers ? width : SeekPreviewImage.usualWidth;

  @override
  Widget build(BuildContext context) {
    final previews = previewsOf(context, player, width: _width);
    final picture = previews == null
        ? _pictureOf(_chapterAt(player, place))
        : SeekPreviewImage(previews: previews, position: place, rest: rest, isRunning: isRunning, width: _width);
    if (isForFingers && FoldPage.acrossOf(context) != null) {
      return LayoutBuilder(
        builder: (context, space) {
          final height = _width / (previews?.aspectRatio ?? (16 / 9));
          final words = MediaQuery.textScalerOf(context).scale(TextStyles.heading.fontSize!) * 1.6 + 16;
          if (picture == null || height + words > space.maxHeight) {
            return FittedBox(fit: BoxFit.scaleDown, child: _buildTime(context, onlyTime: true));
          }
          return _content(context, picture);
        },
      );
    }
    return _content(context, picture);
  }

  Widget _content(BuildContext context, Widget? picture) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 8,
    children: [
      if (picture != null) isForFingers ? _frameSoftly(picture) : _frame(picture),
      isForFingers ? _buildTime(context) : _buildWords(context),
    ],
  );

  Widget _frame(Widget picture) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(border: Border.all(color: Palette.focus, width: 2)),
    child: picture,
  );

  Widget _frameSoftly(Widget picture) => SizedBox(
    width: _width,
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: Palette.focus, width: 2),
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(Sizes.radius), child: picture),
    ),
  );

  Widget _buildWords(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(Sizes.radius)),
    child: switch (sign) {
      final String sign => SignedTime(
        _told(context),
        sign: sign,
        name: isRunning || isLive ? null : _nameAt(context, player, place),
        style: TextStyles.label,
      ),
      null => Text(
        isRunning ? _told(context) : describePlace(context, player, place, isLive: isLive, programme: programme),
        style: TextStyles.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    },
  );

  String _told(BuildContext context) => isLive ? t('live') : _timeAt(context, player, place, programme);

  Widget _buildTime(BuildContext context, {bool onlyTime = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(color: Palette.scrim, borderRadius: BorderRadius.circular(Sizes.radius)),
    child: onlyTime
        ? Text(_told(context), style: TextStyles.heading)
        : switch (sign) {
            final String sign => SignedTime(
              _told(context),
              sign: sign,
              name: isRunning ? null : _describeWhere(context),
              style: TextStyles.heading,
              nameStyle: TextStyles.small.copyWith(color: Palette.text),
            ),
            null => Text.rich(
              TextSpan(
                style: TextStyles.small.copyWith(color: Palette.text),
                children: [
                  TextSpan(
                    text: _told(context),
                    style: TextStyles.heading.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  if (_describeWhere(context) case final String where) TextSpan(text: '   $where'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          },
  );

  /// Of a broadcast people want to know how old it is, and of anything else what comes there.
  String? _describeWhere(BuildContext context) => switch (_playback) {
    _ when isLive => null,
    Playback(isComingIn: true) => describeBehind(_playback.reach.value - place),
    _ => _nameAt(context, player, place),
  };

  /// Better than nothing for a video without previews.
  Widget? _pictureOf(Chapter? chapter) => chapter?.picture == null
      ? null
      : AspectRatio(
          aspectRatio: 16 / 9,
          child: ArtworkImage(artwork: chapter!.picture, width: _width, icon: AppIcons.movie),
        );
}

/// Where the next press leads, beside the [SeekBubble] of where the mark is.
class SeekStep extends StatelessWidget {
  const SeekStep({super.key, required this.player, required this.aim, required this.from, this.programme});

  static const width = 156.0;

  final QueuePlayer player;
  final Aim aim;

  /// Where the mark is.
  final Duration from;

  /// See [Timeline.programme].
  final ProgrammeTimes? programme;

  @override
  Widget build(BuildContext context) {
    // The same ones as those of the mark.
    final previews = previewsOf(context, player, width: SeekPreviewImage.usualWidth);
    final (:place, :isLive) = aim;
    final hasPicture = previews != null && previews.at(place) != previews.at(from);
    final time = isLive ? t('live') : _timeAt(context, player, place, programme);
    // The clock of a broadcast has no seconds.
    if (place == from || !hasPicture && time == _timeAt(context, player, from, programme)) {
      return const SizedBox.shrink();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (hasPicture) SeekStepImage(previews: previews, position: place, width: width),
        StepLabel(time),
      ],
    );
  }
}

/// Null when the server has made none.
SeekPreviews? previewsOf(BuildContext context, QueuePlayer player, {required double width}) =>
    switch (player.playback.state.value) {
      PlaybackState(:final BaseItemDto item, :final MediaSourceInfo source) => SeekPreviews.of(
        item,
        source,
        maxWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
      ),
      _ => null,
    };

/// The time at a [place] in a video, and what the part there is called.
String describePlace(
  BuildContext context,
  QueuePlayer player,
  Duration place, {
  required bool isLive,
  required ProgrammeTimes? programme,
}) => isLive ? t('live') : [_timeAt(context, player, place, programme), ?_nameAt(context, player, place)].join('   ');

/// `10 min behind live`, or `0:20 behind live` within the first minute.
String describeBehind(Duration behind) =>
    t('behind_live', {'time': behind.inMinutes < 1 ? formatClock(behind) : formatMinutes(behind)});

String _timeAt(BuildContext context, QueuePlayer player, Duration place, ProgrammeTimes? programme) => programme == null
    ? formatClock(place)
    : formatTime(SessionScope.of(context).liveTv.now().subtract(player.playback.reach.value - place));

String? _nameAt(BuildContext context, QueuePlayer player, Duration place) =>
    (ServicesScope.of(context).platform.isNear ? _partAt(player, place) : null) ?? _chapterAt(player, place)?.name;

String? _partAt(QueuePlayer player, Duration place) =>
    switch (player.parts.value.where((part) => part.contains(place)).firstOrNull?.type) {
      MediaSegmentType.intro => t('part_intro'),
      MediaSegmentType.outro => t('part_credits'),
      MediaSegmentType.recap => t('part_recap'),
      MediaSegmentType.preview => t('part_preview'),
      MediaSegmentType.commercial => t('part_commercial'),
      _ => null,
    };

Chapter? _chapterAt(QueuePlayer player, Duration place) {
  final chapters = player.chapters.value;
  return chapters.elementAtOrNull(max(0, chapters.indexAt(place)));
}
