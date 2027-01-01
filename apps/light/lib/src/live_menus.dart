part of 'pages.dart';

/// A side panel leaves the guide and the playing channel in place.
class _LiveOptions extends _Options {
  _LiveOptions(this.live) : super(live.page, 'library-options live-options');
  final _LivePage live;

  void favorite(BaseItemDto item, {required bool isWanted}) => unawaited(_setFavorite(item, isWanted));

  Future<void> _setFavorite(BaseItemDto item, bool isWanted) async {
    try {
      await live.session.library.setFavorite(item.id!, isFavorite: isWanted);
      if (live.page.active) live.markFavorite(item, isWanted: isWanted);
    } on Exception catch (error) {
      if (live.page.active) live.page.app.toasts.show(_explain(error));
    }
  }

  @override
  void closed() {
    live.listing?.draw();
    if (live.listing == null) live.strip?.show(select: live.strip?.button);
  }
}

/// The same for a row of the guide, and for what is playing. All but the page of a channel stays over it.
class _OnGuide extends _OnTv {
  _OnGuide(this.live, this.channel) : super(live.page, live.session, live.returnToList, onChange: () {});

  final _LivePage live;
  final BaseItemDto channel;

  @override
  void watchLive(Programme show) => live.tune(channel, liveOnly: true);

  @override
  void watchChannel(BaseItemDto channel) => live.tune(channel);

  @override
  void openDetails(Programme show) => app.programme(session, show.id, back, guide: page);

  @override
  void setFavorite(BaseItemDto channel, {required bool isWanted}) => live.options.favorite(channel, isWanted: isWanted);

  void hold(Programme? show) => show == null ? openChannel(channel) : openShow(show);
}

extension _GuideSettings on _LivePage {
  void markFavorite(BaseItemDto channel, {required bool isWanted}) {
    if (strip case final strip? when strip.channel.id == channel.id) {
      strip.favorite = isWanted;
      strip.draw();
    }
    guide.reloadChannels();
  }

  void guideSettings([int focus = 0]) {
    final settings = session.liveTv.settings;
    final rows = <_Choice>[];
    void flag(Observable<bool> setting, String label) {
      final index = rows.length;
      rows.add((
        name: label,
        on: setting.value,
        choose: () {
          setting.value = !setting.value;
          guideSettings(index);
        },
      ));
    }

    void choice<T>(Observable<T> setting, String label, Map<T, String> names) {
      final index = rows.length;
      void again() => guideSettings(index);
      rows.add((
        name: '$label    ${names[setting.value] ?? names.values.first}',
        on: false,
        choose: () {
          options.show(label, [
            for (final entry in names.entries)
              (
                name: entry.value,
                on: (setting.value ?? names.keys.first) == entry.key,
                choose: () {
                  setting.value = entry.key;
                  again();
                },
              ),
          ], onBack: again);
        },
      ));
    }

    choice(settings.order, t('channel_order'), {
      ChannelOrder.number: t('channel_order_number'),
      ChannelOrder.recent: t('channel_order_recent'),
    });
    flag(settings.hasFavoritesFirst, t('channel_favorites_first'));
    flag(settings.isColored, t('guide_colors'));
    flag(settings.isLiveShown, t('guide_badge_live'));
    flag(settings.isNewShown, t('guide_badge_new'));
    flag(settings.isPremiereShown, t('guide_badge_premiere'));
    flag(settings.isRepeatShown, t('guide_badge_repeat'));
    flag(settings.isHdShown, t('guide_badge_hd'));
    choice(settings.landing, t('live_tv_opens_on'), {for (final tab in session.liveTv.tabs) tab: tab.label});
    options.show(t('guide_settings'), rows, focus: focus);
  }
}
