import 'dart:math';

import 'package:core/core.dart';

/// The guide draws one spare row at either edge. Ask for programmes a few rows
/// at a time, so holding Down doesn't send a request for every channel.
class LiveWindow {
  LiveWindow(this.top, this.total, this.start);

  static const rows = 8;
  static const height = 93;
  static const width = 1350;
  static const batch = 5;
  final int top;
  final int total;
  final DateTime start;
  DateTime get end => start.add(guideSpan);
  Iterable<int> get kept => _range(top - 1, top + rows + 1);
  Iterable<int> get ahead => _range((top ~/ batch - 1) * batch, ((top + rows - 1) ~/ batch + 2) * batch);

  Iterable<int> _range(int first, int end) sync* {
    for (var i = max(0, first); i < min(end, total); i++) {
      yield i;
    }
  }

  int x(DateTime time) =>
      (time.difference(start).inMilliseconds * width / guideSpan.inMilliseconds).round().clamp(0, width);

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

String _two(int n) => n.toString().padLeft(2, '0');

String liveTime(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

String liveDate(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.day)}/${_two(local.month)}';
}

String liveHours(Programme programme) => '${liveTime(programme.start)} – ${liveTime(programme.end)}';

enum LiveButton { pause, guide, number, last, live, retry }

List<LiveButton> liveButtons({required bool failed, required bool previous, required bool behind}) => [
  failed ? LiveButton.retry : LiveButton.pause,
  LiveButton.guide,
  LiveButton.number,
  if (previous) LiveButton.last,
  if (!failed && behind) LiveButton.live,
];
