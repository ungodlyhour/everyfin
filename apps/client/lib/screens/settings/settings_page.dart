import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../app.dart';
import '../../components/detail_text.dart';
import '../../components/edges.dart';
import '../../components/fold_page.dart';
import '../../components/load_view.dart';
import '../../components/markable.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/row_list.dart';
import '../../components/setting_list.dart';
import '../../components/spoken_heading.dart';
import '../../components/whole_words.dart';
import '../../theme.dart';
import '../screen_corner.dart';
import 'settings_view.dart';

/// Opens a page of settings about one subject.
void openSettings(BuildContext context, {required String title, required List<SettingGroup> groups, String? text}) =>
    unawaited(openSubject(context, SettingsPage(title: title, groups: groups, text: text)));

/// Has the pages in it stand beside the list that leads to them, and not on a screen of their own.
class BesideSettings extends InheritedWidget {
  const BesideSettings({super.key, required this.hasRows, required super.child});

  /// Whether there is anything on the page that the remote could be on. The page says so once it is there.
  final Observable<bool> hasRows;

  static bool isIn(BuildContext context) => _of(context) != null;

  static BesideSettings? _of(BuildContext context) => context.getInheritedWidgetOfExactType<BesideSettings>();

  @override
  bool updateShouldNotify(BesideSettings old) => false;
}

/// Only a subject reached from the list brings the list along. The same page may open from a film or a menu.
Future<void> openSubject(BuildContext context, Widget page) async {
  final from = BesideSettings.isIn(context) ? null : context.findAncestorWidgetOfExactType<SettingsView>();
  if (from == null) {
    await Navigator.of(context).push(settingsRoute<void>(page));
    return;
  }
  if (from.onSubject case final select?) {
    select(page, SettingsView.choiceOf(context));
    return;
  }
  var selected = SettingsView.choiceOf(context);
  await Navigator.of(context).push(
    screenRoute<void>(
      BesideList<Widget>(
        initial: page,
        list: (node, select) => SettingsView(
          focusNode: node,
          selected: selected,
          onSubject: (next, title) {
            selected = title;
            select(next);
          },
        ),
        page: (subject) => subject,
      ),
      fold: FoldUse.book,
      hasCast: false,
    ),
  );
}

/// A page of settings, or of anything else that is set from a list. On a small page all of it scrolls as one.
class SettingsPage extends StatefulWidget {
  SettingsPage({
    super.key,
    required this.title,
    List<SettingRow> rows = const [],
    List<SettingGroup>? groups,
    this.detail,
    this.text,
    this.picture,
    this.aside,
    this.notice,
    String? search,
  }) : child = SettingList.grouped(groups: groups ?? [SettingGroup(rows)], search: search),
       hasRows = rows.isNotEmpty || (groups ?? const []).any((group) => group.rows.isNotEmpty),
       sample = null;

  /// With a [child] that is a list, or a [LoadView] with one. What that shows meanwhile is an [UnderListHead].
  const SettingsPage.of({super.key, required this.title, required this.child, this.text, this.sample})
    : detail = null,
      picture = null,
      aside = null,
      notice = null,
      hasRows = true;

  static const width = 680.0;

  /// For a [LoadView] in it.
  static Widget showFailure(BuildContext context, Object error, VoidCallback retry) =>
      UnderListHead(child: ErrorPanel.of(error, onRetry: retry));

  final String title;
  final String? detail;

  /// What the page is about, where the settings alone do not say it.
  final String? text;

  /// Stands before the title.
  final Widget? picture;

  /// Stands beside the text, or below it on a narrow page.
  final Widget? aside;

  /// Stands below both.
  final Widget? notice;

  /// Shows what is set here. It stays in sight while there is room for it and for the list.
  final Widget? sample;
  final Widget child;
  final bool hasRows;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  /// Of the height of the page.
  static const _mostOfSample = 0.35;
  static const _mostBeside = 0.25;

