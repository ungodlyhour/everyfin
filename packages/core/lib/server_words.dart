import 'core.dart';
import 'format.dart';
import 'words.dart';

String describeNotice(ServerNotice notice) {
  final values = {'name': notice.name};
  return switch (notice.kind) {
    ServerNoticeKind.stopping => t('server_stopping'),
    ServerNoticeKind.restarting => t('server_restarting'),
    ServerNoticeKind.back => t('server_back'),
    ServerNoticeKind.restartNeeded => t('server_restart_needed'),
    ServerNoticeKind.pluginInstalling => t('plugin_installing', values),
    ServerNoticeKind.pluginInstalled => t('plugin_installed', values),
    ServerNoticeKind.pluginFailed => t('plugin_failed', values),
    ServerNoticeKind.pluginCancelled => t('plugin_cancelled', values),
    ServerNoticeKind.pluginRemoved => t('plugin_removed', values),
  };
}

/// Something our plugin does on a server, and whether it does.
typedef PluginFact = ({PluginFeature feature, String label, String about, String state});

/// Those that this app has a name for, and the plugin has. Whatever else it can do is of a later time than this app.
List<PluginFact> describeFeatures(PluginAnswer answer) => [
  for (final (feature, label, about) in [
    (PluginFeature.requests, t('plugin_requests'), t('plugin_requests_about')),
    (PluginFeature.downloads, t('plugin_downloads'), t('plugin_downloads_about')),
    (PluginFeature.subtitles, t('plugin_subtitles'), t('plugin_subtitles_about')),
    (PluginFeature.picks, t('picks'), t('picks_detail')),
    (PluginFeature.watching, t('remove_from_continue'), t('plugin_watching_about')),
    (PluginFeature.limits, t('plugin_limits'), t('plugin_limits_about')),
    (PluginFeature.debug, t('debug_information'), t('plugin_debug_about')),
  ])
    if (answer.isOn(feature) case final bool isOn)
      (feature: feature, label: label, about: about, state: _describeState(answer, feature, isOn: isOn)),
];

/// Some are only on for those whom an administrator has chosen.
String _describeState(PluginAnswer answer, PluginFeature feature, {required bool isOn}) =>
    switch (answer.countOf(feature)) {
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
