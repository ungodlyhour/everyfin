import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/dialog.dart';
import '../components/load_view.dart';
import '../components/toasts.dart';
import '../i18n.dart';
import '../scope.dart';
import 'find_server.dart';
import 'guest_sheet.dart';

/// Something that is on no server yet has asked the [question]. Asks who is to be in there, on the server of whoever is watching
/// here, and hands on the [answer]. [onNobody] is for when nobody is let in after all.
Future<void> letDeviceIn(
  BuildContext context,
  EntryQuestion question, {
  required Future<void> Function(EntryAnswer answer) answer,
  required Future<void> Function() onNobody,
}) async {
  final Services(:accounts, :clientOf, :logger) = ServicesScope.of(context);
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
  try {
    final (request: guests, answer: secrets) = await holdWhile(
      context,
      expectEntry(question, client: clientOf(account), serverId: serverId, addresses: addresses),
    );
    if (context.mounted) {
      await letGuestsIn(context, guests, serverId: serverId) ? await answer(secrets) : await onNobody();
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
      await answer(EntryAnswer(serverId: serverId, addresses: addresses));
    }
  } on ApiException catch (error) {
    if (context.mounted) {
      await tell(context, title: describeError(error));
    }
  }
}

/// A phone has said who may be in here. Lets them in, or shows the page of their server where they still have to say who they
/// are.
Future<void> enterWithAnswer(BuildContext context, EntryAnswer answer) async {
  final services = ServicesScope.of(context);
  try {
    final server = await holdWhile(context, services.connector.findByAnswer(answer.addresses, id: answer.serverId));
    if (!context.mounted) {
      return;
    }

    if (server == null) {
      return await tell(context, title: t('error_server_unreachable'));
    }

    if (answer.secrets.isEmpty) {
      return await openSignIn(context, server);
    }

    final signIn = SignIn(
      server: server,
      client: services.createClient(OneAddress(server.baseUrl)),
      accounts: services.accounts,
    );
    final result = await holdWhile(context, signIn.withSecrets(answer.secrets));
    if (result == null) {
      if (context.mounted) {
        await tell(context, title: t('guests_none_in'));
      }
      return;
    }

    if (!result.isComplete) {
      services.toasts.show(
        Toast(
          t(result.watcher == null ? 'sibling_watcher' : 'guests_some_in'),
          title: result.watcher == null ? t('guests_some_in') : null,
          isAboutPeople: true,
        ),
      );
    }
    if (context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  } on ApiException catch (error) {
    if (context.mounted) {
      await tell(context, title: t('guests_none_in'), detail: describeError(error));
    }
  }
}
