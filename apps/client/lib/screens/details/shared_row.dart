import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/on_way_down.dart';
import '../../components/picture_card.dart';
import '../../components/room.dart';
import '../../components/section_column.dart';
import '../../components/shelf_row.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../open_item.dart';

/// Hands [builder] what [item] has in common with other titles, once someone goes down the page. Until that is known, and
/// when it cannot be had, it is an empty list.
class SharedAround extends StatelessWidget {
  const SharedAround({
    super.key,
    required this.item,
    required this.isReady,
    required this.builder,
    this.isOnlyRow = false,
  });

  final BaseItemDto item;

  /// Whether everything else on the page is there.
  final bool isReady;

  /// Whether the page has nothing else to go down to. Then this does not wait for it.
  final bool isOnlyRow;
  final Widget Function(BuildContext context, List<Shared> shared) builder;

  @override
  Widget build(BuildContext context) => OnWayDown(
    isReady: isReady,
    builder: (context, {required isGoingDown}) =>
        _SharedLoad(item: item, isReady: isReady && (isGoingDown || isOnlyRow), builder: builder),
  );
}

class _SharedLoad extends StatefulWidget {
  const _SharedLoad({required this.item, required this.isReady, required this.builder});

  final BaseItemDto item;
  final bool isReady;
  final Widget Function(BuildContext context, List<Shared> shared) builder;

  @override
  State<_SharedLoad> createState() => _SharedLoadState();
}

class _SharedLoadState extends State<_SharedLoad> {
  List<Shared> _shared = const [];

  /// What it was asked for. The same title comes again whenever something about it changes.
  String? _asked;

  /// Without an answer it is asked again once the title comes anew.
  BaseItemDto? _failed;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(_SharedLoad old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final key = sharedKey(widget.item);
    final isMissing = _failed != null && !identical(_failed, widget.item);
    if (widget.isReady && (_asked != key || isMissing)) {
      _asked = key;
      _failed = null;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final logger = ServicesScope.of(context).logger;
    final asked = _asked;
    final item = widget.item;
    try {
      final shared = await SessionScope.of(context).library.getShared(item);
      if (mounted && asked == _asked) {
        setState(() => _shared = shared);
      }
    } on Exception catch (error) {
      logger.debug('The page does without what others have in common with it: $error');
      if (asked == _asked) {
        _failed = item;
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shared);
}

/// The way to everything with the same genre, studio or tag.
Section sharedSection(BuildContext context, List<Shared> shared) {
  final size = Room.of(context).wide;
  return Section(
    id: 'explore',
    height: CardShelf.heightFor(context, size),
    builder: (node, {required isAutofocused}) => CardShelf(
      title: t('explore'),
      count: shared.length,
      size: size,
      focusNode: node,
      idOf: (index) => (shared[index].kind, shared[index].name),
      onSelect: (index) => openList(context, title: shared[index].name, query: shared[index].query),
      builder: (context, index, {required isFocused}) {
        final Shared(:kind, :name, :example, :count) = shared[index];
        return PictureCard(
          size: size,
          isFocused: isFocused,
          title: '${_describe(kind)} · ${plural('titles', count)}',
          spoken: '$name, ${_describe(kind)}, ${plural('titles', count)}',
          picture: _SharedPicture(picture: example?.wide, icon: _iconOf(kind), name: name, width: size.width),
        );
      },
    ),
  );
}

String _describe(SharedKind kind) => switch (kind) {
  SharedKind.genre => t('genre'),
  SharedKind.studio => t('studio'),
  SharedKind.tag => t('tag'),
};

IconData _iconOf(SharedKind kind) => switch (kind) {
  SharedKind.genre => AppIcons.genre,
  SharedKind.studio => AppIcons.studio,
  SharedKind.tag => AppIcons.tag,
};

/// Darker than a title of its own, with the name on it, so that nobody takes it for the one the picture is from.
class _SharedPicture extends StatelessWidget {
  const _SharedPicture({required this.picture, required this.icon, required this.name, required this.width});

  final Artwork? picture;
  final IconData icon;
  final String name;
  final double width;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ExcludeSemantics(
        child: ArtworkImage(artwork: picture, width: width, isCard: true),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x66000000), Color(0xCC000000)],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, size: 24, color: Palette.text),
            ExcludeSemantics(
              child: Text(name, style: TextStyles.heading, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    ],
  );
}
