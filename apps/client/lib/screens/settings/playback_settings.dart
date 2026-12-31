import 'package:core/core.dart';
import 'package:core/playing_words.dart';
import 'package:flutter/widgets.dart';

import '../../components/option_menu.dart';
import '../../components/setting_list.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../quality_choice.dart';
import 'device_formats.dart';
import 'language_row.dart';
import 'settings_page.dart';

/// How videos are played: what the server may do to them, and what happens around them.
class PlaybackSettings extends StatelessWidget {
  const PlaybackSettings({super.key});

  /// What the official apps offer.
  static const _skipLengths = [5, 10, 15, 20, 25, 30];

  @override
  Widget build(BuildContext context) {
    final Session(:profile, preferences: person) = SessionScope.of(context);
    return LanguageNames(
      settings: [profile.audioLanguage, ...person.otherAudioLanguages],
      builder: (context, names) => SettingsPage(title: t('playback'), groups: groupsIn(context, names)),
    );
  }

  static bool _canConvert(Profile profile) => profile.policy?.enableVideoPlaybackTranscoding != false;

  static List<SettingGroup> groupsIn(BuildContext context, Map<String, String> names) {
    final Services(:platform, preferences: device) = ServicesScope.of(context);
    final Session(:profile, preferences: person) = SessionScope.of(context);
    return [
      SettingGroup(title: t('quality'), [
        if (_canConvert(profile)) ...[
          // Only what can be on mobile data has a Wi-Fi that is worth a word.
          if (platform.network == null) ...[
            qualityRow(device.quality, label: t('quality_home')),
            qualityRow(device.qualityAway, label: t('quality_away')),
          ] else ...[
            qualityRow(device.quality, label: t('quality_home_wifi')),
            qualityRow(device.qualityAway, label: t('quality_away_wifi')),
            qualityRow(device.qualityCostly, label: t('quality_costly'), mostByItself: mostCostlyBitrate),
          ],
          SettingRow(
            label: t('converting'),
            detail: () => t('converting_about'),
            leadsOn: true,
            onSelect: _openConverting,
          ),
        ],
        SettingRow(
          label: t('device_formats'),
          detail: () => t('device_formats_about'),
          leadsOn: true,
          onSelect: openDeviceFormats,
        ),
      ]),
      SettingGroup(title: t('next_episode'), [
        if (profile.canChange) SettingRow.flag(profile.isAutoplayOn, label: t('autoplay')),
        SettingRow.flag(person.isNextOffered, label: t('offer_next'), about: t('offer_next_about')),
        SettingRow.choice(
          person.stillWatching,
          label: t('ask_still_watching'),
          about: t('ask_still_watching_about'),
          choices: StillWatchingLimit.values,
          describe: (limit) => limit == StillWatchingLimit.never
              ? t('never')
              : t('after_time', {'time': plural('minutes', limit.duration.inMinutes)}),
        ),
      ]),
      SettingGroup(title: t('audio'), [
        if (profile.canChange)
          languageRow(
            profile.audioLanguage,
            names,
            label: t('audio_language'),
            others: [Option(value: originalLanguage, label: t('original_language'))],
          ),
        ?otherLanguagesRow(
          profile.audioLanguage.value,
          person.otherAudioLanguages,
          names,
          label: t('other_audio_languages'),
          explain: (language) => t('other_audio_languages_text', {'language': language}),
        ),
        if (profile.canChange) ...[
          SettingRow.flag(
            profile.isDefaultAudioPlayed,
            label: t('play_default_audio'),
            about: t('play_default_audio_about'),
          ),
          SettingRow.flag(profile.isAudioRemembered, label: t('remember_audio')),
        ],
      ]),
      SettingGroup(title: t('playback_skipping'), [
        SettingRow.flag(person.isCinemaModeOn, label: t('cinema_mode'), about: t('cinema_mode_about')),
        SettingRow(label: t('skipping'), detail: () => t('skipping_about'), leadsOn: true, onSelect: _openSkipping),
        _skipRow(profile.skipBackSetting, label: t('skip_back')),
        _skipRow(profile.skipForwardSetting, label: t('skip_forward')),
      ]),
      SettingGroup(title: t('playback_resuming'), [
        SettingRow.flag(
          person.isSteppingBack,
          label: t('pause_step_back'),
          about: t('pause_step_back_about', {'time': plural('seconds', pauseStepBacks.last.back.inSeconds)}),
        ),
        SettingRow.choice(
          person.resumeStepBack,
          label: t('resume_step_back'),
          choices: const [0, 5, 10, 30],
          describe: (seconds) => seconds == 0 ? t('off') : plural('seconds', seconds),
        ),
      ]),
      SettingGroup(title: t('this_device'), [
        if (platform.capabilities.hasScreenRates)
          SettingRow.flag(device.isScreenFollowing, label: t('screen_follows'), about: t('screen_follows_about')),
        if (platform.smallWindow case final SmallWindow window)
          SettingRow.flag(
            device.isGoingSmall,
            label: t('small_window_auto'),
            about: window.takesApp ? null : t('small_window_auto_about'),
          ),
        if (platform.whileHidden == WhileHidden.sound)
          SettingRow.flag(device.isHeardUnseen, label: t('heard_unseen'), about: t('heard_unseen_about')),
        if (platform.screenCare case final ScreenCare care)
          SettingRow.flag(device.hasLevelPulls, label: t(care.volume == null ? 'level_pulls_light' : 'level_pulls')),
        if (platform.isNear && platform.castSearch != null)
          SettingRow.flag(
            device.usesCasts,
            label: t('casts'),
            about: t(platform.googleCast == null ? 'casts_about' : 'casts_about_google', {'app': appName}),
          ),
      ]),
    ];
  }

