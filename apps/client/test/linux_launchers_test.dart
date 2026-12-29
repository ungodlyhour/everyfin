@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:client/i18n.dart';
import 'package:client/platform/linux/linux_launchers.dart';
import 'package:client/platform/linux/steam_shortcuts.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';

// Two entries by hand, including a tag with the name we are looking for. The number has its high bit set.
Uint8List _shortcuts({String name = 'Everyfin', String exe = '"elsewhere"', String first = 'Another'}) =>
    Uint8List.fromList(
      ('\x00shortcuts\x00'
              '\x000\x00'
              '\x02appid\x00\x63\x00\x00\x00'
              '\x01AppName\x00$first\x00'
              '\x00tags\x00\x010\x00Everyfin\x00\x08\x08'
              '\x001\x00'
              '\x01appname\x00$name\x00'
              '\x01Exe\x00$exe\x00'
              '\x02AppID\x00\x01\x00\x00\x80'
              '\x02LastPlayTime\x00\x08\x00\x01\x08'
              '\x00tags\x00\x08\x08\x08\x08')
          .codeUnits,
    );

void main() {
  test('the number comes from the entry with the name or the program, never a tag', () {
    expect(findSteamShortcut(_shortcuts()), 2147483649);
    expect(findSteamShortcut(_shortcuts(name: 'Other')), isNull);
    expect(findSteamShortcut(_shortcuts(name: 'Films', exe: '"/A folder/Everyfin.AppImage"')), 2147483649);
    expect(findSteamShortcut(_shortcuts(name: 'Everyfin (deck)', exe: '"/opt/deck/everyfin"')), isNull);
  });

  test('a half-written list never invites a second entry', () {
    final bytes = _shortcuts();
    for (var end = 0; end < bytes.length - 1; end++) {
      expect(() => findSteamShortcut(Uint8List.sublistView(bytes, 0, end)), throwsFormatException);
    }
    expect(() => findSteamShortcut(_shortcuts()..[11] = 100), throwsFormatException);
    expect(() => findSteamShortcut(_shortcuts()..[11] = 8), throwsFormatException);
    expect(findSteamShortcut(Uint8List.sublistView(bytes, 0, bytes.length - 1)), 2147483649);
    expect(() => findSteamShortcut(_shortcuts()..last = 1), throwsFormatException);
    expect(() => findSteamShortcut(Uint8List.fromList([...bytes, 8])), throwsFormatException);
  });

  group('on a desktop', () {
    late Directory folder;
    late String home, bundle, data, config;
    late File image, installed, entry, marker, shortcuts;
    late Map<String, String> env;
    late List<(String, String)> requests;
    late LinuxLaunchers device;
    late Launchers launchers;
    late int turns;
    late bool answers;

    File put(String path, [String text = '']) => File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    const imageBytes = [127, 69, 76, 70, 2, 1, 1, 0, 65, 73, 2, 5];

    void Function(int)? onTurn;
    late Uint8List answer;

    void restart() {
      device = LinuxLaunchers(
        environment: env,
        executable: '$bundle/everyfin',
        marker: marker.path,
        start: (command, uri) async {
          expect(marker.lengthSync(), 0);
          requests.add((command, uri));
        },
        wait: (duration) async {
          expect(duration, const Duration(milliseconds: 500));
          turns++;
          onTurn?.call(turns);
          if (!answers) return;
          if (turns == 2) put(shortcuts.path, 'writing');
          if (turns == 3) shortcuts.writeAsBytesSync(answer);
        },
      );
      launchers = Launchers(device, MemoryStore());
    }

    void nativeSteam() => Link('$home/bin/steam').createSync('/bin/true', recursive: true);

    void handler(String desktop) {
      Link('$home/bin/xdg-open').createSync('/bin/true', recursive: true);
      final query = put('$home/bin/xdg-mime', '#!/bin/sh\necho "$desktop"\n');
      expect(Process.runSync('chmod', ['700', query.path]).exitCode, 0);
    }

    setUp(() {
      folder = Directory.systemTemp.createTempSync('launchers');
      home = '${folder.path}/A home';
      data = '$home/.local/share';
      bundle = '${folder.path}/mount/usr';
      config = '$data/Steam/userdata/23/config';
      shortcuts = File('$config/shortcuts.vdf');
      image = put('$home/Downloads/download.AppImage')..writeAsBytesSync(imageBytes);
      installed = File('$home/Applications/Everyfin.AppImage');
      entry = File('$data/applications/org.everyfin.desktop');
      marker = File('${folder.path}/marker');
      put('$bundle/everyfin');
      put(
        '$bundle/share/applications/org.everyfin.desktop',
        File('linux/everyfin.desktop.in')
            .readAsStringSync()
            .replaceAll('@APPLICATION_NAME@', 'Everyfin')
            .replaceAll('@APPLICATION_ID@', 'org.everyfin'),
      );
      put('$bundle/share/icons/hicolor/scalable/apps/org.everyfin.svg', 'icon');
      for (final name in ['portrait', 'landscape', 'hero', 'logo', 'icon']) {
        put('$bundle/share/everyfin/steam/$name.png', name);
      }
      env = {
        'HOME': home,
        'APPDIR': '${folder.path}/mount',
        'APPIMAGE': image.path,
        'PATH': '$home/bin',
        'XDG_DATA_DIRS': '${folder.path}/system',
      };
      requests = [];
      turns = 0;
      answers = true;
      onTurn = null;
      answer = _shortcuts();
      restart();
    });

    tearDown(() => folder.deleteSync(recursive: true));

    test('the desktop opens the lasting executable, and removing it leaves the file', () async {
      expect((await launchers.refresh()).steam, SteamEntry.unavailable);
      await launchers.change(LauncherAction.addMenu);
      expect(image.readAsBytesSync(), imageBytes);
      expect(device.isOutside, isFalse);
      expect(installed.readAsBytesSync(), imageBytes);
      expect(installed.statSync().mode & 64, isNot(0));
      expect(
        entry.readAsLinesSync(),
        containsAll(['Exec="${installed.path}" %u', 'StartupWMClass=org.everyfin', 'Icon=org.everyfin']),
      );
      final svg = File('$data/icons/hicolor/scalable/apps/org.everyfin.svg');
      final png = File('$data/icons/hicolor/512x512/apps/org.everyfin.png');
      expect(svg.readAsStringSync(), 'icon');
      expect(png.readAsStringSync(), 'icon');
      await launchers.change(LauncherAction.removeMenu);
      expect([entry, svg, png].where((file) => file.existsSync()), isEmpty);
      expect(installed.readAsBytesSync(), imageBytes);
      await launchers.change(LauncherAction.addMenu);
      expect(entry.existsSync(), isTrue);
    });

    test('the runner decides Game Mode, even with the Steam flag off', () {
      env['SteamGamepadUI'] = '0';
      thisDevice = DeviceKind.console;
      addTearDown(() => thisDevice = DeviceKind.other);
      expect(device.isGameMode, isTrue);
      thisDevice = DeviceKind.computer;
      env['SteamGamepadUI'] = '1';
      expect(device.isGameMode, isFalse);
    });

    test('both identical icons already there stay, including a link', () async {
      final svg = put('$data/icons/hicolor/scalable/apps/org.everyfin.svg', 'icon');
      final png = Link('$data/icons/hicolor/512x512/apps/org.everyfin.png')..createSync(svg.path, recursive: true);
      await launchers.change(LauncherAction.addMenu);
      await launchers.change(LauncherAction.removeMenu);
      expect(svg.existsSync(), isTrue);
      expect(png.existsSync(), isTrue);
    });

    test('after a restart only the icon still ours is removed', () async {
      await launchers.change(LauncherAction.addMenu);
      final svg = File('$data/icons/hicolor/scalable/apps/org.everyfin.svg');
      final png = File('$data/icons/hicolor/512x512/apps/org.everyfin.png');
      put('$home/other', 'icon').renameSync(svg.path);
      env['APPIMAGE'] = installed.path;
      restart();
      expect(await launchers.change(LauncherAction.removeMenu), isTrue);
      expect(svg.existsSync(), isTrue);
      expect(png.existsSync(), isFalse);
    });

    Future<bool> addWhileWriting(File target, void Function() arrive) => IOOverrides.runZoned(
      () => launchers.change(LauncherAction.addMenu),
      createFile: (path) => Zone.root.run(() {
        if (path.startsWith('${target.parent.path}/.everyfin-') && path.endsWith('/new')) arrive();
        return File(path);
      }),
    );

    test('a file that takes the final name while the copy is being made wins', () async {
      final action = addWhileWriting(installed, () => put(installed.path, 'other'));
      await expectLater(action, throwsA(isA<FileSystemException>()));
      expect(installed.readAsStringSync(), 'other');
      expect(installed.parent.listSync(), hasLength(1));
      expect(image.readAsBytesSync(), imageBytes);
      expect(entry.existsSync(), isFalse);
    });

    test('a competing entry and its replacement icon survive a failed install', () async {
      final svg = File('$data/icons/hicolor/scalable/apps/org.everyfin.svg');
      final action = addWhileWriting(entry, () {
        put(entry.path, 'other');
        put('$home/other', 'new').renameSync(svg.path);
      });
      await expectLater(action, throwsA(isA<FileSystemException>()));
      expect(entry.readAsStringSync(), 'other');
      expect(svg.readAsStringSync(), 'new');
      expect(Directory('$data/icons').listSync(recursive: true).whereType<File>(), hasLength(1));
      expect(installed.existsSync(), isFalse);
      expect(image.readAsBytesSync(), imageBytes);
    });

    test('a failed desktop entry leaves neither a new executable nor icons behind', () async {
      Directory(entry.path).createSync(recursive: true);
      await expectLater(launchers.change(LauncherAction.addMenu), throwsA(isA<FileSystemException>()));
      expect(image.readAsBytesSync(), imageBytes);
      expect(installed.existsSync(), isFalse);
      expect(Directory('$data/icons').listSync(recursive: true).whereType<File>(), isEmpty);
      expect(Directory(entry.path).existsSync(), isTrue);
    });

    test('another valid AppImage replacing the download while the app is open is left alone', () async {
      final bytes = [...imageBytes]..last = 3;
      final other = put('$home/other')..writeAsBytesSync(bytes);
      other.renameSync(image.path);
      expect(await launchers.change(LauncherAction.addMenu), isFalse);
      expect(launchers.state.value!.menu, MenuEntry.changed);
      expect(entry.existsSync(), isFalse);
      expect(installed.existsSync(), isFalse);
      expect(image.readAsBytesSync(), bytes);
    });

    test('profiles left over after uninstalling Steam do not invite anyone to add it', () async {
      put(shortcuts.path)..writeAsBytesSync(_shortcuts(name: 'Other'));
      put('$home/bin/steam');
      expect((await launchers.refresh()).steam, SteamEntry.unavailable);
    });

    test('a new download beside a package leaves its entry and the download alone', () async {
      final package = put('${folder.path}/system/applications/org.everyfin.desktop');
      nativeSteam();
      expect((await launchers.refresh()).menu, MenuEntry.elsewhere);
      await launchers.change(LauncherAction.addSteam);
      expect(requests.single.$2, endsWith(Uri.encodeComponent(package.path)));
      expect(image.existsSync(), isTrue);
      expect(entry.existsSync(), isFalse);
    });

    test('an inherited AppImage address does not make another program an AppImage', () async {
      env['APPDIR'] = home;
      restart();
      expect(device.isOutside, isFalse);
      expect((await launchers.refresh()).menu, MenuEntry.package);
    });

    test('an unrelated file at the old download address stays put', () async {
      image.writeAsStringSync('not an AppImage');
      await launchers.change(LauncherAction.addMenu);
      expect(image.existsSync(), isTrue);
      expect(entry.existsSync(), isFalse);
    });

    test('another copy is never replaced', () async {
      put(installed.path, 'first');
      await launchers.change(LauncherAction.addMenu);
      expect(launchers.state.value!.menu, MenuEntry.occupied);
      expect(installed.readAsStringSync(), 'first');
      expect(image.existsSync(), isTrue);
    });

    test('an entry from Gear Lever stays the only one', () async {
      final gear = put('$data/applications/gearlever_everyfin.desktop', '[Desktop Entry]\nName=Everyfin\n');
      expect((await launchers.refresh()).menu, MenuEntry.elsewhere);
      await launchers.change(LauncherAction.addMenu);
      await launchers.change(LauncherAction.removeMenu);
      expect(entry.existsSync(), isFalse);
      expect(gear.existsSync(), isTrue);
      expect(image.existsSync(), isTrue);
    });

    test('a package supplies the entry for the address opener', () async {
      env.remove('APPIMAGE');
      restart();
      put(entry.path);
      final package = put('${folder.path}/system/applications/org.everyfin.desktop');
      handler('steam.desktop');
      await launchers.change(LauncherAction.addSteam);
      expect(requests, [('$home/bin/xdg-open', 'steam://addnonsteamgame/${Uri.encodeComponent(package.path)}')]);
      expect(entry.lengthSync(), 0);
      expect(launchers.state.value!.steam, SteamEntry.complete);
    });

    test('a registered Steam handler is needed for the desktop opener', () async {
      handler('');
      put('$data/applications/steam.desktop');
      expect((await launchers.refresh()).steam, SteamEntry.unavailable);
    });

    test('a Flatpak handler alone also explains why Steam cannot open the app', () async {
      handler('com.valvesoftware.Steam.desktop');
      expect((await launchers.refresh()).steam, SteamEntry.flatpak);
      expect(requests, isEmpty);
    });

    test('a shortcut that uses the download still opens it after adding the menu', () async {
      nativeSteam();
      final address = '$home/Downloads/everyfin-x86_64.AppImage';
      image.renameSync(address);
      env['APPIMAGE'] = address;
      restart();
      put(shortcuts.path)..writeAsBytesSync(_shortcuts(name: 'Films', exe: '"$address"'));
      expect((await launchers.refresh()).steam, SteamEntry.needsPictures);
      await launchers.change(LauncherAction.addMenu);
      expect(File(address).readAsBytesSync(), imageBytes);
      expect(requests, isEmpty);
    });

    test('an older shortcut in a newly active profile cannot answer for the first one', () async {
      nativeSteam();
      final other = '$data/Steam/userdata/17/config';
      put('$other/shortcuts.vdf')
        ..writeAsBytesSync(_shortcuts())
        ..setLastModifiedSync(DateTime.utc(2020));
      put('$config/localconfig.vdf');
      onTurn = (turn) {
        if (turn == 1) put('$other/localconfig.vdf').setLastModifiedSync(DateTime.utc(2099));
      };
      expect(await launchers.change(LauncherAction.addSteam), isTrue);
      expect(turns, 3);
      expect(Directory('$other/grid').existsSync(), isFalse);
      expect(Directory('$config/grid').listSync(), hasLength(5));
      expect(launchers.state.value!.steam, SteamEntry.complete);
      expect((await launchers.refresh()).steam, SteamEntry.needsPictures);
    });

    test('a second build has its own entry, artwork and AppImage beside the release', () async {
      nativeSteam();
      const id = 'org.everyfin.deck';
      const name = 'Everyfin (deck)';
      final template = File('$bundle/share/applications/org.everyfin.desktop');
      final text = template.readAsStringSync();
      template
          .renameSync('$bundle/share/applications/$id.desktop')
          .writeAsStringSync(text.replaceAll('org.everyfin', id).replaceFirst('Name=Everyfin', 'Name=$name'));
      File(
        '$bundle/share/icons/hicolor/scalable/apps/org.everyfin.svg',
      ).renameSync('$bundle/share/icons/hicolor/scalable/apps/$id.svg');
      put(entry.path, 'Name=Everyfin\nStartupWMClass=org.everyfin');
      put(installed.path, 'release');
      put(shortcuts.path)..writeAsBytesSync(_shortcuts(first: 'Everyfin', name: 'Other'));
      final cover = put('$config/grid/99p.png', 'release');
      answer = _shortcuts(first: 'Everyfin', name: name);
      restart();
      final desktop = File('$data/applications/$id.desktop');
      final app = File('$home/Applications/Everyfin-deck.AppImage');
      expect(await launchers.change(LauncherAction.addSteam), isTrue);
      expect(app.readAsBytesSync(), imageBytes);
      expect(desktop.readAsLinesSync(), containsAll(['Name=$name', 'Exec="${app.path}" %u', 'Icon=$id']));
      expect(requests.single.$2, endsWith(Uri.encodeComponent(desktop.path)));
      expect(File('$data/icons/hicolor/scalable/apps/$id.svg').existsSync(), isTrue);
      expect(
        Directory('$config/grid').listSync().where((file) => file.path.startsWith('$config/grid/2147483649')),
        hasLength(5),
      );
      expect(cover.readAsStringSync(), 'release');
      await launchers.change(LauncherAction.removeMenu);
      expect(desktop.existsSync(), isFalse);
      expect(installed.readAsStringSync(), 'release');
      expect(entry.readAsStringSync(), startsWith('Name=Everyfin'));
    });

    test('only the recently used profile gets its missing pictures', () async {
      nativeSteam();
      final older = '${shortcuts.parent.parent.parent.path}/17/config';
      put('$older/shortcuts.vdf')
        ..writeAsBytesSync(_shortcuts())
        ..setLastModifiedSync(DateTime.utc(2020));
      put(shortcuts.path)..writeAsBytesSync(_shortcuts());
      await launchers.change(LauncherAction.addPictures);
      expect(Directory('$older/grid').existsSync(), isFalse);
      expect(Directory('$config/grid').listSync(), hasLength(5));
      expect(requests, isEmpty);
    });

    test('a link in place of the empty file is left alone', () async {
      nativeSteam();
      final other = put('${folder.path}/other', 'kept');
      Link(marker.path).createSync(other.path);
      await expectLater(launchers.change(LauncherAction.addSteam), throwsA(isA<FileSystemException>()));
      expect(other.readAsStringSync(), 'kept');
      expect(requests, isEmpty);
    });

    test('Steam gets the menu path once, and only missing pictures are added to its number', () async {
      nativeSteam();
      await launchers.change(LauncherAction.addSteam);
      expect(entry.existsSync(), isTrue);
      expect(requests, [('$home/bin/steam', 'steam://addnonsteamgame/${Uri.encodeComponent(entry.path)}')]);
      expect(requests.single.$2, contains('%2FA%20home%2F'));
      expect(turns, 3);
      expect(launchers.state.value!.steam, SteamEntry.complete);
      final base = '$config/grid/2147483649';
      for (final (suffix, name) in [
        ('p', 'portrait'),
        ('', 'landscape'),
        ('_hero', 'hero'),
        ('_logo', 'logo'),
        ('_icon', 'icon'),
      ]) {
        expect(File('$base$suffix.png').readAsStringSync(), name);
      }
      put('$base.png', 'mine');
      File('${base}p.png').deleteSync();
      expect((await launchers.refresh()).steam, SteamEntry.needsPictures);
      await launchers.change(LauncherAction.addPictures);
      await launchers.change(LauncherAction.addSteam);
      expect(requests, hasLength(1));
      expect(File('$base.png').readAsStringSync(), 'mine');
      expect(File('${base}p.png').readAsStringSync(), 'portrait');
      expect(shortcuts.readAsBytesSync(), _shortcuts());
    });

    test('nothing opens a Flatpak Steam', () async {
      put('$data/applications/com.valvesoftware.Steam.desktop');
      await launchers.change(LauncherAction.addSteam);
      expect(launchers.state.value!.steam, SteamEntry.flatpak);
      expect(requests, isEmpty);
      expect(marker.existsSync(), isFalse);
    });

    test('an unreadable shortcut file stays untouched', () async {
      nativeSteam();
      put(shortcuts.path, 'unreadable');
      await launchers.change(LauncherAction.addSteam);
      expect(launchers.state.value!.steam, SteamEntry.unreadable);
      expect(requests, isEmpty);
      expect(shortcuts.readAsStringSync(), 'unreadable');
    });

    test('waiting stops even if Steam never writes anything', () async {
      answers = false;
      nativeSteam();
      await expectLater(launchers.change(LauncherAction.addSteam), throwsA(isA<TimeoutException>()));
      expect(turns, 20);
      expect(shortcuts.existsSync(), isFalse);
      expect(entry.existsSync(), isTrue);
    });
  });
}
