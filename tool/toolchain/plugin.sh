#!/bin/sh
# Puts the plugin for Jellyfin into a package, inside the container of plugin.Dockerfile: plugin.sh <version> <package>
# With /features there, those are built into it too.
# The same code makes the same package on every computer: with the files in order, all with one date and the same rights.
set -eu
dotnet build /plugin/Everyfin --configuration Release --verbosity quiet --output /tmp/built \
  -p:ArtifactsPath=/tmp/work -p:Version="$1" -p:InformationalVersion="$1" -p:CustomAfterMicrosoftCommonTargets=/features/tests.targets
mkdir /tmp/package
cd /tmp/package
cp /tmp/built/Jellyfin.Plugin.Everyfin.dll /plugin/package/* /out/meta.json .
cp -r /web web
find . -type f -exec chmod 644 {} +
find . -exec touch -d '1980-01-01 00:00:00' {} +
find . -type f | LC_ALL=C sort | TZ=UTC zip -q -X -9 "/out/$2" -@
