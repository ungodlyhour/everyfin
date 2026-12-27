import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/dialog.dart';
import '../../components/setting_list.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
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
    for (final (feature, label, icon) in [
      (PluginFeature.subtitles, t('plugin_subtitles'), AppIcons.subtitles),
      (PluginFeature.downloads, t('plugin_downloads'), AppIcons.download),
      (PluginFeature.requests, t('discover'), AppIcons.requests),
      (PluginFeature.limits, t('plugin_limits'), AppIcons.timer),
    ])
      if (answer.isOn(feature) case final bool isOn)
        SettingRow(
          label: label,
          detail: () => SettingRow.describeFlag(isOn: isOn),
          icon: icon,
          onSelect: _change,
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

String _describeChange() => t('plugin_change', {'app': appName});

Future<void> _change(BuildContext context) => hasBrowser(context)
    ? openPage(context, pluginPage(context))
    : tell(context, title: t('plugin_here', {'app': appName}), detail: _describeChange());
