import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../icons.dart';
import '../input/hands.dart';
import '../input/remote.dart';
import '../input/tab_stops.dart';
import '../theme.dart';
import 'avatar.dart';
import 'detail_text.dart';
import 'edges.dart';
import 'flag_switch.dart';
import 'highlight_scroll.dart';
import 'outside_gate.dart';
import 'panel.dart';
import 'pressable.dart';
import 'room.dart';
import 'room_text.dart';
import 'row_list.dart';
import 'running_text.dart';
import 'section_column.dart';
import 'sheet.dart';
import 'single_stop.dart';

class Option<T> {
  const Option({
    required this.value,
    required this.label,
    this.detail,
    this.icon,
    this.picture,
    this.isEnabled = true,
    this.chosen,
    this.isOn,
    this.leadsOn = false,
    this.begins,
  });

  final T value;
  final bool isEnabled;
  final String label;
  final String? detail;
  final IconData? icon;

  /// Shown instead of an icon.
  final Widget? picture;

  /// What is in force, at the end of the row. Where that has no room for it, it is the first of the [detail].
  final String? chosen;

  /// For what is either on or off. A switch at the end of the row shows it.
  final bool? isOn;

  /// Whether more opens, for which there is an arrow at the end of the row.
  final bool leadsOn;

  /// Those that this is the first of. They go on until others begin.
  final OptionGroup? begins;
}

/// Options that belong together, on a card of their own under what they have in common.
class OptionGroup {
  const OptionGroup([this.title]);

  final String? title;
}

/// Asks for one choice in a panel at the side. Returns null when dismissed.
///
/// Opens with [options] at once. When the full list takes a request, [update] replaces them once it is here.
Future<Option<T>?> showOptions<T>(
  BuildContext context, {
  required String title,
  required List<Option<T>> options,
  Future<List<Option<T>>>? update,
  T? selected,
  double rowHeight = OptionList.defaultRowHeight,
  WidgetBuilder? foot,
  bool isOutside = false,
}) => showPanel(
  context,
  title: title,
  foot: foot,
  isOutside: isOutside,
  builder: (context) => FutureBuilder(
    future: update,
    initialData: options,
    builder: (context, latest) => OptionList(
      options: latest.data ?? options,
      selected: selected,
      isAutofocused: true,
      rowHeight: rowHeight,
      onSelect: (option) => Navigator.of(context).pop(option),
    ),
  ),
);

/// Opens a [Panel] over what is there. The [foot] stays in sight below everything that scrolls. Without [title] it says
/// itself what it is. One about something that [isOutside] our library goes as soon as this person may not see that any
/// more.
Future<T?> showPanel<T>(
  BuildContext context, {
  required String? title,
  required WidgetBuilder builder,
  WidgetBuilder? foot,
  bool isOutside = false,
}) => Navigator.of(context).push(
  OverRoute((context) {
    final panel = Panel(
      title: title,
      foot: foot == null ? null : Builder(builder: foot),
      child: Builder(builder: builder),
    );
    return isOutside ? OutsideGate(child: panel) : panel;
  }, from: context),
);

/// Choices under each other, as one stop for the remote.
class OptionList<T> extends StatefulWidget {
  const OptionList({
    super.key,
    required this.options,
    required this.onSelect,
    this.selected,
    this.ticked = const {},
    this.open,
    this.onHighlight,
    this.focusNode,
    this.isAutofocused = false,
    this.rowHeight = defaultRowHeight,
    this.isBare = false,
    this.search,
  });

  static const defaultRowHeight = 62.0;

  final List<Option<T>> options;
  final ValueChanged<Option<T>> onSelect;

  /// The one in force. The list starts there.
  final T? selected;

  /// Those in force, where there can be several.
  final Set<T> ticked;

  /// The one that is open beside the list. The list starts there.
  final T? open;

  /// Called when the highlight comes to another one. When it [isPointed] at, that is the mouse on its way over the list.
  final void Function(Option<T> option, {required bool isPointed})? onHighlight;
  final FocusNode? focusNode;
  final bool isAutofocused;
  final double rowHeight;

