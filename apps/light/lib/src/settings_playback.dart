part of 'pages.dart';

/// How videos are played: what the server may do to them, and what happens around them.
extension _PlaybackSettings on _Settings {
  List<_Group> _playback(_PlayingOptions panel) {
    _nameLanguages(panel, [profile.audioLanguage, ...person.otherAudioLanguages]);
    final qualities = [Quality.best, Quality.automatic, ...qualitySteps.map(Quality.upTo)];
    return [
      _group([
        if (profile.policy?.enableVideoPlaybackTranscoding != false) ...[
          panel.setting(t('quality_home'), device.quality, qualities, describeQuality),
          panel.setting(t('quality_away'), device.qualityAway, qualities, describeQuality),
          _option(
            t('converting'),
            () => _alone(t('converting'), show, _converting, text: t('converting_text')),
            detail: t('converting_about'),
            leadsOn: true,
          ),
        ],
        _option(t('device_formats'), _formats, detail: t('device_formats_about'), leadsOn: true),
      ], title: t('quality')),
      _group([
        if (profile.canChange) panel.flag(t('autoplay'), profile.isAutoplayOn),
        panel.flag(t('offer_next'), person.isNextOffered, about: t('offer_next_about')),
        panel.setting(
          t('ask_still_watching'),
          person.stillWatching,
          StillWatchingLimit.values,
          (limit) => limit == StillWatchingLimit.never
              ? t('never')
              : t('after_time', {'time': plural('minutes', limit.duration.inMinutes)}),
          about: t('ask_still_watching_about'),
        ),
      ], title: t('next_episode')),
      _group([
        if (profile.canChange) _language(panel, t('audio_language'), profile.audioLanguage, hasOriginal: true),
        ?_otherLanguages(
          profile.audioLanguage.value,
          person.otherAudioLanguages,
          t('other_audio_languages'),
          (language) => t('other_audio_languages_text', {'language': language}),
        ),
        if (profile.canChange) ...[
          panel.flag(t('play_default_audio'), profile.isDefaultAudioPlayed, about: t('play_default_audio_about')),
          panel.flag(t('remember_audio'), profile.isAudioRemembered),
        ],
      ], title: t('audio')),
      _group([
        panel.flag(t('cinema_mode'), person.isCinemaModeOn, about: t('cinema_mode_about')),
        _option(
          t('skipping'),
          () => _alone(t('skipping'), show, _skipping),
          detail: t('skipping_about'),
          leadsOn: true,
        ),
        for (final (label, setting) in [
          (t('skip_back'), profile.skipBackSetting),
          (t('skip_forward'), profile.skipForwardSetting),
        ])
          panel.setting(label, setting, [
            for (final seconds in [5, 10, 15, 20, 25, 30]) '${seconds * 1000}',
          ], (value) => plural('seconds', (int.tryParse(value) ?? 0) ~/ 1000)),
      ], title: t('playback_skipping')),
      _group([
        panel.flag(
          t('pause_step_back'),
          person.isSteppingBack,
          about: t('pause_step_back_about', {'time': plural('seconds', pauseStepBacks.last.back.inSeconds)}),
        ),
        panel.setting(t('resume_step_back'), person.resumeStepBack, [
          0,
          5,
          10,
          30,
        ], (seconds) => seconds == 0 ? t('off') : plural('seconds', seconds)),
      ], title: t('playback_resuming')),
    ];
  }

  List<_Group> _skipping(_PlayingOptions panel) => [
    _group([
      for (final type in PersonPreferences.segmentTypes)
        panel.setting(
          describeSegmentType(type),
          person.segmentAction(type),
          [SegmentAction.ask, SegmentAction.skip, SegmentAction.none],
          (action) => switch (action) {
            SegmentAction.ask => t('segment_ask'),
            SegmentAction.skip => t('segment_skip'),
            SegmentAction.none => t('segment_nothing'),
          },
        ),
    ]),
  ];

