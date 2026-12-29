import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/artwork_image.dart';
import '../../components/clock.dart';
import '../../components/motion.dart';
import '../../components/observe.dart';
import '../../components/pressable.dart';
import '../../components/room.dart';
import '../../components/server_picture.dart';
import '../../constants.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/remote.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../people_screen.dart';
import '../screen_corner.dart';
import 'large_buttons.dart';
import 'place_grid.dart';

bool uprightPhone(BuildContext context) {
  final view = View.of(context);
  final size = view.physicalSize / view.devicePixelRatio;
  return ServicesScope.of(context).platform.use == DeviceUse.carried && size.width < 600 && size.width < size.height;
}

String timeLeft(Duration left) => plural('simple_left', max(1, (left.inSeconds / 60).ceil()));

String? _about(SimplePlace place) => switch (place.line) {
  SimpleLine.none => null,
  SimpleLine.remaining => timeLeft(place.remaining!),
  SimpleLine.watched => t('watched'),
  SimpleLine.onNow => t('simple_now', {'title': place.programme!.name}),
  SimpleLine.next => t('simple_next', {'title': place.start!.name ?? ''}),
  SimpleLine.pictures => plural('simple_pictures', place.title!.childCount!),
  SimpleLine.newFrom => t('simple_from', {'name': place.from!}),
};

/// The same six targets when choosing where to keep a title. Only the first page takes number keys.
class SixPlaces extends StatefulWidget {
  const SixPlaces({super.key, required this.page, required this.onSelect, this.keeping});

  final SimplePage page;
  final ValueChanged<int> onSelect;
  final BaseItemDto? keeping;

  @override
  State<SixPlaces> createState() => _SixPlacesState();
}

class _SixPlacesState extends State<SixPlaces> {
  int _number = 1;
  int _column = 0;
  bool _focused = false;
  bool get _choosing => widget.keeping != null;
  int get _columns => uprightPhone(context) ? 2 : 3;
  bool get _people => !_choosing && ServicesScope.of(context).accounts.all.value.length > 1;
  static const _greeting = -1;

  void _move(int number) {
    if (_number == number) return;
    setState(() {
      _number = number;
      if (number > 0) _column = (number - 1) % _columns;
    });
  }

  void _select(int number) {
    _move(number);
    if (number == _greeting) {
      unawaited(choosePerson(context));
    } else {
      widget.onSelect(number);
    }
  }