  /// Whether options that belong together have no card behind them, and only stand closer together.
  final bool isBare;

  /// What was typed, where these are what was found. With other words the list begins anew.
  final String? search;

  @override
  State<OptionList<T>> createState() => _OptionListState<T>();
}

class _OptionListState<T> extends State<OptionList<T>> {
  late int _index = _selectedIndex;
  late final _scroll = HighlightScroll(
    _offsetIn,
    extentOf: () => _edges?.last ?? _rowHeight,
    isKept: () => _isStill,
    onHand: Hands.follow(context, _stayInSight),
  );
  bool _hasFocus = false;
  bool _hasMoved = false;
  late double _rowHeight;
  Widget? _head;
  final _headNode = FocusNode(canRequestFocus: false, skipTraversal: true);

  /// Of what the list begins with, once that was laid out.
  double _headHeight = 0;

  /// Whether names go on in another line where they do not fit. Under a finger none runs past, because nothing is
  /// highlighted then, and in a small window or a large size they seldom fit. On cards there is all there is to say.
  late bool _isWrapping;

  /// Whether the options are on cards.
  late bool _isCarded;

  /// Where each row begins then, and where the last one ends. Null while all are equally high.
  List<double>? _edges;

  /// Those with what is chosen beside the name, as measured with that.
  final _areBeside = <int>{};

  /// How wide the list was when they were measured, and how high a row at least. A long one is not measured again for each
  /// step of the highlight.
  (double, double)? _measuredFor;

  int get _selectedIndex {
    final start = widget.selected ?? widget.open;
    final index = widget.options.indexWhere((option) => option.isEnabled && option.value == start);
    return index < 0 ? 0 : index;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _head = ListHead.of(context);
    _measure();
  }

  void _measure() {
    final growth = RoomText.growthOf(context);
    _rowHeight = widget.rowHeight * growth;
    final isTouched = Hands.canTouch(context);
    _isCarded = widget.options.any((option) => option.begins != null);
    _isWrapping = _isCarded || growth > 1 || Room.of(context).isNarrow || isTouched;
    _edges = null;
    _scroll.lower = WithinEdges.lowerOf(context);
  }

