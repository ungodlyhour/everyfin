import 'package:jellyfin_api/jellyfin_api.dart';

/// Where someone stopped, so that the pages they come back to can stand on what comes next.
class LastPlayed {
  const LastPlayed({
    required this.item,
    required this.upNext,
    this.versionId,
    this.position = Duration.zero,
    this.played = const {},
  });

  final BaseItemDto item;

  /// The version of it that was on.
  final String? versionId;

  /// What they would go on with: [item] when it was left halfway, or else what followed it. Null when nothing did.
  final BaseItemDto? upNext;

  /// Where in [upNext] to go on.
  final Duration position;

  /// The IDs of [item] and of everything that was in the queue before it.
  final Set<String> played;

  /// Whether that title, or that version of it, was watched to the end, and not only on the way to another one.
  bool isOver(String id) => (item.id == id || versionId == id) && upNext?.id != item.id;

  /// What takes the place of something that was played and has left a row since. Null when it was not played.
  String? heirOf(Object id) => played.contains(id) ? upNext?.id : null;

  /// Where the highlight belongs in a list. Null when it holds nothing of this.
  int? placeIn(List<BaseItemDto> items) => [
    upNext,
    item,
  ].map((wanted) => items.indexWhere((other) => other.id == wanted?.id)).where((index) => index >= 0).firstOrNull;
}
