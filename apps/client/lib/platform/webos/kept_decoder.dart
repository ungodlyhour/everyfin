import 'dart:io';

/// What the chips are called whose decoder needs the device below: https://github.com/webosbrew/webos-homebrew-channel/pull/202.
const _chips = ['k5lp', 'k3lp'];

/// Where a TV says what it calls its chip.
const chipFile = '/etc/prefs/properties/machineName';

/// Whether the TV hides from the app what its chip decodes with. Some of 2019 do so with whatever came through Developer Mode, and an app
/// that decodes by itself shows no film there. Nobody has seen yet whether the media service of such a TV, which decodes outside of the
/// app, plays for it all the same. So this counts for nothing as long as films play.
bool keepsDecoder({String root = ''}) {
  final chip = File('$root$chipFile');
  try {
    return _chips.any(chip.readAsStringSync().toLowerCase().startsWith) && !File('$root/dev/rtkmem').existsSync();
  } on FileSystemException {
    return false;
  }
}