  List<_Group> _converting(_PlayingOptions panel) {
    final capabilities = session.platform.playing.capabilities;
    return [
      _group([
        panel.setting(t('max_width'), device.maxConvertedWidth, convertedWidths, describeConvertedWidth),
        panel.flag(t('max_width_for_all'), device.isWidthForAll, about: t('max_width_for_all_about')),
        panel.setting(t('converted_video'), device.convertedVideoCodec, [
          '',
          ...capabilities.segmentVideoCodecs,
        ], describeConvertedCodec),
      ], title: t('picture')),
      _group([
        panel.setting(t('audio_channels'), device.maxAudioChannels, convertedChannels, describeConvertedChannels),
        panel.flag(t('audio_channels_for_all'), device.areChannelsForAll, about: t('audio_channels_for_all_about')),
        panel.setting(t('converted_audio'), device.convertedAudioCodec, [
          '',
          ...capabilities.segmentAudioCodecs,
        ], describeConvertedCodec),
      ], title: t('audio')),
    ];
  }

  /// What this device plays without help from the server, for people who wonder why something is converted.
  void _formats() => app._story(t('device_formats'), show, (text) {
    final capabilities = session.platform.playing.capabilities;
    final names = {'app': appName};
    add(
      text,
      'type-body',
      capabilities.isReported ? t('device_formats_reported', names) : t('device_formats_published', names),
    );
    add(text, 'type-heading', t('video'));
    for (final video in capabilities.video) {
      final line = add(text, 'story-format type-body');
      add(line, 'format-name', formatCodec(video.codec));
      add(line, 'format-words', describeVideoSupport(video));
    }
    add(text, 'type-heading', t('audio'));
    add(text, 'format-words type-body', capabilities.soundCodecs.map(formatCodec).join('  ·  '));
  });

  _Option _language(_PlayingOptions panel, String title, Observable<String?> setting, {bool hasOriginal = false}) {
    String name(String? value) => value == null || value.isEmpty
        ? t('no_preference')
        : value == originalLanguage
        ? t('original_language')
        : _names[value] ?? value;
    return _option(
      title,
      () async {
        final page = panel.page;
        panel.wait(title);
        final request = panel.root;
        try {
          final all = await session.languages.getAll(likely: {setting.value});
          if (!page.active || panel.root != request) return;
          for (final language in all) {
            final code = language.threeLetterISOLanguageName!;
            _names[code] = language.displayName ?? code;
          }
          panel.choose<String?>(
            title,
            [null, if (hasOriginal) originalLanguage, ..._names.keys],
            setting.value,
            name,
            (v) => setting.value = v,
          );
        } on Exception catch (error) {
          if (page.active && panel.root == request)
            panel.show(title, [(name: problem(error), on: false, choose: () {})]);
        }
      },
      chosen: name(setting.value),
      leadsOn: true,
    );
  }

  /// Codes have no names until the server has told them, and nobody waits for those.
  void _nameLanguages(_PlayingOptions panel, List<Observable<String?>> settings) {
    final codes = settings.map((setting) => setting.value ?? '');
    if (_hasAskedNames || codes.every((code) => code.isEmpty || code == originalLanguage)) return;
    _hasAskedNames = true;
    unawaited(
      session.languages.getAll().then((all) {
        for (final language in all) {
          final code = language.threeLetterISOLanguageName!;
          _names[code] = language.displayName ?? code;
        }
        if (!panel.open) panel.done();
      }, onError: (Object error) => session.platform.log.debug('The languages keep their codes: $error')),
    );
  }

  /// Leads to the languages that are looked for when a video does not have the [first]. Null as long as that is not a
  /// language of someone's own.
  _Option? _otherLanguages(
    String? first,
    List<Observable<String?>> others,
    String title,
    String Function(String language) explain,
  ) {
    if (listWishes(first).isEmpty) return null;
    String nameOf(String code) => _names[code] ?? code;
    final chosen = [for (final other in others) ?other.value];
    final places = [t('second_language'), t('third_language'), t('fourth_language')];
    return _option(
      title,
      () => _alone(
        title,
        show,
        (panel) => [
          _group([for (final (index, other) in others.indexed) _language(panel, places[index], other)]),
        ],
        text: explain(nameOf(first!)),
      ),
      chosen: chosen.isEmpty ? t('no_preference') : chosen.map(nameOf).join(', '),
      leadsOn: true,
    );
  }
}
