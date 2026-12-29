import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../input/hands.dart';
import '../screens/requests/request_texts.dart';
import '../screens/shelves_view.dart';
import '../scope.dart';
import 'backdrop.dart';
import 'item_card.dart';
import 'item_heading.dart';
import 'observe.dart';
import 'room.dart';
import 'room_text.dart';
import 'section_column.dart';
import 'shelf_row.dart';

const _headingSpace = 10.0;

/// A title, what kind of thing it is and the facts.
const _leastHeading = 112.0;

/// Where the rows begin. The first one always fits on the screen, with the names under its cards. On a low page they
/// take the place of the heading.
double _shelvesTop(BuildContext context) {
  final headingTop = Room.of(context).headTop;
  final top = min(340.0, MediaQuery.sizeOf(context).height - ShelfRow.heightFor(context, CardShape.poster));
  final hasHeading = top - headingTop - _headingSpace >= _leastHeading * RoomText.growthOf(context);
  return hasHeading ? top : headingTop;
}

/// Rows with a title described above them: the one that had the highlight last, or the first one where nothing had it yet
/// or fingers highlight nothing. Only the rows near the screen are built.
class ShelvesWithHeading extends StatefulWidget {
  const ShelvesWithHeading({
    super.key,
    required this.shelves,
    required this.focusNode,
    this.wideArtwork,
    this.renewAbove,
    this.emptyMessage,
    this.below = const [],
    this.hasLibraries = false,
  });

  final Shelves shelves;
  final Future<void> Function()? renewAbove;
  final FocusNode focusNode;

  /// Picks another picture for wide cards.
  final ArtworkPicker? wideArtwork;

  /// See [ShelvesView.emptyMessage].
  final String? emptyMessage;

  /// See [ShelvesView.below].
  final List<Section> below;

  /// See [ShelvesView.hasLibraries].
  final bool hasLibraries;

  @override
  State<ShelvesWithHeading> createState() => _ShelvesWithHeadingState();
}

class _ShelvesWithHeadingState extends State<ShelvesWithHeading> {
  /// Null until some title had it. It stays while the highlight is on buttons, so that the room for it is never empty.
  final _lastHighlighted = ValueNotifier<BaseItemDto?>(null);

  @override
  void dispose() {
    _lastHighlighted.dispose();
    super.dispose();
  }

  Iterable<Shelf> get _rows => (widget.shelves.besides(hasLibraries: widget.hasLibraries).value ?? const []).where(
    (row) => !ShelvesView.isStrip(row),
  );

  /// Waits for a row that still loads, so that no other title stands there first, but not for one that has failed.
  BaseItemDto? get _first =>
      _rows.where((row) => row.items.value != null || row.failure.value == null).firstOrNull?.items.value?.firstOrNull;

  /// As it is in the rows now. Null once it is in none of them.
  BaseItemDto? _find(BaseItemDto? last) => last == null
      ? null
      : _rows.expand((row) => row.items.value ?? const <BaseItemDto>[]).where((item) => item.id == last.id).firstOrNull;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: ValueListenableBuilder(
          valueListenable: _lastHighlighted,
          builder: (context, last, _) => Observe(
            widget.shelves.revision,
            builder: (context, _) => _Highlight(item: _find(Hands.areFingers(context) ? null : last) ?? _first),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: _shelvesTop(context),
        bottom: 0,
        child: ShelvesView(
          shelves: widget.shelves,
          renewAbove: widget.renewAbove,
          focusNode: widget.focusNode,
          wideArtwork: widget.wideArtwork,
          emptyMessage: widget.emptyMessage,
          below: widget.below,
          hasLibraries: widget.hasLibraries,
          isLazy: true,
          isUnderWords: true,
          onHighlight: (item) => _lastHighlighted.value = item,
        ),
      ),
    ],
  );
}

class _Highlight extends StatelessWidget {
  const _Highlight({required this.item});

  final BaseItemDto? item;

  @override
  Widget build(BuildContext context) {
    final margins = Room.marginsOf(context);
    final width = Backdrop.wordsWidthOf(context);
    return Stack(
      children: [
        Positioned.fill(child: Backdrop(artwork: item?.backdrop ?? item?.wide)),
        if (item case final BaseItemDto item when _shelvesTop(context) > Room.of(context).headTop)
          PositionedDirectional(
            start: margins.start,
            top: Room.of(context).headTop,
            width: min(ItemHeading.widest, width),
            height: _shelvesTop(context) - Room.of(context).headTop - _headingSpace,
            child: ItemHeading(
              item: item,
              nameWidth: width,
              summary: describeSuggestion(SessionScope.of(context).mixed.reasonOf(item)),
            ),
          ),
      ],
    );
  }
}
