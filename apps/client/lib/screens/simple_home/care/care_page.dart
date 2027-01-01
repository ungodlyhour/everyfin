import 'dart:async';

import 'package:core/core.dart';
import 'package:core/simple_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../app.dart';
import '../../../components/desk_field.dart';
import '../../../components/flag_switch.dart';
import '../../../components/option_menu.dart';
import '../../../components/room.dart';
import '../../../components/step_page.dart';
import '../../../components/while_in_front.dart';
import '../../../i18n.dart';
import '../../../icons.dart';
import '../../../scope.dart';
import '../../../theme.dart';
import '../../attempt.dart';
import '../../text_entry_screen.dart';
import 'care.dart';
import 'pick_title.dart';
import 'places.dart';

class CarePage extends StatefulWidget {
  const CarePage({
    super.key,
    required this.care,
    required this.person,
    required this.page,
    this.title,
    this.number,
    this.onChange,
    this.parent,
  });

  final Care care;
  final CarePerson person;
  final SimplePage page;
  final BaseItemDto? title;
  final int? number;
  final ValueChanged<SimplePage>? onChange;
  final ModalRoute<void>? parent;

  @override
  State<CarePage> createState() => _CarePageState();
}

enum _Choice { put, carry, empty }

class _CarePageState extends State<CarePage> {
  late final _visit = CareVisit(widget.care, widget.person, widget.page);
  late final Session _session = SessionScope.of(context);
  late int? _where = widget.number;
  final _words = TextEditingController();

  /// The server can take a while to say where to look, and nothing on the page shows that.
  bool _isPicking = false;
  Care get _care => widget.care;
  CarePerson get _person => _visit.person;
  SimpleHome get _home => _care.home;
  bool get _mine => _visit.isMine;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _say(String text) {
    if (mounted && !_session.isOver) careNotice(context, text);
  }

  void _leave() {
    _say(t('care_gone'));
    final route = widget.parent ?? ModalRoute.of(context)!;
    if (route.isActive) {
      Navigator.of(context)
        ..popUntil((current) => current == route)
        ..pop();
    }
  }

  Future<CareAnswer?> _ask(Future<CareAnswer?> change, {BaseItemDto? title}) async {
    try {
      final answer = await change;
      if (!mounted) return null;
      if (answer == CareAnswer.lost) {
        _leave();
      } else if (answer != null) {
        setState(() {});
        if (describeCare(answer, _visit, title: title) case final words?) _say(words);
      }
      return answer;
    } on Exception catch (error) {
      _say(explainFailure(error));
      return null;
    }
  }

  Future<void> _edit(Future<CareAnswer?> change) async {
    final answer = await _ask(change, title: widget.title);
    if (!mounted || answer != CareAnswer.saved && answer != CareAnswer.changed) return;
    widget.onChange?.call(_visit.page);
    if (answer == CareAnswer.saved && widget.title != null) Navigator.of(context).pop();
  }

  void _update(SimplePage next) {
    if (mounted) setState(() => _visit.show(next));
  }

