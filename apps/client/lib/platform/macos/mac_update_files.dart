part of 'mac_installer.dart';

final _rename = cLibrary
    .lookupFunction<
      Int Function(Pointer<Uint8>, Pointer<Uint8>, Uint32),
      int Function(Pointer<Uint8>, Pointer<Uint8>, int)
    >('renamex_np');
final _access = cLibrary.lookupFunction<Int Function(Pointer<Uint8>, Int), int Function(Pointer<Uint8>, int)>('access');
final _lstat = cLibrary
    .lookupFunction<Int Function(Pointer<Uint8>, Pointer<Uint8>), int Function(Pointer<Uint8>, Pointer<Uint8>)>(
      'lstat',
    );

bool _swap(Directory staged, Directory target) {
  const swap = 2; // RENAME_SWAP
  return withText(staged.path, (from) => withText(target.path, (to) => _rename(from, to, swap))) == 0;
}

/// st_dev and st_ino in Darwin's 64-bit struct stat. A link is never our file.
typedef _Id = ({int device, int inode});

_Id? _id(FileSystemEntity entry) {
  final kind = entry is File ? FileSystemEntityType.file : FileSystemEntityType.directory;
  if (FileSystemEntity.typeSync(entry.path, followLinks: false) != kind) return null;
  return withBytes(256, (bytes) {
    if (withText(entry.path, (path) => _lstat(path, bytes)) != 0) return null;
    final data = ByteData.sublistView(bytes.asTypedList(16));
    return (device: data.getUint32(0, Endian.host), inode: data.getUint64(8, Endian.host));
  });
}

typedef _FileStamp = ({_Id id, DateTime changed, int size});
typedef _AppStamp = ({_Id folder, _FileStamp program, _FileStamp info});

_FileStamp? _fileStamp(File file) {
  final id = _id(file);
  final stat = file.statSync();
  return id == null ? null : (id: id, changed: stat.changed, size: stat.size);
}

_AppStamp? _appStamp(Directory app) {
  final folder = _id(app);
  if (folder == null) return null;
  final info = _fileStamp(File('${app.path}/Contents/Info.plist'));
  final program = _fileStamp(File('${app.path}/Contents/MacOS/Everyfin'));
  return info == null || program == null ? null : (folder: folder, program: program, info: info);
}

const _prefix = '.everyfin-update-';

Future<Directory> _private(Directory app) async {
  final folder = await app.parent.createTemp(_prefix);
  if (folder.statSync().mode & 0x3f != 0) {
    await folder.delete();
    throw const FileSystemException('No private folder');
  }
  return folder;
}

/// Even a successful rename may only have overwritten one of the two names. Try with empty folders first.
Future<bool> _probe(String path, bool Function(Directory, Directory) exchange) async {
  final app = Directory(path);
  for (final dir in [app, app.parent]) {
    const writeAndEnter = 3;
    if (dir.statSync().mode & 0x92 == 0 || withText(dir.path, (name) => _access(name, writeAndEnter)) != 0) {
      return false;
    }
  }
  final folder = await _private(app);
  final first = Directory('${folder.path}/one');
  final second = Directory('${folder.path}/two');
  try {
    final one = _id(await first.create());
    final two = _id(await second.create());
    return one != null &&
        two != null &&
        one != two &&
        exchange(first, second) &&
        _id(first) == two &&
        _id(second) == one;
  } finally {
    if (await first.exists()) await first.delete();
    if (await second.exists()) await second.delete();
    await folder.delete();
  }
}

// Dart's exclusive File.create closes the descriptor. Keep the original stream even across a settings write.
final _open = cLibrary
    .lookupFunction<
      Pointer<Void> Function(Pointer<Uint8>, Pointer<Uint8>),
      Pointer<Void> Function(Pointer<Uint8>, Pointer<Uint8>)
    >('fopen');
final _write = cLibrary
    .lookupFunction<
      Size Function(Pointer<Uint8>, Size, Size, Pointer<Void>),
      int Function(Pointer<Uint8>, int, int, Pointer<Void>)
    >('fwrite');
final _close = cLibrary.lookupFunction<Int Function(Pointer<Void>), int Function(Pointer<Void>)>('fclose');
final _mkdir = cLibrary.lookupFunction<Int Function(Pointer<Uint8>, Uint32), int Function(Pointer<Uint8>, int)>(
  'mkdir',
);
final _chmod = cLibrary.lookupFunction<Int Function(Pointer<Uint8>, Uint32), int Function(Pointer<Uint8>, int)>(
  'chmod',
);
final _errno = cLibrary.lookupFunction<Pointer<Int> Function(), Pointer<Int> Function()>(
  Platform.isMacOS ? '__error' : '__errno_location',
);

