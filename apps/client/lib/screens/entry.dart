import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/dialog.dart';
import '../components/load_view.dart';
import '../components/toasts.dart';
import '../constants.dart';
import '../i18n.dart';
import '../platform/platform.dart';
import '../scope.dart';
import 'find_server.dart';
import 'guest_sheet.dart';

/// What is on no server yet, and has asked for somebody here to let it in.
abstract interface class Newcomer {
  EntryQuestion get question;

  /// What people call it.
  String get name;

  /// What to do once somebody is signed in here.
  String get nextTime;

  /// Returns whether it has the [answer] now.
  Future<bool> tell(EntryAnswer answer);

  /// The same where it cannot be reached from here. Null when it is on this very device.
  Future<bool> Function(EntryAnswer answer)? get tellAnywhere;

  /// Nobody is let in after all.
  Future<void> leave();
}

/// The app for the screen of a car, on the same phone.
class SiblingNewcomer implements Newcomer {
  const SiblingNewcomer(this._platform, this.question);

  final ClientPlatform _platform;

  @override
  final EntryQuestion question;

  @override
  String get name => question.device.client;

  @override
  String get nextTime => t('sibling_nobody_detail', {'app': name});

  @override
  Future<bool> tell(EntryAnswer answer) => _platform.sibling!.say(answer.toText());

  @override
  Null get tellAnywhere => null;

  @override
  Future<void> leave() => _platform.exit();
}

/// Another device, whose [code] was read here.
class DeviceNewcomer implements Newcomer {
  const DeviceNewcomer(this._services, this.code);

  final Services _services;
  final EntryCode code;

  /// It says its version itself once it is in.
  @override
  EntryQuestion get question =>
      EntryQuestion(ClientIdentity(client: appName, version: appVersion, device: name, deviceId: code.deviceId));

  @override
  String get name => code.device.isEmpty ? t('guests_device') : code.device;

  @override
  String get nextTime => t('entry_nobody_detail');

  @override
  Future<bool> tell(EntryAnswer answer) => sendHome(code, answer, boxes: _services.letterBoxes!);

  @override
  Future<bool> Function(EntryAnswer answer) get tellAnywhere =>
      (answer) => sendAnywhere(code, answer, boxes: _services.letterBoxes!);

  @override
  Future<void> leave() async {}
}

/// Asks who is to be in on the [newcomer], on the server of whoever is watching here, and tells it. Returns whether it knows its
/// server now. [wantedId] is the user that was chosen for it already.
Future<bool> letDeviceIn(BuildContext context, Newcomer newcomer, {String? wantedId}) async {
  final services = ServicesScope.of(context);
  final Services(:accounts, :clientOf, :logger, :toasts) = services;
  final account = accounts.active.value;
  if (account == null) {
    await tell(context, title: t('sibling_nobody'), detail: newcomer.nextTime);
    return false;
  }

  final Account(:serverId, :serverName) = account;
  final addresses = accounts.addressesOf(serverId)!.all.value;
  final next = Completer<void>();
  final stopListening = listenForCodes(services, () => next.isCompleted ? null : next.complete());
  try {
    final (request: guests, answer: secrets) = await holdWhile(
      context,
      expectEntry(
        newcomer.question,
        client: clientOf(account),
        serverId: serverId,
        addresses: addresses,
        name: newcomer.name,
      ),
    );
    if (!context.mounted) {
      return false;
    }

    final people = await chooseGuests(context, guests, serverId: serverId, wantedId: wantedId);
    if (people.isEmpty) {
      await newcomer.leave();
    } else if (context.mounted && await _tell(context, newcomer, secrets, until: next.future)) {
      announceGuests(toasts, guests, people);
      return true;
    }
  } on RequestRejected catch (error) {
    logger.debug('The server has no numbers for another app: $error');
    if (context.mounted &&
        await confirm(
          context,
          question: t('sibling_by_password', {'server': serverName}),
          detail: t('sibling_by_password_detail', {'app': newcomer.name}),
          yes: t('continue'),
          until: next.future,
        ) &&
        context.mounted) {
      final answer = EntryAnswer(serverId: serverId, addresses: addresses);
      return await _tell(context, newcomer, answer, until: next.future);
    }
  } on ApiException catch (error) {
    if (context.mounted) {
      await tell(context, title: describeError(error));
    }
  } finally {
    stopListening();
  }
  return false;
}

/// Tries again for as long as somebody wants that, and nobody has read another code. Anybody can make a code for a device of
/// theirs and send it to somebody, so none is told anything outside of this home before somebody says that they see it.
Future<bool> _tell(BuildContext context, Newcomer newcomer, EntryAnswer answer, {required Future<void> until}) async {
  final target = {'target': newcomer.name};
  final anywhere = newcomer.tellAnywhere;
  var way = newcomer.tell;
  while (!await holdWhile(context, way(answer))) {
    if (!context.mounted) {
      return false;
    }

    final goesOn = anywhere == null || way == anywhere
        ? await confirm(
            context,
            question: t('entry_silent', target),
            detail: t('entry_silent_detail'),
            yes: t('try_again'),
            until: until,
          )
        : await confirm(
            context,
            question: t('entry_afar', target),
            detail: t('entry_afar_detail', {'app': appName}),
            yes: t('continue'),
            isGrave: true,
            until: until,
          );
    if (!goesOn || !context.mounted) {
      return false;
    }

    way = anywhere ?? way;
  }
  return true;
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
