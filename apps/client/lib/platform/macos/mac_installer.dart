import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:core/core.dart';

import '../shared/c_library.dart';
import '../shared/computer.dart';

part 'mac_update_files.dart';

/// The disk image is a download. Only the app copied out of it ever takes the public name.
class MacInstaller implements BundleInstaller {
  MacInstaller(
    this.bundle,
    this._store, {
    Future<ProcessResult> Function(String, List<String>) run = _runProgram,
    bool Function(Directory, Directory) exchange = _swap,
    Future<void> Function(String) restart = _openAgain,
    bool trying = const String.fromEnvironment('TRY_SIGNING') == 'yes',
  }) : _run = run,
       _exchange = exchange,
       _restart = restart,
       _trying = trying,
       _original = _appStamp(bundle) {
    final note = _store.read(_key);
    if (note == null) return;
    final stage = _Stage.read(bundle, note);
    if (stage != null && _isBackup(stage)) {
      _previous = stage;
    } else {
      // An interrupted download or mount need not wait for the first page.
      _cleaning = _remove(stage);
    }
  }

  final Directory bundle;
  final KeyValueStore _store;
  final Future<ProcessResult> Function(String, List<String>) _run;
  final bool Function(Directory, Directory) _exchange;
  final Future<void> Function(String) _restart;
  final bool _trying;
  final _AppStamp? _original;
  late final _key = 'mac_update:${bundle.path}';
  late String _requirement;
  _Stage? _stage;
  _FileStamp? _image;
  _AppStamp? _checked;
  _Stage? _previous;
  Future<void>? _cleaning;

  static Future<void> _openAgain(String path) => Computer.channel.invokeMethod<void>('restart', path);

  static const _codesign = '/usr/bin/codesign';
  static const _hdiutil = '/usr/bin/hdiutil';
  static const _team = 'identifier "org.everyfin" and certificate leaf[subject.OU] = "82V59FJ77X"';
  static const _developer = 'anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13]';

  Future<VersionWay> findWay() async {
    try {
      if (_original != null &&
          !bundle.path.contains('/AppTranslocation/') &&
          await _canReplace().timeout(const Duration(seconds: 3))) {
        return VersionRestart(this);
      }
    } on Object {
      // A slow disk or an unanswered question still leaves the page.
    }
    return const VersionOnPage();
  }

  bool _isBackup(_Stage stage) =>
      stage.isHere &&
      stage.owns(stage.app, stage.old) &&
      (stage.owns(bundle, stage.next) || _original != null && _appStamp(stage.app) == _original);

  Future<List<Object?>> _images() async {
    final text = await _output(_hdiutil, ['info', '-plist']);
    final images = await Computer.channel.invokeListMethod<Object?>('diskImages', text);
    if (images == null) throw const FormatException();
    return images;
  }

  Future<bool> _canReplace() async {
    await _cleaning;
    if (_previous case final stage? when _isBackup(stage)) return false;
    for (final image in await _images()) {
      if (image case {'system-entities': final List entities}) {
        for (final entity in entities) {
          if (entity case {'mount-point': final String mount} when bundle.path.startsWith('$mount/')) return false;
        }
      }
    }
    final path = bundle.path;
    final exchange = _exchange;
    if (!await Isolate.run(() => _probe(path, exchange))) return false;

    // For a self-signed trial the designated requirement ties both copies to the very same certificate.
    final ours = _trying ? _team : '$_team and $_developer';
    if (await _verify(bundle, ours) != 0) return false;
    final result = await _run(_codesign, ['--display', '-r-', path]);
    final description = '${result.stdout}\n${result.stderr}';
    final rule = RegExp(r'^(?:# )?designated => (.+)$', multiLine: true).firstMatch(description)?[1];
    if (result.exitCode != 0 || rule == null || _appStamp(bundle) != _original) return false;
    _requirement = '($rule) and $ours';
    return true;
  }

  Future<int> _verify(Directory app, String requirement) async =>
      (await _run(_codesign, ['--verify', '--deep', '--strict', '-R=$requirement', app.path])).exitCode;

  Future<String> _output(String program, List<String> arguments) async {
    final answer = await _run(program, arguments);
    if (answer.exitCode != 0) throw ProcessException(program, arguments, 'No answer', answer.exitCode);
    return (answer.stdout as String).trim();
  }

  @override
  String get ending => '.dmg';

  @override
  Future<bool> isPermitted() async => true;

  @override
  Future<PermitPlace> findPermitPlace() => throw UnsupportedError('No permission page on a Mac');

  @override
  Future<bool> openPermitPage() async => false;

  Future<int> _free() async {
    final space = await _output('/bin/df', ['-kP', bundle.parent.path]);
    return int.parse(space.split('\n').last.split(RegExp(r'\s+'))[3]) * 1024;
  }