  /// The list stays as it is when the page takes another form.
  final _list = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tellRows();
  }

  @override
  void didUpdateWidget(SettingsPage old) {
    super.didUpdateWidget(old);
    _tellRows();
  }

  /// After this frame, because the page around it is built with it.
  void _tellRows() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) {
      BesideSettings._of(context)?.hasRows.value = widget.hasRows;
    }
  });

  @override
  Widget build(BuildContext context) {
    final list = KeyedSubtree(
      key: _list,
      child: EndsAboveFoot(child: widget.child),
    );
    return ColoredBox(
      color: Palette.background,
      child: switch (widget.sample) {
        _ when !BesideSettings.isIn(context) => Room.of(context).isTight ? _buildSmall(list) : _buildLarge(list),
        null => _buildAsOne(list, head: [_buildHead(top: 0, bottom: 20)]),
        final sample => _buildAbove(list, above: [_buildHead(top: 0, bottom: 20), _buildSample(sample)]),
      },
    );
  }

  Widget _buildLarge(Widget list) => PageColumn(
    width: SettingsPage.width,
    child: _buildAbove(
      list,
      above: [_buildHead(top: 60, bottom: 24), if (widget.sample case final Widget sample) _buildSample(sample)],
    ),
  );

  Widget _buildAbove(Widget list, {required List<Widget> above}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ...above,
      Expanded(child: list),
    ],
  );

  Widget _buildSample(Widget sample) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.heightOf(context) * (BesideSettings.isIn(context) ? _mostBeside : _mostOfSample),
      ),
      child: sample,
    ),
  );

  Widget _buildSmall(Widget list) {
    final room = Room.of(context);
    final head = _buildHead(top: room.titleTop, bottom: 14);
    final sample = widget.sample;
    final page = switch (sample) {
      null => _buildAsOne(list, head: [head]),
      final sample when room.isLow => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Padding(
              padding: EdgeInsets.only(top: room.titleTop),
              child: sample,
            ),
          ),
          Expanded(flex: 3, child: _buildAsOne(list, head: [head])),
        ],
      ),
      final sample when RoomText.isLarge(context) => _buildAsOne(list, head: [head, _buildSample(sample)]),
      final sample => _buildAbove(list, above: [head, _buildSample(sample)]),
    };
    return Padding(padding: Room.marginsOf(context), child: page);
  }

  Widget _buildAsOne(Widget list, {required List<Widget> head}) => Center(
    child: SizedBox(
      width: SettingsPage.width,
      child: ListHead(
        head: Column(crossAxisAlignment: CrossAxisAlignment.start, children: head),
        hasStop: false,
        child: list,
      ),
    ),
  );

  Widget _buildHead({required double top, required double bottom}) {
    final isTight = Room.of(context).isTight;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: top),
        Row(
          spacing: isTight ? 16 : 24,
          children: [
            ?widget.picture,
            Expanded(
              child: Markable(
                child: SpokenHeading(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarkableLine(
                        child: isTight
                            ? WholeWords(widget.title, style: TextStyles.title, maxLines: 4)
                            : Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyles.title),
                      ),
                      if (widget.detail case final String detail)
                        DetailText(
                          detail,
                          maxLines: isTight ? null : 2,
                          overflow: isTight ? null : TextOverflow.ellipsis,
                          style: TextStyles.small,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (isTight) const CornerSpace.besideTitle(),
          ],
        ),
        SizedBox(height: bottom),
        if (widget.text case final String text)
          Padding(
            padding: EdgeInsets.only(bottom: bottom),
            child: _buildText(text),
          ),
        if (widget.notice case final Widget notice)
          Padding(
            padding: EdgeInsets.only(top: 8, bottom: bottom),
            child: notice,
          ),
      ],
    );
  }

  Widget _buildText(String text) {
    final words = Markable(
      child: Text(text, style: TextStyles.body.copyWith(color: Palette.textMuted)),
    );
    return switch (widget.aside) {
      null => words,
      final aside when Room.of(context).isNarrow => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 24,
        children: [words, aside],
      ),
      final aside => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 40,
        children: [
          Expanded(child: words),
          aside,
        ],
      ),
    };
  }
}
