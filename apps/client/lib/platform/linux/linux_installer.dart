part of 'linux_launchers.dart';

/// AppRun waits for the old window and its settings lock to go away, then opens the same name again.
class LinuxInstaller implements AppInstaller {
  LinuxInstaller._(this._image, this._original, this._store, this._restart, this._exchange);

  final File _image;
  _Stamp _original;
  final KeyValueStore _store;
  final Future<void> Function() _restart;
  final bool Function(File, File) _exchange;

  ({File file, String id})? _download;
  _Stamp? _checked;

  static const _prefix = '.everyfin-update-';
  static const _name = 'Everyfin.AppImage';
  static String _key(File image) => 'appimage_update:${image.path}';

  static bool _swap(File first, File second) => _renameFile(first, second, 2); // RENAME_EXCHANGE

  static Future<void> _openAgain() => Computer.channel.invokeMethod<void>('restart');

  static Future<VersionWay> findWay(
    LinuxLaunchers device,
    KeyValueStore store, {
    Future<void> Function() restart = _openAgain,
    bool Function(File, File) exchange = _swap,
    Duration limit = const Duration(seconds: 2),
    Future<bool> Function(Future<bool> Function()) run = Isolate.run<bool>,
  }) async {
    try {
      if (device._running case final running? when Abi.current() == Abi.linuxX64) {
        final image = running.image;
        if (device._app.id == 'org.everyfin' &&
            await _isMounted(device) &&
            (await device._menu()).status != MenuEntry.elsewhere) {
          // Send only the name and the exchange operation. A late worker still runs its finally block.
          final path = image.path;
          if (await run(() => _canReplace(path, exchange)).timeout(limit)) {
            return VersionRestart(LinuxInstaller._(image, running.stamp, store, restart, exchange));
          }
        }
      }
    } on Object {
      // Even a worker that fails to start or to return an answer leaves the download page available.
    }
    return const VersionOnPage();
  }

