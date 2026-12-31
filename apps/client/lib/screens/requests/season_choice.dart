import 'dart:math';

import 'package:core/request_words.dart';
import 'package:core/season_ticks.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/button_tiles.dart';
import '../../components/detail_text.dart';
import '../../components/option_menu.dart';
import '../../components/outside_gate.dart';
import '../../components/panel.dart';
import '../../components/pressable.dart';
import '../../components/question.dart';
import '../../components/request_mark.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/row_list.dart';
import '../../components/way_back.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/hands.dart';
import '../../input/remote.dart';
import '../../theme.dart';

/// Room around the texts for the highlight.
const _inset = 16.0;

/// Asks which seasons someone wants. Null when they want none.
Future<SeasonAnswer?> chooseSeasons(BuildContext context, SeasonTicks ticks) =>
    showOver(context, (_) => OutsideGate(child: _SeasonChoice(ticks)));

enum _Answer { request, in4k, cancel }

class _SeasonChoice extends StatefulWidget {
  const _SeasonChoice(this.ticks);

  final SeasonTicks ticks;

  @override
  State<_SeasonChoice> createState() => _SeasonChoiceState();
}

class _SeasonChoiceState extends State<_SeasonChoice> {
  static const _width = 820.0;
  static const _most = 620.0;

  /// Room for the longest texts above the answers, and everything around them.
  static const _least = 342.0;

  /// Around the list.
  static const _frame = 124.0;
  static const _rowHeight = 50.0;
  static const _answerHeight = 50.0;

  final _list = FocusNode();
  final _side = FocusNode();
  bool _isOnSide = false;
  late final SeasonTicks _ticks = widget.ticks;

  /// Among the answers.
  int _answer = 0;
  late final bool _isAnswering = !_ticks.isEmpty;

  /// On a sheet the button is there for as long as there is something to ask for, and there are other ways out of it.
  List<_Answer> get _answers => [
    if (!_ticks.isEmpty && !_isSheet) _Answer.request,
    if (_ticks.canAsk4k) _Answer.in4k,
    if (!_isSheet) _Answer.cancel else if (_ticks.open.isNotEmpty) _Answer.request,
  ];

  /// One that is low as well has no room for all of that below each other.
  bool get _isSheet => Room.of(context).isNarrow && !_isLow;

  @override
  void dispose() {
    _list.dispose();
    _side.dispose();
    super.dispose();
  }

  void _toggle(int line) => setState(() => _ticks.toggle(line));

  void _choose(_Answer answer) {
    switch (answer) {
      case _Answer.request when _ticks.isEmpty:
        break;
      case _Answer.request:
        Navigator.of(context).pop(_ticks.answer);
      case _Answer.cancel:
        Navigator.of(context).pop();
      case _Answer.in4k:
        setState(() {
          _ticks.changeQuality();
          _answer = _answers.indexOf(_Answer.in4k);
        });
    }
  }

  /// Between the list and the answers.
  bool _onPress(RemotePress press) {
    final (toAnswers, toList) = _isSheet ? (RemoteKey.down, RemoteKey.up) : (RemoteKey.right, RemoteKey.left);
    switch (press.key) {
      case final key when key == toAnswers && _list.hasFocus && _answers.isNotEmpty:
        setState(() => _answer = 0);
        _side.requestFocus();
      case final key when key == toList && _side.hasFocus:
        _list.requestFocus();
      case _:
        return false;
    }
    return true;
  }

  bool _onSidePress(RemotePress press) {
    switch (press.key) {
      case RemoteKey.up when _answer > 0:
        setState(() => _answer--);
      case RemoteKey.down when _answer < _answers.length - 1:
        setState(() => _answer++);
      case RemoteKey.select:
        if (!press.isRepeat) {
          _choose(_answers[_answer]);
        }
      case _:
        return false;
    }
    return true;
  }

  double get _margin => _isLow ? 12 : 28;

  double get _sideWidth => _isLow ? 232 : 260;

  /// Then the answers need all the room there is, and the seasons say by themselves what is asked.
  bool get _isLow => Room.of(context).isLow;

  /// No higher than its list, as long as the texts and all the answers there can be have their place beside it.
  double _heightWithin(double room) {
    final answers = (_ticks.canAsk4k ? _Answer.values.length : _Answer.values.length - 1) * _answerHeight;
    return min(min(_most, room), max(_least + answers, _ticks.lineCount * _rowHeight + _frame));
  }

