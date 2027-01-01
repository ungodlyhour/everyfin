#!/usr/bin/env bash
# DART and ESBUILD may name the executables. Only MEASURE builds drive the remote and POST a report.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$root/apps/light"
dart=${DART:-$dart}
esbuild=${ESBUILD:-esbuild}
version=$(sed -n 's/^version: //p' ../client/pubspec.yaml)
privacy_address=$(sed -n "s/^const privacyAddress = '\(.*\)';/\1/p" ../client/lib/constants.dart)
source_address=$(sed -n "s/^const sourceAddress = '\(.*\)';/\1/p" ../client/lib/constants.dart)
out=build/Everyfin${MEASURE:+Trial}
mkdir -p "$out"
"$dart" pub get ${PUB_OFFLINE:+--offline}
# What DART names may be a link or a script. Dart itself knows where it lies.
printf "import 'dart:io';\nvoid main() => print(File(Platform.resolvedExecutable).parent.parent.path);\n" >build/where.dart
licence=$("$dart" build/where.dart)/LICENSE
[[ -f $licence ]] || { echo "There is no licence of Dart at $licence." >&2; exit 1; }
words=$(python3 - <<'PY'
import json, pathlib, re
english = json.loads(pathlib.Path('../client/assets/i18n/en.json').read_text())
paths = [*pathlib.Path('lib').rglob('*.dart'), *pathlib.Path('../../packages/core/lib').glob('*.dart')]
keys = {key for path in paths
        for key in re.findall(r"\bt\(\s*'([a-z0-9_]+)'", path.read_text())}
keys.update(key for key in english if key.startswith(('sort_', 'filter_')))
keys.update(['time_am', 'time_pm', *(f'weekday_{n}' for n in range(1, 8)), *(f'month_{n}' for n in range(1, 13))])
for path in paths:
    for key in re.findall(r"\bplural\(\s*'([a-z0-9_]+)'", path.read_text()):
        keys.update([key + '_one', key + '_other'])
print(json.dumps({key: english.get(key + '_on_tv', english[key]).replace('{device}', english['device_on_tv']) for key in sorted(keys)}))
PY
)
layout=$(python3 ../../tool/look.py layout)
"$dart" compile js -O4 --no-source-maps "-DVERSION=$version" "-DSOURCE=$source_address" "-DPRIVACY=$privacy_address" "-DWORDS=$words" \
  "-DLAYOUT=$layout" "-DMEASURE=${MEASURE:-}" -o build/main.js lib/main.dart
"$esbuild" build/main.js --target=chrome69 --minify --outfile="$out/light.js"
cp ../client/web/icon.png ../../tool/fonts/{figtree-?00.ttf,atkinson-?00.ttf,icons.otf} "$out/"
python3 ../../tool/look.py css >"$out/light.css"
cat web/{light,live,places,player,simple,care,music,photos,books,titles,outside,remote,people,time,picks}.css >>"$out/light.css"
sed "s/@VERSION@/$version/" web/config.xml >"$out/config.xml"
# What others made of all this, and their terms. The page for that loads the file.
python3 - "$licence" >"$out/licences.js" <<'PY'
import json, pathlib, sys
from urllib.parse import unquote, urlparse
of_client = pathlib.Path('../client/assets/licences')
texts = {name: (of_client / (file + '.txt')).read_text() for name, file in {
    'Atkinson Hyperlegible Next': 'atkinson_hyperlegible_next', 'Figtree': 'figtree', 'Material Icons': 'material_icons'}.items()}
texts['Dart'] = pathlib.Path(sys.argv[1]).read_text()
if 'Dart project authors' not in texts['Dart']:
    sys.exit('This is not the licence of Dart.')
# With everything that our packages take from others.
used, wanted = {}, ['light']
places = {package['name']: package['rootUri'] for package in json.loads(pathlib.Path('.dart_tool/package_config.json').read_text())['packages']}
needs = {package['name']: package['dependencies'] for package in json.loads(pathlib.Path('.dart_tool/package_graph.json').read_text())['packages']}
while wanted:
    name = wanted.pop()
    if name not in used:
        used[name] = True
        wanted += needs[name]
        if places[name].startswith('file:'):
            texts[name] = (pathlib.Path(unquote(urlparse(places[name]).path)) / 'LICENSE').read_text()
print('licences = ' + json.dumps([dict(name=name, text=texts[name]) for name in sorted(texts, key=str.lower)]) + ';')
PY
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
    for name in ('config.xml', 'index.html', 'light.js', 'light.css', 'icon.png', 'figtree-400.ttf', 'figtree-500.ttf',
                 'figtree-600.ttf', 'figtree-700.ttf', 'atkinson-400.ttf', 'atkinson-500.ttf', 'atkinson-600.ttf',
                 'atkinson-700.ttf', 'icons.otf', 'licences.js'):
        widget.write(out / name, name)
PY
echo "apps/light/$out and apps/light/$out.wgt (unsigned)"
