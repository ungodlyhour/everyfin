import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/dialog.dart';
import '../components/load_view.dart';
import '../components/question.dart';
import '../components/toasts.dart';
import '../constants.dart';
import '../i18n.dart';
import '../platform/platform.dart';
import '../scope.dart';
import '../theme.dart';
import 'find_server.dart';
import 'guest_sheet.dart';

/// What is on no server yet, and has asked for somebody here to let it in.
abstract interface class Newcomer {
  EntryQuestion get question;

  /// What people call it.
  String get name;

  /// What to do once somebody is signed in here.
  String get nextTime;

  /// Makes sure that it is the one in front of whoever is asked, and that it answers. Returns whether it is. The question goes
  /// when [until] completes.
  Future<bool> meet(BuildContext context, {required Future<void> until});

  /// Returns whether it has the [answer] now.
  Future<bool> tell(EntryAnswer answer);

  /// Nobody is let in after all.
  Future<void> leave();

  /// Nothing more comes from here, though it was not told anything.
  void giveUp();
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
  Future<bool> meet(BuildContext context, {required Future<void> until}) async => true;

  @override
  Future<bool> tell(EntryAnswer answer) => _platform.sibling!.say(answer.toText());

  @override
  Future<void> leave() => _platform.exit();

  @override
  void giveUp() {}
}

/// Another device, whose [code] was read here.
class DeviceNewcomer implements Newcomer {
  DeviceNewcomer(this._services, this.code);

  final Services _services;
  final EntryCode code;
  EntryVisit? _visit;

  /// Whether somebody has turned away from it while it answers. It has a new code after that.
  bool get isTurnedAway => _isTurnedAway;
  bool _isTurnedAway = false;
  bool _isAnswering = true;

  /// Whether the same code was read once more, which has begun another visit there.
  bool _isReadAgain = false;

  /// It says its version itself once it is in.
  @override
  EntryQuestion get question =>
      EntryQuestion(ClientIdentity(client: appName, version: appVersion, device: name, deviceId: code.deviceId));

  @override
  String get name => code.device.isEmpty ? t('guests_device') : code.device;

  @override
  String get nextTime => t('entry_nobody_detail');

  /// Both show the same number then. Anybody can make a code for a device of theirs and send it to somebody. They choose its
  /// name as well, so the question is without that.
  @override
  Future<bool> meet(BuildContext context, {required Future<void> until}) async {
    if (code.isOutdated) {
      await askQuestion<void>(
        context,
        title: t('entry_outdated', {'target': name, 'app': appName}),
        detail: t('entry_outdated_detail'),
        answers: [(t('ok'), null)],
        until: until,
      );
      return false;
    }

    unawaited(until.then((_) => _isReadAgain = _services.entryCode.value?.key.name == code.key.name));
    final isThere = await _insist(
      context,
      () async => (_visit = await EntryVisit.begin(code, boxes: _services.letterBoxes!)) != null,
      name: name,
      until: until,
    );
    if (!isThere || !context.mounted) {
      return false;
    }

    final visit = _visit!;
    final isSame = await askQuestion(
      context,
      title: t('entry_number'),
      detail: t('entry_number_detail'),
      sign: PairNumber(visit.number),
      answers: [(t('yes'), true), (t('no'), false)],
      onBack: false,
      until: until,
      isReadFirst: true,
    );
    if (isSame != true) {
      return false;
    }

    unawaited(visit.tell(const EntryMatch(isSame: true)));
    return true;
  }

  @override
  Future<bool> tell(EntryAnswer answer) async => _isAnswering = await _visit!.tell(answer);

  @override
  Future<void> leave() async {}

  /// It takes another code then, and shows no number any longer.
  @override
  void giveUp() {
    final visit = _visit;
    _visit = null;
    if (visit == null || _isReadAgain) {
      return;
    }

    _isTurnedAway = _isAnswering;
    unawaited(visit.tell(const EntryMatch(isSame: false)));
  }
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
  var isTold = false;
  final next = Completer<void>();
  final stopListening = listenForCodes(services, () => next.isCompleted ? null : next.complete());
  try {
    if (!await newcomer.meet(context, until: next.future) || !context.mounted) {
      return false;
    }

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
    if (!context.mounted || next.isCompleted) {
      return false;
    }

    final people = await chooseGuests(context, guests, serverId: serverId, wantedId: wantedId);
    if (people.isEmpty) {
      await newcomer.leave();
    } else if (context.mounted) {
      isTold = await _insist(context, () => newcomer.tell(secrets), name: newcomer.name, until: next.future);
      if (isTold) {
        announceGuests(toasts, guests, people);
      }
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
          isReadFirst: true,
        ) &&
        context.mounted) {
      final answer = EntryAnswer(serverId: serverId, addresses: addresses);
      isTold = await _insist(context, () => newcomer.tell(answer), name: newcomer.name, until: next.future);
    }
  } on ApiException catch (error) {
    newcomer.giveUp();
    if (context.mounted) {
      await askQuestion<void>(
        context,
        title: describeError(error),
        answers: [(t('ok'), null)],
        until: next.future,
        isReadFirst: true,
      );
    }
  } finally {
    stopListening();
    if (!isTold) {
      newcomer.giveUp();
    }
  }
  return isTold;
}

/// Tries again for as long as somebody wants that, and nobody has read another code.
Future<bool> _insist(
  BuildContext context,
  Future<bool> Function() reach, {
  required String name,
  required Future<void> until,
}) async {
  while (!await holdWhile(context, reach())) {
    if (!context.mounted ||
        !await confirm(
          context,
          question: t('entry_silent', {'target': name}),
          detail: t('entry_silent_detail'),
          yes: t('try_again'),
          until: until,
        ) ||
        !context.mounted) {
      return false;
    }
  }
  return true;
}

/// What stands on both devices, one digit after the other, in one line everywhere.
class PairNumber extends StatelessWidget {
  const PairNumber(this.number, {super.key});

  final String number;

  @override
  Widget build(BuildContext context) => Semantics(
    label: number.split('').join(' '),
    excludeSemantics: true,
    // Large texts have room for less than four digits on a small phone.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(number, style: TextStyles.code.copyWith(color: Palette.accent), maxLines: 1, softWrap: false),
    ),
  );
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
