import 'package:core/core.dart';
import 'package:core/library_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/load_view.dart';
import '../../components/tabbed_view.dart';
import '../../scope.dart';
import 'music_list_view.dart';
import 'suggestions_view.dart';

/// A music library.
class MusicView extends StatelessWidget {
  const MusicView({super.key, required this.view, required this.focusNode});

  final BaseItemDto view;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    // The tab to start on is shared with the official apps, and comes with the profile.
    final profile = SessionScope.of(context).profile;
    return LoadView(
      load: profile.load,
      isPulled: false,
      focusNode: focusNode,
      builder: (context, _) => TabbedView(
        focusNode: focusNode,
        initialId: profile.custom(LibrarySection.startSettingFor(view)).value,
        tabs: [
          for (final MapEntry(key: id, value: label) in describeMusicTabs().entries)
            ViewTab(
              id: id,
              label: label,
              hasTools: _hasTools(musicTabs[id]),
              builder: (node) => _tab(musicTabs[id], node),
            ),
        ],
      ),
    );
  }

  static bool _hasTools(MusicKind? kind) => kind != null && (kind.sorts.isNotEmpty || kind.filterGroups.isNotEmpty);

  Widget _tab(MusicKind? kind, FocusNode node) => kind == null
      ? SuggestionsView(viewId: view.id!, focusNode: node)
      : MusicListView(query: musicIn(view.id!, kind), focusNode: node);
}
