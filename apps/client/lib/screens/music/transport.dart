import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../components/item_card.dart';
import '../../components/line_mouse.dart';
import '../../components/mark_keys.dart';
import '../../components/mark_label.dart';
import '../../components/mark_motion.dart';
import '../../components/observe.dart';
import '../../components/pressable.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/spinner.dart';
import '../../components/spoken_line.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../input/hands.dart';
import '../../input/remote.dart';
import '../../input/tab_stops.dart';
import '../../theme.dart';

/// Where the song is. Left and right move through it.
class SongTimeline extends StatefulWidget {
  const SongTimeline({
    super.key,
    required this.player,
    required this.scrubber,
    required this.focusNode,
    required this.onSelect,
  });

  final QueuePlayer player;
  final Scrubber scrubber;
  final FocusNode focusNode;
  final VoidCallback onSelect;

  @override
  State<SongTimeline> createState() => _SongTimelineState();
}

class _SongTimelineState extends State<SongTimeline> {
  Scrubber get _scrubber => widget.scrubber;
  bool _hasFocus = false;

  void _drop() {
    _scrubber.confirm();
    widget.focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final playback = widget.player.playback;
    return MarkKeys(
      mark: _scrubber,
      focusNode: widget.focusNode,
      onSelect: widget.onSelect,
      onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
      skip: songStep,
      // It is there in a moment.
      rest: Duration.zero,
      // Moves twice a second, and nothing else on the screen has to be drawn again for it.
      child: RepaintBoundary(
        child: ObserveAll([
          playback.position,
          playback.state,
          _scrubber.target,
          _scrubber.sign,
        ], builder: (context) => _tell(_buildLine())),
      ),
    );
  }

  Widget _buildLine() {
    final playback = widget.player.playback;
    final PlaybackState(:item, :duration) = playback.state.value;
    final position = _scrubber.target.value ?? playback.position.value;
    final isLit = _hasFocus || _scrubber.isHeld;
    final span = TimelineSpan(end: duration);
    final track = MarkMotion(
      mark: _scrubber,
      span: span,
      builder: (context, share) => Stack(
        clipBehavior: Clip.none,
        children: [
          _Track(share: share, isLit: isLit, hasKnob: isLit || Hands.areFingers(context)),
          Positioned(
            bottom: _Track._knob + MarkLabel.gap,
            left: 0,
            right: 0,
            height: 0,
            child: MarkLabel(mark: _scrubber, share: share, describe: _describe),
          ),
        ],
      ),
    );
    Aim aim(LineSpot spot) => _scrubber.aim(span.placeAt(spot.share), reach: span.length * spot.reach);
    return _Line(
      position: position,
      duration: duration,
      isLit: isLit,
      track: widget.player.canSeek && duration > Duration.zero
          ? LineMouse(
              // What someone takes hold of in one song is no place in the next.
              key: ValueKey(item?.id),
              describe: (_, spot) {
                final place = aim(spot).place;
                return (
                  share: span.shareOf(place),
                  child: LineLabel(formatClock(place), sign: formatScale(spot.scale), name: _nameAt(place)),
                );
              },
              onHold: (spot) => _scrubber.hold(aim(spot)),
              onDrop: _drop,
              onCancel: _scrubber.cancel,
              finest: span.finest,
              isHeld: () => _scrubber.isHeld,
              child: track,
            )
          : track,
    );
  }

  /// Someone who cannot see the line goes along it in steps.
  Widget _tell(Widget line) {
    final playback = widget.player.playback;
    final PlaybackState(:item, :duration) = playback.state.value;
    final position = playback.position.value;
    return SpokenLine(
      item: item,
      value: _describe(position),
      valueAfter: (direction) {
        final place = position + songStep * direction;
        return _describe(place.isNegative ? Duration.zero : (place > duration ? duration : place));
      },
      onStep: widget.player.canSeek && duration > Duration.zero
          ? (direction) => unawaited(widget.player.seekBy(songStep * direction))
          : null,
      isSpoken: Hands.areFingers(context),
      child: line,
    );
  }

  String _describe(Duration place) => [formatClock(place), ?_nameAt(place)].join('   ');

  /// An audiobook has chapters.
  String? _nameAt(Duration place) {
    final chapters = widget.player.chapters.value;
    return chapters.elementAtOrNull(max(0, chapters.indexAt(place)))?.name;
  }
}

/// How far the song is, how much of it is left, and the line between.
class _Line extends StatelessWidget {
  const _Line({required this.position, required this.duration, required this.isLit, required this.track});

  final Duration position;
  final Duration duration;
  final bool isLit;
  final Widget track;

  /// The least there is between the times, however large the texts are.
  static const _leastTrack = 72.0;

  /// Of the longest time in it, after a [sign].
  double _widthOf(String sign, TextStyle style, BuildContext context) =>
      measureText('$sign${formatClock(duration)}', style, context, (text) => text.width.ceilToDouble());

