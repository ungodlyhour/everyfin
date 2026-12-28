import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../ports.dart';

/// Who of [people] on this device can give [child] more time there and then: an administrator of the same server with a
/// PIN. The child could press it as one without.
Future<List<Account>> findParents(
  Account child,
  Iterable<Account> people, {
  required JellyfinClient Function(Account account) clientOf,
  required Logger logger,
}) async {
  Future<bool> isAdministrator(Account account) async {
    try {
      return (await clientOf(account).user.getCurrentUser()).policy?.isAdministrator ?? false;
    } on Exception catch (error) {
      logger.debug('Nobody knows whether they are an administrator: $error');
      return false;
    }
  }

  final asked = [
    for (final account in people)
      if (account.serverId == child.serverId && account.id != child.id && account.pin != null && !account.isSignedOut)
        account,
  ];
  final answers = await Future.wait(asked.map(isAdministrator));
  return [
    for (final (index, account) in asked.indexed)
      if (answers[index]) account,
  ];
}
