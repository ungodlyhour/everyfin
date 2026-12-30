#!/usr/bin/env bash
# Both builds need the same throwaway APPLE_KEYS and TRY_SIGNING=yes with tool/build_macos.sh.
set -euo pipefail
[[ -n ${CI:-} ]] || {
  echo "This needs a disposable CI Mac. It installs Everyfin, writes settings, sends a key and changes system trust." >&2
  exit 1
}
[[ $# == 2 ]] || { echo "Usage: $0 <old .app or .dmg> <new .dmg>" >&2; exit 2; }
[[ $(uname) == Darwin ]] || { echo "This needs a Mac" >&2; exit 1; }
exec python3 -Bu "$(dirname "$0")/mac_update.py" "$@"
