import 'package:flutter/widgets.dart';

import '../file_words.dart';
import '../i18n.dart';
import '../theme.dart';
import 'markable.dart';
import 'room_text.dart';

/// What the file of a title is, in small labels. They are no buttons, so nothing here ever has the highlight.
///
/// Their place is as high before anything is known as it is after that. What does not fit into the [rows] is left out,
/// and what matters least goes first. A screen reader says all of it.
class FileBadges extends StatelessWidget {
  const FileBadges(this.badges, {super.key, this.rows = 1});

  static const _height = 25.0;
  static const _gap = 6.0;

  final List<FileBadge> badges;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final growth = RoomText.growthOf(context);
    return SizedBox(
      height: (_height * rows + _gap * (rows - 1)) * growth,
      child: badges.isEmpty
          ? null
          : Semantics(
              label: t('file_badges_spoken', {
                'facts': [for (final badge in badges) badge.text.replaceAll(' · ', ', ')].join(', '),
              }),
              excludeSemantics: true,
              child: LayoutBuilder(
                builder: (context, room) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: _gap * growth,
                  children: [
                    for (final row in _arrange(context, room.maxWidth))
                      SizedBox(
                        height: _height * growth,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: _gap,
                          children: [for (final badge in row) _Badge(badge)],
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  /// As many as fit, by what matters most.
  List<List<FileBadge>> _arrange(BuildContext context, double room) {
    final widths = {for (final badge in badges) badge: _Badge.widthOf(badge, context)};
    final byWeight = [...badges]..sort((a, b) => a.kind.index.compareTo(b.kind.index));
    for (var count = badges.length; count > 0; count--) {
      final kept = byWeight.take(count).toSet();
      final arranged = _breakRows([...badges.where(kept.contains)], widths, room);
      if (arranged != null) {
        return arranged;
      }
    }
    return const [];
  }

  /// Null when they do not fit.
  List<List<FileBadge>>? _breakRows(List<FileBadge> badges, Map<FileBadge, double> widths, double room) {
    bool fits(List<FileBadge> row) =>
        row.fold(_gap * (row.length - 1), (width, badge) => width + widths[badge]!) <= room;
    // What there is to see above what there is to hear, as there are two rows anyway.
    final heard = badges.indexWhere((badge) => badge.kind == BadgeKind.sound);
    if (rows > 1 && heard > 0) {
      final halves = [badges.sublist(0, heard), badges.sublist(heard)];
      if (halves.every(fits)) {
        return halves;
      }
    }

    final broken = [<FileBadge>[]];
    for (final badge in badges) {
      if (broken.last.isNotEmpty && !fits([...broken.last, badge])) {
        broken.add([]);
      }
      broken.last.add(badge);
    }
    return broken.length <= rows && broken.every(fits) ? broken : null;
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.badge);

  static const _inset = 8.0;
  static const _radius = 6.0;
  static final _style = TextStyles.small.copyWith(fontWeight: FontWeight.w600);

  static double widthOf(FileBadge badge, BuildContext context) =>
      measureText(badge.text, _style, context, (text) => text.width).ceilToDouble() + 2 * _inset;

  final FileBadge badge;

  @override
  Widget build(BuildContext context) {
    final (words, ground) = switch (badge) {
      FileBadge(isSpecial: false) => (Palette.text, Palette.surface),
      FileBadge(kind: BadgeKind.colours) => (Palette.hdr, Palette.behindHdr),
      _ => (Palette.cinemaSound, Palette.behindCinemaSound),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: _inset),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: ground, borderRadius: BorderRadius.circular(_radius)),
      child: MarkableLine(
        end: ' ',
        child: Text(
          badge.text,
          style: _style.copyWith(color: words),
          maxLines: 1,
          softWrap: false,
          // `HDR10+` keeps its plus at the end where people read from right to left.
          textDirection: badge.kind == BadgeKind.subtitles ? null : TextDirection.ltr,
        ),
      ),
    );
  }
}