  @override
  void didUpdateWidget(OptionList<T> old) {
    super.didUpdateWidget(old);
    _measure();
    if (widget.search != old.search) {
      _hasMoved = false;
      _scroll.beginAnew();
    }
    final before = _index;
    // Someone who has not moved yet is offered the choice in force, or whatever comes first now.
    _index = _hasMoved
        ? followHighlight(
            _index,
            from: [for (final option in old.options) option.label],
            to: [for (final option in widget.options) option.label],
          )
        : _selectedIndex;
    if (widget.open != null && widget.open != old.open) {
      _index = _selectedIndex;
    }
    if (_index != before && !_isStill) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scroll.reveal(duration: Duration.zero));
    }
  }

  @override
  void dispose() {
    _headNode.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool _isSelected(T value) => (widget.selected != null && value == widget.selected) || widget.ticked.contains(value);

  bool _onPress(RemotePress press) {
    switch (press.key) {
      case RemoteKey.up when _index > 0:
        _highlight(_index - 1);
      case RemoteKey.up when _head != null:
        _scroll.moveBy(-_scroll.destination);
        return false;
      case RemoteKey.down when _index < widget.options.length - 1:
        _highlight(_index + 1);
      case RemoteKey.select when widget.options.isNotEmpty:
        if (!press.isRepeat && widget.options[_index].isEnabled) {
          widget.onSelect(widget.options[_index]);
        }
      case _:
        return false;
    }
    return true;
  }

  bool _onTab(TabPress press) {
    // Going through a page never opens another. The arrows do that here.
    if (widget.open != null) {
      if (press.isEntering && _index != _selectedIndex) {
        setState(() => _index = _selectedIndex);
      }
      return press.isEntering;
    }

    final next = press.from(_index, count: widget.options.length);
    if (next != null) {
      _highlight(next);
    }
    return next != null;
  }

  void _highlight(int index, {bool isPointed = false}) {
    _hasMoved = true;
    if (isPointed && index == _index) {
      return;
    }

    final isOther = index != _index;
    setState(() => _index = index);
    if (!isPointed) {
      _scroll.reveal();
    }
    if (isOther) {
      widget.onHighlight?.call(widget.options[index], isPointed: isPointed);
    }
  }

  bool get _isByHand => (Hands.of(context)?.inUse.value ?? Hand.keys) != Hand.keys;

  /// Whether the list goes to its highlight when that is lit or what is above it grows.
  bool get _followsHighlight => _head != null && !_isByHand;

  /// Whether it stays where it is instead, whatever happens to its rows.
  bool get _isStill => _head != null && _isByHand;

  void _onFocusChange(bool hasFocus) {
    setState(() => _hasFocus = hasFocus);
    if (hasFocus && _followsHighlight) {
      _scroll.reveal();
    }
  }

  void _onHeadHeight(double height) {
    final isOther = height != _headHeight;
    _headHeight = height;
    if (isOther && _hasFocus && _followsHighlight) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scroll.reveal(duration: Duration.zero));
    }
  }

  void _stayInSight() => _highlight(
    min(
      _edges == null ? _scroll.lineInSight(_index, extent: _rowHeight, before: _headHeight) : _rowInSight(_edges!),
      max(0, widget.options.length - 1),
    ),
    isPointed: true,
  );

  /// See [ListScroll.lineInSight].
  int _rowInSight(List<double> edges) {
    final top = min(_scroll.offset - _headHeight, edges.last);
    final bottom = top + _scroll.position.viewportDimension - _scroll.lower;
    final middle = _middleOf(_index);
    if (middle > top && middle < bottom) {
      return _index;
    }

    return middle <= top
        ? edges.indexWhere((edge) => edge >= top)
        : max(0, edges.lastIndexWhere((edge) => edge <= bottom) - 1);
  }

  /// Keeps the highlighted row near the middle. On the first one, all of what is above it is in sight if it can be.
  double _offsetIn(double viewport) => switch (_head) {
    null => _middleOf(_index) - viewport / 2,
    _ when _index == 0 => _hasFocus ? _headHeight + 2 * _middleOf(0) - viewport : 0,
    _ => _headHeight + _middleOf(_index) - viewport / 2,
  };

  double _middleOf(int index) => switch (_edges) {
    null => (index + 0.5) * _rowHeight,
    final edges when index < edges.length - 1 => (edges[index] + edges[index + 1]) / 2,
    _ => 0,
  };

  List<double> _edgesIn(double width, {required double iconWidth}) {
    var edge = 0.0;
    _areBeside.clear();
    double measure(int index, Option<T> option) {
      final (:height, :isBeside) = OptionRow.measure(
        option,
        context,
        width: _isCarded && !widget.isBare ? width - _Card.sides : width,
        iconWidth: iconWidth,
        isSelected: _isSelected(option.value),
      );
      if (isBeside) {
        _areBeside.add(index);
      }
      return max(_rowHeight, height) + (_isCarded ? _cardAt(index).heightAround(context, width: width) : 0);
    }

    return [edge, for (final (index, option) in widget.options.indexed) edge += measure(index, option)];
  }

  _Card _cardAt(int index, {Widget child = const SizedBox.shrink()}) => _Card(
    begins: widget.options[index].begins,
    isBare: widget.isBare,
    isFirst: index == 0,
    isLast: index == widget.options.length - 1 || widget.options[index + 1].begins != null,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final iconWidth = widget.options.any((option) => option.picture is Avatar) ? Avatar.inList : OptionRow.iconSize;
    return RemoteArea(
      focusNode: widget.focusNode,
      isAutofocused: widget.isAutofocused,
      onPress: _onPress,
      onTab: _onTab,
      onFocusChange: _onFocusChange,
      child: _isWrapping
          ? LayoutBuilder(
              builder: (_, room) {
                final size = (room.maxWidth, _rowHeight);
                if (_isStill && size != _measuredFor) {
                  // The same names go on in other lines now, and what was in sight would be elsewhere.
                  _scroll.beginAnew();
                }
                if (_edges == null || size != _measuredFor) {
                  _edges = _edgesIn(room.maxWidth, iconWidth: iconWidth);
                  _measuredFor = size;
                }
                return _buildList(iconWidth);
              },
            )
          : _buildList(iconWidth),
    );
  }

  Widget _buildList(double iconWidth) {
    final padding = EdgeInsets.only(bottom: _scroll.lower);
    final extentOf = switch (_edges) {
      null => null,
      final edges => (int index, _) => index < edges.length - 1 ? edges[index + 1] - edges[index] : null,
    };
    final rows = _Rows(
      (_, index) => _buildRow(index, iconWidth),
      childCount: widget.options.length,
      end: _edges?.last ?? widget.options.length * _rowHeight,
    );
    return switch (_head) {
      null => ListView.custom(
        controller: _scroll,
        shrinkWrap: true,
        padding: padding,
        itemExtent: _edges == null ? _rowHeight : null,
        itemExtentBuilder: extentOf,
        childrenDelegate: rows,
      ),
      final head => CustomScrollView(
        controller: _scroll,
        slivers: [
          ListHeadSliver(
            node: _headNode,
            around: Focus.maybeOf(context, createDependency: false),
            onHeight: _onHeadHeight,
            child: head,
          ),
          SliverPadding(
            padding: padding,
            sliver: SliverVariedExtentList(itemExtentBuilder: extentOf ?? (_, _) => _rowHeight, delegate: rows),
          ),
        ],
      ),
    };
  }

  Widget _buildRow(int index, double iconWidth) {
    final option = widget.options[index];
    final row = Pressable(
      onHighlight: ({required isPointed}) => _highlight(index, isPointed: isPointed),
      onPress: option.isEnabled ? () => widget.onSelect(option) : null,
      child: OptionRow(
        option: option,
        isFocused: _hasFocus && index == _index,
        isSelected: _isSelected(option.value),
        isOpen: widget.open != null && option.value == widget.open,
        iconWidth: iconWidth,
        isWrapping: _isWrapping,
        isBeside: _edges == null ? null : _areBeside.contains(index),
      ),
    );
    return _isCarded ? _cardAt(index, child: row) : row;
  }
}

