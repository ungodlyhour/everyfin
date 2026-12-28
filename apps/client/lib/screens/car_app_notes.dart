import 'dart:async';

import 'package:flutter/widgets.dart';

import '../components/question.dart';
import '../constants.dart';
import '../i18n.dart';
import '../platform/platform.dart';
import '../scope.dart';
import 'open_page.dart';

/// Says once on a phone what nobody can know about the app for the screen of a car: in that one, that the phone has to be started
/// anew. And in a usual app that had this screen in it before, that there is an app for it by now. Never in the car.
class CarAppNotes extends StatefulWidget {
  const CarAppNotes({super.key, required this.child});

  final Widget child;

  @override
  State<CarAppNotes> createState() => _CarAppNotesState();
}

class _CarAppNotesState extends State<CarAppNotes> {
  late final Services _services = ServicesScope.of(context);
  Timer? _start;

  @override
  void initState() {
    super.initState();
    if (_services.platform.sibling != null && !_services.preferences.isCarAppExplained.value) {
      // Whoever has just signed in is about to leave. Everybody else has opened the app for something.
      _start = Timer(isCarApp ? Duration.zero : calmDelay, () => unawaited(_tell()));
    }
  }

  @override
  void dispose() {
    _start?.cancel();
    super.dispose();
  }

  bool get _isFree => mounted && (ModalRoute.isCurrentOf(context) ?? true) && SessionScope.of(context).player.isIdle;

  Future<void> _tell() async {
    final Services(:platform, :preferences) = _services;
    if (platform.isInCar) {
      // Whoever has the app for it there needs no word about that.
      preferences.isCarAppExplained.value = isCarApp;
      return;
    }

    if (!isCarApp && !await platform.sibling!.isMissed() || !_isFree) {
      return;
    }

    preferences.isCarAppExplained.value = true;
    final hasLeft = Completer<void>();
    final stop = platform.car?.state.listen(
      (state) => state.isInCar && !hasLeft.isCompleted ? hasLeft.complete() : null,
    );
    final wantsIt = await askQuestion<bool>(
      context,
      title: isCarApp ? t('car_app_restart', {'app': appTitle}) : t('car_app_apart'),
      detail: isCarApp ? null : t('car_app_apart_detail', {'app': appName}),
      answers: [if (!isCarApp) (t('car_app_get'), true), (t('ok'), false)],
      until: hasLeft.future,
    );
    stop?.call();
    if ((wantsIt ?? false) && mounted) {
      await openPage(context, carAppAddress);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