  Future<int> _size(Directory app) async =>
      int.parse((await _output('/usr/bin/du', ['-sk', app.path])).split(RegExp(r'\s+')).first) * 1024;

  /// Allow for today's app first. Once the image has arrived we can measure the new one.
  @override
  Future<int> getRoom() async => await _free() - await _size(bundle);

  @override
  Future<void> keep(Stream<List<int>> bytes) async {
    await clear();
    if (_stage != null) throw const FileSystemException('The previous image is still attached');
    if (_previous case final stage? when _isBackup(stage)) {
      throw const FileSystemException('Waiting for the first page');
    }
    _previous = null;
    try {
      final (stage, file) = await _Stage.create(bundle, _original!.folder);
      _stage = stage;
      try {
        await _store.write(_key, stage.note);
        await for (final part in bytes) {
          file.write(part);
        }
      } finally {
        file.close();
      }
    } on FileSystemException catch (error) {
      if (const {28, 69}.contains(error.osError?.errorCode)) throw const NoRoomLeft();
      rethrow;
    }
  }

  @override
  Future<AppImageFacts?> inspect() async {
    final stage = _stage!;
    final before = _fileStamp(stage.image);
    if (before == null || !stage.isHere || !stage.owns(stage.image, stage.download)) return null;
    final sum = await _output('/usr/bin/shasum', ['-a', '256', stage.image.path]);
    if (_fileStamp(stage.image) != before) return null;
    _image = before;
    return AppImageFacts(sha256: sum.split(' ').first, size: before.size);
  }

  @override
  Future<InstallProblem?> prepare(String version) async {
    final stage = _stage!;
    try {
      if (_appStamp(bundle) != _original) return InstallProblem.changed;
      if (!stage.isHere || !stage.owns(stage.app, stage.next)) return InstallProblem.wrongFile;
      if (_checked == null) {
        if (_image == null || _fileStamp(stage.image) != _image) return InstallProblem.wrongFile;
        final problem = await _copy(stage);
        if (problem != null) return problem;
      }
      // Even a second press after a long wait must check every part of the bundle.
      final before = _appStamp(stage.app);
      if (before == null || before.folder.inode != stage.next) return InstallProblem.wrongFile;
      final problem = await _check(stage.app, version);
      if (problem != null) return problem;
      if (_appStamp(stage.app) != before) return InstallProblem.wrongFile;
      _checked = before;
      return null;
    } on FormatException {
      return InstallProblem.wrongFile;
    } on Exception {
      return InstallProblem.failed;
    }
  }

  Future<InstallProblem?> _copy(_Stage stage) async {
    final mount = stage.mount;
    final source = Directory('${mount.path}/Everyfin.app');
    try {
      final attached = await _run(_hdiutil, [
        'attach',
        '-readonly',
        '-nobrowse',
        '-noautoopen',
        '-mountpoint',
        mount.path,
        stage.image.path,
      ]);
      if (attached.exitCode != 0 || _id(source) == null) return InstallProblem.wrongFile;
      if (await _free() < await _size(source)) return InstallProblem.noRoom;
      final copy = await _run('/usr/bin/ditto', [source.path, stage.app.path]);
      if (copy.exitCode != 0) {
        final full = RegExp('No space left|Disk quota exceeded').hasMatch(copy.stderr as String);
        return full ? InstallProblem.noRoom : InstallProblem.failed;
      }
      stage.usePermissionsOf(source);
    } finally {
      await _detach(stage);
    }
    return null;
  }

  Future<void> _detach(_Stage stage) async {
    // A killed attach can leave a whole disk and several slices, without a single mount point.
    final path = '${stage.folder.resolveSymbolicLinksSync()}/everyfin.dmg';
    for (final image in await _images()) {
      if (image case {
        'image-path': final String name,
        'system-entities': final List entities,
      } when name == path || name == stage.image.path) {
        final devices = [
          for (final entity in entities)
            if (entity case {'dev-entry': final String device}) device,
        ];
        final disk = devices.where(RegExp(r'^/dev/disk\d+$').hasMatch).firstOrNull;
        if (disk == null) throw const FileSystemException('Cannot find the attached disk');
        await _output(_hdiutil, ['detach', disk]);
      }
    }
  }

  Future<InstallProblem?> _signature(Directory app) async {
    final signature = await _verify(app, _requirement);
    // Only 3 means an intact signature that fails the requirement.
    if (signature != 0) return signature == 3 ? InstallProblem.otherKey : InstallProblem.wrongFile;
    return null;
  }

