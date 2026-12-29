import 'observable.dart';
import 'ports.dart';
import 'preferences.dart';

/// Only an entry put there by this app is ours to remove.
enum MenuEntry { package, absent, ours, elsewhere, occupied, changed }

enum SteamEntry { unavailable, flatpak, absent, unreadable, needsPictures, complete }

enum LauncherAction { addMenu, removeMenu, addSteam, addPictures }

class LauncherState {
  const LauncherState(this.menu, this.steam);

  final MenuEntry menu;
  final SteamEntry steam;

  LauncherAction? get inMenu => switch (menu) {
    MenuEntry.absent => LauncherAction.addMenu,
    MenuEntry.ours => LauncherAction.removeMenu,
    _ => null,
  };

  LauncherAction? get inSteam => switch (steam) {
    SteamEntry.absent when menu != MenuEntry.occupied && menu != MenuEntry.changed => LauncherAction.addSteam,
    SteamEntry.needsPictures => LauncherAction.addPictures,
    _ => null,
  };

  LauncherAction? get offer => switch (menu) {
    MenuEntry.absent => inSteam == LauncherAction.addSteam ? LauncherAction.addSteam : LauncherAction.addMenu,
    _ => null,
  };
}

abstract interface class LauncherDevice {
  bool get isOutside;
  bool get isGameMode;
  bool get isDevelopment;

  Future<LauncherState> inspect({bool keepProfile = false});
  Future<void> addMenu();
  Future<void> removeMenu();
  Future<void> addSteam({required bool picturesOnly});
}

/// Shared by the first question and the settings, also while Steam is still taking its time.
class Launchers {
  Launchers(this._device, KeyValueStore store) : _asked = Setting.flag(store, 'asked_launchers', initial: false);

  final LauncherDevice _device;
  final Setting<bool> _asked;
  final busy = Observable<LauncherAction?>(null);
  final state = Observable<LauncherState?>(null);

  bool get mayAsk => !_asked.value && !_device.isDevelopment && !_device.isGameMode && _device.isOutside;

  void noteAsked() => _asked.value = true;

  Future<LauncherState> refresh() async => state.value = await _device.inspect(keepProfile: busy.value != null);

  Future<bool> change(LauncherAction action) async {
    if (busy.value != null) return false;
    busy.value = action;
    try {
      // Steam or a package may have changed the entry since the page opened.
      final now = await _device.inspect();
      state.value = now;
      if (now.inMenu != action && now.inSteam != action) return false;
      noteAsked();
      switch (action) {
        case LauncherAction.addMenu:
          await _device.addMenu();
        case LauncherAction.removeMenu:
          await _device.removeMenu();
        case LauncherAction.addSteam:
          if (now.menu == MenuEntry.absent) await _device.addMenu();
          await _device.addSteam(picturesOnly: false);
        case LauncherAction.addPictures:
          await _device.addSteam(picturesOnly: true);
      }
    } finally {
      await refresh().whenComplete(() => busy.value = null);
    }
    final result = state.value!;
    return switch (action) {
      LauncherAction.addMenu => result.menu == MenuEntry.ours,
      LauncherAction.removeMenu => result.menu != MenuEntry.ours,
      LauncherAction.addSteam || LauncherAction.addPictures => result.steam == SteamEntry.complete,
    };
  }
}
