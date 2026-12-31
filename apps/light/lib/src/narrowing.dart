part of 'pages.dart';

/// The menu that narrows a list down, a group of choices at a time.
mixin _Narrowing {
  Page get page;
  _Options get menu;
  FilterOptions get filters;
  List<FilterGroup> get filterGroups;
  FilterChoices get choices;

  /// Shows only what goes with the choices.
  void narrow(FilterChoices choices);

  /// Shows everything again.
  void reset();

  void filter([int at = 0]) {
    final groups = filterGroups;
    menu.show(
      t('filter'),
      [
        for (final (i, group) in groups.indexed)
          (name: describeGroup(group), on: false, choose: () => groupMenu(group, i)),
        if (!choices.isEmpty)
          (
            name: t('filter_reset'),
            on: false,
            choose: () {
              reset();
              filter();
            },
          ),
      ],
      focus: at,
      detail: (i) => i < groups.length ? describeFilters(groups[i], choices) : null,
    );
  }

  Future<void> groupMenu(FilterGroup group, int index) async {
    final title = describeGroup(group);
    final before = choices;
    var chosen = before;
    void done() {
      if (before != chosen) narrow(chosen);
      filter(index);
    }

    final List<FilterOption> options;
    if (group.isFromServer) {
      menu.show(title, [(name: '…', on: false, choose: done)], onBack: done);
      final waiting = menu.root;
      try {
        options = await filters.get(group);
      } on Exception catch (error) {
        if (page.active && menu.root == waiting) {
          menu.show(title, [
            (name: '${problem(error)}   ·   ${t('try_again')}', on: false, choose: () => groupMenu(group, index)),
          ], onBack: done);
        }
        return;
      }
      if (!page.active || menu.root != waiting) return;
    } else {
      options = [for (final choice in FilterChoice.of(group)) (value: choice.name, label: describeChoice(choice))];
    }
    void showGroup(int at) {
      menu.show(
        title,
        [
          for (final (i, option) in options.indexed)
            (
              name: option.label,
              on: chosen[group].contains(option.value),
              choose: () {
                chosen = chosen.toggle(group, option.value);
                showGroup(i);
              },
            ),
          if (options.isEmpty) (name: t('filter_nothing'), on: false, choose: done),
        ],
        focus: at,
        onBack: done,
      );
    }

    showGroup(0);
  }
}
