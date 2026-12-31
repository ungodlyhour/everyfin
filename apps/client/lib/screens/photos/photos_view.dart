import 'package:core/core.dart';
import 'package:core/photo_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/tabbed_view.dart';
import '../../scope.dart';
import 'photo_list.dart';

/// A library of photos and home videos.
class PhotosView extends StatelessWidget {
  const PhotosView({super.key, required this.view, required this.focusNode});

  final BaseItemDto view;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) => TabbedView(
    focusNode: focusNode,
    initialId: SessionScope.of(context).profile.custom(LibrarySection.startSettingFor(view)).value,
    tabs: [
      for (final (:id, :label, :kind) in describePhotoTabs())
        ViewTab(
          id: id,
          label: label,
          hasTools: true,
          builder: (node) => PhotoList(parentId: view.id!, kinds: [?kind], isRecursive: kind != null, focusNode: node),
        ),
    ],
  );
}
