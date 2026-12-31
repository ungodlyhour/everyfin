import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/avatar.dart';
import '../../components/load_view.dart';
import '../../components/observe.dart';
import '../../components/option_menu.dart';
import '../../components/panel.dart';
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
              : SettingList.grouped(
                  groups: [
                    SettingGroup([
                      for (final child in all)
                        SettingRow(
                          label: child.name,
                          detail: () => describeChild(child),
                          picture: Avatar(account: _accountOf(context, child, account), size: Avatar.inList),
                          leadsOn: true,
                          onSelect: (context) => Navigator.of(
                            context,
                          ).push(settingsRoute<void>(ChildPage(id: child.id, name: child.name))),
                        ),
                    ]),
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
            notice: switch (child.previousUntil) {
              final DateTime until => Text(
                t('child_device_previous', {'until': formatDateTime(until.toLocal())}),
                style: TextStyles.small,
              ),
              null => null,
            },
            text: '${t('child_about')} ${t(child.devices == null ? 'child_downloads_none' : 'child_downloads_one')}',
            groups: [
              if (child.today case final TimeToday today when !today.isWholeDay)
                SettingGroup(title: t('today'), _rowsForToday(child)),
              SettingGroup(title: t('child_days'), _rowsForDays(child)),
              if (child.today != null && child.devices != null) SettingGroup([_rowForDevice(child)]),
            ],
          ),
          null => SettingsPage(title: name),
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
        chosen: () => _describe(limit.every),
        leadsOn: true,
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
          chosen: () => limit.days.containsKey(day) ? _describe(limit.days[day]) : t('child_as_every'),
          leadsOn: true,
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

  SettingRow _rowForDevice(ChildTime child) => SettingRow(
    label: t('downloads'),
    leadsOn: true,
    detail: () => switch (child.device) {
      final AwayDevice device => t('child_device_one', {'device_name': device.name}),
      null => t('child_device_none'),
    },
    onSelect: (context) => _chooseDevice(context, child),
  );

  /// What it means stands below the choices, so that nobody makes one without it.
  Future<void> _chooseDevice(BuildContext context, ChildTime child) async {
    final Session(:children) = SessionScope.of(context);
    final ChildTime(:device, :devices!) = child;
    final now = ServicesScope.of(context).now();
    final chosen = await showOptions<(AwayDevice?,)>(
      context,
      title: '$name  ·  ${t('downloads')}',
      selected: (devices.where((other) => other.id == device?.id).firstOrNull ?? device,),
      options: [
        Option(value: (null,), label: t('child_device_none')),
        if (device != null && devices.every((other) => other.id != device.id))
          Option(value: (device,), label: device.name, detail: t('child_device_gone', {'name': name})),
        for (final other in devices) Option(value: (other,), label: other.name, detail: _describeUse(other.seen, now)),
      ],
      foot: (context) => Padding(
        // In line with the choices. A sheet from below has half of that around its foot already.
        padding: EdgeInsets.symmetric(horizontal: Panel.isAside(context) ? OptionRow.inset : OptionRow.inset / 2),
        child: Text(
          t(device == null && devices.isEmpty ? 'child_device_first' : 'child_device_about', {'name': name}),
          style: TextStyles.small,
        ),
      ),
    );
    if (chosen == null || chosen.value.$1?.id == device?.id || !context.mounted) {
      return;
    }

    await attempt(context, () => children.setDevice(child, chosen.value.$1));
  }

  static String? _describeUse(DateTime? seen, DateTime now) => switch (seen?.toLocal()) {
    final DateTime day when daysBetween(day, now) <= 0 => t('child_device_today'),
    final DateTime day => t('child_device_seen', {'date': formatDate(day)}),
    null => null,
  };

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