  Future<InstallProblem?> _check(Directory app, String version) async {
    final info = await _run('/usr/bin/plutil', ['-convert', 'json', '-o', '-', '${app.path}/Contents/Info.plist']);
    if (info.exitCode != 0) return InstallProblem.wrongFile;
    if (jsonDecode(info.stdout as String) case {
      'CFBundleIdentifier': 'org.everyfin',
      'CFBundleShortVersionString': final String promised,
      'CFBundleExecutable': 'Everyfin',
      'LSMinimumSystemVersion': final String minimum,
    } when promised == version) {
      if (_system(minimum) > _system(await _output('/usr/bin/sw_vers', ['-productVersion']))) {
        return InstallProblem.tooOld;
      }
    } else {
      return InstallProblem.wrongFile;
    }
    final processor = await _run(_codesign, ['--display', '--architecture', 'arm64', app.path]);
    if (processor.exitCode != 0) return InstallProblem.wrongFile;
    final problem = await _signature(app);
    if (problem != null) return problem;
    if (!_trying && (await _run('/usr/sbin/spctl', ['--assess', '--type', 'execute', app.path])).exitCode != 0) {
      return InstallProblem.wrongFile;
    }
    return null;
  }

  static VersionNumber _system(String text) {
    final parts = text.split('.');
    while (parts.length < 3) {
      parts.add('0');
    }
    return VersionNumber.parse(parts.join('.')) ?? (throw const FormatException());
  }

  @override
  Future<InstallProblem> install() async => (await installIf(null))!;

  @override
  Future<InstallProblem?> installIf(bool Function()? canRestart) async {
    final stage = _stage;
    final checked = _checked;
    if (stage == null || checked == null || !stage.isHere || _appStamp(stage.app) != checked) {
      return InstallProblem.wrongFile;
    }
    if (_appStamp(bundle) != _original) return InstallProblem.changed;
    if (!_exchange(stage.app, bundle)) return InstallProblem.failed;
    _stage = null;
    final old = _id(stage.app);
    if (old == null) return InstallProblem.changed;
    InstallProblem? problem = InstallProblem.changed;
    if (_appStamp(stage.app) == _original && _appStamp(bundle) == checked) {
      try {
        problem = await _signature(bundle);
        if (problem == null && (_appStamp(bundle) != checked || _appStamp(stage.app) != _original)) {
          problem = InstallProblem.changed;
        }
        if (problem == null && canRestart?.call() != false) {
          await _restart(bundle.path);
          return await Completer<InstallProblem>().future;
        }
      } on Exception {
        problem = InstallProblem.failed;
      }
    }
    // Undo only our own exchange, including when a film started while codesign was running.
    if (_appStamp(bundle) != checked || _id(stage.app) != old) {
      if (_isBackup(stage)) {
        _previous = stage;
        // A different app in the same directory cannot confirm this update on the next start.
        if (stage.owns(bundle, stage.next)) {
          stage.replaced = true;
          try {
            await _store.write(_key, stage.note);
          } on FileSystemException {
            // Leave both apps in place even if the settings cannot be saved.
          }
        }
      }
      return InstallProblem.changed;
    }
    if (!_exchange(stage.app, bundle)) {
      if (_isBackup(stage)) _previous = stage;
      return InstallProblem.failed;
    }
    _stage = stage;
    return problem;
  }

  @override
  Future<void> clear() async {
    await _cleaning;
    final stage = _stage;
    _image = null;
    _checked = null;
    if (stage != null) await (_cleaning = _remove(stage));
  }

  /// Only the new copy, after a good first page, can let go of the old one.
  Future<void> opened() async {
    if (_previous case final stage? when !stage.replaced && _original?.folder.inode == stage.next) {
      _previous = null;
      _cleaning = _remove(stage, opened: true);
    }
    await _cleaning;
  }

  Future<void> _remove(_Stage? stage, {bool opened = false}) async {
    if (stage != null && stage.isHere) {
      if (stage.owns(stage.image, stage.download) || !stage.image.existsSync()) {
        try {
          await _detach(stage);
        } on Exception {
          // Keep both the stage and its record for the next press or start.
          if (stage.isHere && stage.owns(stage.image, stage.download)) {
            _stage = stage;
            return;
          }
        }
      }
      try {
        if (stage.isHere && stage.owns(stage.image, stage.download)) await stage.image.delete();
        if (stage.isHere &&
            (stage.owns(stage.app, stage.next) || opened && _isBackup(stage) && _appStamp(bundle) == _original)) {
          await stage.app.delete(recursive: true);
        }
        if (stage.isHere && _id(stage.mount)?.device == _id(stage.folder)?.device) await stage.mount.delete();
        if (stage.isHere) await stage.folder.delete();
      } on FileSystemException {
        // Leave any other files in place and use a new name next time.
      }
    }
    _stage = null;
    try {
      await _store.write(_key, null);
    } on FileSystemException {
      // The next download can still replace an obsolete note.
    }
  }
}
