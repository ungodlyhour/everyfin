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
  ...{if (room.isTight) LiveTvTab.channels, ...tabs},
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

  /// Everything that was there since this was opened. Nothing goes from under whoever is on it.
  final _tabs = <LiveTvTab>{};
  LiveTvTab? _open;

  /// Whether [_tabs] are still those from the last time, because the server has not said since what there is now.
  bool _areOld = true;

  @override
  void initState() {
    super.initState();
    final Session(:liveTv, :library, :profile) = _session;
    _stops = [
      liveTv.filledTabs.listen((_) => setState(_leaveOutEmpty)),
      for (final change in [liveTv.revision, library.revision, profile.user]) change.listen((_) => _onChange()),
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

  void _onChange() {
    _areOld |= !KeptPage.isOpen(context);
    KeptPage.whenShown(context, _look);
  }

  void _leaveOutEmpty() {
    if (_areOld) {
      _tabs.retainAll({_open, ..._session.liveTv.tabs});
      _areOld = false;
    }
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
          builder: (node) => _build(_open = tab, node),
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
