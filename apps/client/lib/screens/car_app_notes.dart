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
  const CarAppNotes({super.key, required this.isHome, required this.child});

  final bool isHome;
  final Widget child;

  @override
  State<CarAppNotes> createState() => _CarAppNotesState();
}

class _CarAppNotesState extends State<CarAppNotes> {
  late final Services _services = ServicesScope.of(context);
  Timer? _start;
  VoidCallback? _stop;

  @override
  void initState() {
    super.initState();
    final Services(:platform, :preferences) = _services;
    if (platform.sibling == null || preferences.isCarAppExplained.value) {
      return;
    }
    if (isCarApp || preferences.needsCarAppNote.value) {
      _wait(isCarApp ? Duration.zero : calmDelay);
    } else {
      _stop = preferences.needsCarAppNote.listen((needed) => needed ? _wait() : null);
    }
  }

  void _wait([Duration delay = calmDelay]) => _start = Timer(delay, () => unawaited(_tell()));

  @override
  void dispose() {
    _stop?.call();
    _start?.cancel();
    super.dispose();
  }

  bool get _isFree =>
      widget.isHome &&
      (ModalRoute.isCurrentOf(context) ?? true) &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed &&
      !SessionScope.of(context).isAnythingOn;

  Future<void> _tell() async {
    final Services(:platform, :preferences) = _services;
    if (isCarApp && platform.isInCar) {
      // Whoever has the app for it there needs no word about that.
      preferences.isCarAppExplained.value = true;
      return;
    }

    if (platform.isInCar || !_isFree) {
      return _wait();
    }

    final hasLeft = Completer<void>();
    final stop = platform.car?.state.listen(
      (state) => state.isInCar && !hasLeft.isCompleted ? hasLeft.complete() : null,
    );
    final answer = askQuestion<bool>(
      context,
      title: isCarApp ? t('car_app_restart', {'app': appTitle}) : t('car_app_apart'),
      detail: isCarApp ? null : t('car_app_apart_detail', {'app': appName}),
      answers: [if (!isCarApp) (t('car_app_get'), true), (t('ok'), false)],
      until: hasLeft.future,
    );
    preferences.isCarAppExplained.value = true;
    preferences.needsCarAppNote.value = false;
    final wantsIt = await answer;
    stop?.call();
    if ((wantsIt ?? false) && mounted) {
      await openPage(context, carAppAddress);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
