import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';

import '../shared/computer.dart';
import 'closed_files.dart';
import 'win32.dart';

final _readValue = DynamicLibrary.open('advapi32.dll')
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Uint16>, Pointer<Uint16>, Uint32, Pointer<Uint32>, Pointer<Void>, Pointer<Uint32>),
      int Function(int, Pointer<Uint16>, Pointer<Uint16>, int, Pointer<Uint32>, Pointer<Void>, Pointer<Uint32>)
    >('RegGetValueW');
final _free = kernel
    .lookupFunction<
      Int32 Function(Pointer<Uint16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>),
      int Function(Pointer<Uint16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>)
    >('GetDiskFreeSpaceExW');

String? _readInstallation(String field) {
  const user = -2147483647; // HKEY_CURRENT_USER
  const key = r'Software\Microsoft\Windows\CurrentVersion\Uninstall\org.everyfin_is1';
  const string64 = 0x10002; // RRF_SUBKEY_WOW6464KEY | RRF_RT_REG_SZ
  const capacity = 32768 * 2;
  return withText(
    key,
    (key) => withText(
      field,
      (name) => withMemory(capacity + 4, (memory) {
        final size = memory.cast<Uint32>()..value = capacity;
        final data = (size + 1).cast<Uint16>();
        return _readValue(user, key, name, string64, nullptr, data.cast(), size) == 0 ? readText(data) : null;
      }),
    ),
  );
}

final _version = DynamicLibrary.open('version.dll');
final _infoSize = _version
    .lookupFunction<Uint32 Function(Pointer<Uint16>, Pointer<Uint32>), int Function(Pointer<Uint16>, Pointer<Uint32>)>(
      'GetFileVersionInfoSizeW',
    );
final _readInfo = _version
    .lookupFunction<
      Int32 Function(Pointer<Uint16>, Uint32, Uint32, Pointer<Void>),
      int Function(Pointer<Uint16>, int, int, Pointer<Void>)
    >('GetFileVersionInfoW');
final _queryInfo = _version
    .lookupFunction<
      Int32 Function(Pointer<Void>, Pointer<Uint16>, Pointer<Pointer<Uint32>>, Pointer<Uint32>),
      int Function(Pointer<Void>, Pointer<Uint16>, Pointer<Pointer<Uint32>>, Pointer<Uint32>)
    >('VerQueryValueW');

