import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter/services.dart';

/// Has the system put a new version in the place of this one, see `Installer.kt`.
class AndroidInstaller implements AppInstaller {
  const AndroidInstaller(this._file, {required this.ending});

  /// Null where somebody else sees to new versions: a shop, or whoever develops this.
  static Future<VersionWay?> findWay() async {
    final path = await _channel.invokeMethod<String>('findFile');
    if (path == null) {
      return null;
    }

    final isForCarScreen = (await _channel.invokeMethod<bool>('isForCarScreen'))!;
    return VersionInstalled(AndroidInstaller(File(path), ending: isForCarScreen ? '-car.apk' : '.apk'));
  }

  static const _channel = MethodChannel('client/installer');

  /// What Linux says when nothing more fits on the disk.
  static const _isFull = 28;

  final File _file;

  /// The file for the screen of a car comes from the same key and has the same name for Android, so it goes over the usual one
  /// and the other way round. Only by this does each stay what it is, see `docs/car.md`.
  @override
  final String ending;

  @override
  Future<bool> isPermitted() async => (await _channel.invokeMethod<bool>('isPermitted'))!;

  @override
  Future<PermitPlace> findPermitPlace() async =>
      PermitPlace.values.byName((await _channel.invokeMethod<String>('findPermitPlace'))!);

  @override
  Future<bool> openPermitPage() async => (await _channel.invokeMethod<bool>('openPermitPage'))!;

  @override
  Future<int> getRoom() async => (await _channel.invokeMethod<int>('getRoom'))!;

  @override
  Future<void> keep(Stream<List<int>> bytes) async {
    try {
      final file = await _file.open(mode: FileMode.write);
      try {
        await for (final part in bytes) {
          await file.writeFrom(part);
        }
      } finally {
        await file.close();
      }
    } on FileSystemException catch (error) {
      throw error.osError?.errorCode == _isFull ? const NoRoomLeft() : error;
    }
  }

  @override
  Future<PackageFacts> inspect() async {
    final facts = (await _channel.invokeMapMethod<String, Object?>('inspect'))!;
    return PackageFacts(
      sha256: facts['sha256']! as String,
      version: facts['version']! as String,
      isThisApp: facts['isThisApp']! as bool,
      hasOwnKey: facts['hasOwnKey']! as bool,
      fitsSystem: facts['fitsSystem']! as bool,
    );
  }

  @override
  Future<InstallProblem> install() async =>
      InstallProblem.values.byName((await _channel.invokeMethod<String>('install'))!);

  @override
  Future<void> clear() async {
    await _channel.invokeMethod<void>('callBack');
    if (await _file.exists()) {
      await _file.delete();
    }
  }
}
