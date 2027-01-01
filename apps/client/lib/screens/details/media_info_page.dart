import 'package:core/item_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/reading_page.dart';
import '../../i18n.dart';
import '../../scope.dart';

/// What is in the files of an item, for when it matters which codec or bitrate they have.
void openMediaInfo(BuildContext context, BaseItemDto item) => openReadingPage(
  context,
  title: item.name ?? t('media_info'),
  children: [
    for (final (:title, :facts) in describeMedia(item, hasPath: SessionScope.of(context).profile.isAdministrator))
      FactList(title: title, facts: facts),
  ],
);
