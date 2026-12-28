import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/dialog.dart';
import '../../components/setting_list.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../limits/children_page.dart';
import '../open_page.dart';
import '../web_pages.dart';

/// What our plugin does on this server, for whoever can change that there. Empty for everybody else, and on a server
/// without it.
List<SettingRow> pluginRows(Session session) => switch (session.plugin.answer.value) {
  final PluginAnswer answer when session.profile.isAdministrator => _listFeatures(answer),
  _ => const [],
};

/// Those that this app has a name for, and the plugin has. Whatever else it can do is of a later time than this app.
List<SettingRow> _listFeatures(PluginAnswer answer) {
  final features = [
    for (final (feature, label, icon, onSelect) in [
      (PluginFeature.subtitles, t('plugin_subtitles'), AppIcons.subtitles, _change),
      (PluginFeature.downloads, t('plugin_downloads'), AppIcons.download, _change),
      (PluginFeature.requests, t('discover'), AppIcons.requests, _change),
      (
        PluginFeature.limits,
        t('plugin_limits'),
        AppIcons.timer,
        // Whoever is told of how many may set it from here.
        answer.countOf(PluginFeature.limits) == null ? _change : openChildren,
      ),
      (PluginFeature.picks, t('picks'), AppIcons.sofa, _change),
    ])
      if (answer.isOn(feature) case final bool isOn)
        SettingRow(
          label: label,
          detail: () => _describe(isOn: isOn, people: answer.countOf(feature)),
          icon: icon,
          onSelect: onSelect,
        ),
  ];
  return [
    SettingRow(
      label: t('plugin_here', {'app': appName}),
      detail: () => [answer.version, if (features.isNotEmpty) _describeChange()].join('  ·  '),
      icon: AppIcons.star,
      onSelect: _change,
    ),
    ...features,
  ];
}

/// Some are only on for those whom an administrator has chosen.
String _describe({required bool isOn, required int? people}) =>
    isOn && people != null ? plural('plugin_on_for', people) : SettingRow.describeFlag(isOn: isOn);

String _describeChange() => t('plugin_change', {'app': appName});

Future<void> _change(BuildContext context) => hasBrowser(context)
    ? openPage(context, pluginPage(context))
    : tell(context, title: t('plugin_here', {'app': appName}), detail: _describeChange());