Never _failed() => throw FileSystemException('Cannot write the update', '', OSError('', _errno().value));

class _Download {
  _Download(File file) : _stream = withText(file.path, (name) => withText('wx', (mode) => _open(name, mode))) {
    if (_stream == nullptr) _failed();
  }

  final Pointer<Void> _stream;

  void write(List<int> part) {
    if (part.isEmpty) return;
    withBytes(part.length, (bytes) {
      bytes.asTypedList(part.length).setAll(0, part);
      if (_write(bytes, 1, part.length, _stream) != part.length) _failed();
    });
  }

  void close() {
    if (_close(_stream) != 0) _failed();
  }
}

class _Stage {
  _Stage(this.folder, this.id, this.download, this.old, this.next);

  final Directory folder;
  final int id;
  final int download;
  final int old;
  final int next;
  bool replaced = false;
  Directory get app => Directory('${folder.path}/Everyfin.app');
  Directory get mount => Directory('${folder.path}/mounted');
  File get image => File('${folder.path}/everyfin.dmg');

  // An APFS volume may have a different device number on the next start.
  bool get isHere => owns(folder, id);
  bool owns(FileSystemEntity entry, int inode) {
    final here = _id(folder.parent);
    return here != null && _id(entry) == (device: here.device, inode: inode);
  }

  // ditto leaves an existing directory's mode alone. Keep the owner and group assigned here at creation.
  void usePermissionsOf(Directory source) {
    final stat = source.statSync();
    if (stat.type != FileSystemEntityType.directory || !isHere || !owns(app, next)) {
      throw const FileSystemException('Missing app');
    }
    final mode = stat.mode & 0xfff;
    if (withText(app.path, (path) => _chmod(path, mode)) != 0 || app.statSync().mode & 0xfff != mode) _failed();
  }

  String get note => jsonEncode([folder.path.split('/').last, id, download, old, next, if (replaced) 'changed']);

  static _Stage? read(Directory bundle, String note) {
    try {
      if (jsonDecode(note) case [
        final String name,
        final id,
        final image,
        final old,
        final next,
        ...final flags,
      ] when name.startsWith(_prefix) && !name.contains('/') && !name.contains('\x00')) {
        int inode(Object? value) {
          if (value is int) return value;
          if (value is String && RegExp(r'^\d+:-?\d+$').hasMatch(value)) return int.parse(value.split(':').last);
          throw const FormatException();
        }

        if (flags.isNotEmpty && (flags.length != 1 || flags.single != 'changed')) return null;
        return _Stage(Directory('${bundle.parent.path}/$name'), inode(id), inode(image), inode(old), inode(next))
          ..replaced = flags.isNotEmpty;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static Future<(_Stage, _Download)> create(Directory bundle, _Id old) async {
    final folder = await _private(bundle);
    final id = _id(folder);
    final image = File('${folder.path}/everyfin.dmg');
    final app = Directory('${folder.path}/Everyfin.app');
    _Download? file;
    _Id? download, next;
    try {
      if (id == null || id.device != old.device) throw const FileSystemException('Wrong volume');
      file = _Download(image);
      download = _id(image);
      if (withText(app.path, (path) => _mkdir(path, 0x1c0)) != 0) _failed();
      next = _id(app);
      if (download == null ||
          next == null ||
          download.device != id.device ||
          next.device != id.device ||
          _id(folder) != id) {
        throw const FileSystemException('Missing download');
      }
      return (_Stage(folder, id.inode, download.inode, old.inode, next.inode), file);
    } on FileSystemException {
      file?.close();
      if (id != null && _id(folder) == id) {
        if (next != null && _id(app) == next) await app.delete();
        if (download != null && _id(image) == download) await image.delete();
        if (await folder.list().isEmpty) await folder.delete();
      }
      rethrow;
    }
  }
}

/// A damaged or encrypted image must not leave the window waiting for a question on the terminal.
Future<ProcessResult> _runProgram(String program, List<String> arguments) async {
  final process = await Process.start(program, arguments, environment: {'LC_ALL': 'C'});
  final limit = Timer(const Duration(seconds: 45), () => process.kill(ProcessSignal.sigkill));
  try {
    final output = const Utf8Decoder(allowMalformed: true).bind(process.stdout).join();
    final errors = const Utf8Decoder(allowMalformed: true).bind(process.stderr).join();
    await process.stdin.close();
    return ProcessResult(process.pid, await process.exitCode, await output, await errors);
  } finally {
    limit.cancel();
  }
}
