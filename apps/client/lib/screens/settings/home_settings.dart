import 'dart:async';

import 'package:core/core.dart';
import 'package:core/playing_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../app.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/quiet_panel.dart';
import '../../components/row_list.dart';
import '../../components/setting_list.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../home_shell.dart';
import '../libraries_view.dart';
import '../simple_home/care/care.dart';
import '../simple_home/simple_start.dart';
import 'libraries_page.dart';
import 'settings_page.dart';

/// What the home screen shows, and which libraries there are to go to.
class HomeSettings extends StatelessWidget {
  const HomeSettings({super.key});

  /// 0 is for any time.
  static const _nextUpDays = [30, 90, 180, 365, 0];

  @override
  Widget build(BuildContext context) {
    final plugin = SessionScope.of(context).plugin;
    return ObserveAll([
      plugin.offer(PluginFeature.simple),
      plugin.offer(PluginFeature.care),
    ], builder: (context) => SettingsPage(title: t('home'), groups: groupsIn(context)));
  }

  static List<SettingGroup> groupsIn(BuildContext context) {
    final session = SessionScope.of(context);
    final Session(:home, :profile, :preferences) = session;
    final views = home.keptViews ?? const [];
    return [
      // Which of the two home pages it is, before what is on the usual one.
      SettingGroup([
        if (session.plugin.offer(PluginFeature.simple).value != null) simpleSwitch(session),
        ...careRows(session),
      ]),
      SettingGroup(title: t('home_screen'), [
        SettingRow(
          label: t('home_rows'),
          detail: () => t('home_rows_about'),
          leadsOn: true,
          onSelect: (context) => Navigator.of(context).push(settingsRoute<void>(const _RowsPage())),
        ),
        SettingRow.flag(preferences.hasSuggestions, label: t('home_suggestions'), about: t('home_suggestions_about')),
        if (profile.canChange)
          SettingRow.flag(profile.configured('HidePlayedInLatest', initial: true), label: t('latest_hides_watched')),
      ]),
      SettingGroup(title: t('home_going_on'), [
        SettingRow.flag(preferences.isNextUpMerged, label: t('home_merged')),
        SettingRow.choice(
          preferences.nextUpDays,
          label: t('next_up_days'),
          choices: _nextUpDays,
          describe: (days) => days == 0 ? t('next_up_always') : t('next_up_within', {'time': plural('days', days)}),
        ),
        SettingRow.flag(preferences.isRewatching, label: t('next_up_rewatching'), about: t('next_up_rewatching_about')),
      ]),
      SettingGroup(title: t('libraries'), [
        SettingRow(
          label: t('libraries_arrange'),
          detail: () => t('libraries_detail'),
          leadsOn: true,
          onSelect: (context) => Navigator.of(context).push(settingsRoute<void>(const LibrariesPage())),
        ),
        if (profile.canChange)
          SettingRow(
            label: t('libraries_combine'),
            detail: () => t('libraries_combine_about'),
            leadsOn: true,
            onSelect: (context) => Navigator.of(context).push(settingsRoute<void>(const _CombinePage())),
          ),
        if (HomeShell.hasBar(context) && views.isNotEmpty && !home.rows.offersRequests)
          SettingRow(
            label: t('bar_library'),
            setting: preferences.thirdPlace,
            chosen: () => home.thirdPlaceIn(views)?.name ?? '',
            leadsOn: true,
            onSelect: (context) => unawaited(chooseThirdPlace(context, views)),
          ),
      ]),
    ];
  }
}

/// All rows of the home screen from the top: those of the official apps with what is in them, and what someone pinned.
class _RowsPage extends StatelessWidget {
  const _RowsPage();