  /// An extracted copy has the same environment. Only the mount goes away when AppRun lets go of it.
  static Future<bool> _isMounted(LinuxLaunchers device) async {
    final mount = device._env['APPDIR']!
        .replaceAll(r'\', r'\134')
        .replaceAll(' ', r'\040')
        .replaceAll('\t', r'\011')
        .replaceAll('\n', r'\012');
    for (final line in await File(device.mounts).readAsLines()) {
      if (line.split(' ') case [_, final path, final type, ...] when path == mount) {
        return type == 'fuse' || type.startsWith('fuse.');
      }
    }
    return false;
  }

  static bool _writable(File image) {
    const write = 2;
    const writeBits = 0x92; // 0222
    bool may(FileSystemEntity entry, int mode) =>
        entry.statSync().mode & writeBits != 0 && withText(entry.path, (path) => _access(path, mode)) == 0;
    return may(image, write) && may(image.parent, write | _mayRun);
  }

  static Future<File> _prepare(File image) async {
    final folder = await image.parent.createTemp(_prefix);
    try {
      final file = File('${folder.path}/$_name');
      if (folder.statSync().mode & 0x3f != 0) throw const FileSystemException('No private folder');
      return file;
    } on FileSystemException {
      folder.deleteSync();
      rethrow;
    }
  }

  /// A writable disk may ignore permissions or lack atomic exchange. Try both with empty files.
  static Future<bool> _canReplace(String path, bool Function(File, File) exchange) async {
    final image = File(path);
    if (!_writable(image) || !await LinuxLaunchers._hasMark(image)) return false;
    final first = await _prepare(image);
    final second = File('${first.parent.path}/other');
    final made = <File, String>{};
    try {
      for (final file in [first, second]) {
        file.createSync(exclusive: true);
        final stamp = _stamp(file);
        if (stamp == null) return false;
        made[file] = stamp.file;
      }
      _makeExecutable(first);
      return exchange(first, second) && _stamp(first)?.file == made[second] && _stamp(second)?.file == made[first];
    } finally {
      for (final file in [first, second]) {
        if (made.containsValue(_stamp(file)?.file)) file.deleteSync();
      }
      first.parent.deleteSync();
    }
  }

  /// The private name holds either an unfinished download, or, after the exchange, the previous version.
  /// Only the very image that took its place can forget the previous one.
  static Future<void> opened(LinuxLaunchers device, KeyValueStore store) async {
    final running = device._running;
    if (running == null) return;
    final key = _key(running.image);
    final note = store.read(key);
    if (note == null) return;
    try {
      if (jsonDecode(note) case [
        final String folder,
        final String old,
        final String next,
      ] when folder.startsWith(_prefix) && !folder.contains('/')) {
        final private = Directory('${running.image.parent.path}/$folder');
        if (FileSystemEntity.typeSync(private.path, followLinks: false) != FileSystemEntityType.directory) return;
        final file = File('${private.path}/$_name');
        final kept = _stamp(file)?.file;
        final replaced = kept == old && running.stamp.file == next && _stamp(running.image) == running.stamp;
        if (kept == next || replaced) {
          file.deleteSync();
          private.deleteSync();
          await store.write(key, null);
        }
      }
    } on Exception {
      // A moved file or a read-only folder must not keep the app from opening.
    }
  }

  @override
  String get ending => '-x86_64.AppImage';

  @override
  Future<bool> isPermitted() async => true;

  @override
  Future<PermitPlace> findPermitPlace() => throw UnsupportedError('No permission page on Linux');

  @override
  Future<bool> openPermitPage() async => false;

  @override
  Future<int> getRoom() async {
    final room = await Process.run('/usr/bin/stat', ['-f', '-c', '%a %S', _image.parent.path]);
    if (room.exitCode != 0) throw const FileSystemException('Cannot measure free space');
    final parts = (room.stdout as String).trim().split(' ');
    return int.parse(parts.first) * int.parse(parts.last);
  }

  @override
  Future<void> keep(Stream<List<int>> bytes) async {
    await clear();
    try {
      final staged = await _prepare(_image);
      final private = staged.parent;
      final RandomAccessFile file;
      try {
        file = await staged.open(mode: FileMode.write);
      } on FileSystemException {
        private.deleteSync();
        rethrow;
      }
      try {
        final folder = private.path.split('/').last;
        final stamp = _stamp(staged);
        if (stamp == null) throw const FileSystemException('Missing download');
        _download = (file: staged, id: stamp.file);
        await _store.write(_key(_image), jsonEncode([folder, _original.file, stamp.file]));
        await for (final part in bytes) {
          await file.writeFrom(part);
        }
        await file.flush();
      } finally {
        await file.close();
      }
      if (_stamp(staged)?.file != _download!.id) throw const FileSystemException('Download changed');
      _makeExecutable(staged);
    } on FileSystemException catch (error) {
      if (const {28, 122}.contains(error.osError?.errorCode)) throw const NoRoomLeft();
      rethrow;
    }
  }

  @override
  Future<AppImageFacts?> inspect() async {
    final staged = _download!.file;
    final before = _stamp(staged);
    if (before == null || before.file != _download!.id || before.size < 64) return null;
    // ELF64, little endian, type 2 AppImage, executable or position independent, EM_X86_64.
    final header = await staged.openRead(0, 20).expand((bytes) => bytes).toList();
    if (header case [127, 69, 76, 70, 2, 1, 1, _, 65, 73, 2, _, _, _, _, _, 2 || 3, 0, 62, 0]) {
      final sum = await Process.run('/usr/bin/sha256sum', [_name], workingDirectory: staged.parent.path);
      if (sum.exitCode == 0 && _stamp(staged) == before) {
        _checked = before;
        return AppImageFacts(sha256: (sum.stdout as String).split(' ').first, size: before.size);
      }
    }
    return null;
  }

  @override
  Future<InstallProblem> install() async {
    final staged = _download?.file;
    final checked = _checked;
    if (staged == null || checked == null || _stamp(staged) != checked) return InstallProblem.wrongFile;
    if (_stamp(_image) != _original) return InstallProblem.changed;
    if (!_writable(_image) || !_exchange(staged, _image)) return InstallProblem.failed;
    _download = null;
    // A rename changes the change time of both files. Compare their identities again across the exchange.
    final old = _stamp(staged);
    final next = _stamp(_image);
    final changed = old?.file != _original.file || next?.file != checked.file;
    if (!changed) {
      try {
        await _restart();
        return await Completer<InstallProblem>().future;
      } on Exception {
        // The runner could not take over. Put the running version back.
      }
    }
    // Roll back only our own publication. Somebody else may already have taken the public name.
    if (next?.file != checked.file || old == null || _stamp(staged) != old || _stamp(_image) != next) {
      return InstallProblem.changed;
    }
    if (_exchange(staged, _image)) {
      if (_stamp(staged)?.file != checked.file) return InstallProblem.changed;
      _download = (file: staged, id: checked.file);
      if (_stamp(_image) case final restored? when !changed && restored.file == _original.file) {
        _original = restored;
      }
    }
    return changed ? InstallProblem.changed : InstallProblem.failed;
  }

  @override
  Future<void> clear() async {
    final download = _download;
    _download = null;
    _checked = null;
    if (download == null || _stamp(download.file)?.file != download.id) return;
    try {
      download.file.deleteSync();
      download.file.parent.deleteSync();
      await _store.write(_key(_image), null);
    } on FileSystemException {
      // Try again on the next start.
    }
  }
}