  @override
  Widget build(BuildContext context) => RemoteArea(
    canFocus: false,
    onPress: _onPress,
    child: _isSheet
        ? Panel(title: _ticks.question, foot: _buildFoot(), child: _buildOptions())
        : FadeTransition(
            opacity: ModalRoute.of(context)!.animation!,
            child: ColoredBox(
              color: Palette.scrim,
              child: Beside(child: Center(child: _buildWindow())),
            ),
          ),
  );

  Widget _buildOptions() => OptionList(
    focusNode: _list,
    isAutofocused: !_isAnswering,
    options: [
      if (_ticks.missing.isNotEmpty)
        Option(
          value: 0,
          label: t('all_missing'),
          detail: formatNumber(_ticks.missing.length),
          icon: _tickIcon(isTicked: _ticks.isAllTicked),
        ),
      for (final (index, season) in _ticks.seasons.indexed)
        if (_ticks.canTick(season))
          Option(
            value: index + 1,
            label: nameSeason(season),
            detail: _ticks.describe(season, isShort: _isLow),
            icon: _tickIcon(isTicked: _ticks.isTicked(season)),
          )
        else
          _barredOption(index + 1, season),
    ],
    onSelect: (option) => _toggle(option.value),
  );

  Option<int> _barredOption(int line, BaseItemDto season) {
    final standing = _ticks.standingOf(season);
    return Option(
      value: line,
      label: nameSeason(season),
      detail: describeSeason(standing, isKept: _ticks.isKept(season)),
      picture: switch (signOf(standing, isKept: _ticks.isKept(season))) {
        (:final icon, :final color) => Icon(icon, size: OptionRow.iconSize, color: color),
        null => null,
      },
    );
  }

