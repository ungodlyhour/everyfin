import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/dialog.dart';
import '../../components/setting_list.dart';
import '../../constants.dart';
import '../../format.dart';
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

/// Those that this app has a name for, and the plugin has. Whatever else it can do is of a later time than this app.
List<SettingRow> _listFeatures(PluginAnswer answer) => [
  for (final (feature, label, about, onSelect) in [
    (PluginFeature.requests, t('plugin_requests'), t('plugin_requests_about'), _change),
    (PluginFeature.downloads, t('plugin_downloads'), t('plugin_downloads_about'), _change),
    (PluginFeature.subtitles, t('plugin_subtitles'), t('plugin_subtitles_about'), _change),
    (PluginFeature.picks, t('picks'), t('picks_detail'), _change),
    (PluginFeature.watching, t('remove_from_continue'), t('plugin_watching_about'), _change),
    (
      PluginFeature.limits,
      t('plugin_limits'),
      t('plugin_limits_about'),
      // Whoever is told of how many may set it from here.
      answer.countOf(PluginFeature.limits) == null ? _change : openChildren,
    ),
    (PluginFeature.debug, t('debug_information'), t('plugin_debug_about'), _change),
  ])
    if (answer.isOn(feature) case final bool isOn)
      SettingRow(
        label: label,
        detail: () => about,
        chosen: () => _describe(answer, feature, isOn: isOn),
        leadsOn: true,
        onSelect: onSelect,
      ),
  SettingRow(
    label: t('plugin_settings'),
    detail: _describeChange,
    chosen: () => answer.version,
    leadsOn: true,
    onSelect: _change,
  ),
];

/// Some are only on for those whom an administrator has chosen.
String _describe(PluginAnswer answer, PluginFeature feature, {required bool isOn}) => switch (answer.countOf(feature)) {
  final int people when isOn => plural('plugin_on_for', people),
  _ when isOn => _describeHours(answer.offer(feature)) ?? t('on'),
  _ => t('off'),
};

/// Between which times a feature works, where it has any: `from 1:00 to 7:00`, by the clock of whoever has set them.
String? _describeHours(FeatureOffer? offer) => switch (offer?.values) {
  {'from': final String from, 'to': final String to} when from == to => t('plugin_downloads_always'),
  {'from': final String from, 'to': final String to} => t('plugin_downloads_hours', {
    'from': _formatHour(from),
    'to': _formatHour(to),
  }),
  _ => null,
};

/// The plugin says `01:00`.
String _formatHour(String hour) => switch (DateTime.tryParse('2000-01-01T$hour')) {
  final DateTime time => formatTime(time),
  null => hour,
};

String _describeChange() => t('plugin_change', {'app': appName});

Future<void> _change(BuildContext context) => hasBrowser(context)
    ? openPage(context, pluginPage(context))
    : tell(context, title: t('plugin_here', {'app': appName}), detail: _describeChange());
