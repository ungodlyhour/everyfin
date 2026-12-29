import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

import '../../components/edges.dart';
import '../../components/fold_page.dart';
import '../../components/observe.dart';
import '../../components/pressable.dart';
import '../../components/way_back.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';

/// Read all the controls before the tabs and their page, even when the tabs are above the controls.
enum PlayerPart {
  back,
  tools,
  controls,
  tabs,
  page;

  Widget read(Widget child) =>
      Semantics(container: true, explicitChildNodes: true, sortKey: OrdinalSortKey(index.toDouble()), child: child);
}

/// The lower half of a phone on a table. Each kind of player supplies its own controls and the pages it already has.
class Stand extends StatelessWidget {
  const Stand({
    super.key,
    required this.kind,
    required this.controls,
    required this.panels,
    this.cover,
    this.tools = const [],
  });

  final String kind;
  final Widget controls;
  final Widget? cover;
  final List<Widget> tools;

  /// Labels in the order in which they are offered. The first available one is the default on a wide stand.
  final Map<String, Widget> panels;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.background,
    child: WithinEdges(
      child: Builder(
        builder: (context) {
          final width = MediaQuery.widthOf(context);
          final beside = width >= 700;
          final body = PlayerPart.controls.read(cover ?? _Controls(child: controls));
          return PlayerPanels(
            kind: kind,
            panels: panels,
            beside: beside,
            builder: (tabs, page) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
                  child: Row(
                    children: [
                      PlayerPart.back.read(const BackArrow(isBare: true)),
                      Expanded(child: tabs),
                      if (tools.isNotEmpty) PlayerPart.tools.read(Row(mainAxisSize: MainAxisSize.min, children: tools)),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (page) {
                    null => body,
                    _ when !beside => page,
                    _ => FacingPages(spine: Rect.fromLTWH(width * .52, 0, 1, 0), first: body, second: page),
                  },
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// The same pages and remembered choice below a picture or beside it in a book.
class PlayerPanels extends StatelessWidget {
  const PlayerPanels({
    super.key,
    required this.kind,
    required this.panels,
    required this.beside,
    required this.builder,
  });

  final String kind;
  final Map<String, Widget> panels;
  final bool beside;
  final Widget Function(Widget tabs, Widget? page) builder;

  @override
  Widget build(BuildContext context) {
    final choice = SessionScope.of(context).preferences.standPanel(kind);
    return Observe(
      choice,
      builder: (context, last) {
        final current = panels.containsKey(last)
            ? last
            : beside && last != 'controls'
            ? panels.keys.firstOrNull
            : null;
        final page = panels[current];
        void choose(String name) => choice.value = name == current ? 'controls' : name;
        final tabs = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 6,
            children: [
              if (!beside && page != null)
                _Choice(label: t('controls'), onPress: () => choose('controls'))
              else
                for (final name in panels.keys)
                  _Choice(label: t(name), selected: current == name, onPress: () => choose(name)),
            ],
          ),
        );
        return builder(
          PlayerPart.tabs.read(tabs),
          page == null
              ? null
              : PlayerPart.page.read(
                  ColoredBox(
                    color: beside ? Palette.surface : Palette.background,
                    child: Padding(padding: const EdgeInsets.only(top: 10), child: page),
                  ),
                ),
        );
      },
    );
  }
}

/// The buttons stay in reach with the three system buttons, larger text or an unusually low fold.
class _Controls extends StatelessWidget {
  const _Controls({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, space) => SingleChildScrollView(
      primary: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: space.maxHeight),
        child: Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: child),
        ),
      ),
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.onPress, this.selected = false});

  final String label;
  final VoidCallback onPress;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: selected ? t('close') : null,
    child: Pressable(
      onPress: onPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        constraints: const BoxConstraints(minHeight: 48),
        decoration: BoxDecoration(
          color: selected ? Palette.surfaceRaised : Palette.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          spacing: 8,
          children: [
            Text(label, style: TextStyles.label.copyWith(color: selected ? Palette.accent : Palette.text)),
            if (selected) const Icon(AppIcons.close, size: 20, color: Palette.accent),
          ],
        ),
      ),
    ),
  );
}