  /// What is chosen, and the one thing to do with it.
  Widget _buildFoot() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final text in [
        [
          if (!_ticks.isEmpty) ...[_ticks.seasonCount, _ticks.episodeCount],
          if (_ticks.isEmpty && _ticks.open.isEmpty) t('request_error_no_seasons'),
          ?_ticks.left,
        ].join(' · '),
        if (!_ticks.isEmpty || _ticks.hasReason) ?_ticks.note,
      ])
        if (text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: DetailText(text, style: TextStyles.body.copyWith(color: Palette.textMuted)),
          ),
      RemoteArea(
        focusNode: _side,
        isAutofocused: _isAnswering,
        onPress: _onSidePress,
        onFocusChange: (hasFocus) => setState(() => _isOnSide = hasFocus),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, answer) in _answers.indexed)
              Pressable(
                onPress: () => _choose(answer),
                child: answer == _Answer.request
                    ? BroadButton(
                        label: t(_ticks.isEmpty ? 'request_choose_one' : 'request'),
                        isFocused: _isOnSide && index == _answer || !_ticks.isEmpty && Hands.areFingers(context),
                      )
                    : _buildAnswer(index, answer),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _buildAnswer(int index, _Answer answer) => SizedBox(
    height: _answerHeight * RoomText.growthOf(context),
    child: OptionRow(
      option: Option(value: answer, label: _describeAnswer(answer), icon: _iconOf(answer)),
      isFocused: _isOnSide && index == _answer,
      isSelected: false,
    ),
  );

  Widget _buildWindow() => Container(
    margin: EdgeInsets.symmetric(horizontal: _margin),
    width: _width,
    height: _heightWithin(MediaQuery.sizeOf(context).height - 2 * _margin),
    padding: EdgeInsets.fromLTRB(_margin, _margin, _margin, 0),
    decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 18,
      children: [
        if (!_isLow)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: _inset),
            child: Text(_ticks.question, style: TextStyles.title),
          ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _margin,
            children: [
              Expanded(
                child: RowList(
                  count: _ticks.lineCount,
                  index: _ticks.line,
                  extent: _rowHeight,
                  top: 0,
                  focusNode: _list,
                  isAutofocused: !_isAnswering,
                  onMove: (line) => setState(() => _ticks.moveTo(line)),
                  onSelect: _toggle,
                  builder: _row,
                ),
              ),
              SizedBox(width: _sideWidth, child: _buildSide()),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _row(BuildContext context, int line, {required bool isFocused}) {
    final season = _ticks.seasonAt(line);
    if (season == null) {
      return _SeasonRow(
        name: t('all_missing'),
        detail: formatNumber(_ticks.missing.length),
        icon: _tickIcon(isTicked: _ticks.isAllTicked),
        isFocused: isFocused,
      );
    }

    final standing = _ticks.standingOf(season);
    final isOpen = _ticks.canTick(season);
    final sign = signOf(standing, isKept: _ticks.isKept(season));
    return _SeasonRow(
      name: nameSeason(season),
      detail: isOpen
          ? _ticks.describe(season, isShort: _isLow)
          : describeSeason(standing, isKept: _ticks.isKept(season)),
      icon: isOpen ? _tickIcon(isTicked: _ticks.isTicked(season)) : sign?.icon,
      color: isOpen ? null : sign?.color,
      isFocused: isFocused,
      isMuted: !isOpen,
    );
  }

  static IconData _tickIcon({required bool isTicked}) => isTicked ? AppIcons.ticked : AppIcons.unticked;

  /// What will happen, and the answers below it.
  Widget _buildSide() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: _inset, vertical: _isLow ? 6 : 12),
          child: FittedBox(
            alignment: AlignmentDirectional.topStart,
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: _sideWidth - 2 * _inset,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  if (_ticks.isEmpty)
                    Text(
                      t(_ticks.open.isEmpty ? 'request_error_no_seasons' : 'request_choose_one'),
                      style: TextStyles.heading,
                    )
                  else ...[
                    Text(_ticks.seasonCount, style: TextStyles.heading),
                    Text(_ticks.episodeCount, style: TextStyles.body),
                  ],
                  if (_ticks.left case final String left)
                    Text(left, style: TextStyles.body.copyWith(color: Palette.textMuted)),
                  if (_ticks.note case final String note)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(note, style: TextStyles.body, maxLines: 4, overflow: TextOverflow.ellipsis),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      RemoteArea(
        focusNode: _side,
        isAutofocused: _isAnswering,
        onPress: _onSidePress,
        onFocusChange: (hasFocus) => setState(() => _isOnSide = hasFocus),
        child: Column(
          children: [
            for (final (index, answer) in _answers.indexed)
              Pressable(
                onHighlight: ({required isPointed}) =>
                    isPointed && index != _answer ? setState(() => _answer = index) : null,
                onPress: () => _choose(answer),
                child: _buildAnswer(index, answer),
              ),
          ],
        ),
      ),
      SizedBox(height: _margin),
    ],
  );

  IconData _iconOf(_Answer answer) => switch (answer) {
    _Answer.request => AppIcons.add,
    _Answer.in4k => _tickIcon(isTicked: _ticks.is4k),
    _Answer.cancel => AppIcons.close,
  };

  static String _describeAnswer(_Answer answer) => switch (answer) {
    _Answer.request => t('request'),
    _Answer.in4k => t('in_4k'),
    _Answer.cancel => t('cancel'),
  };
}

class _SeasonRow extends StatelessWidget {
  const _SeasonRow({
    required this.name,
    required this.detail,
    required this.icon,
    required this.isFocused,
    this.color,
    this.isMuted = false,
  });

  final String name;
  final String detail;
  final IconData? icon;

  /// Of the icon.
  final Color? color;
  final bool isFocused;
  final bool isMuted;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 2),
    padding: const EdgeInsets.symmetric(horizontal: _inset),
    decoration: BoxDecoration(
      color: isFocused ? Palette.focus : Palette.clear,
      borderRadius: BorderRadius.circular(Sizes.radius),
    ),
    child: Row(
      spacing: 14,
      children: [
        SizedBox(
          width: 24,
          child: icon == null ? null : Icon(icon, size: 24, color: isFocused ? Palette.onFocus : color ?? Palette.text),
        ),
        Expanded(
          child: Text(
            name,
            style: TextStyles.label.copyWith(
              color: isFocused ? Palette.onFocus : (isMuted ? Palette.textMuted : Palette.text),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(detail, style: TextStyles.small.copyWith(color: isFocused ? Palette.surfaceRaised : Palette.textMuted)),
      ],
    ),
  );
}
