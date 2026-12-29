import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/button_row.dart';
import '../../components/button_tiles.dart';
import '../../components/channel_logo.dart';
import '../../components/detail_text.dart';
import '../../components/edges.dart';
import '../../components/hand_button.dart';
import '../../components/observe.dart';
import '../../components/pressable.dart';
import '../../components/room.dart';
import '../../components/row_list.dart';
import '../../components/spoken_heading.dart';
import '../../components/way_back.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../limits/time_sign.dart';
import '../live_tv/live_tv_texts.dart';
import '../live_tv/on_channel.dart';
import '../live_tv/programme_rows.dart';
import '../unnoted.dart';
import 'hand_buttons.dart';
import 'seek_bubble.dart';
import 'stand.dart';
import 'subtitle_wait.dart';
import 'timeline.dart';
import 'video_clock.dart';
import 'video_stage.dart';

/// What the controls under a finger say about a video, whether that is a film or a channel.
class VideoCaption {
  const VideoCaption({required this.title, this.detail = '', this.channel, this.plan = RecordingPlan.none});

  factory VideoCaption.of(BaseItemDto item) => VideoCaption(
    title: item.name ?? '',
    detail: [if (item.type == BaseItemKind.episode) ?item.seriesName, ?item.episodeCode].join(' · '),
  );

  factory VideoCaption.on(ChannelMoment moment, GuideSettings settings) {
    final ChannelMoment(:channel, :now, :programme) = moment;
    return VideoCaption(
      channel: channel,
      title: programme?.name ?? (now.isLoaded ? t('no_guide') : ''),
      detail: programme == null ? '' : [?badgeOf(programme, settings), ?episodeOf(programme)].join(' · '),
      plan: programme?.plan ?? RecordingPlan.none,
    );
  }

  final String title;
  final String detail;

  /// Where it is on. Null for what is no channel.
  final BaseItemDto? channel;
  final RecordingPlan plan;
}

/// The controls of a video for fingers, on the picture and below it. See [VideoStage].
class HandControls extends StatelessWidget {
  const HandControls({
    super.key,
    required this.stage,
    required this.isShown,
    required this.isArriving,
    this.isDim = false,
    this.cover,
    this.canChangeChannel = false,
    required this.caption,
    required this.player,
    required this.scrubber,
    required this.timelineNode,
    required this.buttonsNode,
    required this.actions,
    required this.tools,
    this.lowerTools = const [],
    required this.isReady,
    this.programme,
    this.line,
    this.note,
    required this.onPoint,
    this.before,
    this.after,
    this.info,
    this.list,
    this.panels = const {},
    this.offer,
  });

  /// What those at the head of a picture take.
  static const headHeight = 64.0;

  /// The same for the arrow alone.
  static const _arrowHeight = 56.0;

  /// What those at the foot of a page take that is all picture.
  static double footIn(BuildContext context) => _footMargin(context) + 2 * _lineHeight + _lineGap;

  static double _footMargin(BuildContext context) => max(8, WithinEdges.of(context).bottom);

  static const _lineHeight = 48.0;
  static const _lineGap = 2.0;

  /// The button in the middle, which is the largest, and how much of what it leaves is above it.
  static const _middle = 76.0;
  static const _aboveMiddle = 0.46;

  /// Where the buttons in the middle of a page begin that is all picture. They keep clear of a [WhiteOffer] also while
  /// there is none, so that they do not move when it comes, just before a finger is there.
  static double _middleTopIn(BuildContext context, double height) =>
      min((height - _middle) * _aboveMiddle, height - footIn(context) - BroadButton.height - _middle);

  final VideoStage stage;

  /// Whether those on the picture are in sight. The others always are.
  final bool isShown;

  /// Whether those have only just come, so that taps still go to the picture behind them.
  final bool isArriving;

  /// Whether nobody has touched what is below the picture for a while, so that it does not shine beside it.
  final bool isDim;

