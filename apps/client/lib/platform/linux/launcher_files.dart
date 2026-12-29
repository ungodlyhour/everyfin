part of 'linux_launchers.dart';

final _access = cLibrary.lookupFunction<Int Function(Pointer<Uint8>, Int), int Function(Pointer<Uint8>, int)>('access');
final _chmod = cLibrary.lookupFunction<Int Function(Pointer<Uint8>, Uint32), int Function(Pointer<Uint8>, int)>(
  'chmod',
);
final _statx = cLibrary
    .lookupFunction<
      Int Function(Int, Pointer<Uint8>, Int, Uint32, Pointer<Uint8>),
      int Function(int, Pointer<Uint8>, int, int, Pointer<Uint8>)
    >('statx');
final _rename = cLibrary
    .lookupFunction<
      Int Function(Int, Pointer<Uint8>, Int, Pointer<Uint8>, Uint32),
      int Function(int, Pointer<Uint8>, int, Pointer<Uint8>, int)
    >('renameat2');

const _here = -100; // AT_FDCWD
const _mayRun = 1; // X_OK

void _makeExecutable(File staged) {
  const ownerOnly = 0x1c0; // 0700
  // Nothing runs from a disk that is mounted with noexec, whatever the file allows.
  if (withText(staged.path, (path) => _chmod(path, ownerOnly)) != 0 ||
      withText(staged.path, (path) => _access(path, _mayRun)) != 0) {
    throw const FileSystemException('Cannot make AppImage executable');
  }
}

bool _renameFile(File staged, File target, int flags) =>
    withText(staged.path, (from) => withText(target.path, (to) => _rename(_here, from, _here, to, flags))) == 0;

/// The disk and inode distinguish a replacement. The change time also catches a rewrite in place.
typedef _Stamp = ({String file, int size, String changed});

_Stamp? _stamp(File file) => withBytes(256, (bytes) {
  // struct statx in linux/stat.h. Ask about the file itself, never the target of a link.
  const noFollow = 0x100;
  const basicStats = 0x7ff;
  if (withText(file.path, (path) => _statx(_here, path, noFollow, basicStats, bytes)) != 0) return null;
  final data = ByteData.sublistView(bytes.asTypedList(256));
  if (data.getUint16(28, Endian.host) & 0xf000 != 0x8000) return null;
  int number(int offset) => data.getUint64(offset, Endian.host);
  return (
    file: '${number(136)}:${number(32)}',
    size: number(40),
    changed: '${number(96)}:${data.getUint32(104, Endian.host)}',
  );
});

/// Only a finished file can appear under the public name. A file that got there first always wins.
Future<_Stamp> _publish(File target, Future<void> Function(File) prepare) async {
  await target.parent.create(recursive: true);
  final private = await target.parent.createTemp('.everyfin-');
  try {
    final staged = File('${private.path}/new');
    await prepare(staged);
    final before = _stamp(staged);
    if (before == null) throw const FileSystemException('Missing launcher file');
    const noReplace = 1;
    if (!_renameFile(staged, target, noReplace)) throw const FileSystemException('Could not add launcher file');
    final after = _stamp(target);
    if (after == null || after.file != before.file) throw const FileSystemException('Launcher file changed');
    return after;
  } finally {
    try {
      await private.delete(recursive: true);
    } on FileSystemException {
      // Failure to remove the temporary folder must not undo a successful publication.
    }
  }
}

Future<_Stamp?> _copyMissing(File source, File target) async {
  if (await FileSystemEntity.type(target.path, followLinks: false) != FileSystemEntityType.notFound) return null;
  return _publish(target, (staged) => source.copy(staged.path));
}