/// Rows that know where the last one ends. A list guesses it from those in sight, and could not be scrolled to its end while
/// higher ones are further down.
class _Rows extends SliverChildBuilderDelegate {
  const _Rows(super.builder, {required super.childCount, required this.end});

  final double end;

  @override
  double estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => end;
}

/// The part of a card that is behind one row, and above the first one what the card is about.
class _Card extends StatelessWidget {
  const _Card({
    required this.begins,
    required this.isBare,
    required this.isFirst,
    required this.isLast,
    required this.child,
  });

  /// Null for a row further down on the card.
  final OptionGroup? begins;

  /// See [OptionList.isBare].
  final bool isBare;

  /// Whether nothing is above it in the list.
  final bool isFirst;

  /// Whether the card ends here.
  final bool isLast;
  final Widget child;

  /// Beside a row that is lit up.
  static const _side = 4.0;
  static const sides = 2 * _side;
  static const _radius = Radius.circular(Sizes.radius + _side);
  static const _line = 1.0;

  /// Between two cards.
  static const _gap = 16.0;
  static const _titleGap = 26.0;
  static const _underTitle = 8.0;
  static const _words = EdgeInsets.symmetric(horizontal: _side + OptionRow.inset);

  double get _above => switch (begins) {
    null => 0,
    _ when isFirst => 0,
    OptionGroup(title: null) => _gap,
    _ => _titleGap,
  };

