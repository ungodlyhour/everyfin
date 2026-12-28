import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/avatar.dart';
import '../../components/card_row.dart';
import '../../components/face.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/spoken_heading.dart';
import '../../components/step_page.dart';
import '../../i18n.dart';
import '../../input/hands.dart';
import '../../theme.dart';
import '../screen_corner.dart';

/// Everybody on this device who can be in front of it, to be ticked. For the keys it is one stop.
class PickPeople extends StatelessWidget {
  const PickPeople({
    super.key,
    required this.focusNode,
    required this.isAutofocused,
    required this.all,
    required this.chosen,
    required this.proven,
    required this.likely,
    required this.onPress,
  });

  /// Beside the title, across the room.
  static const _widest = 104.0;
  static const _narrowest = 76.0;
  static const _titleWidth = 210.0;
  static const _below = 10.0;

  final FocusNode focusNode;
  final bool isAutofocused;
  final List<Account> all;
  final List<Account> chosen;

  /// Those of them who have entered their PIN, by their IDs.
  final Set<String> proven;

  /// Who was here the last time.
  final List<Account> likely;
  final ValueChanged<Account> onPress;

  static double heightOf(BuildContext context) => Face.heightOf(context, hasDetails: false) + _below;

  bool _isChosen(Account account) => chosen.any((other) => other.id == account.id);

  /// Whoever comes here with the keys most likely wants somebody who is not ticked yet, and first of all the one who only
  /// has to enter a PIN.
  int get _first {
    final missing = likely.where((account) => !_isChosen(account)).firstOrNull;
    final index = all.indexWhere((account) => missing == null ? !_isChosen(account) : account.id == missing.id);
    return index < 0 ? 0 : index;
  }

  @override
  Widget build(BuildContext context) => StepPage.suits(context) ? _buildInHand(context) : _buildBesideTitle(context);

  /// On a low page there is no title above them, and so they stand beside what is in the corner.
  Widget _buildInHand(BuildContext context) => Row(
    children: [
      Expanded(child: _buildFaces(context)),
      if (Room.of(context).isLow) const CornerSpace.besideTitle(),
    ],
  );

  Widget _buildBesideTitle(BuildContext context) => Row(
    children: [
      SizedBox(
        width: Room.marginsOf(context).start + _titleWidth * RoomText.growthOf(context),
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: Room.marginsOf(context).start),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SpokenHeading(
                child: Text(t('picks'), style: TextStyles.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Text(t('picks_who'), style: TextStyles.small),
            ],
          ),
        ),
      ),
      Expanded(child: _buildFaces(context, margins: EdgeInsetsDirectional.zero)),
      const CornerSpace.beside(),
    ],
  );

  Widget _buildFaces(BuildContext context, {EdgeInsetsDirectional? margins}) => LayoutBuilder(
    builder: (context, room) => CardRow(
      focusNode: focusNode,
      isAutofocused: isAutofocused,
      margins: margins,
      count: all.length,
      extent: margins == null
          ? Face.widthIn(room.maxWidth, count: all.length)
          : (room.maxWidth / all.length).clamp(_narrowest, _widest),
      height: Face.heightOf(context, hasDetails: false),
      // A finger finds them all from the first one on.
      initialIndex: Hands.canTouch(context) ? 0 : _first,
      idOf: (index) => all.elementAtOrNull(index)?.id,
      onSelect: (index) => onPress(all[index]),
      builder: (context, index, {required isFocused}) {
        final account = all[index];
        return Face(
          name: account.userName,
          isLocked: account.pin != null && !_isChosen(account) && !proven.contains(account.id),
          isChosen: _isChosen(account),
          isFocused: isFocused,
          picture: Avatar(account: account, size: Face.small),
        );
      },
    ),
  );
}
