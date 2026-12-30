#!/usr/bin/env bash
# DART and ESBUILD may name the executables. Only MEASURE builds drive the remote and POST a report.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$root/apps/light"
dart=${DART:-$dart}
esbuild=${ESBUILD:-esbuild}
version=$(sed -n 's/^version: //p' ../client/pubspec.yaml)
out=build/Everyfin${MEASURE:+Trial}
mkdir -p "$out"
"$dart" pub get ${PUB_OFFLINE:+--offline}
words=$(python3 - <<'PY'
import json, pathlib, re
english = json.loads(pathlib.Path('../client/assets/i18n/en.json').read_text())
keys = {key for path in pathlib.Path('lib').rglob('*.dart')
        for key in re.findall(r"\bt\(\s*'([a-z0-9_]+)'", path.read_text())}
print(json.dumps({key: english[key] for key in sorted(keys)}))
PY
)
"$dart" compile js -O4 --no-source-maps "-DVERSION=$version" "-DWORDS=$words" \
  "-DMEASURE=${MEASURE:-}" -o build/main.js lib/main.dart
"$esbuild" build/main.js --target=chrome69 --minify --outfile="$out/light.js"
cp web/light.css ../client/web/icon.png ../../site/public/cast/fonts/figtree-{400,600,700,licence}.* "$out/"
cat web/live.css >>"$out/light.css"
sed "s/@VERSION@/$version/" web/config.xml >"$out/config.xml"
python3 - "$out" <<'PY'
import json, os, pathlib, sys, zipfile
out = pathlib.Path(sys.argv[1])
trial = ''
if address := os.environ.get('MEASURE'):
    config = out / "config.xml"
    extra = '  <tizen:privilege name="http://developer.samsung.com/privilege/productinfo"/>\n'
    config.write_text(config.read_text().replace("  <tizen:profile", extra + "  <tizen:profile"))
    parts = sorted(pathlib.Path('measure').glob('*.js'))
    script = '\n'.join(p.read_text() for p in [pathlib.Path('web/measure.js'), *parts]).replace('REPORT_URL', json.dumps(address).replace('<', r'\u003c'))
    trial = '<script>' + script + '</script>'
(out / 'index.html').write_text(pathlib.Path('web/index.html').read_text().replace('<!-- trial -->', trial))
with zipfile.ZipFile(out.with_suffix('.wgt'), 'w', zipfile.ZIP_DEFLATED) as widget:
    for name in ('config.xml', 'index.html', 'light.js', 'light.css', 'icon.png', 'figtree-400.woff2', 'figtree-600.woff2',
                 'figtree-700.woff2', 'figtree-licence.txt'):
        widget.write(out / name, name)
PY
echo "apps/light/$out and apps/light/$out.wgt (unsigned)"
