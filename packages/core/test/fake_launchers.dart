import 'dart:async';

import 'package:core/core.dart';

class FakeLauncherDevice implements LauncherDevice {
  @override
  bool isOutside = true;
  @override
  bool isGameMode = false;
  @override
  bool isDevelopment = false;

  var menu = MenuEntry.absent;
  var steam = SteamEntry.absent;
  final steps = <String>[];
  Completer<void>? wait;
  final started = Completer<void>();

  @override
  Future<LauncherState> inspect({bool keepProfile = false}) async => LauncherState(menu, steam);

  @override
  Future<void> addMenu() async {
    steps.add('menu');
    menu = MenuEntry.ours;
  }

  @override
  Future<void> removeMenu() async {
    steps.add('remove');
    menu = MenuEntry.absent;
  }

  @override
  Future<void> addSteam({required bool picturesOnly}) async {
    if (!picturesOnly) {
      steps.add('steam');
      started.complete();
      await wait?.future;
    }
    steps.add('pictures');
    steam = SteamEntry.complete;
  }
}
