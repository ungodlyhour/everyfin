#!/usr/bin/env bash
# On a Linux host with Docker. Test the files just as they would be pushed to the two repositories.
set -euo pipefail
out=$(realpath "$1")
docker info >/dev/null 2>&1 || { echo 'Checking the desktop packages needs Docker.'; exit 77; }
image=$(docker build -q - < "$(dirname "$0")/Dockerfile")
docker run --rm -i -v "$out/scoop:/bucket:ro" "$image" bash -eu <<'INSIDE'
curl -fsSL --retry 2 https://raw.githubusercontent.com/ScoopInstaller/Scoop/master/schema.json -o schema.json
python3 - <<'PY'
import json, jsonschema
with open("schema.json") as file:
    schema = json.load(file)
with open("/bucket/bucket/everyfin.json") as file:
    manifest = json.load(file)
jsonschema.validate(manifest, schema)
automatic = manifest["autoupdate"]["architecture"]["64bit"]["url"]
assert automatic.replace("$version", manifest["version"]) == manifest["architecture"]["64bit"]["url"]
print("Scoop schema passed")
PY
INSIDE
docker run --rm -i -v "$out/homebrew:/tap:ro" -e HOMEBREW_NO_AUTO_UPDATE=1 -e HOMEBREW_NO_ANALYTICS=1 \
  homebrew/brew:latest bash -eu <<'INSIDE'
tap="$(brew --repository)/Library/Taps/zackpollard/homebrew-everyfin"
mkdir -p "$tap"
cp -R /tap/. "$tap/"
brew style "$tap/Casks/everyfin.rb"
brew audit --cask zackpollard/everyfin/everyfin
INSIDE
