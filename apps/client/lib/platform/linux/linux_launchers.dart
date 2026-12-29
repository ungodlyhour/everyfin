import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import '../../constants.dart';
import '../../i18n.dart';
import '../shared/c_library.dart';
import '../shared/computer.dart';
import 'steam_shortcuts.dart';

part 'launcher_files.dart';
part 'linux_installer.dart';

/// The installed Linux bundle and the desktop of the person running it.
class LinuxLaunchers implements LauncherDevice {
  LinuxLaunchers({
    Map<String, String>? environment,
    String? executable,
    this.mounts = '/proc/self/mounts',
    this.marker = '/tmp/addnonsteamgamefile',
    this.start = _start,
    this.wait = Future<void>.delayed,
  }) : _env = environment ?? Platform.environment,
       _program = File(executable ?? Platform.resolvedExecutable) {
    // Capture the file at start, before anybody opens Settings. Another app can inherit an AppImage's environment.
    final path = _env['APPIMAGE'];
    final mount = _env['APPDIR'];
    if (path != null && path.startsWith('/') && mount != null && _program.path == '$mount/usr/everyfin') {
      _image = File(path);
      _original = _stamp(_image!);
      if (_original != null) _running = (image: _image!, stamp: _original!);
    }
  }

  final Map<String, String> _env;
  final File _program;
  final String mounts;
  final String marker;
  final Future<void> Function(String, String) start;
  final Future<void> Function(Duration) wait;

  static const _owned = 'X-Everyfin-AppImage=true';
  late final _home = _env['HOME'] ?? (throw const FileSystemException('No home directory'));
  late final _data = _folder('XDG_DATA_HOME', '$_home/.local/share');
  late final _system = _folder('XDG_DATA_DIRS', '/usr/local/share:/usr/share').split(':');
  late final _bundle = '${_program.parent.path}/share';
  late final _pictures = '$_bundle/everyfin/steam';
  late final _app = _readEntry();
  late final _installed = File('$_home/Applications/${_app.image}');
  late final _entry = File('$_data/applications/${_app.id}.desktop');
  File? _image;
  _Stamp? _original;
  // Adding a menu entry changes the file to copy from, never the one AppRun started.
  ({File image, _Stamp stamp})? _running;

  String _folder(String key, String fallback) => switch (_env[key]) {
    final String path when path.startsWith('/') => path,
    _ => fallback,
  };

  /// A build beside the release has a name and a window ID of its own.
  ({String id, String name, String image, String template}) _readEntry() {
    final entries = Directory(
      '$_bundle/applications',
    ).listSync().whereType<File>().where((file) => file.path.endsWith('.desktop'));
    if (entries.length != 1) throw const FormatException('Expected one desktop entry');
    final file = entries.single;
    final template = file.readAsStringSync();
    final id = file.uri.pathSegments.last.replaceFirst(RegExp(r'\.desktop$'), '');
    final name = RegExp(r'^Name=(.+)$', multiLine: true).firstMatch(template)?.group(1);
    if (name == null || !template.contains('Exec=everyfin ') || !template.split('\n').contains('Icon=$id')) {
      throw const FormatException('Invalid bundled desktop entry');
    }
    final suffix = id == 'org.everyfin' ? '' : '-${id.replaceFirst('org.everyfin.', '')}';
    return (id: id, name: name, image: 'Everyfin$suffix.AppImage', template: template);
  }

  @override
  bool get isDevelopment => !kReleaseMode || devBridgeUrl.isNotEmpty;

  @override
  bool get isGameMode => thisDevice == DeviceKind.console;

  @override
  bool get isOutside =>
      _image != null && (_image!.parent.path != '$_home/Applications' || _image!.path != _installed.path);

  Future<bool> _isImage(File file) async {
    if (_original == null || _stamp(file) != _original) return false;
    return _hasMark(file);
  }

  static Future<bool> _hasMark(File file) async {
    final header = await file.openRead(0, 11).expand((bytes) => bytes).toList();
    return switch (header) {
      [127, 69, 76, 70, _, _, _, _, 65, 73, 2] => true,
      _ => false,
    };
  }

  @override
  Future<LauncherState> inspect({bool keepProfile = false}) async {
    final menu = switch (_image) {
      null => MenuEntry.package,
      final image when await _isImage(image) => (await _menu()).status,
      _ => MenuEntry.changed,
    };
    return LauncherState(menu, await _steamStatus(keepProfile));
  }