  /// Stands on the picture and needs an answer first.
  final Widget? cover;
  final bool canChangeChannel;
  final VideoCaption caption;
  final QueuePlayer player;
  final Scrubber scrubber;
  final FocusNode timelineNode;
  final FocusNode buttonsNode;
  final List<RowAction> actions;

  /// At the upper right of the picture.
  final List<HandTool> tools;

  /// At the lower right of a page that is all picture.
  final List<HandTool> lowerTools;

  /// Until then there is only a title to show.
  final bool isReady;

  /// See [Timeline.programme].
  final ProgrammeTimes? programme;

  /// Stands where the timeline does while there is none.
  final Widget? line;

  /// A quiet word right above the timeline. Only below the picture.
  final Widget? note;

  /// See [Timeline.onPoint].
  final ValueChanged<bool> onPoint;

  /// What comes before and after this: another video, or another channel. Null where it has no button.
  final HandTool? before;
  final HandTool? after;

  /// See [PlaybackInfo]. Only below the picture.
  final Widget? info;

  /// Rows below everything else, see [ListHead].
  final Widget? list;
  final Map<String, Widget> panels;
  final Widget? offer;

  @override
  Widget build(BuildContext context) => switch (stage.form) {
    ControlsForm.below when stage.onStand => Stand(
      kind: caption.channel != null
          ? 'live'
          : player.state.value.item?.type == BaseItemKind.episode
          ? 'episode'
          : 'film',
      panels: cover == null || canChangeChannel ? panels : const {},
      tools: [
        if (canChangeChannel && cover != null) ...[
          if (before != null) HandButton.tool(before!, size: 56),
          if (after != null) HandButton.tool(after!, size: 56),
        ] else
          for (final tool in tools) HandButton.tool(tool, size: 48),
      ],
      cover: cover,
      controls: _StandControls(controls: this),
    ),
    ControlsForm.below => Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            SizedBox(height: stage.picture.top),
            cover == null
                ? SizedBox(
                    height: stage.picture.height,
                    child: IgnorePointer(
                      ignoring: isArriving,
                      child: Fading(isShown: isShown, child: _buildAbove(context)),
                    ),
                  )
                : _buildCovered(context),
            SizedBox(height: stage.rest.top - stage.picture.bottom),
            Expanded(child: _buildBelow(context)),
          ],
        ),
        if (BarSide.of(context) case final UprightBars bars)
          // Below the picture, where they need not come and go.
          BarSide.placeAll(BarSide.from(bars, stage.picture.bottom + BarSide.gap), [
            const BackArrow(),
            if (cover == null)
              for (final tool in tools) HandButton.tool(tool, size: BarSide.button, ground: BarSide.ground),
          ]),
      ],
    ),
    _ => Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          ignoring: isArriving,
          child: Fading(
            isShown: isShown,
            child: _Over(controls: this),
          ),
        ),
        ?cover,
      ],
    ),
  };

  /// Nothing where bars stand upright, because all of it is there.
  Widget _buildAbove(BuildContext context) => BarSide.of(context) != null
      ? const SizedBox.expand()
      : Stack(
          children: [
            const Positioned(top: 0, left: 0, right: 0, height: 80, child: _Veil.above()),
            _buildHead(tools),
          ],
        );

  Widget _buildHead(List<HandTool> tools) => Positioned(
    top: 4,
    left: 8,
    right: 8,
    child: Row(
      children: [const BackArrow(isBare: true), const Spacer(), for (final tool in tools) HandButton.tool(tool)],
    ),
  );

  /// Never cut off. What is below the picture makes room for as much as that needs.
  Widget _buildCovered(BuildContext context) => Stack(
    children: [
      Container(
        margin: const EdgeInsets.only(top: _arrowHeight),
        constraints: BoxConstraints(minHeight: stage.picture.height - _arrowHeight),
        child: RoomScope(
          room: Room(step: Room.of(context).step, isLow: true),
          child: cover!,
        ),
      ),
      if (BarSide.of(context) == null) _buildHead(const []),
    ],
  );

  Widget _buildBelow(BuildContext context) => AnimatedOpacity(
    // Whoever asked for the [info] reads it while the video plays.
    opacity: isDim && info == null ? _dimmed : 1,
    duration: shadeDuration,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _widest),
        child: list == null
            ? SingleChildScrollView(child: _Block(controls: this))
            : ListHead(
                head: _Block(controls: this),
                child: list!,
              ),
      ),
    ),
  );

  static const _dimmed = 1 / 3;
  static const _widest = 760.0;

  Widget _buildLine() => SizedBox(
    height: _lineHeight,
    child: isReady && player.canSeek
        ? Timeline(
            player: player,
            scrubber: scrubber,
            focusNode: timelineNode,
            programme: programme,
            form: stage.form,
            onPoint: onPoint,
          )
        : line,
  );

  /// How far behind a broadcast or a running recording that is, where one could be at live.
  Widget _buildBehind(TextStyle style) => ObserveAll(
    [player.playback.position, player.playback.reach],
    builder: (context) => isReady && player.playback.isBehind
        ? Text(describeBehind(player.playback.behind), style: style.copyWith(color: Palette.recordingText))
        : const SizedBox.shrink(),
  );

  List<Widget> _buildSteps(BuildContext context, {required double middle, required double size, Color? ground}) {
    final profile = SessionScope.of(context).profile;
    final canSeek = isReady && player.canSeek;
    Widget skip(int direction, Duration length) => HandButton(
      label: t(direction < 0 ? 'skip_back' : 'skip_forward'),
      onPress: canSeek ? () => scrubber.move(direction) : null,
      size: size,
      ground: ground ?? Palette.clear,
      child: SkipSign(length: length, isForward: direction > 0),
    );
    final isPaused = player.playback.state.value.phase == PlaybackPhase.paused;
    return [
      skip(-1, profile.skipBackLength),
      HandButton(
        label: t(isPaused ? 'play' : 'pause'),
        onPress: isReady ? () => unawaited(player.togglePause()) : null,
        size: middle,
        ground: ground ?? Palette.surfaceRaised,
        child: Icon(isPaused ? AppIcons.play : AppIcons.pause, size: 40, color: Palette.text),
      ),
      skip(1, profile.skipForwardLength),
    ];
  }
}