  Future<void> _choose(int number) async {
    final place = _visit.page.place(number);
    final choice = await showOptions(
      context,
      title: placeName(place, helper: true),
      options: [
        Option(value: _Choice.put, label: t('care_somewhere'), icon: AppIcons.add),
        Option(value: _Choice.carry, label: t('care_carry'), icon: AppIcons.play),
        if (!place.isEmpty) Option(value: _Choice.empty, label: t('care_empty_it'), icon: AppIcons.close),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice.value) {
      case _Choice.put:
        await _pick(number: number);
      case _Choice.carry:
        await _edit(_visit.change(() => _home.carryOn(_visit.page, number)));
      case _Choice.empty:
        await _edit(_visit.change(() => _home.clear(_visit.page, number)));
    }
  }

  Future<void> _pick({int? number, bool play = false}) async {
    if (_isPicking) return;
    if (!_visit.isOffered) return _leave();
    final BaseItemDto? title;
    _isPicking = true;
    try {
      title = await pickTitle(context, play: play);
    } on Exception catch (error) {
      return _say(explainFailure(error));
    } finally {
      _isPicking = false;
    }
    if (!mounted || title == null) return;
    if (play) {
      await _ask(_visit.play(title), title: title);
      return;
    }
    await Navigator.of(context).push(
      settingsRoute<void>(
        CarePage(
          care: _care,
          person: _person,
          page: _visit.page,
          title: title,
          number: number,
          onChange: _update,
          parent: ModalRoute.of<void>(context),
        ),
      ),
    );
  }

  Future<void> _subtitles() async {
    final choice = await showOptions(
      context,
      title: t('subtitles'),
      selected: _visit.page.subtitles,
      options: [
        for (final setting in SimpleSubtitles.values) Option(value: setting, label: describeHomeSubtitles(setting)),
      ],
    );
    if (choice == null || !mounted) return;
    await _edit(_visit.change(() => _home.setSubtitles(_visit.page, choice.value)));
  }

  Future<void> _helpers() => showPanel<void>(
    context,
    title: t('care_helpers'),
    builder: (panel) => StatefulBuilder(
      builder: (panel, refresh) => OptionList<String>(
        isAutofocused: true,
        ticked: _person.helpers,
        options: [for (final person in _visit.candidates) Option(value: person.id, label: person.name)],
        onSelect: (choice) async {
          await _ask(_visit.toggleHelper(choice.value));
          if (panel.mounted) refresh(() {});
        },
      ),
    ),
  );

  Future<void> _check() async {
    if (await _visit.isOver() && mounted && ModalRoute.isCurrentOf(context) == true) _leave();
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.title == null ? _overview() : _put(widget.title!);
    return _mine
        ? page
        : WhileInFront(
            every: const Duration(minutes: 1),
            needsSight: true,
            catchesUp: true,
            onTurn: () => unawaited(_check()),
            child: page,
          );
  }

  Widget _overview() {
    final helpers = _visit.helpers.map((person) => person.name).join(', ');
    final page = _visit.page;
    final room = Room.of(context);
    final wide = room.isAmple;
    final places = SixPlaces(page: page, onChoose: _choose);
    final privacy = Text(t('care_privacy', _person.names), style: _detail);
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: wide ? 16 : 12,
      children: [
        if (!wide) places,
        if (_visit.retry case final retry?) CareButton(t('try_again'), () => _edit(_visit.change(retry))),
        CareButton(t('care_somewhere'), _pick, icon: AppIcons.add, primary: true),
        CareButton(t('care_play'), () => _pick(play: true), icon: AppIcons.liveTv),
        if (!wide) const SizedBox(height: 2),
        Text(_person.name, style: wide ? TextStyles.heading : TextStyles.label),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row(t('care_simple'), t('care_six'), () => unawaited(_edit(_visit.setOn())), on: page.on),
            _row(t('subtitles'), describeHomeSubtitles(page.subtitles), _subtitles),
            if (_care.isAdministrator) _row(t('care_helpers'), helpers.isEmpty ? t('care_nobody') : helpers, _helpers),
          ],
        ),
        if (!wide) privacy,
      ],
    );
    final title = t('care_page', _person.names);
    final hint = Text(t('care_tap'), style: TextStyles.body.copyWith(color: Palette.textMuted));
    return StepPage(
      width: room.isTight ? StepPage.usualWidth : double.infinity,
      title: wide ? null : title,
      titleStyle: TextStyles.title,
      belowTitle: wide ? null : hint,
      child: wide
          ? Row(
              spacing: 40,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      Semantics(header: true, child: Text(title, style: TextStyles.display)),
                      hint,
                      places,
                      privacy,
                    ],
                  ),
                ),
                Expanded(flex: 2, child: controls),
              ],
            )
          : controls,
    );
  }

  TextStyle get _detail =>
      Room.of(context).isTight ? TextStyles.small : TextStyles.body.copyWith(color: Palette.textMuted);

  Widget _row(String label, String detail, VoidCallback select, {bool? on}) => CareStop(
    onSelect: select,
    build: (focused) => Semantics(
      button: on == null,
      toggled: on,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: focused ? Palette.surfaceRaised : null,
          border: const Border(bottom: BorderSide(color: Palette.surfaceRaised)),
        ),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: Room.of(context).isTight ? TextStyles.label : TextStyles.heading),
                  Text(detail, style: _detail),
                ],
              ),
            ),
            if (on == null) const Icon(AppIcons.chevron, color: Palette.textMuted) else FlagSwitch(isOn: on),
          ],
        ),
      ),
    ),
  );

  Future<void> _write() async {
    final text = await enterText(context, title: t('care_words'), initial: _words.text);
    if (text != null && mounted) setState(() => _words.text = text);
  }

  void _save() {
    final number = _where;
    if (number == null) return _say(t('care_choose'));
    final words = _words.text.trim();
    if (words.runes.length > CareVisit.mostLetters) return _say(t('care_limit'));
    unawaited(_edit(_visit.put(number, widget.title!, words: words)));
  }

  Widget _put(BaseItemDto title) {
    final selected = _where == null ? null : _visit.page.place(_where!);
    final label = _mine ? t('care_put_mine') : t('care_put', _person.names);
    final room = Room.of(context);
    final wide = room.isAmple;
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(aspectRatio: 16 / 9, child: CarePicture(title)),
    );
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text(title.name ?? '', style: TextStyles.title),
        Text(
          _mine ? t('care_mine') : t('care_this', _person.names),
          style: TextStyles.body.copyWith(color: Palette.textMuted),
        ),
      ],
    );
    final heading = !wide && !room.isTight
        ? Row(
            spacing: 24,
            children: [
              Expanded(child: picture),
              Expanded(child: caption),
            ],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [picture, caption]);
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(t('care_where'), style: wide ? TextStyles.title : TextStyles.label),
        SixPlaces(
          page: _visit.page,
          selected: _where,
          preview: title,
          onChoose: (number) => setState(() => _where = number),
        ),
        if (selected != null && selected.makesRoomFor(title))
          Text(t('care_replace', {'title': placeName(selected, helper: true)}), style: _detail),
        if (!_mine)
          if (ServicesScope.of(context).platform.hasTextInput) ...[
            Text(t('care_words'), style: TextStyles.label),
            DeskField(controller: _words, label: t('care_words'), isAutofocused: false, onDone: _save),
          ] else
            CareButton(_words.text.isEmpty ? t('care_words') : _words.text, _write),
        CareButton(label, _save, primary: true),
      ],
    );
    return StepPage(
      width: room.isTight ? StepPage.usualWidth : double.infinity,
      hasFields: true,
      child: wide
          ? Row(
              spacing: 40,
              children: [
                Expanded(flex: 2, child: heading),
                Expanded(flex: 3, child: controls),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 18, children: [heading, controls]),
    );
  }
}
