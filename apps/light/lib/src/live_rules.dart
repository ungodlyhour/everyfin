import 'dart:math';

import 'package:core/core.dart';
import 'package:core/format.dart';

/// The guide draws one spare row at either edge. Ask for programmes a few rows
/// at a time, so holding Down doesn't send a request for every channel.
class LiveWindow {
  LiveWindow(this.top, this.total, this.start, {required this.width, this.rows = 8, this.span = guideSpan});

  final int rows;
  final int width;
  final Duration span;
  static const batch = 5;
  final int top;
  final int total;
  final DateTime start;
  DateTime get end => start.add(span);
  Iterable<int> get kept => _range(top - 1, top + rows + 1);
  Iterable<int> get ahead => _range((top ~/ batch - 1) * batch, ((top + rows - 1) ~/ batch + 2) * batch);

  Iterable<int> _range(int first, int end) sync* {
    for (var i = max(0, first); i < min(end, total); i++) {
      yield i;
    }
  }

  int x(DateTime time) => (time.difference(start).inMilliseconds * width / span.inMilliseconds).round().clamp(0, width);

  /// Keep even a minute-long bulletin reachable.
  Iterable<({GuideCell cell, int left, int width})> visible(List<GuideCell> cells) sync* {
    final until = end;
    for (final cell in cells) {
      if (cell.start.isBefore(until) && cell.end.isAfter(start)) {
        final left = min(width - 1, x(cell.start));
        yield (cell: cell, left: left, width: max(1, x(cell.end) - left));
      }
    }
  }
}

String liveTime(DateTime time) => formatTime(time.toLocal());

enum LiveButton { pause, channels, number, last, record, guide, favorite, more, live, retry }

List<LiveButton> liveButtons({
  required bool failed,
  required bool previous,
  required bool behind,
  bool record = false,
  bool favorite = false,
}) => [
  failed ? LiveButton.retry : LiveButton.pause,
  LiveButton.channels,
  LiveButton.number,
  if (previous) LiveButton.last,
  if (record) LiveButton.record,
  LiveButton.guide,
  if (favorite) LiveButton.favorite,
  if (!failed) LiveButton.more,
  if (!failed && behind) LiveButton.live,
];
