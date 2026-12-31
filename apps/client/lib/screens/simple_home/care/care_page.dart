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
  late SimplePage _page = widget.page;
  late int? _where = widget.number;
  final _words = TextEditingController();
  bool _busy = false;
  Future<SimplePage> Function()? _retry;
  Care get _care => widget.care;
  CarePerson get _person => _care.people[_page.owner] ?? widget.person;
  SimpleHome get _home => _care.home;
  bool get _mine => _page.owner == _care.me;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  void _say(String text) {
    if (mounted && !_care.session.isOver) careNotice(context, text);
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

  Future<void> _run(Future<void> Function() action, {BaseItemDto? title}) async {
    if (_busy) return;
    if (!_home.available || !_mine && !looksAfter(_care.session)) return _leave();
    _busy = true;
    try {
      await action();
    } on TitleNotVisible {
      _cannotSee(title);
    } on RequestRejected catch (error) {
      if (!mounted) return;
      if (error.statusCode == 404 || error.statusCode == 403) {
        _leave();
      } else {
        _say(explainFailure(error));
      }
    } on Exception catch (error) {
      _say(explainFailure(error));
    } finally {
      _busy = false;
    }
  }

  void _cannotSee(BaseItemDto? title) => _say(
    _mine
        ? t('care_you_cannot')
        : t(title?.type == BaseItemKind.movie ? 'care_not_film' : 'care_not_visible', _person.names),
  );

  Future<void> _edit(Future<SimplePage> Function() save) => _run(() async {
    final next = await save();
    if (!mounted) return;
    _update(next);
    widget.onChange?.call(next);
    if (next.conflict) {
      _retry = save;
      _say(t('care_changed'));
    } else if (widget.title != null) {
      _say(_mine ? t('care_saved_mine') : t('care_saved', _person.names));
      Navigator.of(context).pop();
    }
  }, title: widget.title);

  void _update(SimplePage next) {
    if (!mounted) return;
    setState(() {
      _page = next;
      _retry = null;
    });
  }

  Future<void> _choose(int number) async {
    final place = _page.place(number);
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
        await _edit(() => _home.carryOn(_page, number));
      case _Choice.empty:
        await _edit(() => _home.clear(_page, number));
    }
  }

  Future<void> _pick({int? number, bool play = false}) => _run(() async {
    final title = await pickTitle(context, play: play);
    if (!mounted || title == null) return;
    if (play) {
      switch (await _home.play(_page.owner, title.id!)) {
        case SimplePlay.away:
          _say(t('care_away', _person.names));
        case SimplePlay.sent:
          _say(t('care_playing', _person.names));
        case SimplePlay.notVisible:
          _cannotSee(title);
      }
    } else {
      await Navigator.of(context).push(
        settingsRoute<void>(
          CarePage(
            care: _care,
            person: _person,
            page: _page,
            title: title,
            number: number,
            onChange: _update,
            parent: ModalRoute.of<void>(context),
          ),
        ),
      );
    }
  });

  Future<void> _subtitles() async {
    final choice = await showOptions(
      context,
      title: t('subtitles'),
      selected: _page.subtitles,
      options: [for (final setting in SimpleSubtitles.values) Option(value: setting, label: _describe(setting))],
    );
    if (choice != null && mounted) await _edit(() => _home.setSubtitles(_page, choice.value));
  }

  String _describe(SimpleSubtitles setting) => setting == SimpleSubtitles.large ? t('care_large') : t(setting.name);

  Future<void> _helpers() => showPanel<void>(
    context,
    title: t('care_helpers'),
    builder: (panel) => StatefulBuilder(
      builder: (panel, refresh) => OptionList<String>(
        isAutofocused: true,
        ticked: _person.helpers,
        options: [
          for (final person in _care.people.values)
            if (person.id != _page.owner && (!person.disabled || _person.helpers.contains(person.id)))
              Option(value: person.id, label: person.name),
        ],
        onSelect: (choice) => unawaited(
          _run(() async {
            final helpers = {..._person.helpers};
            if (!helpers.remove(choice.value)) helpers.add(choice.value);
            final saved = await _care.changeHelpers(_person, helpers);
            if (!mounted) return;
            if (!saved) _say(t('care_changed'));
            if (panel.mounted) refresh(() {});
            setState(() {});
          }),
        ),
      ),
    ),
  );

  Future<void> _check() async {
    if (!_busy && !await _care.stillHelps(_page.owner) && mounted && ModalRoute.isCurrentOf(context) == true) {
      _leave();
    }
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
    final helpers = [
      for (final person in _care.people.values)
        if (_person.helpers.contains(person.id)) person.name,
    ];
    final room = Room.of(context);
    final wide = room.isAmple;
    final places = SixPlaces(page: _page, onChoose: _choose);
    final privacy = Text(t('care_privacy', _person.names), style: _detail);
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: wide ? 16 : 12,
      children: [
        if (!wide) places,
        if (_retry case final retry?) CareButton(t('try_again'), () => _edit(retry)),
        CareButton(t('care_somewhere'), _pick, icon: AppIcons.add, primary: true),
        CareButton(t('care_play'), () => _pick(play: true), icon: AppIcons.liveTv),
        if (!wide) const SizedBox(height: 2),
        Text(_person.name, style: wide ? TextStyles.heading : TextStyles.label),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row(t('care_simple'), t('care_six'), () {
              final on = !_page.on;
              unawaited(_edit(() => _home.setOn(_page, on)));
            }, on: _page.on),
            _row(t('subtitles'), _describe(_page.subtitles), _subtitles),
            if (_care.admin) _row(t('care_helpers'), helpers.isEmpty ? t('care_nobody') : helpers.join(', '), _helpers),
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
    if (words.runes.length > 200) return _say(t('care_limit'));
    unawaited(_edit(() => _home.put(_page, number, widget.title!.id!, words: words.isEmpty ? null : words)));
  }

  Widget _put(BaseItemDto title) {
    final selected = _where == null ? null : _page.place(_where!);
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
        SixPlaces(page: _page, selected: _where, preview: title, onChoose: (number) => setState(() => _where = number)),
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
