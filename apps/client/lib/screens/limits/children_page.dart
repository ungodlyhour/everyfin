import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/avatar.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/quiet_panel.dart';
import '../../components/row_list.dart';
import '../../components/setting_list.dart';
import '../../components/while_in_front.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../../time_words.dart';
import '../attempt.dart';
import '../settings/settings_page.dart';

Future<void> openChildren(BuildContext context) =>
    Navigator.of(context).push(settingsRoute<void>(const ChildrenPage()));

/// Whether this person looks after others here whose time is limited, so that a way to that belongs beside their own.
bool looksAfterChildren(Session session) =>
    session.profile.isAdministrator && session.plugin.offer(PluginFeature.limits).value != null;

/// Everybody whose time an administrator can set, and how it stands with them today.
class ChildrenPage extends StatelessWidget {
  const ChildrenPage({super.key});

  @override
  Widget build(BuildContext context) {
    final Session(:children, :account) = SessionScope.of(context);
    return SettingsPage.of(
      title: t('plugin_limits'),
      text: t('children_about'),
      child: LoadView<void>(
        load: children.load,
        interval: programmeTick,
        placeholder: const UnderListHead(child: LoadingPanel()),
        onFailure: SettingsPage.showFailure,
        builder: (context, _) => Observe(
          children.all,
          builder: (context, all) => all == null || all.isEmpty
              ? UnderListHead(child: Text(t('children_none'), style: TextStyles.heading))
              : SettingList(
                  rows: [
                    for (final child in all)
                      SettingRow(
                        label: child.name,
                        detail: () => describeChild(child),
                        picture: Avatar(account: _accountOf(context, child, account), size: Avatar.inList),
                        onSelect: (context) =>
                            Navigator.of(context).push(settingsRoute<void>(ChildPage(id: child.id, name: child.name))),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  /// With their picture when they are on this device as well.
  static Account _accountOf(BuildContext context, ChildTime child, Account own) {
    final theirs = Account(
      serverId: own.serverId,
      serverName: own.serverName,
      userId: child.id,
      userName: child.name,
      token: null,
    );
    return ServicesScope.of(context).accounts.find(theirs.id) ?? theirs;
  }
}

/// How long one of them may watch: more for today with one press, and the time of each day.
class ChildPage extends StatelessWidget {
  const ChildPage({super.key, required this.id, required this.name});

  final String id;
  final String name;

  /// From little to much. Somebody who looks for a limit looks for one of these.
  static const _choices = [0, 15, 30, 45, 60, 75, 90, 105, 120, 150, 180, 240, 300, 360];

  @override
  Widget build(BuildContext context) {
    final Session(:children) = SessionScope.of(context);
    return WhileInFront(
      every: programmeTick,
      onTurn: () => unawaited(_renew(context)),
      child: Observe(
        children.all,
        builder: (context, _) => switch (children.find(id)) {
          final ChildTime child => SettingsPage(
            title: name,
            detail: describeChild(child),
            text: t('child_about'),
            rows: [
              if (child.today case final TimeToday today when !today.isWholeDay) ..._rowsForToday(child),
              ..._rowsForDays(child),
            ],
          ),
          null => SettingsPage(title: name, rows: const []),
        },
      ),
    );
  }

  /// It goes on by itself, so nobody has to hear that the server did not answer once.
  Future<void> _renew(BuildContext context) async {
    final logger = ServicesScope.of(context).logger;
    try {
      await SessionScope.of(context).children.load();
    } on Exception catch (error) {
      logger.debug('Nobody knows how much was watched: $error');
    }
  }

  List<SettingRow> _rowsForToday(ChildTime child) => [
    SettingRow(
      label: t('child_more', {'minutes': timeGift}),
      detail: () => t('child_more_detail'),
      onSelect: (context) => _give(context, timeGift),
    ),
    if (child.extra > Duration.zero)
      SettingRow(
        label: t('child_less', {'minutes': timeGift}),
        detail: () => t('child_given', {'time': formatMinutes(child.extra)}),
        onSelect: (context) => _give(context, -timeGift),
      ),
  ];

  Future<void> _give(BuildContext context, int minutes) async {
    final Session(:children) = SessionScope.of(context);
    await attempt(context, () => children.give(id, minutes));
  }

  List<SettingRow> _rowsForDays(ChildTime child) {
    final limit = child.limit;
    return [
      SettingRow(
        label: t('child_every'),
        detail: () => _describe(limit.every),
        onSelect: (context) => _choose(
          context,
          title: t('child_every'),
          child: child,
          selected: limit.every ?? DayLimit.wholeDay,
          change: (minutes) => limit.withEvery(minutes == DayLimit.wholeDay ? null : minutes),
        ),
      ),
      for (var day = DateTime.monday; day <= DateTime.sunday; day++)
        SettingRow(
          label: t('weekday_$day'),
          detail: () => limit.days.containsKey(day) ? _describe(limit.days[day]) : t('child_as_every'),
          onSelect: (context) => _choose(
            context,
            title: t('weekday_$day'),
            child: child,
            selected: limit.days[day],
            hasNone: true,
            change: (minutes) => limit.withDay(day, minutes),
          ),
        ),
    ];
  }

  static String _describe(int? minutes) => switch (minutes) {
    0 => t('child_nothing'),
    null || >= DayLimit.wholeDay => t('child_no_limit'),
    _ => formatLength(Duration(minutes: minutes)),
  };

  /// Changes the limit of [child] as it was when the choices opened. Of a day that [hasNone] of its own, null is one of them.
  Future<void> _choose(
    BuildContext context, {
    required String title,
    required ChildTime child,
    required int? selected,
    required DayLimit Function(int? minutes) change,
    bool hasNone = false,
  }) async {
    final Session(:children, :plugin) = SessionScope.of(context);
    final times = {..._choices, ?selected, DayLimit.wholeDay}.toList()..sort();
    final chosen = await showOptions<(int?,)>(
      context,
      title: '$name  ·  $title',
      selected: (selected,),
      options: [
        if (hasNone) Option(value: (null,), label: t('child_as_every')),
        for (final minutes in times) Option(value: (minutes,), label: _describe(minutes)),
      ],
    );
    if (chosen == null || chosen.value.$1 == selected || !context.mounted) {
      return;
    }

    // For how many people it is on stands beside the way to this page.
    if (await attempt(context, () => children.set(child, change(chosen.value.$1)))) {
      unawaited(plugin.ask());
    }
  }
}
