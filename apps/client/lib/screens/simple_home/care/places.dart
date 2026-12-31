import 'package:core/core.dart';
import 'package:core/simple_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../components/artwork_image.dart';
import '../../../components/button_tiles.dart';
import '../../../components/item_card.dart';
import '../../../components/room.dart';
import '../../../components/server_picture.dart';
import '../../../components/single_stop.dart';
import '../../../i18n.dart';
import '../../../icons.dart';
import '../../../input/hands.dart';
import '../../../input/remote.dart';
import '../../../theme.dart';
import '../place_grid.dart';

class SixPlaces extends StatelessWidget {
  const SixPlaces({super.key, required this.page, required this.onChoose, this.selected, this.preview});

  final SimplePage page;
  final ValueChanged<int> onChoose;
  final int? selected;
  final BaseItemDto? preview;

  @override
  Widget build(BuildContext context) => RemoteArea(
    canFocus: false,
    onPress: (press) => switch (press.key) {
      RemoteKey.left => FocusManager.instance.primaryFocus!.focusInDirection(TraversalDirection.left),
      RemoteKey.right => FocusManager.instance.primaryFocus!.focusInDirection(TraversalDirection.right),
      _ => false,
    },
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: Palette.surfaceRaised),
        borderRadius: BorderRadius.circular(12),
      ),
      child: PlaceGrid(
        page: page,
        columns: 3,
        gap: Room.of(context).isTight ? 7 : 14,
        buildPlace: (place) => _place(context, place),
      ),
    ),
  );

  Widget _place(BuildContext context, SimplePlace place) {
    final chosen = place.number == selected;
    final title = chosen
        ? preview
        : place.isCarryOn
        ? null
        : place.title;
    final name = title?.name ?? placeName(place, helper: true);
    final small = Room.of(context).isTight;
    return CareStop(
      autofocus: place.number == (selected ?? 1),
      onSelect: () => onChoose(place.number),
      build: (focused) => Semantics(
        label: t('care_place', {'number': place.number}),
        selected: chosen,
        button: true,
        child: AspectRatio(
          aspectRatio: small ? 4 / 3 : 1.45,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: focused
                    ? Palette.focus
                    : chosen
                    ? Palette.accent
                    : Palette.clear,
                width: 2.5,
                strokeAlign: BorderSide.strokeAlignOutside,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (title == null)
                    ColoredBox(
                      color: Palette.surfaceRaised,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: small ? 16 : 28),
                        child: Icon(
                          place.isCarryOn ? AppIcons.play : AppIcons.add,
                          color: Palette.textMuted,
                          size: small ? 28 : 48,
                        ),
                      ),
                    )
                  else
                    CarePicture(title),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Palette.clear, Palette.scrim],
                        stops: [0.38, 1],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: small ? 6 : 10,
                    bottom: small ? 5 : 8,
                    end: small ? 4 : 8,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small ? TextStyles.label.copyWith(fontSize: 13) : TextStyles.heading,
                    ),
                  ),
                  if (chosen)
                    const PositionedDirectional(
                      top: 4,
                      end: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(shape: BoxShape.circle, color: Palette.accent),
                        child: Icon(AppIcons.check, color: Palette.onFocus, size: 18),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CarePicture extends StatelessWidget {
  const CarePicture(this.item, {super.key});
  final BaseItemDto item;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Palette.surfaceRaised,
    child: LayoutBuilder(
      builder: (context, space) {
        final artwork = item.channelLogo ?? item.wide ?? item.poster;
        final fallback = Center(
          child: Icon(iconOf(item), size: space.maxHeight * 0.36, color: Palette.textMuted),
        );
        if (artwork == null) return fallback;
        final picture = ServerPicture(
          key: ValueKey(artwork.itemId),
          image: artworkProvider(context, artwork, space.maxWidth),
          fit: item.isTvChannel ? BoxFit.contain : BoxFit.cover,
          fallback: fallback,
        );
        return item.isTvChannel
            ? Padding(padding: EdgeInsets.fromLTRB(10, 10, 10, space.maxHeight * .30), child: picture)
            : picture;
      },
    ),
  );
}

class CareButton extends StatelessWidget {
  const CareButton(this.label, this.onSelect, {super.key, this.icon, this.primary = false});

  final String label;
  final VoidCallback onSelect;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) => CareStop(
    onSelect: onSelect,
    build: (focused) => BroadButton(
      label: label,
      icon: icon == null ? null : Icon(icon),
      isFocused: focused || primary && Hands.areFingers(context),
    ),
  );
}

class CareStop extends StatefulWidget {
  const CareStop({super.key, required this.onSelect, required this.build, this.autofocus = false});

  final VoidCallback onSelect;
  final Widget Function(bool focused) build;
  final bool autofocus;

  @override
  State<CareStop> createState() => _CareStopState();
}

class _CareStopState extends State<CareStop> {
  final _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleStop(
    focusNode: _node,
    isAutofocused: widget.autofocus,
    onSelect: widget.onSelect,
    builder: (context, {required isFocused}) => widget.build(isFocused && !Hands.areFingers(context)),
  );
}
