import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../app.dart';
import '../../../components/item_card.dart';
import '../../../components/item_grid.dart';
import '../../../components/option_menu.dart';
import '../../../components/room.dart';
import '../../../i18n.dart';
import '../../../icons.dart';
import '../../../scope.dart';
import '../../../theme.dart';
import '../../text_entry_screen.dart';
import 'care.dart';

/// Stay in the helper's own libraries. Selecting a card returns it instead of opening its details.
Future<BaseItemDto?> pickTitle(BuildContext context, {required bool play}) async {
  final session = SessionScope.of(context);
  final libraries = (await session.client.userView.getUserViews()).items;
  final needsChannels =
      session.profile.policy?.enableLiveTvAccess == true &&
      !libraries.any((view) => view.collectionType == CollectionType.livetv);
  if (!context.mounted) return null;
  final choice = await showOptions<BaseItemDto?>(
    context,
    title: t(play ? 'care_play' : 'care_somewhere'),
    options: [
      Option(value: null, label: t('search'), icon: AppIcons.search),
      if (needsChannels)
        Option(
          value: BaseItemDto.of(collectionType: CollectionType.livetv),
          label: t('channels'),
          icon: AppIcons.liveTv,
        ),
      for (final library in libraries)
        if (library.collectionType != CollectionType.boxsets)
          Option(value: library, label: library.name ?? '', icon: iconOf(library)),
    ],
  );
  if (!context.mounted || choice == null) return null;
  final view = choice.value;
  final term = view == null ? (await enterText(context, title: t('search')))?.trim() : null;
  if (!context.mounted || view == null && (term == null || term.isEmpty)) return null;
  final channels = view?.collectionType == CollectionType.livetv;
  final kinds = switch (view?.collectionType) {
    CollectionType.movies => const [BaseItemKind.movie],
    CollectionType.tvshows => const [BaseItemKind.series],
    CollectionType.music => const [BaseItemKind.musicAlbum, BaseItemKind.playlist],
    CollectionType.books => const [BaseItemKind.book],
    CollectionType.playlists => const [BaseItemKind.playlist],
    CollectionType.homevideos ||
    CollectionType.photos => const [BaseItemKind.photoAlbum, BaseItemKind.folder, BaseItemKind.video],
    _ => homeKinds,
  };
  final items = channels
      ? session.liveTv.listChannels()
      : session.library.list(ItemQuery(parentId: view?.id, term: term, kinds: kinds));
  return Navigator.of(context).push(
    settingsRoute<BaseItemDto>(
      ColoredBox(
        color: Palette.background,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: Room.marginsOf(context).copyWith(top: Room.of(context).titleTop, bottom: 16),
              child: Text(term ?? choice.label, style: TextStyles.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            Expanded(
              child: Builder(
                builder: (context) => ItemGrid(
                  items: items,
                  shape: CardShape.wide,
                  isAutofocused: true,
                  onSelect: (title) => Navigator.of(context).pop(title),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
