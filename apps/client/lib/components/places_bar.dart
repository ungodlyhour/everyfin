import 'package:flutter/widgets.dart';

import '../input/remote.dart';
import '../theme.dart';
import 'lower_edge.dart';
import 'pressable.dart';

/// One of the places in a [PlacesBar].
class BarPlace {
  const BarPlace({
    required this.label,
    required this.onSelect,
    this.icon,
    this.picture,
    this.caption,
    this.sign,
    this.count,
    this.isOpen = false,
    this.onHold,
  });

  final String label;
  final IconData? icon;

  /// Shown instead of an icon, such as the face of a person.
  final Widget? picture;

  /// What stands below it instead of the [label].
  final String? caption;

  /// Something to know about it, small beside the picture.
  final ({IconData icon, String label})? sign;

  final ({int number, String label})? count;

  /// Whether it is where someone is.
  final bool isOpen;
  final VoidCallback onSelect;
  final VoidCallback? onHold;
}

/// The places of the app, within reach of a thumb. A [LowerEdge] puts them at the foot of a page or beside it, see
/// [PlacesSide].
class PlacesBar extends StatefulWidget {
  const PlacesBar({super.key, required this.places, this.focusNode});

  /// Five at most. More would be too small for a finger.
  final List<BarPlace> places;
  final FocusNode? focusNode;

  /// Of the icon or picture of a place.
  static const iconSize = 25.0;

  @override
  State<PlacesBar> createState() => _PlacesBarState();
}

class _PlacesBarState extends State<PlacesBar> {
  /// The words stay short enough for the smallest phone, however large the device wants its texts.
  static const _mostGrowth = 1.2;

  late int _index = _open;
  bool _hasFocus = false;

  int get _open {
    final index = widget.places.indexWhere((place) => place.isOpen);
    return index < 0 ? 0 : index;
  }

  @override
  void didUpdateWidget(PlacesBar old) {
    super.didUpdateWidget(old);
    if (!_hasFocus || _index >= widget.places.length) {
      _index = _open;
    }
  }

  bool _onPress(RemotePress press, {required bool isRail}) {
    switch (press.key) {
      case RemoteKey.select:
        if (!press.isRepeat) {
          widget.places[_index].onSelect();
        }
      case RemoteKey.up when isRail && _index > 0:
      case RemoteKey.left when !isRail && _index > 0:
        _highlight(_index - 1);
      case RemoteKey.down when isRail && _index < widget.places.length - 1:
      case RemoteKey.right when !isRail && _index < widget.places.length - 1:
        _highlight(_index + 1);
      case _:
        return false;
    }
    return true;
  }

  void _highlight(int index) => setState(() => _index = index);

  /// Whoever comes back begins where they are.
  void _onFocus(bool hasFocus) => setState(() {
    _hasFocus = hasFocus;
    _index = hasFocus ? _index : _open;
  });

  @override
  Widget build(BuildContext context) {
    final isRail = PlacesSide.of(context) != PlacesSide.foot;
    final height = PlacesSide.heightIn(context);
    return RemoteArea(
      focusNode: widget.focusNode,
      onPress: (press) => _onPress(press, isRail: isRail),
      onHold: widget.places[_index].onHold,
      onFocusChange: _onFocus,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: _mostGrowth,
        child: SizedBox(
          height: height == null ? null : height * widget.places.length,
          child: Flex(
            direction: isRail ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, place) in widget.places.indexed)
                Expanded(
                  child: _buildPlace(
                    index,
                    place,
                    isRail: isRail,
                    isBare: height != null && height < PlacesSide.height,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlace(int index, BarPlace place, {required bool isRail, required bool isBare}) {
    final isLit = _hasFocus && index == _index;
    final color = isLit ? Palette.onFocus : (place.isOpen ? Palette.text : Palette.textMuted);
    final word = Text(
      place.caption ?? place.label,
      style: TextStyles.small.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: color),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Pressable(
      onHighlight: ({required isPointed}) => _highlight(index),
      onPress: place.onSelect,
      onHold: place.onHold,
      child: Semantics(
        button: true,
        selected: place.isOpen,
        label: [place.label, ?place.caption, ?place.sign?.label, ?place.count?.label].join(', '),
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isLit ? Palette.focus : Palette.clear,
            borderRadius: BorderRadius.circular(Sizes.radius),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            // The lowest pages have just enough for five.
            spacing: isRail ? 2 : 4,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  if (place.picture case final Widget picture)
                    SizedBox.square(dimension: PlacesBar.iconSize, child: picture)
                  else
                    Icon(place.icon, size: PlacesBar.iconSize, color: color),
                  if (place.count case (:final number, label: _))
                    PositionedDirectional(
                      start: 16,
                      top: -5,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(color: Palette.text, borderRadius: BorderRadius.circular(12)),
                        child: Text(
                          number > 99 ? '99+' : '$number',
                          style: TextStyles.small.copyWith(
                            color: Palette.background,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  if (place.sign case (:final icon, label: _))
                    PositionedDirectional(end: -11, top: -5, child: _Sign(icon: icon)),
                ],
              ),
              // Upright there is less room for a word. A name of somebody can be of any length.
              if (!isBare) isRail && place.picture == null ? FittedBox(fit: BoxFit.scaleDown, child: word) : word,
            ],
          ),
        ),
      ),
    );
  }
}

class _Sign extends StatelessWidget {
  const _Sign({required this.icon});

  static const _size = 13.0;

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: const BoxDecoration(color: Palette.surfaceRaised, shape: BoxShape.circle),
    child: Icon(icon, size: _size, color: Palette.text),
  );
}
