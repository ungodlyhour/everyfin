import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/edges.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../input/hands.dart';
import '../../theme.dart';

/// The page itself, the text on it, and what matters less.
typedef PagePaints = ({Color paper, Color ink, Color quiet});

/// Easy on the eyes in a dark room and in a bright one.
PagePaints paintsOf(PageColours colours) => switch (colours) {
  PageColours.dark => (paper: Palette.black, ink: const Color(0xFFD8DADC), quiet: const Color(0xFF80858D)),
  PageColours.sepia => (paper: const Color(0xFFE8DBC2), ink: const Color(0xFF3A2E21), quiet: const Color(0xFF857560)),
  PageColours.light => (paper: const Color(0xFFF1F0EB), ink: const Color(0xFF1B1B1D), quiet: const Color(0xFF75757A)),
};

extension PageAreaRect on PageArea {
  Rect get rect => Rect.fromLTWH(left, top, width, height);
}

extension PageLookHere on PageLook {
  Size get screen => Size(width, height);

  PagePaints get paints => paintsOf(colours);
}

/// For whatever shows a page.
PageLook pageLookOf(BuildContext context, BookPreferences preferences) {
  final Size(:width, :height) = MediaQuery.sizeOf(context);
  if (!Hands.canTouch(context)) {
    return PageLook(preferences, width: width, height: height);
  }

  final edges = WithinEdges.of(context).resolve(Directionality.of(context));
  return PageLook.inHand(
    preferences,
    width: width,
    height: height,
    edges: (left: edges.left, top: edges.top, right: edges.right, bottom: edges.bottom),
    growth: RoomText.growthOf(context),
    spine: switch (pageSpineFor(context, preferences)) {
      Rect(:final left, :final top, :final width, :final height) => PageArea(left, top, width, height),
      null => null,
    },
  );
}

Rect? pageSpineFor(BuildContext context, BookPreferences preferences) =>
    preferences.columns == 1 ? Room.hingeOf(context) : Fold.spineOf(context);

/// Whether two pages of text have room beside each other on something held in a hand.
bool canHaveColumnsOn(Size screen) => PageLook.canHaveColumnsOn(screen.width, screen.height);
