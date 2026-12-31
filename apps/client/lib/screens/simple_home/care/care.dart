import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../app.dart';
import '../../../components/dialog.dart';
import '../../../components/option_menu.dart';
import '../../../components/setting_list.dart';
import '../../../components/toasts.dart';
import '../../../i18n.dart';
import '../../../icons.dart';
import '../../../scope.dart';
import '../../attempt.dart';
import 'care_page.dart';

Care careOf(Session session) =>
    Care(client: session.client, plugin: session.plugin, home: session.simple, me: session.account.userId);

/// The ways to the home pages of others, for whoever looks after one, and to who looks after one's own.
List<SettingRow> careRows(Session session) {
  final care = careOf(session);
  return [
    if (care.looksAfter)
      SettingRow(label: t('care_people'), detail: () => t('care_people_detail'), leadsOn: true, onSelect: openCare),
    if (care.hasHelpers)
      SettingRow(label: t('care_my_helpers'), leadsOn: true, onSelect: (context) => _tellHelpers(context, care)),
  ];
}

Future<void> _tellHelpers(BuildContext context, Care care) => attempt(context, () async {
  final helpers = await holdWhile(context, care.helpers());
  if (context.mounted) {
    await tell(context, title: t('care_my_helpers'), detail: helpers.join('\n'));
  }
});

void careNotice(BuildContext context, String text) =>
    ServicesScope.of(context).toasts.show(Toast(text, subject: 'care'));

Future<void> openCare(BuildContext context, {BaseItemDto? title}) async {
  final session = SessionScope.of(context);
  final care = careOf(session);
  try {
    final people = await care.findPeople(mine: title == null ? null : CarePerson(care.me, session.account.userName));
    if (!context.mounted || session.isOver) return;
    final choices = [
      for (final person in people)
        person.id == care.me
            ? Option(value: person, label: t('care_mine'), icon: AppIcons.home)
            : Option(value: person, label: person.name, icon: AppIcons.person),
    ];
    if (choices.isEmpty) {
      unawaited(session.plugin.ask());
      careNotice(context, t('care_none'));
      return;
    }
    final person =
        choices.singleOrNull?.value ??
        (await showOptions(context, title: t(title == null ? 'care_people' : 'care_whom'), options: choices))?.value;
    if (person == null || !context.mounted) return;
    final page = await care.home.read(person.id);
    if (!context.mounted || session.isOver) return;
    await Navigator.of(
      context,
    ).push(settingsRoute<void>(CarePage(care: care, person: person, page: page, title: title)));
  } on Exception catch (error) {
    if (context.mounted && !session.isOver) {
      careNotice(context, error is RequestRejected && error.statusCode == 404 ? t('care_gone') : explainFailure(error));
    }
  }
}
