#!/usr/bin/env bash
# sign_apple.sh <app> <ios|tvos>   Signs a finished app the way Apple's shop and TestFlight want it, on a Mac. The build scripts run this.
# sign_apple.sh <app> macos <package>   With FOR_SHOPS=yes signs a Mac app and its installer for TestFlight. Beside the "Apple
# Distribution" are macos.provisionprofile and installer/{distribution.p12,password} for the "3rd Party Mac Developer Installer".
# sign_apple.sh <app|image> macos   Signs an app for Macs, or the disk image around it, the way macOS wants a download.
# APPLE_KEYS is a folder outside of this repository. In it are distribution.p12, the certificate with its key, and password, which
# opens that file. The certificate is an "Apple Distribution", with ios.mobileprovision or tvos.mobileprovision beside it, or for
# a Mac a "Developer ID Application" and nothing else. docs/apple.md says where they come from.
# The certificate goes into a keychain of its own, which is gone again afterwards. Nobody's keychains or their settings are touched.
# TRY_SIGNING=yes takes a certificate that Apple has not given out, for trying all of this, and asks Apple nothing.
# It ends with 75 when Apple's clock is away, which each signature needs, and with 1 when something is wrong.
# SIGNING_SINCE is when that began, in seconds since 1970, for whoever signs several things and has no more time for all of them.
set -euo pipefail
signed=$1 system=$2 package=${3:-}
if [[ $system == macos && ${FOR_SHOPS:-} == yes ]]; then
  [[ -d $signed && $package == *.pkg ]] || { echo "The Mac shop needs an app and a .pkg to make"; exit 1; }
elif [[ -n $package ]]; then
  echo "Only a Mac build with FOR_SHOPS=yes makes a package"
  exit 1
fi
# In seconds. Every library needs an answer of its own from Apple's clock, and they share the time, because GitHub ends a job that takes too long.
patience=600 pause=30
deadline=$((${SIGNING_SINCE:-$(date +%s)} + patience))
# macOS has no "timeout", but perl can set an alarm. This is what a program ends with when it goes off.
alarm=142
here=$(cd "$(dirname "$0")" && pwd)
case $system:$package in
  macos:)
    kind="Developer ID Application" between="Developer ID Certification Authority"
    # What Apple puts into certificates of this kind only: https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements
    from_apple='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13]'
    ;;
  *) kind="Apple Distribution" between="Worldwide Developer Relations" from_apple='anchor apple generic' ;;
esac
work=$(mktemp -d)
keychain=$work/everyfin.keychain-db
# Everything about keychains is written down in the home of whoever asks, such as which of them are looked through.
export HOME=$work
tidy() {
  [[ ! -e $keychain ]] || security delete-keychain "$keychain"
  rm -rf "$work"
}
trap tidy EXIT
mkdir -p "$HOME/Library/Preferences"
fail() {
  echo "$1" >&2
  exit 1
}

needed=(distribution.p12 password)
profile=$system.mobileprovision
if [[ -n $package ]]; then
  profile=macos.provisionprofile
  needed+=("$profile" installer/distribution.p12 installer/password)
elif [[ $system != macos ]]; then
  needed+=("$profile")
fi
for name in "${needed[@]}"; do
  [[ -s $APPLE_KEYS/$name ]] || fail "$APPLE_KEYS has no $name. See docs/apple.md"