  static SettingRow _skipRow(Observable<String> setting, {required String label}) => SettingRow.choice(
    setting,
    label: label,
    choices: [for (final seconds in _skipLengths) '${seconds * 1000}'],
    describe: (length) => plural('seconds', (int.tryParse(length) ?? 0) ~/ 1000),
  );

  static void _openSkipping(BuildContext context) =>
      openSettings(context, title: t('skipping'), groups: skippingIn(context));

  static List<SettingGroup> skippingIn(BuildContext context) {
    final person = SessionScope.of(context).preferences;
    return [
      SettingGroup([
        for (final type in PersonPreferences.segmentTypes)
          SettingRow.choice(
            person.segmentAction(type),
            label: describeSegmentType(type),
            choices: const [SegmentAction.ask, SegmentAction.skip, SegmentAction.none],
            describe: (action) => switch (action) {
              SegmentAction.ask => t('segment_ask'),
              SegmentAction.skip => t('segment_skip'),
              SegmentAction.none => t('segment_nothing'),
            },
          ),
      ]),
    ];
  }

  static void _openConverting(BuildContext context) =>
      openSettings(context, title: t('converting'), text: t('converting_text'), groups: convertingIn(context));

  /// None for those the server converts nothing for.
  static List<SettingGroup> convertingIn(BuildContext context) {
    if (!_canConvert(SessionScope.of(context).profile)) {
      return const [];
    }

    final services = ServicesScope.of(context);
    final device = services.preferences;
    final capabilities = services.platform.capabilities;
    SettingRow codecRow(Setting<String> setting, List<String> codecs, {required String label}) => SettingRow.choice(
      setting,
      label: label,
      choices: ['', ...codecs],
      describe: (codec) => codec.isEmpty ? t('automatic') : formatCodec(codec),
    );

    return [
      SettingGroup(title: t('picture'), [
        SettingRow.choice(
          device.maxConvertedWidth,
          label: t('max_width'),
          choices: const [null, 3840, 1920, 1280, 854, 640],
          describe: (width) => switch (width) {
            null => t('as_the_file'),
            3840 => '4K',
            final int width => '${width * 9 ~/ 16}p',
          },
        ),
        SettingRow.flag(device.isWidthForAll, label: t('max_width_for_all'), about: t('max_width_for_all_about')),
        codecRow(device.convertedVideoCodec, capabilities.segmentVideoCodecs, label: t('converted_video')),
      ]),
      SettingGroup(title: t('audio'), [
        SettingRow.choice(
          device.maxAudioChannels,
          label: t('audio_channels'),
          choices: const [null, 1, 2, 6, 8],
          describe: (channels) => switch (channels) {
            null => t('as_the_file'),
            1 => t('mono'),
            2 => t('stereo'),
            final int channels => '${channels - 1}.1',
          },
        ),
        SettingRow.flag(
          device.areChannelsForAll,
          label: t('audio_channels_for_all'),
          about: t('audio_channels_for_all_about'),
        ),
        codecRow(device.convertedAudioCodec, capabilities.segmentAudioCodecs, label: t('converted_audio')),
      ]),
    ];
  }
}
