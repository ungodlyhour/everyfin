import 'package:core/request_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/observe.dart';
import '../../components/on_way_down.dart';
import '../../components/section_column.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../details/related_sections.dart';
import 'quiet_load.dart';

/// Hands [builder] what is not in the library around [item], once [isReady] and someone goes down the page. Until that
/// is known, and when it cannot be had, it is an empty list.
///
/// Our own server has to look for each of those titles, which is a lot to ask for everyone who only presses Play.
class MissingAround extends StatelessWidget {
  const MissingAround({
    super.key,
    required this.item,
    required this.builder,
    this.isReady = true,
    this.isOnlyRow = false,
  });

  final BaseItemDto item;
  final bool isReady;

  /// Whether the page has nothing else to go down to. Then this does not wait for it.
  final bool isOnlyRow;
  final Widget Function(BuildContext context, List<BaseItemDto> missing) builder;

  @override
  Widget build(BuildContext context) => OnWayDown(
    isReady: isReady,
    builder: (context, {required isGoingDown}) => QuietLoad(
      isReady: isReady && (isGoingDown || isOnlyRow),
      load: () => SessionScope.of(context).requests.getMissingAround(item),
      builder: (context, missing) => builder(context, missing ?? const []),
    ),
  );
}

/// The row of what is not in the library, which follows how it stands with it.
Section missingSection(BuildContext context, List<BaseItemDto> items) {
  final requests = SessionScope.of(context).requests;
  final row = itemSection(
    context,
    id: 'missing',
    title: t('not_in_library'),
    items: items,
    caption: (item) => captionOutside(requests, item),
  );
  return Section(
    id: row.id,
    height: row.height,
    builder: (node, {required isAutofocused}) =>
        Observe(requests.revision, builder: (_, _) => row.builder(node, isAutofocused: isAutofocused)),
  );
}
