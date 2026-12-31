import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/setting_list.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../quality_choice.dart';
import '../settings/settings_page.dart';

/// How music sounds, and what is there while it plays.
class MusicSettings extends StatelessWidget {
  const MusicSettings({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(title: t('music'), groups: groupsIn(context));

  static List<SettingGroup> groupsIn(BuildContext context) {
    final Services(:platform, preferences: device) = ServicesScope.of(context);
    final session = SessionScope.of(context);
    final canConvert = session.profile.policy?.enableAudioPlaybackTranscoding ?? true;
    return [
      SettingGroup([
        SettingRow.choice(
          session.preferences.loudness,
          label: t('loudness'),
          about: t('loudness_about'),
          choices: Loudness.values,
          describe: (loudness) => switch (loudness) {
            Loudness.off => t('off'),
            Loudness.song => t('loudness_song'),
            Loudness.album => t('loudness_album'),
          },
        ),
        // Anything but the best is converted by the server, which not everyone may ask of it.
        if (canConvert) ...[
          qualityRow(device.musicQuality, label: t('music_quality'), isMusic: true),
          if (platform.network != null)
            qualityRow(
              device.musicQualityCostly,
              label: t('quality_costly'),
              isMusic: true,
              mostByItself: mostCostlyMusicBitrate,
            ),
        ],
        SettingRow.flag(session.preferences.isShowingLyrics, label: t('lyrics_shown')),
      ]),
    ];
  }
}
