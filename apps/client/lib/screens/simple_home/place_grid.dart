import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../i18n.dart';

String placeName(SimplePlace place, {bool choosing = false, bool helper = false}) {
  if (place.isCarryOn && (helper || choosing || place.title == null)) return t('simple_carry');
  return place.name ?? t(helper ? 'care_empty' : 'simple_choose');
}

/// The same numbered rows for the person and the helper. Only the first page fills a fixed height.
class PlaceGrid extends StatelessWidget {
  const PlaceGrid({
    super.key,
    required this.page,
    required this.columns,
    required this.gap,
    required this.buildPlace,
    this.fill = false,
  });

  final SimplePage page;
  final int columns;
  final double gap;
  final Widget Function(SimplePlace) buildPlace;
  final bool fill;

  @override
  Widget build(BuildContext context) => Column(
    spacing: gap,
    children: [
      for (var n = 0; n < page.places.length; n += columns)
        if (fill) Expanded(child: _row(n)) else _row(n),
    ],
  );

  Widget _row(int first) => Row(
    spacing: gap,
    crossAxisAlignment: fill ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
    children: [for (final place in page.places.skip(first).take(columns)) Expanded(child: buildPlace(place))],
  );
}
