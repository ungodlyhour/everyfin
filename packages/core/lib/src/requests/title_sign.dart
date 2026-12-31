import 'package:jellyfin_api/jellyfin_api.dart';

import 'requests.dart';
import 'standing.dart';

/// What the corner of a picture says about a title outside.
enum TitleSign { missing, kept, asked, onItsWay, partlyThere, there }

/// Null where there is nothing to say. One that [isKept] is on our server, but not for this person.
TitleSign? signFor(Standing standing, {bool isKept = false}) => switch (standing) {
  _ when isKept => TitleSign.kept,
  Standing.waiting || Standing.approved => TitleSign.asked,
  Standing.loading => TitleSign.onItsWay,
  Standing.partlyThere => TitleSign.partlyThere,
  Standing.there => TitleSign.there,
  _ => null,
};

extension TitleSigns on Requests {
  /// Of a card, or of one that stands for the request in [entry]: a film can be there while someone still waits for it in
  /// 4K, and a series on its way of which their season is not.
  TitleSign? signOn(BaseItemDto item, {RequestEntry? entry}) {
    final report = reportOf(item);
    return switch (entry == null ? isKept(item) : isRequestKept(entry)) {
      null => null,
      true => TitleSign.kept,
      false when entry == null && canRequest(item) => TitleSign.missing,
      false when entry == null && report.isThere => null,
      false => signFor(entry?.standing ?? report.standing),
    };
  }
}