  @override
  Widget build(BuildContext context) {
    final style = TextStyles.label.copyWith(
      color: isLit ? Palette.text : Palette.textMuted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (Room.of(context).isAmple) {
      return _buildRow(style, gap: 18, before: 74, after: 82);
    }

    // Where a line is short, the times beside it take no more than they need, and leave some of it for a finger.
    const gap = 12.0;
    final (before, after) = (_widthOf('', style, context), _widthOf('-', style, context));
    return LayoutBuilder(
      builder: (context, space) {
        final share = min(1.0, (space.maxWidth - 2 * gap - _leastTrack) / (before + after));
        return _buildRow(style, gap: gap, before: before * share, after: after * share);
      },
    );
  }

  Widget _buildRow(TextStyle style, {required double gap, required double before, required double after}) {
    final left = duration - position;
    return Row(
      spacing: gap,
      children: [
        _buildTime(formatClock(position), style, width: before),
        Expanded(child: track),
        _buildTime(
          duration == Duration.zero ? '' : '-${formatClock(left.isNegative ? Duration.zero : left)}',
          style,
          width: after,
          isAtEnd: true,
        ),
      ],
    );
  }

  static Widget _buildTime(String time, TextStyle style, {required double width, bool isAtEnd = false}) => SizedBox(
    width: width,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: isAtEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Text(time, style: style),
    ),
  );
}

class _Track extends StatelessWidget {
  const _Track({required this.share, required this.isLit, required this.hasKnob});

  static const _knob = 18.0;

  /// How much of it is over, from 0 to 1, from frame to frame.
  final ValueListenable<double> share;
  final bool isLit;

  /// Whether it has something for a finger to take hold of.
  final bool hasKnob;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: _knob,
    child: CustomPaint(
      painter: _TrackPainter(share, thickness: isLit ? 9 : 5, knob: hasKnob ? _knob : 0),
    ),
  );
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.share, {required this.thickness, required this.knob}) : super(repaint: share);

  final ValueListenable<double> share;
  final double thickness;
  final double knob;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    final line = Rect.fromLTWH(0, middle - thickness / 2, size.width, thickness);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(line, Radius.circular(thickness / 2)))
      ..drawRect(line, Paint()..color = ProgressLine.ahead)
      ..drawRect(
        Rect.fromLTWH(line.left, line.top, line.width * share.value, thickness),
        Paint()..color = Palette.accent,
      )
      ..restore();
    if (knob > 0) {
      // It stays within the line.
      final along = knob / 2 + (size.width - knob) * share.value;
      canvas.drawCircle(Offset(along, middle), knob / 2, Paint()..color = Palette.focus);
    }
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.share != share || old.thickness != thickness || old.knob != knob;
}

class TransportButton {
  const TransportButton({
    required this.label,
    required this.icon,
    required this.onSelect,
    this.sign,
    this.isOn = false,
    this.isMain = false,
    this.isBusy = false,
    this.isFaint = false,
  });

  /// Shown under the button while the remote is on it.
  final String label;
  final IconData icon;

  /// Drawn instead of the [icon].
  final Widget Function(Color color)? sign;
  final VoidCallback onSelect;
  final bool isOn;

  /// The big one in the middle, where the remote starts.
  final bool isMain;
  final bool isBusy;

  /// Has nothing to do right now, but keeps its place.
  final bool isFaint;
}

/// Round buttons side by side, as one stop for the remote.
class TransportRow extends StatefulWidget {
  const TransportRow({
    super.key,
    required this.buttons,
    required this.focusNode,
    this.isSpread = false,
    this.onStand = false,
  });

  /// How high it is with [isSpread].
  static const spreadHeight = _RoundButton.largestSize;

  final List<TransportButton> buttons;
  final FocusNode focusNode;

  /// Whether they take the whole width, larger and with their names closer below them, as under a thumb.
  final bool isSpread;
  final bool onStand;

  @override
  State<TransportRow> createState() => _TransportRowState();
}

class _TransportRowState extends State<TransportRow> {
  static const _usualGap = 14.0;

  /// Of what each button has where there is no room for the usual size, the gap beside it included.
  static const _buttonShare = 0.8;

  /// How far a label runs out beyond its button.
  static const _labelReach = 60.0;

  late int _index = _mainIn(widget);
  bool _hasFocus = false;

  static int _mainIn(TransportRow row) => row.buttons.indexWhere((button) => button.isMain);

  /// An audiobook after a song has fewer buttons.
  @override
  void didUpdateWidget(TransportRow old) {
    super.didUpdateWidget(old);
    _index = (_index + _mainIn(widget) - _mainIn(old)).clamp(0, widget.buttons.length - 1);
  }

  bool _onPress(RemotePress press) {
    switch (press.key) {
      case RemoteKey.left:
        _highlight(_index - 1);
      case RemoteKey.right:
        _highlight(_index + 1);
      case RemoteKey.select:
        if (!press.isRepeat) {
          widget.buttons[_index].onSelect();
        }
      case _:
        return false;
    }
    return true;
  }

  bool _onTab(TabPress press) {
    final next = press.from(_index, count: widget.buttons.length);
    if (next != null) {
      _highlight(next);
    }
    return next != null;
  }

