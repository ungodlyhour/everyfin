import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/kept_page.dart';
import '../../components/option_menu.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/setting_list.dart';
import '../../components/tabbed_view.dart';
import '../../i18n.dart';
import '../../scope.dart';
import 'channels_view.dart';
import 'guide_painter.dart';
import 'guide_view.dart';
import 'live_shelves.dart';
import 'recordings_view.dart';
import 'schedule_view.dart';
import 'series_rules_view.dart';

extension LiveTvTabLabel on LiveTvTab {
  String get label => switch (this) {
    LiveTvTab.guide => t('guide'),
    LiveTvTab.programmes => t('programmes'),
    LiveTvTab.channels => t('channels'),
    LiveTvTab.recordings => t('recordings'),
    LiveTvTab.schedule => t('schedule'),
    LiveTvTab.series => t('recording_series'),
  };
}

/// The [tabs] of live TV in the order for a page with that much [room]. Whoever has not said where it opens gets the first
/// one: a list is what a thumb can use, and the guide is for a large screen.
List<LiveTvTab> liveTvTabsIn(Room room, Set<LiveTvTab> tabs) => [
  for (final tab in {if (room.isTight) LiveTvTab.channels, ...LiveTvTab.values})
    if (tabs.contains(tab)) tab,
];

/// Where live TV opens, for a list of settings.
SettingRow liveTvStart(BuildContext context, {required String label, IconData? icon}) {
  final Session(:liveTv) = SessionScope.of(context);
  final landing = liveTv.settings.landing;
  final tabs = liveTvTabsIn(Room.of(context), liveTv.tabs);
  return SettingRow(
    label: label,
    icon: icon,
    setting: landing,
    detail: () => (landing.value ?? tabs.first).label,
    onSelect: (context) async {
      final chosen = await showOptions(
        context,
        title: label,
        selected: landing.value ?? tabs.first,
        options: [for (final tab in tabs) Option(value: tab, label: tab.label)],
      );
      landing.value = chosen?.value ?? landing.value;
    },
  );
}

/// Everything about television under the tab of its library.
class LiveTvView extends StatefulWidget {
  const LiveTvView({super.key, required this.focusNode, this.start});

  final FocusNode focusNode;

  /// What somebody asked for by name. Null opens it where they like it to.
  final LiveTvTab? start;

  @override
  State<LiveTvView> createState() => _LiveTvViewState();
}

class _LiveTvViewState extends State<LiveTvView> {
  late final Session _session = SessionScope.of(context);
  late final List<void Function()> _stops;

  /// Everything that was there since this is open. Nothing goes from under whoever is on it.
  final _tabs = <LiveTvTab>{};

  @override
  void initState() {
    super.initState();
    final Session(:liveTv, :library, :profile) = _session;
    _stops = [
      liveTv.filledTabs.listen((_) => setState(() {})),
      for (final change in [liveTv.revision, library.revision, profile.user])
        change.listen((_) => KeptPage.whenShown(context, _look)),
    ];
    unawaited(liveTv.findFilledTabs());
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  /// Somebody may also be allowed more than before.
  void _look() {
    setState(() {});
    unawaited(_session.liveTv.findFilledTabs());
  }

  /// Where it opens. The setting counts on every device, and one of them can have texts that the guide is too small for.
  LiveTvTab? _findStart() => switch (_session.liveTv.settings.landing.value) {
    LiveTvTab.guide when RoomText.growthOf(context) > GuideMetrics.mostGrowth => LiveTvTab.channels,
    final tab => tab,
  };

  @override
  Widget build(BuildContext context) => TabbedView(
    focusNode: widget.focusNode,
    initialId: (widget.start ?? _findStart())?.id,
    tabs: [
      for (final tab in liveTvTabsIn(Room.of(context), _tabs..addAll(_session.liveTv.tabs)))
        ViewTab(
          id: tab.id,
          label: tab.label,
          hasTools: tab == LiveTvTab.guide || tab == LiveTvTab.channels,
          builder: (node) => _build(tab, node),
        ),
    ],
  );

  Widget _build(LiveTvTab tab, FocusNode node) => switch (tab) {
    LiveTvTab.guide => GuideView(focusNode: node),
    LiveTvTab.programmes => LiveShelves(
      list: (liveTv) => liveTv.getProgrammeShelves(),
      emptyMessage: t('programmes_empty'),
      focusNode: node,
    ),
    LiveTvTab.channels => ChannelsView(focusNode: node),
    LiveTvTab.recordings => RecordingsView(focusNode: node),
    LiveTvTab.schedule => ScheduleView(focusNode: node),
    LiveTvTab.series => SeriesRulesView(focusNode: node),
  };
}
