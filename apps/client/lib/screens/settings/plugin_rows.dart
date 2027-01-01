import 'package:core/core.dart';
import 'package:core/server_words.dart';
import 'package:flutter/widgets.dart';

import '../../components/dialog.dart';
import '../../components/setting_list.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../limits/children_page.dart';
import '../open_page.dart';
import '../web_pages.dart';

/// What our plugin does on this server, for whoever can change that there. Empty for everybody else, and on a server
/// without it.
List<SettingGroup> pluginGroups(Session session) => switch (session.plugin.answer.value) {
  final PluginAnswer answer when session.profile.isAdministrator => [
    SettingGroup(title: t('plugin_here', {'app': appName}), _listFeatures(answer)),
  ],
  _ => const [],
};

List<SettingRow> _listFeatures(PluginAnswer answer) => [
  for (final (:feature, :label, :about, :state) in describeFeatures(answer))
    SettingRow(
      label: label,
      detail: () => about,
      chosen: () => state,
      leadsOn: true,
      // Whoever is told how many children have a limit may set it from here.
      onSelect: feature == PluginFeature.limits && answer.countOf(feature) != null ? openChildren : _change,
    ),
  SettingRow(
    label: t('plugin_settings'),
    detail: _describeChange,
    chosen: () => answer.version,
    leadsOn: true,
    onSelect: _change,
  ),
];

String _describeChange() => t('plugin_change', {'app': appName});

Future<void> _change(BuildContext context) => hasBrowser(context)
    ? openPage(context, pluginPage(context))
    : tell(context, title: t('plugin_here', {'app': appName}), detail: _describeChange());
