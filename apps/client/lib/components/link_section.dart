import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'fitted_line.dart';
import 'room.dart';
import 'room_text.dart';
import 'section_column.dart';
import 'single_stop.dart';

/// Says in one quiet line that there is nothing in this place. It is no stop for a remote.
Section emptySection(BuildContext context, {required String id, required String text}) => Section(
  id: id,
  height: 48 * RoomText.growthOf(context),
  canFocus: false,
  builder: (_, {required isAutofocused}) => Padding(
    padding: Room.marginsOf(context),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(text, style: TextStyles.small),
    ),
  ),
);

/// A line that leads on from the lines above it, such as to those that are not shown there.
Section linkSection(BuildContext context, {required String id, required String text, required VoidCallback onSelect}) =>
    Section(
      id: id,
      height: 48 * RoomText.growthOf(context),
      isRow: true,
      builder: (node, {required isAutofocused}) => SingleStop(
        focusNode: node,
        onSelect: onSelect,
        builder: (context, {required isFocused}) => Container(
          padding: Room.marginsOf(context),
          alignment: AlignmentDirectional.centerStart,
          color: isFocused ? Palette.focus : Palette.clear,
          child: FittedLine(
            text,
            style: TextStyles.label.copyWith(color: isFocused ? Palette.onFocus : Palette.accent),
          ),
        ),
      ),
    );
