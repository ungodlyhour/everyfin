import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../format.dart';
import '../scope.dart';
import '../theme.dart';
import 'backdrop.dart';
import 'facts_line.dart';
import 'room.dart';
import 'whole_words.dart';

/// Title, facts and summary of one item.
class ItemHeading extends StatelessWidget {
  /// As much of it as there is room for. Below the name nothing moves from one item to the next because of how long that is.
  const ItemHeading({super.key, required this.item, this.nameWidth, this.facts, this.summary})
    : hasOverview = true,
      _isWhole = false;

  /// As high as it has to be, for a page that scrolls.
  const ItemHeading.whole({super.key, required this.item, required this.facts, required this.hasOverview})
    : nameWidth = null,
      summary = null,
      _isWhole = true;

  /// Longer lines are hard to read.
  static const widest = 660.0;

  /// What long names shrink to at most, before they are cut off.
  static const _smallestName = 0.65;
  static const _overviewLines = 2;
  static const _overviewSpace = 10.0;

  final BaseItemDto item;

  /// How far a name may go where that is wider than the rest should be. One that is too long for it even in smaller letters
  /// has two lines then, of which the first begins above the heading.
  final double? nameWidth;
  final String? summary;

  /// All that is known, unless told otherwise.
  final List<ShortFact>? facts;
  final bool hasOverview;
  final bool _isWhole;

  @override
  Widget build(BuildContext context) {
    final isEpisode = item.type == BaseItemKind.episode;
    final second = isEpisode
        ? item.name
        : item.isMusic
        ? [item.artistLine, if (item.isSong) ?item.album].where((part) => part.isNotEmpty).join('  ·  ')
        : item.episodeTitle;
    final facts =
        this.facts ??
        [
          if (item.type == BaseItemKind.program) ...[
            if (formatAiring(item, now: SessionScope.of(context).liveTv.now()) case final String time) ShortFact(time),
            if (item.channelName case final String channel) ShortFact(channel),
          ],
          ...formatFacts(item),
        ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((isEpisode ? item.seriesName : null) ?? item.name ?? '' case final name)
          if (_isWhole)
            ShadedName(
              child: WholeWords(name, style: TextStyles.display, maxLines: Room.of(context).isWide ? 2 : 3),
            )
          else
            LayoutBuilder(builder: (context, room) => _name(context, name, nameWidth ?? room.maxWidth)),
        if (second != null && second.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(second, style: TextStyles.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 12),
        if (facts.isNotEmpty) FactsLine(facts: facts),
        if (summary ?? item.overview case final String overview when hasOverview && overview.isNotEmpty)
          if (_isWhole)
            _overview(context, overview, double.infinity)
          else
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) => _overview(context, overview, constraints.maxHeight),
              ),
            ),
      ],
    );
  }

  /// Stands on the same line whatever its size.
  Widget _name(BuildContext context, String name, double width) {
    final style = TextStyles.display;
    return SizedBox(
      height: (MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!).ceilToDouble(),
      child: OverflowBox(
        alignment: AlignmentDirectional.bottomStart,
        minHeight: 0,
        maxHeight: double.infinity,
        maxWidth: width,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.bottomStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width / _smallestName),
            child: Text(name, style: style, maxLines: nameWidth == null ? 1 : 2, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }

  /// As much of it as there is room for.
  Widget _overview(BuildContext context, String overview, double height) {
    final style = TextStyles.body;
    final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    final lines = min(_overviewLines, (height - _overviewSpace) / line).floor();
    return lines < 1
        ? const SizedBox()
        : Padding(
            padding: const EdgeInsets.only(top: _overviewSpace),
            child: Text(overview, style: style, maxLines: lines, overflow: TextOverflow.ellipsis),
          );
  }
}