  bool _press(RemotePress press) {
    final cols = _columns;
    final col = min(cols - 1, _column);
    switch (press.key) {
      case RemoteKey.select:
        if (!press.isRepeat) _select(_number);
      case RemoteKey.up when _number == 0:
        _move(7 - cols + col);
      case RemoteKey.up when _number > cols:
        _move(_number - cols);
      case RemoteKey.up when _people:
        _move(_greeting);
      case RemoteKey.down when _number == _greeting:
        _move(1 + col);
      case RemoteKey.down when _number > 0 && _number <= 6 - cols:
        _move(_number + cols);
      case RemoteKey.down when !_choosing && _number > 0:
        _move(0);
      case RemoteKey.left when _number > 0 && (_number - 1) % cols != 0:
        _move(_number - 1);
      case RemoteKey.right when _number > 0 && _number % cols != 0:
        _move(_number + 1);
      case _:
        return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Observe(
    ServicesScope.of(context).accounts.all,
    builder: (context, accounts) {
      if (!_people && _number == _greeting) _number = 1;
      final order = [if (_people) _greeting, 1, 2, 3, 4, 5, 6, if (!_choosing) 0];
      return RemoteArea(
        isAutofocused: true,
        onFocusChange: (on) => setState(() => _focused = on),
        onPress: _press,
        onTab: (press) {
          final next = press.from(order.indexOf(_number), count: order.length);
          if (next == null) return false;
          _move(order[next]);
          return true;
        },
        onNumber: _choosing
            ? null
            : (digit) {
                final n = int.tryParse(digit);
                if (n != null && n <= 6) _select(n);
              },
        child: LayoutBuilder(builder: _layout),
      );
    },
  );

  Widget _layout(BuildContext context, BoxConstraints bounds) {
    final room = Room.of(context);
    final wide = room.isAmple;
    final small = bounds.maxHeight < 450;
    final gap = wide
        ? 24.0
        : room.isTight
        ? 12.0
        : 20.0;
    final header = wide
        ? 78.0
        : small
        ? 40.0
        : 70.0;
    final aimed = widget.page.place(max(1, _number));
    final grid = Padding(
      padding: Room.marginsOf(
        context,
        top: _choosing
            ? room.titleTop
            : wide
            ? 24
            : 6,
        bottom: wide ? 24 : 10,
      ),
      child: Column(
        children: [
          SizedBox(
            height: header,
            child: _choosing
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: line(
                      t('simple_where', {'title': widget.keeping!.name ?? ''}),
                      wide ? 32 : 21,
                      lines: small ? 1 : 2,
                    ),
                  )
                : EveryMinute(builder: (context, now) => _head(now, wide, small)),
          ),
          Expanded(
            child: PlaceGrid(page: widget.page, columns: _columns, gap: gap, buildPlace: _place, fill: true),
          ),
          SizedBox(height: gap),
          if (_choosing)
            SizedBox(
              height: wide ? 54 : 34,
              child: line(
                aimed.makesRoomFor(widget.keeping!)
                    ? t('simple_replace', {'title': placeName(aimed, choosing: true)})
                    : '',
                wide ? 26 : 18,
                bold: false,
              ),
            )
          else
            _target(
              0,
              '0, ${t('simple_else')}',
              Container(
                color: Palette.surfaceRaised,
                height: wide ? 64 : 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  spacing: wide ? 20 : 10,
                  children: [
                    _digit(0, wide ? 42 : 30),
                    Flexible(flex: wide ? 0 : 1, child: line(t('simple_else'), wide ? 28 : 21)),
                    if (wide) Expanded(child: line(t('simple_else_detail'), 24, bold: false, color: light)),
                    Icon(AppIcons.chevron, size: wide ? 32 : 22, color: Palette.text),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (!_choosing || !wide) return grid;
    return Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1060, maxHeight: 620), child: grid),
    );
  }

  Widget _head(DateTime now, bool wide, bool small) {
    final session = SessionScope.of(context);
    final name = ServicesScope.of(context).accounts.find(session.account.id)?.userName ?? session.account.userName;
    final words = switch (now.hour) {
      < 12 => t('simple_morning', {'name': name}),
      < 18 => t('simple_afternoon', {'name': name}),
      _ => t('simple_evening', {'name': name}),
    };
    final greeting = line(
      words,
      wide
          ? 34
          : small
          ? 18
          : 23,
    );
    final date = line(
      formatDay(now),
      wide
          ? 27
          : small
          ? 15
          : 17,
      color: light,
      bold: false,
    );
    final stacked = !small && Room.of(context).isNarrow;
    return Row(
      spacing: wide ? 24 : 10,
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(child: _people ? _target(_greeting, words, greeting) : greeting),
                if (stacked) Flexible(child: date),
              ],
            ),
          ),
        ),
        if (!stacked)
          Flexible(
            child: Align(alignment: AlignmentDirectional.centerEnd, child: date),
          ),
        line(
          formatTime(now),
          wide
              ? 40
              : small
              ? 18
              : 24,
        ),
        const CornerSpace.beside(),
      ],
    );
  }

  Widget _target(int n, String label, Widget child) {
    final on = _focused && _number == n;
    return Pressable(
      onHighlight: ({required isPointed}) => _move(n),
      onPress: () => _select(n),
      child: Semantics(
        label: label,
        button: true,
        focused: on,
        container: true,
        onTap: () => _select(n),
        excludeSemantics: true,
        child: LargeFocus(on: on, child: child),
      ),
    );
  }

  Widget _place(SimplePlace place) {
    final title = placeName(place, choosing: _choosing);
    final detail = _choosing ? null : _about(place);
    final words = !_choosing && place.isNew ? place.words : null;
    final number = place.number;
    final label = ['$number', title, ?detail, ?words].join(', ');
    return _target(
      number,
      label,
      AnimatedSwitcher(
        duration: wantsLessMotion(context) || MediaQuery.disableAnimationsOf(context) ? Duration.zero : reactionTime,
        layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
        child: LayoutBuilder(
          key: ValueKey((place.stamp, place.picture, label)),
          builder: (context, bounds) {
            final h = bounds.maxHeight;
            final w = bounds.maxWidth;
            final scale = min(h / 240, w / 374).clamp(.48, 1.0);
            final inset = 14 * scale;
            final font = max(18.0, scale * 35);
            final note = max(15.0, scale * 24);
            final logo = place.title?.isTvChannel ?? false;
            final extra = words != null && h >= 142;
            final lines = h >= 210 && words != null ? 2 : 1;
            return ColoredBox(
              color: Palette.surfaceRaised,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (place.picture != null)
                    Padding(
                      padding: logo ? EdgeInsets.fromLTRB(w * .12, h * .05, w * .12, h * .40) : EdgeInsets.zero,
                      child: ArtworkImage(artwork: place.picture, width: logo ? w * .76 : w, isWhole: logo),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Palette.clear, Color(0xC0000000), Color(0xF5000000)],
                        stops: [.32, .74, 1],
                      ),
                    ),
                  ),
                  PositionedDirectional(start: inset, top: inset, child: _digit(number, 50 * scale)),
                  PositionedDirectional(
                    start: 20 * scale,
                    end: inset,
                    bottom: inset,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4 * scale,
                      children: [
                        line(title, font),
                        if (detail != null)
                          Row(
                            spacing: 9 * scale,
                            children: [
                              if (place.isNew) _portrait(place, 32 * scale),
                              Expanded(
                                child: line(!extra && words != null ? '$detail · $words' : detail, note, bold: false),
                              ),
                            ],
                          ),
                        if (extra) line(words, note, bold: false, lines: lines),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _portrait(SimplePlace place, double size) {
    final session = SessionScope.of(context);
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: ServerPicture(
          image: pictureAt(
            context,
            session.simple.picture(place),
            width: 96,
            authorization: session.client.authorization,
            isKept: false,
          ),
          fit: BoxFit.cover,
          fallback: ColoredBox(
            color: Palette.people[4],
            child: Center(child: line(place.from!.characters.take(1).toUpperCase().string, size * .55)),
          ),
        ),
      ),
    );
  }

  Widget _digit(int n, double size) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: Palette.scrim, borderRadius: BorderRadius.circular(size / 4)),
    child: Text('$n', textScaler: TextScaler.noScaling, style: largeText(size * .65)),
  );
}
