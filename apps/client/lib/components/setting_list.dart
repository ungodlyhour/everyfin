import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import 'option_menu.dart';

/// One line in a list of settings, showing the choice in force.
class SettingRow {
  const SettingRow({
    required this.label,
    required this.onSelect,
    this.detail,
    this.chosen,
    this.isOn,
    this.leadsOn = false,
    this.icon,
    this.picture,
    this.setting,
  });

  /// Switches between on and off. The [about] says what it does, where the label does not.
  static SettingRow flag(Observable<bool> setting, {required String label, IconData? icon, String? about}) =>
      SettingRow(
        label: label,
        icon: icon,
        setting: setting,
        detail: about == null ? null : () => about,
        isOn: () => setting.value,
        onSelect: (_) => setting.value = !setting.value,
      );

  /// Opens a menu of choices. The [about] says what is chosen there, where the label does not. What is to know about one
  /// of the choices, [explain] says in the menu.
  static SettingRow choice<T>(
    Observable<T> setting, {
    required String label,
    required List<T> choices,
    required String Function(T value) describe,
    String? Function(T value)? explain,
    IconData? icon,
    String? about,
  }) => SettingRow(
    label: label,
    icon: icon,
    setting: setting,
    detail: about == null ? null : () => about,
    chosen: () => describe(setting.value),
    leadsOn: true,
    onSelect: (context) =>
        choose(context, setting, label: label, choices: choices, describe: describe, explain: explain),
  );

  static Future<void> choose<T>(
    BuildContext context,
    Observable<T> setting, {
    required String label,
    required List<T> choices,
    required String Function(T value) describe,
    String? Function(T value)? explain,
  }) async {
    // Options wrap the value, because null can be a choice and is also what a dismissed menu returns.
    final options = [
      for (final choice in choices) Option(value: (choice,), label: describe(choice), detail: explain?.call(choice)),
    ];
    final chosen = await showOptions(context, title: label, selected: (setting.value,), options: options);
    if (chosen != null) {
      setting.value = chosen.value.$1;
    }
  }

  final String label;
  final IconData? icon;

  /// Shown instead of an icon.
  final Widget? picture;

  /// What there is to say about it, below the label.
  final String Function()? detail;

  /// What is in force, at the end of the row.
  final String Function()? chosen;

  /// For what is either on or off, instead of [chosen].
  final bool Function()? isOn;

  /// Whether a page or a menu opens.
  final bool leadsOn;
  final FutureOr<void> Function(BuildContext context) onSelect;

  /// The row shows its new state when this changes.
  final Observable<Object?>? setting;
}

/// Settings about one thing, and what that is.
class SettingGroup {
  const SettingGroup(this.rows, {this.title});

  final String? title;
  final List<SettingRow> rows;
}

enum _Form {
  menu(OptionList.defaultRowHeight),
  cards(54),
  names(48);

  const _Form(this.rowHeight);

  /// Of one with nothing below its label. On cards the space around it is not a part of it.
  final double rowHeight;
}

/// Settings under each other, always showing what is in force.
class SettingList extends StatefulWidget {
  /// The few that a menu has.
  SettingList({super.key, required List<SettingRow> rows, this.focusNode})
    : groups = [SettingGroup(rows)],
      _form = _Form.menu,
      search = null,
      open = null,
      onHighlight = null;

  /// Each group on a card of its own, as on a page.
  const SettingList.grouped({super.key, required this.groups, this.focusNode, this.search, this.open, this.onHighlight})
    : _form = _Form.cards;

  /// Only their names, for a list that leads to pages beside it.
  const SettingList.names({
    super.key,
    required this.groups,
    required this.focusNode,
    required this.open,
    required this.onHighlight,
  }) : _form = _Form.names,
       search = null;

  final List<SettingGroup> groups;
  final _Form _form;
  final FocusNode? focusNode;

  /// See [OptionList.search].
  final String? search;

  /// The label of what is open beside the list, see [OptionList.open].
  final String? open;
  final void Function(String label, {required bool isPointed})? onHighlight;

  @override
  State<SettingList> createState() => _SettingListState();
}

class _SettingListState extends State<SettingList> {
  List<void Function()> _stops = const [];

  /// All of them under each other, and where a group begins.
  late List<(SettingRow, OptionGroup?)> _rows;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(SettingList old) {
    super.didUpdateWidget(old);
    _stop();
    _listen();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _listen() {
    _rows = [
      for (final SettingGroup(:title, :rows) in widget.groups)
        for (final (index, row) in rows.indexed)
          (row, widget._form != _Form.menu && index == 0 ? OptionGroup(title) : null),
    ];
    _stops = [
      for (final (row, _) in _rows)
        if (row.setting case final Observable<Object?> setting) setting.listen((_) => setState(() {})),
    ];
  }

  void _stop() {
    for (final stop in _stops) {
      stop();
    }
  }

  @override
  Widget build(BuildContext context) => OptionList<int>(
    focusNode: widget.focusNode,
    isAutofocused: true,
    rowHeight: widget._form.rowHeight,
    isBare: widget._form == _Form.names,
    search: widget.search,
    open: widget.open == null ? null : _rows.indexWhere((row) => row.$1.label == widget.open),
    onHighlight: switch (widget.onHighlight) {
      null => null,
      final onHighlight => (option, {required isPointed}) => onHighlight(option.label, isPointed: isPointed),
    },
    onSelect: (option) => _rows[option.value].$1.onSelect(context),
    options: [
      for (final (index, (row, begins)) in _rows.indexed)
        Option(
          value: index,
          label: row.label,
          detail: row.detail?.call(),
          chosen: row.chosen?.call(),
          isOn: row.isOn?.call(),
          leadsOn: row.leadsOn,
          icon: row.icon,
          picture: row.picture,
          begins: begins,
        ),
    ],
  );
}