  Future<({MenuEntry status, File? file})> _menu() async {
    for (final share in [_data, ..._system]) {
      final apps = Directory('$share/applications');
      if (!await apps.exists()) continue;
      final exact = File('${apps.path}/${_app.id}.desktop');
      if (await exact.exists()) {
        final ours = exact.path == _entry.path && _stamp(exact) != null && (await exact.readAsLines()).contains(_owned);
        return (status: ours ? MenuEntry.ours : MenuEntry.elsewhere, file: exact);
      }
      // Gear Lever and other AppImage managers choose their own desktop IDs.
      await for (final file in apps.list()) {
        if (file is! File || !file.path.endsWith('.desktop')) continue;
        final name = file.uri.pathSegments.last.toLowerCase();
        if (!name.contains('everyfin') && !name.contains('gearlever') && !name.startsWith('appimagekit')) continue;
        final lines = await file.readAsLines();
        if (lines.contains('Name=${_app.name}') || lines.contains('StartupWMClass=${_app.id}')) {
          return (status: MenuEntry.elsewhere, file: file);
        }
      }
    }
    final occupied =
        isOutside && await FileSystemEntity.type(_installed.path, followLinks: false) != FileSystemEntityType.notFound;
    return (status: occupied ? MenuEntry.occupied : MenuEntry.absent, file: null);
  }

  Future<void> _copyImage(File staged) async {
    final image = _image!;
    if (!await _isImage(image)) throw const FileSystemException('AppImage changed');
    await image.copy(staged.path);
    if (await staged.length() != _original!.size || _stamp(image) != _original) {
      throw const FileSystemException('AppImage changed while copying');
    }
    _makeExecutable(staged);
  }

  Map<File, File> get _icons {
    final icons = 'icons/hicolor/scalable/apps/${_app.id}.svg';
    return {
      File('$_data/$icons'): File('$_bundle/$icons'),
      File('$_data/icons/hicolor/512x512/apps/${_app.id}.png'): File('$_pictures/icon.png'),
    };
  }

  String _iconMark(File icon, _Stamp stamp) =>
      'X-Everyfin-Icon-${icon.path.split('.').last}=${stamp.file}:${stamp.size}:${stamp.changed}';

