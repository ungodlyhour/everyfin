#!/usr/bin/env bash
# Runs inside the container. Signs with a throwaway certificate, because installing signs again.
set -euo pipefail
eval "$(dbus-launch --sh-syntax)"
printf 'x\n' | gnome-keyring-daemon --unlock --components=secrets >/dev/null 2>&1
password=$(head -c 12 /dev/urandom | base64 | tr -dc 'a-zA-Z0-9')
# By hand, because every certificate that Samsung's own tool makes ends on 1 January 2027. Its Java reads only the older form of the file.
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj /C=GB/CN=build -keyout "$HOME/build.key" -out "$HOME/build.crt" 2>/dev/null
openssl pkcs12 -export -legacy -inkey "$HOME/build.key" -in "$HOME/build.crt" -name build -out "$HOME/build.p12" -passout "pass:$password"
said=$("$TIZEN_SDK/tools/ide/bin/tizen" security-profiles add -n build -a "$HOME/build.p12" -p "$password" 2>&1) || { echo "$said" >&2; exit 1; }
flutter-tizen build tpk --device-profile tv --security-profile build "$@"
