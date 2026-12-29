#!/usr/bin/env bash
# aur.sh <version> <AppImage or sha256> <folder>. Set AUR_MAINTAINER for the copy going to the AUR.
set -euo pipefail
if [[ $# != 3 || ! $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo 'Usage: aur.sh <version> <AppImage or sha256> <folder>' >&2
  exit 1
fi
version=$1 folder=$3 maintainer=${AUR_MAINTAINER:-@MAINTAINER@}
[[ $maintainer != *$'\n'* && $maintainer != *$'\r'* ]] || { echo 'The maintainer must fit on one line.' >&2; exit 1; }
if [[ -f $2 ]]; then
  sum=$(sha256sum <"$2")
  sum=${sum%% *}
elif [[ $2 =~ ^[[:xdigit:]]{64}$ ]]; then
  sum=${2,,}
else
  echo 'Expected an AppImage file or its SHA-256 checksum.' >&2
  exit 1
fi

# Read the recipe first so the output can be packaging/aur itself.
recipe=$(sed -e '1d' -e "s/^pkgver=.*/pkgver=$version/" -e "s/^sha256sums=.*/sha256sums=('$sum')/" \
  "$(dirname "$0")/../../packaging/aur/PKGBUILD")
mkdir -p "$folder"
printf '# Maintainer: %s\n%s\n' "$maintainer" "$recipe" >"$folder/PKGBUILD"

# Keep generation independent of Docker. tool/test_aur.sh compares this with makepkg.
CARCH=x86_64
source "$folder/PKGBUILD"
{
  echo "pkgbase = $pkgname"
  for key in pkgdesc pkgver pkgrel url arch license depends provides conflicts noextract options source sha256sums; do
    declare -n values=$key
    printf "\t$key = %s\n" "${values[@]}"
  done
  printf '\npkgname = %s\n' "$pkgname"
} >"$folder/.SRCINFO"