/// On a stand the title, line and main buttons stay together even when the list beside them scrolls.
class _StandControls extends StatelessWidget {
  const _StandControls({required this.controls});

  final HandControls controls;

  @override
  Widget build(BuildContext context) {
    final HandControls(:caption, :before, :after, :info, :note, :offer) = controls;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(caption.title, style: TextStyles.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          if (caption.channel case final channel?)
            Text(describeChannel(channel), style: TextStyles.small, maxLines: 1, overflow: TextOverflow.ellipsis)
          else if (caption.detail.isNotEmpty)
            Text(caption.detail, style: TextStyles.small, maxLines: 1, overflow: TextOverflow.ellipsis),
          ?note,
          controls._buildLine(),
          LayoutBuilder(
            builder: (context, space) {
              final middle = MediaQuery.heightOf(context) < 310 ? 80.0 : 88.0;
              final count = 2 + (before == null ? 0 : 1) + (after == null ? 0 : 1);
              final size = min(72.0, (space.maxWidth - middle) / count);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  if (before != null) HandButton.tool(before, size: size, iconSize: 34),
                  ...controls._buildSteps(context, middle: middle, size: size),
                  if (after != null) HandButton.tool(after, size: size, iconSize: 34),
                ],
              );
            },
          ),
          SizedBox(height: MediaQuery.heightOf(context) >= 360 ? 12 : 6),
          ButtonRow(kind: RowKind.tiles, focusNode: controls.buttonsNode, actions: controls.actions),
          ?offer,
          ?info,
        ],
      ),
    );
  }
}

