import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/line_mouse.dart';
import '../../components/mark_keys.dart';
import '../../components/mark_label.dart';
import '../../components/mark_motion.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/spoken_line.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../input/hands.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../player/timeline.dart';

/// Where another device is, and the way to another place there. It goes once the hand rests, because each
/// jump takes the device a moment.
class ControlTimeline extends StatefulWidget {
  const ControlTimeline({super.key, required this.remote, required this.focusNode});

  final RemotePlayer remote;
  final FocusNode focusNode;

  @override
  State<ControlTimeline> createState() => _ControlTimelineState();
}

class _ControlTimelineState extends State<ControlTimeline> {
  /// Of the times beside the line. Larger ones would leave nothing of it on a phone.
  static const _mostGrowth = 1.3;

  late final Profile _profile = SessionScope.of(context).profile;
  late final AppClock _clock = ServicesScope.of(context).clock;
  late final _mark = RemoteMark(remote: _remote, profile: _profile, steady: () => _clock.steady);
  late final Timer _refresh;
  bool _hasFocus = false;

  RemotePlayer get _remote => widget.remote;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(playbackTick, (_) => _remote.isPlaying ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _refresh.cancel();
    _mark.cancel();
    super.dispose();
  }

  Duration _placeAfter(int direction) {
    final place = (_mark.target.value ?? _remote.position) + _mark.skipOf(direction) * direction;
    final last = _mark.last;
    return place.isNegative ? Duration.zero : (place > last ? last : place);
  }

  @override
  Widget build(BuildContext context) => MarkKeys(
    mark: _mark,
    focusNode: widget.focusNode,
    onSelect: () => unawaited(_remote.togglePause()),
    onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
    child: ObserveAll([_mark.target, _mark.sign], builder: _buildLine),
  );

  Widget _buildLine(BuildContext context) {
    final target = _mark.target.value;
    final style = TextStyles.label.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final position = _remote.position;
    final left = _remote.duration - (target ?? position);
    // Under a thumb the line has all the room that the times leave, whatever they need. It stays as long while they change.
    final isInHand = Hands.of(context) != null && !Room.of(context).isAmple;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: _mostGrowth);
    final longest = formatClock(_remote.duration);
    Widget time(String text, {required double width, bool isLeft = false}) => isInHand
        ? Stack(
            alignment: isLeft ? Alignment.centerRight : Alignment.centerLeft,
            children: [
              Visibility.maintain(
                visible: false,
                child: ExcludeSemantics(
                  child: Text(isLeft ? '-$longest' : longest, style: style, textScaler: scaler),
                ),
              ),
              Text(text, style: style, textScaler: scaler),
            ],
          )
        : SizedBox(
            width: width,
            child: Text(text, style: style, textAlign: isLeft ? TextAlign.right : null),
          );
    final span = TimelineSpan(end: _remote.duration);
    final areFingers = Hands.areFingers(context);
    final canSeek = _remote.playState.canSeek ?? false;
    Aim aim(LineSpot spot) => _mark.aim(span.placeAt(spot.share), reach: Duration.zero);
    final track = MarkMotion(
      mark: _mark,
      span: span,
      builder: (context, mark) => TimelineTrack(
        span: span,
        position: position,
        mark: mark,
        target: target,
        hasFocus: _hasFocus,
        isForFingers: areFingers,
        above: MarkLabel(mark: _mark, share: mark, describe: formatClock),
      ),
    );
    final line = Row(
      spacing: isInHand ? 12 : 18,
      children: [
        time(formatClock(target ?? position), width: 74),
        Expanded(
          child: canSeek
              ? LineMouse(
                  // What someone takes hold of in one title is no place in the next.
                  key: ValueKey(_remote.item?.id),
                  describe: (_, spot) {
                    final place = aim(spot).place;
                    return (
                      share: span.shareOf(place),
                      child: LineLabel(formatClock(place), sign: formatScale(spot.scale)),
                    );
                  },
                  onHold: (spot) => _mark.hold(aim(spot)),
                  onDrop: _mark.confirm,
                  onCancel: _mark.cancel,
                  finest: span.finest,
                  isHeld: () => _mark.isHeld,
                  child: track,
                )
              : track,
        ),
        time(_remote.duration == Duration.zero ? '' : '-${formatClock(left)}', width: 82, isLeft: true),
      ],
    );
    return _tell(line, isSpoken: areFingers);
  }

  /// Someone who cannot see the line goes along it in steps.
  Widget _tell(Widget line, {required bool isSpoken}) => SpokenLine(
    item: _remote.item,
    value: formatClock(_mark.target.value ?? _remote.position),
    valueAfter: (direction) => formatClock(_placeAfter(direction)),
    onStep: _remote.playState.canSeek ?? false ? _mark.move : null,
    isSpoken: isSpoken,
    child: line,
  );
}
