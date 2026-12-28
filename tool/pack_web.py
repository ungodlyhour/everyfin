#!/usr/bin/env python3
"""Makes the folder that a server hands out from what Flutter has built for browsers.

  tool/pack_web.py <what flutter build web made> <letters> <hls.js> <folder> <checksum of the code>

Everything but index.html gets a name with a checksum of what is in it, so that a browser can keep it for ever: with anything
new it has another name. Beside each file lie the same bytes packed, as .br and .gz."""
import concurrent.futures, gzip, hashlib, json, os, pathlib, re, shutil, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAGE = ROOT / "apps/client/web"
# The engine for WebAssembly and the one for JavaScript, each in a smaller one for Chromium and one for everybody else.
ENGINE = [f"{name}.{kind}" for name in ("skwasm", "skwasm_heavy", "canvaskit", "chromium/canvaskit") for kind in ("js", "wasm")]
# These are packed already.
PACKED = {".woff2", ".png"}
# Flutter takes these as soon as it runs, one after the other.
EARLY = ["FontManifest.json", "assets/i18n/languages.json", "assets/i18n/en.json"]

# Flutter fetches this at every start, for texts that name no typeface: from Google, or a copy that it has put into the build. All
# of ours name one, so what stands in for it is already there.
SPARE = "Roboto"
SPARE_FOLDER = "fonts/fallback/"


def sign(files):
    """The same for the same files, whatever their dates."""
    total = hashlib.sha256()
    for name, content in sorted(files.items()):
        total.update(f"{name}\0{len(content)}\0".encode() + content)
    return total.hexdigest()[:16]


def read_folder(folder, names=None):
    paths = [folder / name for name in names] if names else [path for path in sorted(folder.rglob("*")) if path.is_file()]
    return {path.relative_to(folder).as_posix(): path.read_bytes() for path in paths}


def name_file(name, content):
    """main.wasm becomes main.0123456789abcdef.wasm."""
    stem, _, kind = name.rpartition(".")
    return f"{stem}.{sign({'': content})}.{kind}"


def strip_map(script):
    """Nobody has the file that this names."""
    return re.sub(rb"\n//# sourceMappingURL=.*", b"", script)


def spare_typeface(manifest):
    families = [family for family in json.loads(manifest) if family["family"] != SPARE]
    figtree = next(family for family in families if family["family"] == "Figtree")
    return json.dumps([*families, {**figtree, "family": SPARE}]).encode()


def write_page(html, *, files, early, icon):
    """The page itself, with everything in it that is known by now."""
    background = "#" + re.search(r"ground = 0x(\w{6});", (ROOT / "apps/client/lib/theme.dart").read_text())[1]
    preloads = "\n  ".join(f'<link rel="preload" href="{name}" as="fetch" crossorigin>' for name in early)
    html = html.replace("BACKGROUND", background).replace("<!-- PRELOADS -->", preloads).replace("<!-- ICON -->", icon.strip())
    for name, packed in files.items():
        assert f'="{name}"' in html, f"index.html does not ask for {name}"
        html = html.replace(f'="{name}"', f'="{packed}"')
    return html


def make(built, letters, hls, revision, made_of):
    """All files of the folder, by their names. [made_of] stays in the start, for whoever has to know of what code all this is."""
    more = [path.name for path in built.glob("main.dart*") if path.suffix != ".map"]
    if sorted(more) != ["main.dart.js", "main.dart.mjs", "main.dart.wasm"]:
        sys.exit(f"Flutter has built other parts than this knows: {', '.join(sorted(more))}")

    engine, content, spare = read_folder(built / "canvaskit", ENGINE), read_folder(built / "assets"), read_folder(letters)
    content = {name: file for name, file in content.items() if not name.startswith(SPARE_FOLDER)}
    content["FontManifest.json"] = spare_typeface(content["FontManifest.json"])
    # Only browsers need it, so no other copy of the app has its licence.
    content["assets/licences/hls.txt"] = (hls / "LICENSE").read_bytes()
    spare = {name: file for name, file in spare.items() if not name.startswith(f"{SPARE.lower()}/")}
    folders = {"engine": engine, "content": {f"assets/{name}": file for name, file in content.items()}, "letters": spare}
    places = {name: f"{name}.{sign(files)}/" for name, files in folders.items()}
    made = {places[name] + path: file for name, files in folders.items() for path, file in files.items()}

    def add(name, content):
        made[packed := name_file(name, content)] = content
        return packed

    main = {part: add(f"main.{kind}", (built / f"main.dart.{kind}").read_bytes()) for part, kind in [("wasm", "wasm"), ("support", "mjs"), ("script", "js")]}
    player = add("hls.js", strip_map((hls / "dist/hls.min.js").read_bytes()))
    known = {**places, **main, "hls": player, "revision": revision, "madeOf": made_of}
    start = f"self.everyfinFiles = {json.dumps(known)};\n".encode() + (built / "flutter.js").read_bytes() + b"\n" + (PAGE / "start.js").read_bytes()
    fonts = {font["asset"]: None for family in json.loads(content["FontManifest.json"]) for font in family["fonts"]}
    page = write_page(
        (PAGE / "index.html").read_text(),
        files={"start.js": add("start.js", strip_map(start))} | {name: add(name, (PAGE / name).read_bytes()) for name in ("icon.svg", "icon.png")},
        early=[f"{places['content']}assets/{name}" for name in [*EARLY, *fonts]],
        icon=(PAGE / "icon.svg").read_text(),
    )
    return {**made, "index.html": page.encode()}


def pack(path):
    subprocess.run(["brotli", "--best", "--force", "--keep", path], check=True)
    pathlib.Path(f"{path}.gz").write_bytes(gzip.compress(path.read_bytes(), 9, mtime=0))


def write(made, folder):
    # Beside the old one, so that there is never half of it.
    new = folder.with_name(folder.name + ".new")
    shutil.rmtree(new, ignore_errors=True)
    for name, content in made.items():
        path = new / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
    with concurrent.futures.ThreadPoolExecutor(int(os.environ.get("JOBS", 4))) as pool:
        list(pool.map(pack, [new / name for name in made if pathlib.Path(name).suffix not in PACKED]))
    shutil.rmtree(folder, ignore_errors=True)
    new.rename(folder)


if __name__ == "__main__":
    if len(sys.argv) != 6:
        sys.exit(__doc__)
    built, letters, hls, folder = map(pathlib.Path, sys.argv[1:5])
    revision = json.loads(re.search(r"buildConfig = (\{.*\});", (built / "flutter_bootstrap.js").read_text())[1])["engineRevision"]
    write(make(built, letters, hls, revision, sys.argv[5]), folder)
