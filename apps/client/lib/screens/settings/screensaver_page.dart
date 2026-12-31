import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/observe.dart';
import '../../components/setting_list.dart';
import '../../i18n.dart';
import '../../scope.dart';
import 'settings_page.dart';

class ScreensaverPage extends StatelessWidget {
  const ScreensaverPage({super.key});

  static const _minutes = [1, 2, 5, 10, 20, 30];
  static const _seconds = [10, 30, 60, 300];
  static const _brightnesses = [100, 60, 30];

  @override
  Widget build(BuildContext context) => Observe(
    ServicesScope.of(context).preferences.screensaver,
    builder: (context, _) => SettingsPage(
      title: t('screensaver'),
      // At a desk it is not enough that nobody is there.
      text: ServicesScope.of(context).platform.isNear ? t('screensaver_detail') : null,
      groups: groupsIn(context),
    ),
  );

  static List<SettingGroup> groupsIn(BuildContext context) {
    final services = ServicesScope.of(context);
    final preferences = services.preferences;
    final kind = preferences.screensaver.value;
    return [
      SettingGroup([
        SettingRow.choice(
          preferences.screensaver,
          label: t('screensaver_kind'),
          choices: ScreensaverKind.values,
          describe: (kind) => switch (kind) {
            ScreensaverKind.pictures => t('screensaver_pictures'),
            ScreensaverKind.clock => t('screensaver_clock'),
            ScreensaverKind.black => t('screensaver_black'),
            ScreensaverKind.off => t('screensaver_off'),
          },
        ),
        if (kind != ScreensaverKind.off)
          SettingRow.choice(
            preferences.screensaverMinutes,
            label: t('screensaver_after'),
            choices: _minutes,
            describe: (minutes) => plural('minutes', minutes),
          ),
        // Whoever sits at a desk can turn down the screen itself.
        if (!services.platform.isNear && (kind == ScreensaverKind.pictures || kind == ScreensaverKind.clock))
          SettingRow.choice(
            preferences.screensaverBrightness,
            label: t('brightness'),
            choices: _brightnesses,
            describe: (brightness) => '$brightness %',
          ),
      ]),
      if (kind == ScreensaverKind.pictures)
        SettingGroup(title: t('pictures'), [
          SettingRow.choice(
            preferences.screensaverSeconds,
            label: t('screensaver_every'),
            choices: _seconds,
            describe: _describeSeconds,
          ),
          SettingRow.flag(
            preferences.isScreensaverForAllAges,
            label: t('screensaver_all_ages'),
            about: t('screensaver_all_ages_about'),
          ),
        ]),
      if (kind != ScreensaverKind.off)
        SettingGroup([SettingRow(label: t('screensaver_now'), onSelect: (_) => services.idle.rest())]),
    ];
  }
}

String _describeSeconds(int seconds) => seconds < 60 ? plural('seconds', seconds) : plural('minutes', seconds ~/ 60);
