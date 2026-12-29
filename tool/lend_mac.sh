#!/usr/bin/env bash
# lend_mac.sh <jobs>   Lends a Mac of one's own to GitHub for the next jobs that build for Apple, for when it has none free.
# MAC=name@address, as ssh knows it. It has to be awake, with the Xcode that the workflows name. On its
# battery it takes no further job below 40%.
#
# This repository is public, so no Mac waits here for whoever sends a job. Each runner takes one job and is gone then. It answers
# to a name made up for this time, which release.yml and testflight.yml read from the variable APPLE_RUNNER while this runs. What
# a pull request starts does not read it. On the Mac everything lies in everyfin-build, with a home of its own.
# It ends when the jobs are done, or when none has come for ten minutes. From then on GitHub's own Macs are asked for again.
set -euo pipefail
source "$(dirname "$0")/env.sh"
jobs=${1:?How many jobs?} repo=${REPO:-zackpollard/everyfin}
: "${MAC:?MAC=name@address of the Mac}"
version=2.339.1 checksum=7858ee3f0b31047857e4d2a5ab1858ac57dc585152033cc3c806434376826962
xcode=$(sed -n 's|.*/Applications/Xcode_\([0-9.]*\)\.app.*|\1|p' "$root/.github/workflows/testflight.yml" | head -n 1)

on_mac() { ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=15 "$MAC" /bin/bash -s -- "$@"; }

check_power() {
  on_mac <<'THERE'
said=$(pmset -g batt)
[[ $said == *"AC Power"* ]] && exit
left=$(sed -n 's/.*[^0-9]\([0-9]*\)%.*/\1/p' <<<"$said")
((left >= 40)) || { echo "The Mac is on its battery, which has $left% left" >&2; exit 1; }
THERE
}

check_power
on_mac "$version" "$checksum" "$xcode" <<'THERE'
set -euo pipefail
version=$1 checksum=$2 xcode=$3
stop() { echo "$1" >&2; exit 1; }
found=$(DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -version | sed -n 's/^Xcode //p')
[[ $found == "$xcode" ]] || stop "The Mac needs Xcode $xcode as /Applications/Xcode.app, and has $found"
(($(df -g ~ | awk 'NR == 2 { print $4 }') >= 25)) || stop "The Mac has less than 25 GB free"
mkdir -p ~/everyfin-build/{home,tmp,pub-cache}
cd ~/everyfin-build
if [[ ! -d runner-$version ]]; then
  rm -rf runner.new && mkdir runner.new
  from=https://github.com/actions/runner/releases/download/v$version
  curl -fsSL -o runner.tar.gz "$from/actions-runner-osx-arm64-$version.tar.gz"
  echo "$checksum  runner.tar.gz" | shasum -a 256 --check --quiet
  tar -xzf runner.tar.gz -C runner.new
  rm runner.tar.gz
  mv runner.new "runner-$version"
fi
# Takes one job. What it says goes into a file, so that a line that breaks off does not end the job.
cat >take_job.sh <<'JOB'
read -r config
cd ~/everyfin-build
there=$PWD
env -i USER="$USER" LOGNAME="$USER" LANG=en_US.UTF-8 PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$there/home" \
  CFFIXED_USER_HOME="$there/home" TMPDIR="$there/tmp" PUB_CACHE="$there/pub-cache" OFFICIAL_FLUTTER_ROOT="$there/flutter" \
  FLUTTER_TVOS_ROOT="$there/flutter-tvos" ACTIONS_RUNNER_INPUT_JITCONFIG="$config" \
  nice "$there/$1/run.sh" >runner.log 2>&1 </dev/null &
runner=$!
caffeinate -is -w $runner &
for ((waited = 0; waited < 600; waited += 5)); do
  sleep 5
  grep -q "Running job" runner.log && break
  kill -0 $runner 2>/dev/null || break
done
if ! grep -q "Running job" runner.log; then
  pkill -f "$there/$1/bin/Runner.Listener"
  tail -n 5 runner.log
  exit 3
fi
wait $runner
# altool leaves this behind.
pkill -U "$USER" -f '^/usr/bin/log stream --predicate process contains "altool"'
grep "Running job\|completed with result" runner.log
JOB
THERE

label=mac-$(openssl rand -hex 12)
tidy() {
  gh variable delete APPLE_RUNNER --repo "$repo" || true
  # One that got no job is still written down.
  gh api "repos/$repo/actions/runners?per_page=100" \
    --jq ".runners[] | select((.name | startswith(\"$label\")) and (.busy | not)) | .id" |
    xargs -I{} gh api -X DELETE "repos/$repo/actions/runners/{}" || true
}
trap tidy EXIT
gh variable set APPLE_RUNNER --repo "$repo" --body "$label"
echo "Lent as $label"
for ((job = 1; job <= jobs; job++)); do
  check_power
  # As good as a password until the runner has used it, so it is in no list of programs.
  gh api -X POST "repos/$repo/actions/runners/generate-jitconfig" -f "name=$label-$job" -F runner_group_id=1 \
    -f "labels[]=$label" -f work_folder=_work --jq .encoded_jit_config |
    ssh -o BatchMode=yes -o ServerAliveInterval=15 "$MAC" /bin/bash everyfin-build/take_job.sh "runner-$version"
done