  /// How much higher all of it is than the row.
  double heightAround(BuildContext context, {required double width}) {
    if (isBare) {
      return _above;
    }

    final ends = isLast ? _side / 2 : 0.0;
    return switch (begins) {
      null => _line + ends,
      OptionGroup(:final title) =>
        _above +
            (title == null
                ? 0
                : _underTitle +
                      measureText(
                        title,
                        TextStyles.small,
                        context,
                        (text) => text.height,
                        width: max(0, width - _words.horizontal),
                      )) +
            _side / 2 +
            ends,
    };
  }

  @override
  Widget build(BuildContext context) => isBare
      ? Padding(
          padding: EdgeInsets.only(top: _above),
          child: child,
        )
      : _buildCard();

  Widget _buildCard() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (begins != null) SizedBox(height: _above),
      if (begins?.title case final String title)
        Padding(
          padding: _words.copyWith(bottom: _underTitle),
          child: Semantics(container: true, header: true, child: Text(title, style: TextStyles.small)),
        ),
      Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Palette.surface,
            borderRadius: BorderRadius.vertical(
              top: begins == null ? Radius.zero : _radius,
              bottom: isLast ? _radius : Radius.zero,
            ),
            // Rows seldom end where a pixel does. Without this there is a faint line between two of them.
            boxShadow: [if (begins == null) const BoxShadow(color: Palette.surface, offset: Offset(0, -_line))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (begins == null)
                const Padding(
                  padding: _words,
                  child: SizedBox(
                    height: _line,
                    child: ColoredBox(color: Palette.surfaceRaised),
                  ),
                )
              else
                const SizedBox(height: _side / 2),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _side),
                  child: child,
                ),
              ),
              if (isLast) const SizedBox(height: _side / 2),
            ],
          ),
        ),
      ),
    ],
  );
}

/// One choice in a column with other things. An [OptionList] scrolls by itself, and this goes with all of that. It
/// [isTicked] where it is among several that count.
Section optionSection(
  Option<Object?> option, {
  required Object id,
  bool isTicked = false,
  required VoidCallback onSelect,
}) => Section.flowing(
  id: id,
  isRow: true,
  builder: (node, {required isAutofocused}) => SingleStop(
    focusNode: node,
    isAutofocused: isAutofocused,
    onSelect: onSelect,
    builder: (context, {required isFocused}) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _sectionHeight),
      child: OptionRow(option: option, isFocused: isFocused, isSelected: isTicked, isWrapping: true),
    ),
  ),
);

const _sectionHeight = 56.0;

/// One choice in such a list.
class OptionRow extends StatelessWidget {
  const OptionRow({
    super.key,
    required this.option,
    required this.isFocused,
    required this.isSelected,
    this.isOpen = false,
    this.iconWidth = iconSize,
    this.isWrapping = false,
    this.isBeside,
  });

  static const iconSize = 24.0;
  static const _margin = EdgeInsets.symmetric(vertical: 2);
  static const inset = 16.0;
  static const _gap = 14.0;
  static const _arrowSize = 20.0;

  /// Above and below texts that go on in more lines.
  static const _air = 9.0;

  final Option<Object?> option;
  final bool isFocused;
  final bool isSelected;

  /// Whether what it leads to is there already, beside the list.
  final bool isOpen;

  /// As wide as the faces in other rows, so that all labels start in one line.
  final double iconWidth;

  /// Whether what does not fit goes on in another line. Otherwise it ends in dots, and runs past while the remote is on
  /// it.
  final bool isWrapping;

  /// Whether what is chosen goes beside the name, where a list has measured that. Otherwise each row does.
  final bool? isBeside;

  /// How high a row is that is wrapping, when it is so [width], and whether what is chosen goes beside the name.
  static ({double height, bool isBeside}) measure(
    Option<Object?> option,
    BuildContext context, {
    required double width,
    required double iconWidth,
    required bool isSelected,
  }) {
    final hasPicture = option.picture != null || option.icon != null;
    final all =
        width -
        2 * inset -
        (hasPicture ? iconWidth + _gap : 0) -
        (option.isOn == null ? 0 : _gap + FlagSwitch.size.width) -
        (option.leadsOn ? _gap + _arrowSize : 0) -
        (isSelected ? _gap + iconSize : 0);
    final beside = _besideIn(option, context, width: all);
    final room = beside == null ? all : all - _gap - beside;
    double height(String text, TextStyle style) =>
        measureText(DetailText.hold(text), style, context, (text) => text.height, width: max(0, room));
    final below = _below(option, isBeside: beside != null);
    return (
      height:
          height(option.label, TextStyles.label) +
          (below == null ? 0 : height(below, TextStyles.small)) +
          2 * _air +
          _margin.vertical,
      isBeside: beside != null,
    );
  }

