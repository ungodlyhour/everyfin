/// What can be done on this device about a new version.
sealed class VersionWay {
  const VersionWay();
}

/// Nothing. It is only said where somebody looks for it.
class VersionTold extends VersionWay {
  const VersionTold();
}

/// Its page opens in a browser, and somebody installs it as they did with this one.
class VersionOnPage extends VersionWay {
  const VersionOnPage();
}

/// The app fetches it and hands it to the system.
class VersionInstalled extends VersionWay {
  const VersionInstalled(this.installer);

  final AppInstaller installer;
}

/// This copy puts the file in place and opens it again itself.
class VersionRestart extends VersionInstalled {
  const VersionRestart(super.installer);
}

/// What somebody has to do so that this app may install its next version, which systems call by different names.
enum PermitPlace {
  /// Turn on the one switch of the page about this app.
  ownPage,

  /// Turn on this app in a list of all that ask for it.
  list,

  /// The same, somewhere in the options for developers of a Fire TV.
  fireTv,

  /// Let every app do it, on an Android that knows no difference between them.
  everyApp,
}

/// Why there is no new version after somebody wanted it.
enum InstallProblem {
  /// The line broke, or there was none.
  noLine,
  noRoom,

  /// Not what the release says it is.
  wrongFile,

  /// The copy that started the download is no longer at that address.
  changed,

  /// It is no longer the newest one, and neither is any other that is newer than this copy.
  withdrawn,

  /// Made with another key than this copy, so the system puts neither over the other.
  otherKey,

  /// The system of this device is too old for it.
  tooOld,

  /// Somebody said no when the system asked, or nothing at all.
  declined,
  failed;

  /// Whether nothing about it would be different the next time.
  bool get isFinal => this == otherKey || this == tooOld;
}

sealed class FileFacts {
  const FileFacts({required this.sha256});

  final String sha256;
}

/// An image the release identifies by size and sum.
class AppImageFacts extends FileFacts {
  const AppImageFacts({required super.sha256, required this.size});

  final int size;
}

/// A Windows installer for this app and processor.
class SetupFacts extends FileFacts {
  const SetupFacts({required super.sha256, required this.size, required this.version});

  final int size;
  final String version;
}

/// What Android says about a package. Of one it cannot read there is only the sum.
class PackageFacts extends FileFacts {
  const PackageFacts({
    required super.sha256,
    this.version = '',
    this.isThisApp = false,
    this.hasOwnKey = false,
    this.fitsSystem = false,
  });

  final String version;
  final bool isThisApp;

  /// Whether whoever made this copy of the app made that one.
  final bool hasOwnKey;
  final bool fitsSystem;
}

/// Puts another version of this app in the place of the one that runs. Keeps one file at a time.
abstract interface class AppInstaller {
  /// How the names of its files end.
  String get ending;

  /// Whether the owner of the device lets this app install anything.
  Future<bool> isPermitted();

  Future<PermitPlace> findPermitPlace();

  /// Shows where that is allowed. Returns whether there was such a page.
  Future<bool> openPermitPage();

  /// How many bytes there is room for.
  Future<int> getRoom();

  /// Writes down the file, in place of any other. Throws [NoRoomLeft].
  Future<void> keep(Stream<List<int>> bytes);

  /// Null if the file cannot run here.
  Future<FileFacts?> inspect();

  /// Hands the file to the system, which may ask once more. When all goes well this never returns, because the system ends
  /// the app for it.
  Future<InstallProblem> install();

  /// Throws the file away, and calls back what the system was handed.
  Future<void> clear();
}

/// The image must match the release before it is opened. Checking the app inside can take long enough for a film to start.
abstract interface class BundleInstaller implements AppInstaller {
  Future<InstallProblem?> prepare(String version);

  /// A restart that became unsafe during the final check leaves the download ready for another press.
  Future<InstallProblem?> installIf(bool Function()? canRestart);
}
