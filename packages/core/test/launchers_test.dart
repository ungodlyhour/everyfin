import 'dart:async';

import 'package:core/core.dart';
import 'package:test/test.dart';

import 'fake_launchers.dart';
import 'fakes.dart';

void main() {
  late FakeLauncherDevice device;
  late MemoryStore store;
  late Launchers launchers;

  setUp(() {
    device = FakeLauncherDevice();
    store = MemoryStore();
    launchers = Launchers(device, store);
  });

  test('only a downloaded copy on the desktop asks, and only once on the computer', () {
    expect(launchers.mayAsk, isTrue);
    device.isDevelopment = true;
    expect(launchers.mayAsk, isFalse);
    device
      ..isDevelopment = false
      ..isGameMode = true;
    expect(launchers.mayAsk, isFalse);
    device
      ..isGameMode = false
      ..isOutside = false;
    expect(launchers.mayAsk, isFalse);
    device.isOutside = true;
    launchers.noteAsked();
    expect(Launchers(device, store).mayAsk, isFalse);
  });

  test('one press puts the AppImage in place before Steam gets it, even when pressed twice', () async {
    final first = await launchers.refresh();
    expect(first.offer, LauncherAction.addSteam);
    expect(first.inMenu, LauncherAction.addMenu);
    device.wait = Completer();
    final pending = launchers.change(first.offer!);
    expect(await launchers.change(first.offer!), isFalse);
    device.wait!.complete();
    expect(await pending, isTrue);
    expect(device.steps, ['menu', 'steam', 'pictures']);
    expect(launchers.state.value!.inSteam, isNull);
    expect(launchers.state.value!.inMenu, LauncherAction.removeMenu);
    await launchers.change(LauncherAction.removeMenu);
    expect(device.steps.last, 'remove');
    expect(launchers.mayAsk, isFalse);
  });

  for (final menu in [MenuEntry.package, MenuEntry.elsewhere, MenuEntry.ours]) {
    test('Steam gets the entry already there ($menu)', () async {
      device.menu = menu;
      final now = await launchers.refresh();
      expect(now.offer, isNull);
      expect(now.inMenu, menu == MenuEntry.ours ? LauncherAction.removeMenu : null);
      await launchers.change(now.inSteam!);
      expect(device.steps, ['steam', 'pictures']);
    });
  }

  for (final menu in [MenuEntry.occupied, MenuEntry.changed]) {
    test('a different file is never replaced or sent to Steam ($menu)', () async {
      device.menu = menu;
      final now = await launchers.refresh();
      expect(now.offer, isNull);
      expect(now.inMenu, isNull);
      expect(now.inSteam, isNull);
      expect(await launchers.change(LauncherAction.addSteam), isFalse);
      expect(device.steps, isEmpty);
    });
  }

  for (final steam in [SteamEntry.unavailable, SteamEntry.flatpak, SteamEntry.unreadable, SteamEntry.complete]) {
    test('only the menu is offered with $steam', () {
      final now = LauncherState(MenuEntry.absent, steam);
      expect(now.offer, LauncherAction.addMenu);
      expect(now.inSteam, isNull);
    });
  }

  test('an entry that appeared while looking at settings only needs its pictures', () async {
    final before = await launchers.refresh();
    device.steam = SteamEntry.needsPictures;
    expect(await launchers.change(before.inSteam!), isFalse);
    expect(device.steps, isEmpty);
    final now = launchers.state.value!;
    expect(now.offer, LauncherAction.addMenu);
    expect(now.inSteam, LauncherAction.addPictures);
    await launchers.change(now.inSteam!);
    expect(device.steps, ['pictures']);
  });

  test('the menu stays when Steam does not answer', () async {
    device.wait = Completer();
    final pending = launchers.change(LauncherAction.addSteam);
    await device.started.future;
    device.wait!.completeError(TimeoutException('Steam'));
    await expectLater(pending, throwsA(isA<TimeoutException>()));
    expect(launchers.busy.value, isNull);
    expect(launchers.state.value!.menu, MenuEntry.ours);
    expect(device.steps, ['menu', 'steam']);
  });
}