done
read_certificate() {
  openssl pkcs12 -in "$1/distribution.p12" -passin "file:$1/password" -nokeys -clcerts 2>/dev/null |
    openssl x509 -outform der -out "$work/$2" 2>/dev/null || fail "The password does not open $1/distribution.p12"
}
read_certificate "$APPLE_KEYS" certificate
identity=$(openssl x509 -inform der -in "$work/certificate" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
who=$(openssl x509 -inform der -in "$work/certificate" -noout -subject)
[[ $who == *"$kind"* ]] || fail "The certificate is of another kind than \"$kind\""
if [[ $system == macos && -z $package ]]; then
  # Apple still has to look through the app after this.
  openssl x509 -inform der -in "$work/certificate" -noout -checkend $((25 * 60 * 60)) >/dev/null ||
    fail "The certificate is over, or will be within a day. See docs/apple.md for a new one"
  cp "$here/../../apps/client/macos/App.entitlements" "$work/rights.plist"
  # The hardened runtime takes only libraries of the same team at Apple, and a certificate of one's own has none.
  [[ ${TRY_SIGNING:-} != yes ]] || sed -i.before 's|<dict>|<dict><key>com.apple.security.cs.disable-library-validation</key><true/>|' "$work/rights.plist"
else
  python3 "$here/apple_profile.py" "$APPLE_KEYS/$profile" "$work/certificate" "$signed" "$system" >"$work/rights.plist"
fi

if [[ -n $package ]]; then
  read_certificate "$APPLE_KEYS/installer" installer
  field() {
    openssl x509 -inform der -in "$work/$1" -noout -subject -nameopt sep_multiline,sname,utf8 | sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*//p"
  }
  installer=$(field installer CN)
  [[ $installer == "3rd Party Mac Developer Installer: "* ]] || fail "The package needs a Mac Installer Distribution certificate"
  team=$(field certificate OU)
  [[ -n $team && $team == "$(field installer OU)" ]] || fail "The app and installer certificates must be from the same team"
  openssl x509 -inform der -in "$work/installer" -noout -checkend 0 >/dev/null || fail "The Mac Installer Distribution certificate has expired"
fi

# Everybody on the Mac can read the words behind a program. So what has a password in it goes to security another way, each word in quotes.
tell_security() {
  printf '%s\n' "$@" | sed 's/[\\"]/\\&/g; s/.*/"&"/' | paste -s -d ' ' - | security -i
}
password=$(openssl rand -hex 24)
tell_security create-keychain -p "$password" "$keychain"
security list-keychains -d user -s "$keychain"
security set-keychain-settings "$keychain"
tell_security unlock-keychain -p "$password" "$keychain"
tell_security import "$APPLE_KEYS/distribution.p12" -k "$keychain" -f pkcs12 -P "$(<"$APPLE_KEYS/password")" -T /usr/bin/codesign >/dev/null
if [[ -n $package ]]; then
  tell_security import "$APPLE_KEYS/installer/distribution.p12" -k "$keychain" -f pkcs12 -P "$(<"$APPLE_KEYS/installer/password")" -T /usr/bin/productbuild >/dev/null
fi
# Or macOS would ask somebody at the screen whether codesign may use the key.
tell_security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$keychain" >/dev/null

sign() {
  local said= code left
  while left=$((deadline - $(date +%s))) && ((left > 0)); do
    said=$(perl -e 'alarm shift; exec @ARGV or die "$!\n"' "$left" \
      codesign --force --keychain "$keychain" --sign "$identity" "$@" 2>&1) && return
    code=$?
    ((code != alarm)) || break
    [[ $said == *timestamp* ]] || fail "$said"
    sleep "$pause"
  done
  echo "Apple's clock has not answered for every signature within $((patience / 60)) minutes. ${said:-codesign was still waiting for it.}" >&2
  exit 75
}
time=--timestamp
[[ ${TRY_SIGNING:-} != yes ]] || time=--timestamp=none
# From the inside out: each signature counts what lies in it.
if [[ -f $signed ]]; then
  sign "$time" --identifier org.everyfin.image "$signed"
elif [[ $system == macos ]]; then
  if [[ -n $package ]]; then
    cp "$APPLE_KEYS/$profile" "$signed/Contents/embedded.provisionprofile"
    # The keys belong to their owner alone. Of the app everybody on the Mac reads everything, or Apple does not take the package.
    chmod -R a+rX "$signed"
  fi
  for part in "$signed"/Contents/Frameworks/*.{dylib,framework}; do
    sign "$time" --options runtime "$part"
  done
  sign "$time" --options runtime --entitlements "$work/rights.plist" --generate-entitlement-der "$signed"
  # Whatever has another signature would end the app as soon as it is needed.
  while IFS= read -r -d '' file; do
    case $(od -An -tx1 -N4 "$file" | tr -d ' ') in cffaedfe | cafebabe) ;; *) continue ;; esac
    codesign --verify --strict -R="certificate leaf = H\"$identity\"" "$file" || fail "$file has another signature than the app"
  done < <(find "$signed" -type f -print0)
else
  cp "$APPLE_KEYS/$system.mobileprovision" "$signed/embedded.mobileprovision"
  # Apple turns down an app for which the engine was not signed by itself before. That of the iPhone comes signed by its makers,
  # that of the Apple TV does not, and gets the same kind of signature.
  for part in "$signed"/Frameworks/*.framework; do
    sign "$time" --options runtime "$part"
  done
  sign "$time" --entitlements "$work/rights.plist" --generate-entitlement-der "$signed"
fi

# What can be found out without Apple.
codesign --verify --deep --strict "$signed"
[[ ${TRY_SIGNING:-} == yes ]] || codesign --verify --deep --strict -R="$from_apple" "$signed" ||
  fail "The signature does not lead to Apple. The certificate between the two, \"$between\", is missing in distribution.p12"
# The certificate has its owner's name in it, and everybody can read GitHub's logs.
echo "$(basename "$signed") is signed by $(codesign -dvv "$signed" 2>&1 | sed -n 's/^Authority=\([^:]*\).*/\1/p' | head -1)"

if [[ -n $package ]]; then
  signature=(--keychain "$keychain" --sign "$installer" "$time")
  # productbuild takes only a certificate that the Mac trusts, and nobody trusts one that is made for trying.
  [[ ${TRY_SIGNING:-} != yes ]] || signature=(--quiet)
  # Both tools print the name of the owner of the account.
  productbuild "${signature[@]}" --component "$signed" /Applications "$package" >"$work/packing" 2>&1 ||
    fail "productbuild could not sign the package. Check the Mac Installer Distribution certificate and its key in installer/distribution.p12"
  [[ ${TRY_SIGNING:-} == yes ]] || pkgutil --check-signature "$package" >"$work/signature" 2>&1 ||
    fail "macOS does not trust the signature of the package. Check the installer certificate and its intermediate in installer/distribution.p12"
  echo "$(basename "$package") is $([[ ${TRY_SIGNING:-} == yes ]] && echo packed without a signature || echo signed for the Mac App Store)"
fi