  void _highlight(int index) => setState(() => _index = index.clamp(0, widget.buttons.length - 1));

  /// As large as a finger wants it, where there is room for that.
  double get _middle => widget.onStand ? 88 : _RoundButton.largestSize;

  double _spreadSize(double width) =>
      min(widget.onStand ? 72 : _RoundButton.usualSize, (width - _middle) / (widget.buttons.length - 1));

  Widget _pressable(int index, {required Widget child}) => Pressable(
    onHighlight: ({required isPointed}) => index == _index ? null : _highlight(index),
    onPress: widget.buttons[index].onSelect,
    child: child,
  );

  @override
  Widget build(BuildContext context) => RemoteArea(
    focusNode: widget.focusNode,
    isAutofocused: true,
    onPress: _onPress,
    onTab: _onTab,
    onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final isTouched = Hands.areFingers(context);
        if (widget.isSpread) {
          final main = _mainIn(widget);
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (index, button) in widget.buttons.indexed)
                _pressable(
                  index,
                  child: _RoundButton(
                    button: button,
                    size: button.isMain ? _middle : _spreadSize(constraints.maxWidth),
                    iconSize: button.isMain ? 40 : ((index - main).abs() == 1 ? 36 : 26),
                    isFocused: _hasFocus && index == _index,
                    isWhite: button.isMain && isTouched,
                    hasLabelBeyond: true,
                    hideLabel: widget.onStand,
                    labelAlign: switch (index) {
                      0 => TextAlign.left,
                      _ when index == widget.buttons.length - 1 => TextAlign.right,
                      _ => TextAlign.center,
                    },
                  ),
                ),
            ],
          );
        }

        final share = (constraints.maxWidth - _RoundButton.mainSize) / (widget.buttons.length - 1);
        final size = min(_RoundButton.usualSize, share * _buttonShare);
        final gap = min(_usualGap, share - size);
        final isAtEdge = (share - size - gap) * (widget.buttons.length - 1) < 2 * _labelReach;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: gap,
          children: [
            for (final (index, button) in widget.buttons.indexed)
              _pressable(
                index,
                child: _RoundButton(
                  button: button,
                  size: button.isMain ? _RoundButton.mainSize : size,
                  iconSize: button.isMain ? 40 : size / 2,
                  isFocused: _hasFocus && index == _index,
                  isWhite: button.isMain && isTouched,
                  labelAlign: index == 0 && isAtEdge ? TextAlign.left : TextAlign.center,
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.button,
    required this.size,
    required this.iconSize,
    required this.isFocused,
    required this.isWhite,
    this.hasLabelBeyond = false,
    this.hideLabel = false,
    required this.labelAlign,
  });

  final TransportButton button;
  final double size;
  final double iconSize;
  final bool isFocused;

  /// Whether it is white without the remote, because it is the one thing to press.
  final bool isWhite;

  /// Whether its label is outside of what it takes, in the gap below it.
  final bool hasLabelBeyond;
  final bool hideLabel;
  final TextAlign labelAlign;

  static const mainSize = 72.0;
  static const largestSize = 76.0;
  static const usualSize = 54.0;

  /// Longer than the button is wide, so it runs out over both sides, or only to the right.
  static const _labelWidth = 320.0;
  static const _labelHeight = 20.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: button.isOn,
    enabled: !button.isFaint,
    label: button.label,
    child: hasLabelBeyond
        ? Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: max(size, largestSize),
                child: Center(child: _buildCircle()),
              ),
              if (!hideLabel)
                Positioned(left: 0, right: 0, bottom: -_labelHeight + 2, height: _labelHeight, child: _buildLabel()),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              SizedBox(
                height: mainSize,
                child: Center(child: _buildCircle()),
              ),
              SizedBox(width: size, height: _labelHeight, child: _buildLabel()),
            ],
          ),
  );

  Widget _buildLabel() => isFocused
      ? OverflowBox(
          alignment: switch (labelAlign) {
            TextAlign.left => Alignment.centerLeft,
            TextAlign.right => Alignment.centerRight,
            _ => Alignment.center,
          },
          maxWidth: _labelWidth,
          child: Text(
            button.label,
            style: TextStyles.small.copyWith(color: Palette.text),
            textAlign: labelAlign,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        )
      : const SizedBox.shrink();

  Widget _buildCircle() {
    final isLit = isFocused || isWhite;
    final color = switch (isLit ? Palette.onFocus : (button.isOn ? Palette.accent : Palette.text)) {
      final color when button.isFaint => color.withValues(alpha: 0.35),
      final color => color,
    };
    final icon = Icon(button.icon, size: iconSize, color: color);
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isLit ? Palette.focus : (button.isMain ? const Color(0x33FFFFFF) : Palette.clear),
          shape: BoxShape.circle,
        ),
        child: switch (button.sign) {
          null when button.isBusy => Center(
            child: Spinner(size: iconSize, color: isLit ? color : null, meanwhile: icon),
          ),
          null => icon,
          final sign => ExcludeSemantics(child: sign(color)),
        },
      ),
    );
  }
}
