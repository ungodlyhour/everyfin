import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/avatar.dart';
import '../../components/option_menu.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../attempt.dart';
import '../pin_screen.dart';

/// Has one of [parents] give whoever is watching more time for today, once their PIN says that it is them.
Future<void> askForMore(BuildContext context, List<Account> parents) async {
  final Session(:account, :time) = SessionScope.of(context);
  final services = ServicesScope.of(context);
  final parent = await _chooseParent(context, parents);
  if (parent == null || !context.mounted || !await checkPin(context, parent) || !context.mounted) {
    return;
  }

  if (await attempt(context, () => services.childrenOf(parent).give(account.userId, timeGift))) {
    await time.ask();
  }
}

Future<Account?> _chooseParent(BuildContext context, List<Account> parents) async => parents.length == 1
    ? parents.single
    : (await showOptions(
        context,
        title: t('child_more', {'minutes': timeGift}),
        options: [
          for (final parent in parents)
            Option(
              value: parent,
              label: parent.userName,
              picture: Avatar(account: parent, size: Avatar.inList),
            ),
        ],
      ))?.value;
