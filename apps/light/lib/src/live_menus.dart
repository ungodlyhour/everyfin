part of 'pages.dart';

/// A side panel leaves the guide and the playing channel in place.
class _LiveOptions extends _PlayingOptions {
  _LiveOptions(this.live) : super(live.page, live.session, live.page.root, () {}, style: 'live-options');
  final _LivePage live;

  @override
  void highlight(web.HTMLElement row) => page.select(row);

  /// Where another device has the channel, there is nothing more to see of it here.
  @override
  Future<void> sendOn() async {
    final strip = live.strip;
    await super.sendOn();
    if (session.isDirected && strip != null && live.strip == strip) live.stop();
  }

  void favorite(BaseItemDto item, {required bool isWanted}) => unawaited(_setFavorite(item, isWanted));

  Future<void> _setFavorite(BaseItemDto item, bool isWanted) async {
    try {
      await live.session.library.setFavorite(item.id!, isFavorite: isWanted);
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

extension _GuideSettings on _LivePage {
  /// A channel can also be marked on its own page, which lies over this.
  void noteHeart() {
    final change = session.library.change;
    bool isNew(BaseItemDto channel) => change.applyTo(channel).isFavorite != channel.isFavorite;
    if (strip case final strip? when isNew(strip.channel)) {
      strip.channel = change.applyTo(strip.channel);
      strip.favorite = strip.channel.isFavorite;
      strip.draw();
    }
    if (guide.channels.value.find(isNew, near: cursor.place.value.row) != null) guide.reloadChannels();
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