  @override
  Widget build(BuildContext context) {
    final Session(:home, :preferences) = SessionScope.of(context);
    return ObserveAll(
      [
        preferences.pinnedRows,
        preferences.requestsAt,
        preferences.hasHomeRequests,
        SessionScope.of(context).seerr.state,
      ],
      builder: (context) => SettingsPage(
        title: t('home_rows'),
        text: t('home_rows_text'),
        rows: [
          for (final row in home.rows.all)
            switch (row) {
              HomeSlot(:final index) => SettingRow(
                label: _nameOf(row),
                setting: home.slots[index],
                chosen: () => _describeHere(context, home.sectionIn(index)),
                leadsOn: true,
                onSelect: (context) => unawaited(_choose(context, index)),
              ),
              RequestsRow() => SettingRow(
                label: _nameOf(row),
                setting: preferences.hasHomeRequests,
                chosen: () => t(preferences.hasHomeRequests.value ? 'on' : 'off'),
                leadsOn: true,
                onSelect: (context) => unawaited(_move(context, row)),
              ),
              PinnedRow() => SettingRow(
                label: row.name,
                chosen: () => _describeKind(row.type),
                leadsOn: true,
                onSelect: (context) => unawaited(_move(context, row)),
              ),
            },
        ],
      ),
    );
  }

  static String _nameOf(HomeRow row) => switch (row) {
    HomeSlot(:final index) => t('home_row', {'number': index + 1}),
    RequestsRow() => t('your_requests'),
    PinnedRow(:final name) => name,
  };

  static String _describeKind(BaseItemKind type) => switch (type) {
    BaseItemKind.boxSet => t('collection'),
    BaseItemKind.playlist => t('playlist'),
    _ => t('genre'),
  };

  Future<void> _choose(BuildContext context, int slot) async {
    final Session(:home, :profile) = SessionScope.of(context);
    final current = home.sectionIn(slot);
    final chosen = await showOptions(
      context,
      title: t('home_row', {'number': slot + 1}),
      selected: current,
      options: [
        for (final section in HomeSection.values)
          if (section == current || !section.isLiveTv || (profile.policy?.enableLiveTvAccess ?? false))
            Option(value: section, label: _describeHere(context, section)),
      ],
    );
    if (chosen != null) {
      home.place(slot, chosen.value);
    }
  }

  /// Offers every place under a row with something in it.
  Future<void> _move(BuildContext context, HomeRow row) async {
    final Session(:home) = SessionScope.of(context);
    final rows = home.rows;
    final enabled = SessionScope.of(context).preferences.hasHomeRequests;
    void move(HomeRow? under) {
      rows.move(row, under: under);
      if (row is RequestsRow) {
        enabled.value = true;
      }
    }

    final chosen = await showOptions<VoidCallback>(
      context,
      title: _nameOf(row),
      options: [
        Option(value: () => move(null), label: t('home_place_top'), icon: AppIcons.moveToTop),
        for (final other in rows.all)
          if (_contentOf(home, other) case final String content when other != row)
            Option(value: () => move(other), label: t('home_place', {'row': content}), icon: AppIcons.move),
        if (row is PinnedRow)
          Option(value: () => rows.remove(row.id), label: t('home_unpin'), icon: AppIcons.delete)
        else
          Option(value: () => enabled.value = !enabled.value, label: t(enabled.value ? 'off' : 'on')),
      ],
    );
    chosen?.value();
  }

  static String? _contentOf(Home home, HomeRow row) => switch (row) {
    RequestsRow() => t('your_requests'),
    PinnedRow(:final name) => name,
    HomeSlot(:final index) => switch (home.sectionIn(index)) {
      HomeSection.none => null,
      final section => describeHomeSection(section),
    },
  };

  /// Also says when a row is only there on other devices, and in the official apps.
  static String _describeHere(BuildContext context, HomeSection section) {
    final name = describeHomeSection(section);
    return section.isLibraries && !HomeShell.hasBar(context) ? t('home_row_elsewhere', {'row': name}) : name;
  }
}

/// Makes one library of several with the same kind of thing in them.
class _CombinePage extends StatelessWidget {
  const _CombinePage();

  @override
  Widget build(BuildContext context) {
    final arrangement = SessionScope.of(context).arrangement;
    return SettingsPage.of(
      title: t('libraries_combine'),
      text: t('libraries_combine_text'),
      child: LoadView(
        load: arrangement.getFolders,
        placeholder: const UnderListHead(child: LoadingPanel()),
        onFailure: SettingsPage.showFailure,
        builder: (context, folders) => folders.isEmpty
            ? UnderListHead(child: Text(t('libraries_combine_none'), style: TextStyles.heading))
            : SettingList.grouped(
                groups: [
                  SettingGroup([
                    for (final folder in folders) SettingRow.flag(arrangement.isGrouped(folder), label: folder.name),
                  ]),
                ],
              ),
      ),
    );
  }
}
