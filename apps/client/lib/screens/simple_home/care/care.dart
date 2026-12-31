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

bool looksAfter(Session session) =>
    session.plugin.offer(PluginFeature.simple).value != null &&
    session.plugin.offer(PluginFeature.care).value?.values['looksAfter'] == true;

const homeKinds = [
  BaseItemKind.movie,
  BaseItemKind.series,
  BaseItemKind.video,
  BaseItemKind.musicVideo,
  BaseItemKind.musicAlbum,
  BaseItemKind.playlist,
  BaseItemKind.tvChannel,
  BaseItemKind.photoAlbum,
  BaseItemKind.folder,
  BaseItemKind.book,
];

bool canPut(Session session, BaseItemDto item) =>
    item.id != null &&
    homeKinds.contains(item.type) &&
    (looksAfter(session) || session.plugin.offer(PluginFeature.simple).value?.values['enabled'] == true);

class CarePerson {
  const CarePerson(this.id, this.name, {this.helpers = const {}, this.rev = '', this.disabled = false});

  factory CarePerson.read(Map<String, Object?> json) => CarePerson(
    json['id']! as String,
    json['name']! as String,
    rev: json['rev'] as String? ?? '',
    helpers: (json['helpers'] as List<Object?>? ?? []).whereType<String>().toSet(),
    disabled: json['disabled'] == true,
  );

  final String id;
  final String name;
  final Set<String> helpers;
  final String rev;
  final bool disabled;

  Map<String, String> get names => {
    'name': name,
    'whose': t(name.toLowerCase().endsWith('s') ? 'care_whose_s' : 'care_whose', {'name': name}),
  };
}

/// Only a visit to the page or a choice in More needs the list of people.
class Care {
  Care(this.session);

  static const _api = '/everyfin/api/care/1';
  final Session session;
  SimpleHome get home => session.simple;
  final Map<String, CarePerson> people = {};
  bool get admin => session.plugin.offer(PluginFeature.care).value?.values['administrator'] == true;
  String get me => session.account.userId;

  Future<List<String>> helpers() async {
    final answer = await session.client.send('GET', '$_api/me');
    if (answer case {'helpers': final List<Object?> names}) return names.whereType<String>().toList();
    return const [];
  }

  Future<void> load() async {
    final answer = await session.client.send('GET', admin ? '$_api/people' : '$_api/me');
    if (answer case {'people': final List<Object?> list}) {
      people.clear();
      for (final entry in list.whereType<Map<String, Object?>>()) {
        final person = CarePerson.read(entry);
        people[person.id] = person;
      }
    } else {
      throw const FormatException('Missing people');
    }
  }

  /// A small check of this particular choice, even if the helper still looks after other people.
  Future<bool> stillHelps(String id) async {
    if (!looksAfter(session)) return false;
    try {
      await session.client.send('GET', '$_api/people/$id');
    } on RequestRejected catch (error) {
      if (error.statusCode == 404 || error.statusCode == 403) {
        unawaited(session.plugin.ask());
        return false;
      }
    } on ApiException {
      // A server out of reach says nothing about a change of helpers.
    }
    return true;
  }

  Future<bool> changeHelpers(CarePerson person, Set<String> helpers) async {
    try {
      final saved = await session.client.send(
        'PUT',
        '$_api/people/${person.id}',
        body: {'rev': person.rev, 'helpers': helpers.toList()},
      );
      people[person.id] = CarePerson.read(saved! as Map<String, Object?>);
      return true;
    } on RequestRejected catch (error) {
      if (error.statusCode != 409) rethrow;
      await load();
      return false;
    }
  }
}

/// The ways to the home pages of others, for whoever looks after one, and to who looks after one's own.
List<SettingRow> careRows(Session session) => [
  if (looksAfter(session))
    SettingRow(label: t('care_people'), detail: () => t('care_people_detail'), leadsOn: true, onSelect: openCare),
  if (session.plugin.offer(PluginFeature.care).value?.values['hasHelpers'] == true)
    SettingRow(label: t('care_my_helpers'), leadsOn: true, onSelect: (context) => _tellHelpers(context, session)),
];

Future<void> _tellHelpers(BuildContext context, Session session) => attempt(context, () async {
  final helpers = await holdWhile(context, Care(session).helpers());
  if (context.mounted) {
    await tell(context, title: t('care_my_helpers'), detail: helpers.join('\n'));
  }
});

void careNotice(BuildContext context, String text) =>
    ServicesScope.of(context).toasts.show(Toast(text, subject: 'care'));

Future<void> openCare(BuildContext context, {BaseItemDto? title}) async {
  final session = SessionScope.of(context);
  final care = Care(session);
  final own = title != null && care.home.isOn;
  try {
    if (looksAfter(session)) await care.load();
    if (!context.mounted || session.isOver) return;
    final choices = [
      if (own) Option(value: CarePerson(care.me, session.account.userName), label: t('care_mine'), icon: AppIcons.home),
      for (final person in care.people.values)
        if (!person.disabled && person.id != care.me) Option(value: person, label: person.name, icon: AppIcons.person),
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