  @override
  Future<void> addMenu() async {
    if ((await _menu()).status != MenuEntry.absent) return;
    // Desktop entries unescape the value once before interpreting the quoted command.
    final path = _installed.path
        .replaceAllMapped(RegExp(r'["`$\\]'), (m) => '\\${m[0]}')
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '%%');
    if (path.contains(RegExp(r'[\r\n=]'))) throw const FormatException('Invalid desktop path');
    final entry = _app.template.replaceFirst('Exec=everyfin ', 'Exec="$path" ');
    final made = <File, _Stamp>{};
    try {
      if (isOutside) made[_installed] = await _publish(_installed, _copyImage);
      final marks = <String>[_owned];
      for (final icon in _icons.entries) {
        if (await _copyMissing(icon.value, icon.key) case final stamp?) {
          made[icon.key] = stamp;
          marks.add(_iconMark(icon.key, stamp));
        }
      }
      await _publish(_entry, (file) => file.writeAsString('$entry\n${marks.join('\n')}\n'));
      if (isOutside) {
        _image = _installed;
        _original = made[_installed];
      }
    } on Exception {
      for (final item in made.entries) {
        try {
          if (_stamp(item.key) == item.value) item.key.deleteSync();
        } on FileSystemException {
          // Still try to remove the other files and report the original failure.
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> removeMenu() async {
    final entry = _stamp(_entry);
    if (entry == null) return;
    final lines = await _entry.readAsLines();
    if (!lines.contains(_owned) || _stamp(_entry) != entry) return;
    for (final icon in _icons.keys) {
      final stamp = _stamp(icon);
      if (stamp != null && lines.contains(_iconMark(icon, stamp))) icon.deleteSync();
    }
    _entry.deleteSync();
  }

  Future<String?> _which(String program) async {
    for (final path in (_env['PATH'] ?? '').split(':')) {
      if (!path.startsWith('/')) continue;
      final file = File('$path/$program');
      if (await file.exists() && withText(file.path, (name) => _access(name, _mayRun)) == 0) return file.path;
    }
    return null;
  }

  Future<Directory?> _users() async {
    for (final root in [
      '$_home/.steam/steam',
      '$_data/Steam',
      '$_home/.steam/root',
      '$_home/.steam/debian-installation',
    ]) {
      final users = Directory('$root/userdata');
      if (await users.exists()) return users;
    }
    return null;
  }

  String? _profile;
  String? _command;

  Future<SteamEntry> _steamStatus(bool keepProfile) async {
    _command = await _which('steam');
    if (_command == null) {
      const flatpak = 'com.valvesoftware.Steam';
      if (await Directory('$_home/.var/app/$flatpak').exists()) return SteamEntry.flatpak;
      for (final share in [_data, ..._system]) {
        if (await File('$share/applications/$flatpak.desktop').exists() ||
            await Directory('$share/flatpak/app/$flatpak').exists()) {
          return SteamEntry.flatpak;
        }
      }
      final query = await _which('xdg-mime');
      final opener = await _which('xdg-open');
      if (query == null || opener == null) return SteamEntry.unavailable;
      final ProcessResult answer;
      try {
        answer = await Process.run(query, ['query', 'default', 'x-scheme-handler/steam']);
      } on ProcessException {
        return SteamEntry.unavailable;
      }
      final handler = (answer.stdout as String).trim();
      if (handler == '$flatpak.desktop') return SteamEntry.flatpak;
      if (answer.exitCode != 0 || !handler.endsWith('.desktop')) return SteamEntry.unavailable;
      _command = opener;
    }

    try {
      if (!keepProfile) _profile = await _latestProfile();
      final grid = await _grid(_profile);
      if (grid == null) return SteamEntry.absent;
      for (final suffix in _art.values) {
        if (!await File('$grid$suffix').exists()) return SteamEntry.needsPictures;
      }
      return SteamEntry.complete;
    } on FormatException {
      return SteamEntry.unreadable;
    } on FileSystemException {
      return SteamEntry.unreadable;
    }
  }

  Future<String?> _latestProfile() async {
    final users = await _users();
    if (users == null) return null;
    DateTime? latest;
    String? config;
    await for (final user in users.list(followLinks: false)) {
      if (user is! Directory || !RegExp(r'/[1-9]\d*$').hasMatch(user.path)) continue;
      final folder = '${user.path}/config';
      for (final name in ['localconfig.vdf', 'shortcuts.vdf']) {
        final file = File('$folder/$name');
        if (!await file.exists()) continue;
        final changed = await file.lastModified();
        if (latest == null || changed.isAfter(latest)) {
          latest = changed;
          config = folder;
        }
      }
    }
    return config;
  }

  Future<String?> _grid(String? config) async {
    if (config == null) return null;
    final shortcuts = File('$config/shortcuts.vdf');
    if (!await shortcuts.exists()) return null;
    final number = findSteamShortcut(
      await shortcuts.readAsBytes(),
      name: _app.name,
      desktopId: _app.id,
      image: _app.image,
    );
    return number == null ? null : '$config/grid/$number';
  }

  static Future<void> _start(String command, String uri) async {
    await Process.start(command, [uri], mode: ProcessStartMode.detached);
  }

  Future<String> _launchPath() async {
    if (_image == null) {
      for (final share in [..._system, _data]) {
        final file = File('$share/applications/${_app.id}.desktop');
        if (await file.exists()) return file.path;
      }
      return _program.path;
    }
    // The program under APPDIR disappears as soon as the AppImage closes.
    final entry = (await _menu()).file;
    if (entry == null) throw const FileSystemException('Missing desktop entry');
    return entry.path;
  }

  /// Keep the same profile from the last inspection through the handover, even if another one becomes active.
  Future<String> _requestShortcut(String? config, String command) async {
    final path = await _launchPath();
    final flag = File(marker);
    // An earlier request may have left the empty file behind. Never truncate a file or follow a link here.
    if (await FileSystemEntity.type(marker, followLinks: false) != FileSystemEntityType.file ||
        await flag.length() != 0) {
      await flag.create(exclusive: true);
    }
    await start(command, 'steam://addnonsteamgame/${Uri.encodeComponent(path)}');
    for (var turn = 0; turn < 20; turn++) {
      await wait(const Duration(milliseconds: 500));
      try {
        // On the first start of Steam even the profile may be new.
        config ??= await _latestProfile();
        final grid = await _grid(config);
        if (grid != null) {
          _profile = config;
          return grid;
        }
      } on FormatException {
        // In the middle of Steam writing it.
      } on PathNotFoundException {
        // Steam is replacing the file.
      }
    }
    throw TimeoutException('Steam');
  }

  static const _art = {
    'portrait': 'p.png',
    'landscape': '.png',
    'hero': '_hero.png',
    'logo': '_logo.png',
    'icon': '_icon.png',
  };

  @override
  Future<void> addSteam({required bool picturesOnly}) async {
    final command = _command;
    if (command == null) throw const FileSystemException('No Steam launcher');
    final config = _profile;
    final existing = await _grid(config);
    if (existing == null && picturesOnly) throw const FileSystemException('Shortcut has gone');
    final grid = existing ?? await _requestShortcut(config, command);
    for (final art in _art.entries) {
      await _copyMissing(File('$_pictures/${art.key}.png'), File('$grid${art.value}'));
    }
  }
}