/// Everything below the picture that is no list.
class _Block extends StatelessWidget {
  const _Block({required this.controls});

  static const _logo = Size(44, 26);

  /// Of nearly every phone. On narrower pages the buttons are closer together.
  static const _usualWidth = 350.0;

  /// Of the button in the middle, and between three of them.
  static const _middle = 72.0;
  static const _gap = 36.0;

  final HandControls controls;

  @override
  Widget build(BuildContext context) {
    final HandControls(:caption, :before, :after, :info) = controls;
    // Five of them take all of a narrow page, and three stay together.
    final isTight = Room.of(context).isNarrow && before != null;
    final usualSize = MediaQuery.sizeOf(context).width < _usualWidth ? 48.0 : 56.0;
    return Padding(
      padding: Room.marginsOf(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: controls.stage.rest.top > controls.stage.picture.bottom ? 34 : 18),
          if (caption.channel case final BaseItemDto channel)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                spacing: 10,
                children: [
                  if (channel.channelLogo != null)
                    ChannelLogo(logo: channel.channelLogo, name: channel.name ?? '', size: _logo),
                  Expanded(
                    child: Text(
                      describeChannel(channel),
                      style: TextStyles.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          Row(
            spacing: 10,
            children: [
              Flexible(
                child: SpokenHeading(
                  child: Text(caption.title, style: TextStyles.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              ),
              if (caption.plan != RecordingPlan.none) PlanMark(plan: caption.plan),
              const UnnotedSign(),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 14,
            runSpacing: 2,
            children: [
              if (caption.detail.isNotEmpty) SpokenAside(child: DetailText(caption.detail, style: TextStyles.small)),
              if (caption.channel == null && controls.isReady) VideoClock.end(playback: controls.player.playback),
              if (controls.isReady && SessionScope.of(context).time.isLimited)
                TimeSign.nearEnd(style: TextStyles.small),
              // The white button for the same is on the picture, and gone after a while.
              Pressable(
                onPress: () => unawaited(controls.player.catchUp()),
                child: controls._buildBehind(TextStyles.small),
              ),
            ],
          ),
          // Nothing moves when it comes.
          Container(
            height: SubtitleWait.heightIn(context),
            margin: const EdgeInsets.only(top: 2),
            alignment: AlignmentDirectional.centerStart,
            child: controls.note,
          ),
          controls._buildLine(),
          const SizedBox(height: 10),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isTight ? 6 : 0),
            // Beside upright bars even those can be too many at a high zoom level.
            child: LayoutBuilder(
              builder: (context, space) {
                final others = 2 + (before == null ? 0 : 1) + (after == null ? 0 : 1);
                final size = min(usualSize, (space.maxWidth - _middle) / others);
                final left = space.maxWidth - _middle - others * size;
                return Row(
                  mainAxisAlignment: isTight ? MainAxisAlignment.spaceBetween : MainAxisAlignment.center,
                  spacing: isTight ? 0 : min(_gap, left / others),
                  children: [
                    if (before != null) HandButton.tool(before, size: size, iconSize: 30),
                    ...controls._buildSteps(context, middle: _middle, size: size),
                    if (after != null) HandButton.tool(after, size: size, iconSize: 30),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          ButtonRow(kind: RowKind.tiles, focusNode: controls.buttonsNode, actions: controls.actions),
          if (info != null) Padding(padding: const EdgeInsets.only(top: 22), child: info),
        ],
      ),
    );
  }
}

/// All of the controls on the picture.
class _Over extends StatelessWidget {
  const _Over({required this.controls});

  /// Around the signs on the buttons: those with names, and those without.
  static const _nameInset = 12.0;
  static const _signInset = 11.0;

  final HandControls controls;

  @override
  Widget build(BuildContext context) => ObserveWhat(
    [controls.scrubber.target, controls.scrubber.sign],
    read: () => controls.scrubber.isHeld || controls.scrubber.isSought,
    // Whoever looks for a place sees that, and where the line leads.
    builder: (context, isLooking) => _buildAll(context, isLooking: isLooking || controls.cover != null),
  );

  Widget _buildAll(BuildContext context, {required bool isLooking}) {
    final HandControls(:tools, :lowerTools, :stage) = controls;
    final sides = Room.sidesOf(context);
    final edges = WithinEdges.of(context);
    Widget unlessLooking(Widget child) =>
        Visibility(visible: !isLooking, maintainState: true, maintainAnimation: true, maintainSize: true, child: child);
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned(top: 0, left: 0, right: 0, height: 130, child: _Veil.above()),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: min(220, stage.picture.height * 0.6),
          child: const _Veil.below(),
        ),
        Positioned(
          top: max(6, edges.top),
          left: max(8, sides.left - _signInset),
          right: max(8, sides.right - _signInset),
          child: Row(
            spacing: 8,
            children: [
              const BackArrow(isBare: true),
              Expanded(child: _OverCaption(controls: controls)),
              unlessLooking(
                Row(mainAxisSize: MainAxisSize.min, children: [for (final tool in tools) HandButton.tool(tool)]),
              ),
            ],
          ),
        ),
        Positioned(
          top: HandControls._middleTopIn(context, stage.picture.height),
          left: 0,
          right: 0,
          child: Center(
            child: unlessLooking(
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 56,
                children: controls._buildSteps(context, middle: HandControls._middle, size: 60, ground: Palette.scrim),
              ),
            ),
          ),
        ),
        // The signs on the buttons begin and end where the line does.
        Positioned(
          left: sides.left - _nameInset,
          right: sides.right - _signInset,
          bottom: HandControls._footMargin(context),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: _nameInset, right: _signInset),
                child: controls._buildLine(),
              ),
              const SizedBox(height: HandControls._lineGap),
              unlessLooking(
                Row(
                  children: [
                    Expanded(
                      child: ButtonRow(
                        focusNode: controls.buttonsNode,
                        actions: controls.actions,
                        isQuiet: true,
                        inset: _nameInset,
                      ),
                    ),
                    if (controls.isReady && SessionScope.of(context).time.isLimited)
                      TimeSign.nearEnd(padding: const EdgeInsets.only(right: 14), style: TextStyles.small),
                    if (controls.isReady) VideoClock.end(playback: controls.player.playback),
                    for (final tool in lowerTools) HandButton.tool(tool, size: 48),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OverCaption extends StatelessWidget {
  const _OverCaption({required this.controls});

  final HandControls controls;

  @override
  Widget build(BuildContext context) {
    final VideoCaption(:title, :detail, :channel, :plan) = controls.caption;
    // Nothing muted: a bright picture shines through the veil.
    final small = TextStyles.small.copyWith(color: Palette.text);
    return SpokenHeading(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 12,
            children: [
              Flexible(
                child: Text(title, style: TextStyles.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              if (channel != null)
                Flexible(
                  child: Text(describeChannel(channel), style: small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              if (plan != RecordingPlan.none) PlanMark(plan: plan),
              const UnnotedSign(),
            ],
          ),
          Row(
            spacing: 12,
            children: [
              if (detail.isNotEmpty)
                Flexible(
                  child: Text(detail, style: small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              controls._buildBehind(small),
            ],
          ),
        ],
      ),
    );
  }
}

/// Makes words readable at an edge of the picture.
class _Veil extends StatelessWidget {
  const _Veil.above() : _isAbove = true;

  const _Veil.below() : _isAbove = false;

  final bool _isAbove;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: _isAbove ? Alignment.bottomCenter : Alignment.topCenter,
          end: _isAbove ? Alignment.topCenter : Alignment.bottomCenter,
          colors: const [Palette.clear, Palette.scrim],
          stops: _isAbove ? null : const [0, 0.55],
        ),
      ),
    ),
  );
}
