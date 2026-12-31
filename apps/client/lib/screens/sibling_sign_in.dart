import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../components/button_row.dart';
import '../components/dialog.dart';
import '../constants.dart';
import '../i18n.dart';
import '../icons.dart';
import '../platform/platform.dart';
import '../scope.dart';

/// In the app for the screen of a car, finds the button that has the usual one on the same phone let people in here. There is none
/// where that is not on the phone, nor on the screen of the car: it would open there, and nobody types a PIN before others.
class SiblingFinder extends StatefulWidget {
  const SiblingFinder({super.key, this.isMain = false, required this.builder});

  /// Whether nothing else on the page matters as much.
  final bool isMain;
  final Widget Function(BuildContext context, RowAction? action) builder;

  @override
  State<SiblingFinder> createState() => _SiblingFinderState();
}

class _SiblingFinderState extends State<SiblingFinder> {
  late final ClientPlatform _platform = ServicesScope.of(context).platform;
  late final List<void Function()> _stops;
  SiblingState _found = SiblingState.none;

  @override
  void initState() {
    super.initState();
    // Somebody may install it meanwhile, or its new version.
    final back = AppLifecycleListener(onResume: () => unawaited(_find()));
    _stops = [back.dispose, ?_platform.car?.state.listen((_) => setState(() {}))];
    unawaited(_find());
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    super.dispose();
  }

  Future<void> _find() async {
    final found = isCarApp ? await _platform.sibling?.find() : null;
    if (mounted && found != null && found != _found) {
      setState(() => _found = found);
    }
  }

  Future<void> _ask() async {
    final Services(:accounts, :identity) = ServicesScope.of(context);
    // Whoever comes back from there is the one who went.
    accounts.sendAway();
    if (await _platform.sibling!.say(EntryQuestion(identity).toText())) {
      return;
    }

    accounts.keepHere();
    if (mounted) {
      await tell(context, title: t('sibling_old', {'app': appName}), detail: t('sibling_old_detail', {'app': appName}));
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    _found == SiblingState.none || _platform.isInCar
        ? null
        : RowAction(
            id: 'sibling',
            label: t('sibling_sign_in', {'app': appName}),
            detail: t('sibling_sign_in_detail', {'app': appName}),
            icon: AppIcons.phone,
            isMain: widget.isMain,
            onSelect: () => unawaited(_ask()),
          ),
  );
}
