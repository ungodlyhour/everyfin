import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/button_row.dart';
import '../components/dialog.dart';
import '../components/load_view.dart';
import '../constants.dart';
import '../i18n.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../scope.dart';
import 'find_server.dart';
import 'guest_sheet.dart';

/// In the app for the screen of a car, finds the button that has the usual one on the same phone let people in here. There is none
/// where that is not on the phone, nor on the screen of the car: it would open there, and nobody types a PIN before others.
class SiblingFinder extends StatefulWidget {
  const SiblingFinder({super.key, this.isMain = false, required this.builder});

  /// Whether nothing else on the page matters as much.
  final bool isMain;
  final Widget Function(BuildContext context, RowAction? action) builder;

  @override
  State<SiblingFinder> createState() => _SiblingFinderState();
}

class _SiblingFinderState extends State<SiblingFinder> {
  late final ClientPlatform _platform = ServicesScope.of(context).platform;
  late final List<void Function()> _stops;
  SiblingState _found = SiblingState.none;

  @override
  void initState() {
    super.initState();
    // Somebody may install it meanwhile, or its new version.
    final back = AppLifecycleListener(onResume: () => unawaited(_find()));
    _stops = [back.dispose, ?_platform.car?.state.listen((_) => setState(() {}))];
    unawaited(_find());
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  Future<void> _find() async {
    final found = isCarApp ? await _platform.sibling?.find() : null;
    if (mounted && found != null && found != _found) {
      setState(() => _found = found);
    }
  }

  Future<void> _ask() async {
    final Services(:accounts, :identity) = ServicesScope.of(context);
    // Whoever comes back from there is the one who went.
    accounts.sendAway();
    if (await _platform.sibling!.say(SiblingQuestion(identity).toText())) {
      return;
    }

    accounts.keepHere();
    if (mounted) {
      await tell(context, title: t('sibling_old', {'app': appName}), detail: t('sibling_old_detail', {'app': appName}));
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _found == SiblingState.none || _platform.isInCar
        ? null
        : RowAction(
            id: 'sibling',
            label: t('sibling_sign_in', {'app': appName}),
            detail: t('sibling_sign_in_detail', {'app': appName}),
            icon: AppIcons.phone,
            isMain: widget.isMain,
            onSelect: () => unawaited(_ask()),
          ),
  );
}

/// The app for the screen of a car has asked to be signed in. Asks who is to be in there, on the server of whoever is watching here,
/// and goes back to it.
Future<void> letSiblingIn(BuildContext context, SiblingQuestion question) async {
  final Services(:accounts, :clientOf, :platform, :logger) = ServicesScope.of(context);
  final account = accounts.active.value;
  if (account == null) {
    return tell(
      context,
      title: t('sibling_nobody'),
      detail: t('sibling_nobody_detail', {'app': question.device.client}),
    );
  }

  final Account(:serverId, :serverName) = account;
  final addresses = accounts.addressesOf(serverId)!.all.value;
  Future<void> answer(SiblingAnswer answer) => platform.sibling!.say(answer.toText());
  try {
    final (request: guests, answer: secrets) = await holdWhile(
      context,
      expectSibling(question, client: clientOf(account), serverId: serverId, addresses: addresses),
    );
    if (context.mounted) {
      await letGuestsIn(context, guests, serverId: serverId) ? await answer(secrets) : await platform.exit();
    }
  } on RequestRejected catch (error) {
    logger.debug('The server has no numbers for another app: $error');
    if (context.mounted &&
        await confirm(
          context,
          question: t('sibling_by_password', {'server': serverName}),
          detail: t('sibling_by_password_detail', {'app': question.device.client}),
          yes: t('continue'),
        )) {
      await answer(SiblingAnswer(serverId: serverId, addresses: addresses));
    }
  } on ApiException catch (error) {
    if (context.mounted) {
      await tell(context, title: describeError(error));
    }
  }
}

/// The usual app has said who may be in here. Lets them in, or shows the page of their server where they still have to say who they
/// are.
Future<void> enterFromSibling(BuildContext context, SiblingAnswer answer) async {
  final services = ServicesScope.of(context);
  try {
    final server = await holdWhile(context, services.connector.findAt(answer.addresses, id: answer.serverId));
    if (!context.mounted) {
      return;
    }

    if (server == null) {
      return await tell(context, title: t('error_server_unreachable'));
    }

    if (answer.secrets.isEmpty) {
      return await openSignIn(context, server);
    }

    final isIn = await holdWhile(context, _enter(services, server, answer));
    if (!context.mounted) {
      return;
    }

    isIn ? Navigator.of(context).popUntil((route) => route.isFirst) : await tell(context, title: t('guests_none_in'));
  } on ApiException catch (error) {
    if (context.mounted) {
      await tell(context, title: t('guests_none_in'), detail: describeError(error));
    }
  }
}

/// The car is elsewhere than the sofa, so the app needs all the addresses of the server that the other one has.
Future<bool> _enter(Services services, ServerInfo server, SiblingAnswer answer) async {
  final Services(:accounts, :createClient) = services;
  final signIn = SignIn(server: server, client: createClient(OneAddress(server.baseUrl)), accounts: accounts);
  final account = await signIn.withSecrets(answer.secrets);
  final known = account == null ? null : accounts.addressesOf(account.serverId);
  answer.addresses.forEach(known?.addUnlessWorse ?? (_) {});
  return account != null;
}
