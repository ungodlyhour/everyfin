#!/usr/bin/env bash
# Puts Flutter's engine for LG TVs on GitHub, as webos_engine.sh made it here. Every later tool/setup.sh webos takes it from there.
#   release_webos_engine.sh           packs it, looks through it, and says where it lies
#   release_webos_engine.sh publish   does the same, and makes the release
# That is a release of its own, webos-engine-<key>. It is no version of the app and never the newest release, which is where every copy
# of the app looks for a new version. It is needed again once webos_engine.sh key says another name, and that change is on main.
set -euo pipefail
source "$(dirname "$0")/../env.sh"
recipe=$root/tool/toolchain
made=$webos_engine_root
folder=$made/release
key=$("$recipe/webos_engine.sh" key)
page=https://github.com/ungodlyhour/everyfin
files=(libflutter_engine.so icudtl.dat gen_snapshot)

[ "$(cat "$made/engine/key" 2>/dev/null)" = "$key" ] || { echo "$made/engine is not the engine $key. tool/setup.sh webos makes it."; exit 1; }
(cd "$made" && sha256sum --check --quiet "$recipe/webos_engine.sha256")
[ "$(git -C "$OFFICIAL_FLUTTER_ROOT" rev-parse HEAD)" = "$flutter_commit" ] || { echo "$OFFICIAL_FLUTTER_ROOT is another Flutter, with other licences"; exit 1; }

rm -rf "$folder"
mkdir -p "$folder"/{packed/engine,main}
# Its tag names the commit that says how to make it.
commit=$(git -C "$root" rev-parse origin/main)
git -C "$root" archive "$commit" tool | tar -x -C "$folder/main"
[ "$("$folder/main/tool/toolchain/webos_engine.sh" key)" = "$key" ] || { echo "By what is on main it is another engine, so this change has to land first"; exit 1; }
rm -r "$folder/main"

for file in "${files[@]}"; do cp "$made/engine/$file" "$folder/packed/engine/"; done
cp "$OFFICIAL_FLUTTER_ROOT/bin/cache/pkg/sky_engine/LICENSE" "$folder/packed/"
home=$(getent passwd "$(id -u)" | cut -d: -f6)
if grep -rlaE "$home/|$root|192\.168\.[0-9]+\.[0-9]+|libflutter_common|libflutter_webos_media|lge\.com|LG Electronics" "$folder/packed"; then
  echo "The files above name this PC or its network, or have something of LG's in them"
  exit 1
fi
chmod -R u=rwX,go=rX "$folder/packed"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime='2026-01-01 UTC' -C "$folder/packed" -c engine LICENSE | xz -9e >"$folder/webos-engine.tar.xz"
mv "$folder/packed/LICENSE" "$folder/"
rm -r "$folder/packed"
(cd "$folder" && sha256sum webos-engine.tar.xz LICENSE >SHA256SUMS)

cat >"$folder/notes.md" <<END
**Nobody has to download this by hand, and it is no version of Everyfin.** That is at [releases/latest]($page/releases/latest).

It is the engine of [Flutter](https://flutter.dev), made for LG TVs. The app for those TVs is built with it. Whoever builds that app runs \`tool/setup.sh webos\`, which fetches this file and looks at its checksums. Making the engine instead takes 12 GB of disk and an hour or two on an ordinary PC.

- **What it is made of:** Flutter $flutter_version, commit [\`${flutter_commit:0:10}\`](https://github.com/flutter/flutter/tree/$flutter_commit), with [this patch]($page/blob/$commit/tool/toolchain/webos_engine.patch), against the libraries of Debian 10 that are listed [here]($page/blob/$commit/tool/toolchain/webos_sources.txt). Nothing in it is from LG.
- **What is in \`webos-engine.tar.xz\`:** \`libflutter_engine.so\` for the 32-bit ARM processors of the TVs, \`icudtl.dat\`, which is what it knows about the world's languages, and \`gen_snapshot\`, a program for Linux PCs that compiles the code of the app.
- **Making it yourself:** in this repository, at the tag of this release, run \`FROM_SOURCE=yes tool/toolchain/webos_engine.sh\`. It needs Docker, and ends with an error when what it made is not the same as this, byte by byte.
- **Licence:** that of Flutter, BSD with three clauses, and those of everything that is in it. They are in \`LICENSE\`, and once more beside the files in the archive. A few lines of libgcc are in it as well, under the exception that GCC's licence makes for that.

\`\`\`
$(cat "$recipe/webos_engine.sha256")
\`\`\`
END

ls -l "$folder"
[ "${1:-}" = publish ] || { echo "Look at it in $folder. With the word publish it goes to GitHub"; exit; }
gh release create "webos-engine-$key" --repo "${page#https://github.com/}" --target "$commit" --prerelease --latest=false \
  --title "Flutter's engine for LG TVs ($key)" --notes-file "$folder/notes.md" "$folder"/{webos-engine.tar.xz,LICENSE,SHA256SUMS}
