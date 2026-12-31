import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/setting_list.dart';
import '../../components/zoom_host.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../home_shell.dart';
import 'icon_page.dart';
import 'settings_page.dart';

/// Half past six in the evening shows the difference between the two clocks best.
final _exampleTime = DateTime(2000, 1, 1, 18, 30);

/// How the app looks here, and what its pages show.
class DisplayPage extends StatelessWidget {
  const DisplayPage({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(title: t('display'), groups: groupsIn(context));

  static List<SettingGroup> groupsIn(BuildContext context) {
    final services = ServicesScope.of(context);
    final session = SessionScope.of(context);
    final preferences = session.preferences;
    final reading = preferences.reading;
    final zoom = services.zoomOf(session);
    return [
      SettingGroup(title: t('display_text'), [
        if (languageNames.length > 1)
          SettingRow.choice(
            reading.language,
            label: t('language'),
            choices: ['', ...languageNames.keys],
            describe: (language) => languageNames[language] ?? t('as_on_device'),
          ),
        SettingRow(
          label: t('display_size'),
          setting: zoom,
          chosen: () => ZoomHost.describe(zoom.value),
          leadsOn: true,
          onSelect: (context) => SettingRow.choose(
            context,
            zoom,
            label: t('display_size'),
            // A window may have another size by now.
            choices: ZoomHost.roomOf(context).choices(zoom.value),
            describe: ZoomHost.describe,
          ),
        ),
        SettingRow.choice(
          preferences.typeface,
          label: t('typeface'),
          choices: Typeface.values,
          describe: (typeface) => t('typeface_${typeface.name}'),
        ),
        if (services.platform.iconChoice case final IconChoice choice) iconRow(choice),
      ]),
      SettingGroup(title: t('display_time'), [
        SettingRow.choice(
          reading.clock,
          label: t('clock_format'),
          choices: ClockFormat.values,
          describe: _describeClock,
        ),
        SettingRow.choice(
          reading.dates,
          label: t('date_format'),
          choices: DateOrder.values,
          describe: (order) =>
              order == DateOrder.automatic ? t('as_on_device') : formatDate(services.now(), order: order),
        ),
        // On any other TV this would only be a way to get the time wrong.
        if (services.clock.canSetTimeZone &&
            (services.clock.isDeviceLost || services.preferences.timeZone.value.isNotEmpty))
          SettingRow.choice(
            services.preferences.timeZone,
            label: t('time_zone'),
            choices: ['', ...timeZones.keys],
            describe: (name) => name.isEmpty ? t('as_on_device') : t('zone_$name'),
          ),
        if (!HomeShell.hasBar(context)) SettingRow.flag(preferences.hasClock, label: t('clock_shown')),
      ]),
      SettingGroup(title: t('display_titles'), [
        SettingRow.flag(preferences.hasBackdrops, label: t('backdrops'), about: t('backdrops_about')),
        SettingRow.flag(preferences.hasFileBadges, label: t('file_badges'), about: t('file_badges_about')),
        SettingRow.flag(preferences.hasThemeSongs, label: t('theme_songs'), about: t('theme_songs_about')),
        SettingRow.flag(preferences.hasThemeVideos, label: t('theme_videos'), about: t('theme_videos_about')),
      ]),
      SettingGroup(title: t('episodes'), [
        if (session.profile.canChange)
          SettingRow.flag(
            session.profile.configured('DisplayMissingEpisodes', initial: false),
            label: t('missing_episodes'),
            about: t('missing_episodes_about'),
          ),
        SettingRow.flag(
          session.profile.showsEpisodePictures,
          label: t('episode_pictures'),
          about: t('episode_pictures_about'),
        ),
      ]),
    ];
  }
}

String _describeClock(ClockFormat format) => switch (format) {
  ClockFormat.automatic => t('as_on_device'),
  ClockFormat.hours24 || ClockFormat.hours12 => formatTime(_exampleTime, is24Hour: format == ClockFormat.hours24),
};
