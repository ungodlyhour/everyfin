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
  final libraries = await careOf(
    session,
  ).findLibraries(canWatchChannels: session.profile.policy?.enableLiveTvAccess == true);
  if (!context.mounted) return null;
  final choice = await showOptions<BaseItemDto?>(
    context,
    title: t(play ? 'care_play' : 'care_somewhere'),
    options: [
      Option(value: null, label: t('search'), icon: AppIcons.search),
      for (final library in libraries)
        Option(value: library, label: library.name ?? t('channels'), icon: iconOf(library)),
    ],
  );
  if (!context.mounted || choice == null) return null;
  final view = choice.value;
  final term = view == null ? (await enterText(context, title: t('search')))?.trim() : null;
  if (!context.mounted || view == null && (term == null || term.isEmpty)) return null;
  final channels = view?.collectionType == CollectionType.livetv;
  final items = channels ? session.liveTv.listChannels() : session.library.list(Care.titlesIn(view, term: term));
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
