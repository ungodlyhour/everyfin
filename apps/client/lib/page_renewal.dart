import 'package:core/core.dart';

import 'constants.dart';
import 'platform/browser_page.dart';
import 'scope.dart';

/// Loads [page] anew once the server has another one, because the files of this one are gone then. A plugin changes only when
/// the server starts again, which cuts the line of [session]. Whoever has just come to a page that was open for long has had no
/// line to be cut. Without an answer it asks again, and loads nothing until there is one. What somebody has open in the player
/// comes first. Returns what ends it.
List<void Function()> keepPageNew(BrowserPage page, Session session, {required AppClock clock}) {
  var isOld = false;
  final looking = Retry();
  void renew() => isOld && session.player.isIdle && !session.isOver ? page.loadAnew() : null;
  void look() {
    isOld = false;
    looking.begin(() async {
      final answer = await page.isOld();
      isOld = answer ?? isOld;
      renew();
      return answer != null;
    });
  }

  if (clock.steady >= newPageLimit) {
    look();
  }
  return [session.events.gaps.listen((_) => look()), session.player.state.listen((_) => renew()), looking.cancel];
}