  /// How wide what is chosen is, where it goes beside the name without moving that to another line. The two have [width].
  static double? _besideIn(Option<Object?> option, BuildContext context, {required double width}) {
    final chosen = option.chosen;
    if (chosen == null) {
      return null;
    }

    double measure(String text, TextStyle style) =>
        measureText(DetailText.hold(text), style, context, (text) => text.width).ceilToDouble();
    final wide = measure(chosen, TextStyles.small);
    return measure(option.label, TextStyles.label) + _gap + wide <= width ? wide : null;
  }

  static String? _below(Option<Object?> option, {required bool isBeside}) {
    final parts = [if (!isBeside) ?option.chosen, ?option.detail];
    return parts.isEmpty ? null : parts.join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final color = switch (option.isEnabled) {
      false => Palette.textMuted,
      true when isFocused => Palette.onFocus,
      true => isWrapping && isSelected ? Palette.accent : Palette.text,
    };
    final quiet = isFocused && option.isEnabled ? Palette.surfaceRaised : Palette.textMuted;
    return Semantics(
      button: option.isOn == null,
      toggled: option.isOn,
      enabled: option.isEnabled,
      selected: isSelected || isOpen,
      child: Container(
        margin: _margin,
        padding: const EdgeInsets.symmetric(horizontal: inset),
        decoration: BoxDecoration(
          color: switch (isFocused) {
            true when option.isEnabled => Palette.focus,
            false when !isOpen => Palette.clear,
            _ => Palette.surfaceRaised,
          },
          borderRadius: BorderRadius.circular(Sizes.radius),
        ),
        child: Row(
          spacing: _gap,
          children: [
            if (option.picture case final Widget picture)
              picture
            else if (option.icon case final IconData icon)
              SizedBox(
                width: iconWidth,
                child: Icon(icon, size: iconSize, color: color),
              ),
            Expanded(
              child: switch (isBeside) {
                _ when option.chosen == null => _buildWords(color, below: option.detail, quiet: quiet),
                final bool isBeside => _buildChosen(color, quiet, isBeside: isBeside),
                null => LayoutBuilder(
                  builder: (context, room) =>
                      _buildChosen(color, quiet, isBeside: _besideIn(option, context, width: room.maxWidth) != null),
                ),
              },
            ),
            if (option.isOn case final bool isOn)
              FlagSwitch(isOn: isOn, isFocused: isFocused, isEnabled: option.isEnabled),
            if (option.leadsOn) Icon(AppIcons.chevron, size: _arrowSize, color: quiet),
            if (isSelected) Icon(AppIcons.check, size: iconSize, color: isFocused ? Palette.onFocus : Palette.accent),
          ],
        ),
      ),
    );
  }

  Widget _buildChosen(Color color, Color quiet, {required bool isBeside}) {
    final words = _buildWords(
      color,
      below: _below(option, isBeside: isBeside),
      quiet: quiet,
    );
    return !isBeside
        ? words
        : Row(
            spacing: _gap,
            children: [
              Expanded(child: words),
              DetailText(option.chosen!, style: TextStyles.small.copyWith(color: quiet)),
            ],
          );
  }

  Widget _buildWords(Color color, {required String? below, required Color quiet}) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _line(option.label, TextStyles.label.copyWith(color: color)),
      if (below != null) _line(below, TextStyles.small.copyWith(color: quiet)),
    ],
  );

  Widget _line(String text, TextStyle style) =>
      isWrapping ? DetailText(text, style: style) : TextLine(text, style: style, isFocused: isFocused);
}
