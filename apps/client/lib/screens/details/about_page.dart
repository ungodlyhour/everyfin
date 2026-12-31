import 'package:core/about_words.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/reading_page.dart';
import '../../components/room_text.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../theme.dart';

export 'package:core/about_words.dart' show hasAbout;

/// The whole story of an item, and everything else the server knows about it.
void openAbout(BuildContext context, BaseItemDto item) => openReadingPage(
  context,
  title: item.name ?? '',
  children: _tell(item, hasRatings: RoomText.isLarge(context)),
  isOutside: item.isOutside,
);

/// With large texts it [hasRatings], which are on the page of the item otherwise.
List<Widget> _tell(BaseItemDto item, {bool hasRatings = false}) {
  final facts = [
    ...describeAbout(item),
    if (hasRatings && describeRatings(item).isNotEmpty)
      (label: t('about_ratings'), value: [for (final rating in describeRatings(item)) rating.text].join(' · ')),
  ];
  return [
    if (item.taglines.firstOrNull case final String tagline when tagline.isNotEmpty)
      Text(tagline, style: TextStyles.heading.copyWith(color: Palette.textMuted)),
    if (item.overview case final String overview when overview.isNotEmpty) Text(overview, style: TextStyles.body),
    if (facts.isNotEmpty) FactList(facts: facts),
  ];
}