/// Inno gives the uninstaller its own file version and Everyfin's product version.
VersionNumber? _productVersion(File file) => withText(file.path, (path) {
  final size = _infoSize(path, nullptr);
  if (size == 0) return null;
  return withMemory(sizeOf<IntPtr>() + 8 + size, (memory) {
    final result = memory.cast<Pointer<Uint32>>();
    final length = (result + 1).cast<Uint32>();
    final info = (length + 2).cast<Void>();
    if (_readInfo(path, 0, size, info) == 0 ||
        withText(r'\', (key) => _queryInfo(info, key, result, length)) == 0 ||
        length.value < 24)
      return null;
    // dwProductVersionMS and dwProductVersionLS of VS_FIXEDFILEINFO.
    final high = result.value[4];
    return VersionNumber(high >> 16, high & 0xffff, result.value[5] >> 16);
  });
});

int _freeBytes(Directory folder) => withText(
  folder.path,
  (path) => withMemory(8, (memory) {
    final bytes = memory.cast<Uint64>();
    return _free(path, bytes, nullptr, nullptr) == 0 ? 0 : bytes.value;
  }),
);

/// The same process keeps the file open from the first byte of the checksum until Setup has finished.
/// No command on its pipe (including when the app dies) means no installation.
abstract interface class HeldSetup {
  String get sha256;
  String get version;
  String get originalName;
  Future<void> start();
  Future<void> cancel();
}

class _Setup implements HeldSetup {
  _Setup(this._process, this._answers, this._ended, this.sha256, this.version, this.originalName);

  final Process _process;
  final StreamIterator<String> _answers;
  final Future<void> _ended;
  @override
  final String sha256;
  @override
  final String version;
  @override
  final String originalName;

  static Future<HeldSetup?> hold(File file) async {
    final folder = file.parent;
    final copy = await _helper(folder.parent).copy('${folder.path}/everyfin-update.exe');
    final process = await Process.start(
      copy.path,
      ['$pid'],
      workingDirectory: folder.path,
      mode: ProcessStartMode.detachedWithStdio,
    );
    final ended = process.stderr.drain<void>();
    final answers = StreamIterator(process.stdout.transform(utf8.decoder).transform(const LineSplitter()));
    try {
      if (await answers.moveNext().timeout(const Duration(seconds: 30))) {
        if (answers.current.split(' ') case [final sum, final version, final name]) {
          return _Setup(process, answers, ended, sum, version, name);
        }
      }
    } on TimeoutException {
      // Do not let an unresponsive helper keep the panel open.
    }
    await _stop(process, answers, ended);
    return null;
  }

  @override
  Future<void> start() async {
    _process.stdin.write('1');
    await _process.stdin.flush();
    if (!await _answers.moveNext().timeout(const Duration(seconds: 5)) || _answers.current != 'ready') {
      throw const FileSystemException('Setup is no longer there');
    }
    await Computer.channel.invokeMethod<void>('close');
  }

  @override
  Future<void> cancel() => _stop(_process, _answers, _ended);

  static Future<void> _stop(Process process, StreamIterator<String> answers, Future<void> ended) async {
    // A detached process has no exitCode. Its last pipe closes when Windows lets go of the files.
    await answers.cancel();
    try {
      await process.stdin.close();
      await ended.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill();
    } on IOException {
      // The helper may already have gone.
    }
  }
}

File _helper(Directory program) => File('${program.path}/data/everyfin-update.exe');

class WindowsInstaller implements AppInstaller {
  WindowsInstaller(
    this.program,
    this._store, {
    String? Function(String) registry = _readInstallation,
    VersionNumber? Function(File) productVersion = _productVersion,
    int Function(Directory) room = _freeBytes,
    bool Function(Directory) protect = closeToOthers,
    Future<HeldSetup?> Function(File) hold = _Setup.hold,
  }) : _registry = registry,
       _uninstallerVersion = productVersion,
       _room = room,
       _protect = protect,
       _hold = hold;

  final Directory program;
  final KeyValueStore _store;
  final String? Function(String) _registry;
  final VersionNumber? Function(File) _uninstallerVersion;
  final int Function(Directory) _room;
  final bool Function(Directory) _protect;
  final Future<HeldSetup?> Function(File) _hold;

  static const _prefix = '.everyfin-update-';
  static String _name(FileSystemEntity entry) => entry.uri.pathSegments.lastWhere((part) => part.isNotEmpty);

  String get _key => 'windows_update:${program.path.toLowerCase()}';
  Directory? _folder;
  HeldSetup? _held;
  FileStat? _checked;
  File get _file => File('${_folder!.path}/setup.exe');

  bool get _installed {
    String normal(String name) => name.replaceAll('\\', '/').replaceFirst(RegExp(r'/+$'), '').toLowerCase();
    if (normal(_registry('InstallLocation') ?? '') != normal(program.path)) return false;
    final uninstaller = File('${program.path}/unins000.exe');
    final command = _registry('UninstallString') ?? '';
    final name = command.startsWith('"') && command.endsWith('"') && command.length > 1
        ? command.substring(1, command.length - 1)
        : command;
    if (normal(name) != normal(uninstaller.path) || !uninstaller.existsSync() || !_helper(program).existsSync()) {
      return false;
    }
    final claimed = VersionNumber.parse(_registry('DisplayVersion') ?? '');
    final found = _uninstallerVersion(uninstaller);
    return claimed != null && found != null && found.compareTo(claimed) >= 0;
  }

  Future<VersionWay?> findWay() async {
    if (await File('${program.path}/managed').exists()) return null;
    return _installed ? VersionRestart(this) : const VersionOnPage();
  }

  @override
  String get ending => '-windows-x64-setup.exe';

  @override
  Future<bool> isPermitted() async => true;

  @override
  Future<PermitPlace> findPermitPlace() => throw UnsupportedError('No permission page on Windows');

  @override
  Future<bool> openPermitPage() async => false;

  /// The download, the unpacked program and room for Setup itself. The earlier files only change names.
  static const _copies = 6;

  @override
  Future<int> getRoom() async => _room(program) ~/ _copies;

  @override
  Future<void> keep(Stream<List<int>> bytes) async {
    await clear();
    if (_store.read(_key) != null) throw const FileSystemException('An earlier update is still here');
    try {
      final folder = _folder = await program.createTemp(_prefix);
      if (!_protect(folder)) throw const FileSystemException('No private folder');
      await _store.write(_key, _name(folder));
      final file = await _file.open(mode: FileMode.write);
      try {
        await for (final part in bytes) {
          await file.writeFrom(part);
        }
        await file.flush();
      } finally {
        await file.close();
      }
    } on FileSystemException catch (error) {
      if (const {39, 112, 1295}.contains(error.osError?.errorCode)) throw const NoRoomLeft();
      rethrow;
    }
  }

  /// DOS header, PE signature, AMD64, executable (not a DLL) and PE32+.
  static Future<bool> _isExecutable(File file) async {
    final input = await file.open();
    try {
      final dos = await input.read(64);
      if (dos.length < 64 || dos[0] != 77 || dos[1] != 90) return false;
      final offset = ByteData.sublistView(dos).getUint32(60, Endian.little);
      if (offset < 64 || offset > 65536) return false;
      await input.setPosition(offset);
      final header = ByteData.sublistView(await input.read(26));
      return header.lengthInBytes == 26 &&
          header.getUint32(0, Endian.little) == 0x4550 &&
          header.getUint16(4, Endian.little) == 0x8664 &&
          header.getUint16(22, Endian.little) & 0x2002 == 2 &&
          header.getUint16(24, Endian.little) == 0x20b;
    } finally {
      await input.close();
    }
  }

  @override
  Future<SetupFacts?> inspect() async {
    final file = _file;
    final setup = _held = await _hold(file);
    if (setup == null || setup.originalName != 'org.everyfin-inno-setup.exe' || !await _isExecutable(file)) return null;
    final checked = _checked = await file.stat();
    return SetupFacts(sha256: setup.sha256, version: setup.version, size: checked.size);
  }

  @override
  Future<InstallProblem> install() async {
    final setup = _held;
    final checked = _checked;
    if (setup == null || checked == null) return InstallProblem.wrongFile;
    final now = _file.statSync();
    if (now.size != checked.size || now.modified != checked.modified) return InstallProblem.wrongFile;
    if (!_installed || File('${program.path}/managed').existsSync()) return InstallProblem.changed;
    if (_room(program) < checked.size * (_copies - 1)) return InstallProblem.noRoom;
    await setup.start();
    return Completer<InstallProblem>().future;
  }

  @override
  Future<void> clear() async {
    final held = _held;
    final folder = _folder;
    _held = null;
    _checked = null;
    _folder = null;
    await held?.cancel();
    if (folder != null) {
      await _remove(folder);
    } else {
      await _retryRemoval();
    }
  }

  bool _hasOpened = false;

  Future<void> opened() async {
    _hasOpened = true;
    if (_folder == null) await _retryRemoval();
  }

  Future<void> _retryRemoval() async {
    final name = _store.read(_key);
    if (name == null || !name.startsWith(_prefix) || name.contains(RegExp(r'[/\\:]'))) return;
    await _remove(Directory('${program.path}/$name'));
  }

  Future<void> _remove(Directory folder) async {
    try {
      final type = await FileSystemEntity.type(folder.path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        // Never discard a repair. A successful installation keeps its backup until a working page.
        await for (final entry in folder.list(followLinks: false)) {
          final name = _name(entry);
          if (name == 'restoring' || !_hasOpened && (name == 'previous' || name == 'installing')) return;
        }
        await folder.delete(recursive: true);
      } else if (type != FileSystemEntityType.notFound) {
        return;
      }
      // A failed lookup can also give notFound. Only a complete listing proves the folder is gone.
      final name = _name(folder);
      if (await program.list(followLinks: false).any((entry) => _name(entry).toLowerCase() == name.toLowerCase()))
        return;
      if (_store.read(_key) == name) await _store.write(_key, null);
    } on Exception {
      // Another start can try again when Windows has let go of the files.
    }
  }
}
