#!/usr/bin/env python3
"""Makes the folder where anybody can try the app on the site: the web app that tool/build_web.sh has built, with a Jellyfin that is
only pretended inside of its page.

  tool/build_try.py [<web app> [<folder>]]   By itself from apps/client/build/web into site/public/try, which git leaves out.
  tool/build_try.py --check [<folder>]       Says whether the folder is there, whole, and made of this very checkout.
  tool/build_try.py --count app              One checksum of all the code of the web app, which tool/build_web.sh writes into it.

The app is taken as it is. Only its start gets something before it: site/try/server and site/try/library.json, as one script. What
else lies in site/try is copied, in folders whose names have a checksum of what is in them, so that a browser can keep it for ever."""
import collections, hashlib, json, pathlib, re, shutil, sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from pack_web import name_file, read_folder, sign

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "site/try"
FOLDER = ROOT / "site/public/try"
# Each may name only what stands before it.
MODULES = ["shapes", "guide", "stream", "library", "recordings", "answers", "frame", "page"]
DATA = ["pictures", "play", "previews"]
# Of what the folder is made: the web app, and the server that is put before it.
SOURCES = json.loads((SOURCE / "sources.json").read_text())
STAMP = "made-of.json"
# Cloudflare takes no larger file: https://developers.cloudflare.com/workers/platform/limits/
LARGEST_FILE = 25 * 1024 * 1024


def join(read=lambda name: (SOURCE / "server" / f"{name}.js").read_text()):
    """All parts of the pretended server as one script, without what only somebody who reads them needs."""
    parts = []
    for name in MODULES:
        code = re.sub(r"^import .* from '\./.*';\n", "", read(name), flags=re.M)
        code = re.sub(r"^\s*(//.*|/\*\*.*\*/)\n|^/\*\*(?:.|\n)*?\*/\n", "", code, flags=re.M)
        parts.append(re.sub(r"^export ", "", code, flags=re.M))
    script = "".join(parts)
    assert not re.search(r"^(import|export)\b", script, re.M), "a part of the pretended server is imported in a way that this does not know"
    return script


def begin(folders):
    """What the page does before anything of the app."""
    library = json.dumps(json.loads((SOURCE / "library.json").read_text()), ensure_ascii=False, separators=(",", ":"))
    return f"(() => {{\n'use strict';\n{join()}self.everyfinTry = pretend(self, {library}, {json.dumps(folders)});\n}})();\n".encode()


def list_files(path):
    """The names of all files in a folder, or that of the file itself."""
    found = (ROOT / path).rglob("*") if (ROOT / path).is_dir() else [ROOT / path]
    return sorted(file.relative_to(ROOT).as_posix() for file in found if file.is_file())


def count(files):
    """One checksum of many files, by their names. infra/domain/site.tf counts in the same way."""
    lines = sorted(f"{hashlib.sha256(content).hexdigest()} {name}" for name, content in files.items())
    return hashlib.sha256("\n".join(lines).encode()).hexdigest()


def count_sources(part):
    return count({name: (ROOT / name).read_bytes() for path in SOURCES[part] for name in list_files(path)})


def list_ahead(page, start, known):
    """What the start page has a browser fetch before somebody presses anything, see site/public/live.js: what every browser begins with,
    and what start.js takes in Chromium ("wasm") and in all others ("script")."""
    engine = known["engine"]
    return {
        "all": [*re.findall(r'rel="preload" href="([^"]+)"', page), start, known["hls"]],
        "wasm": [f"{engine}skwasm.js", f"{engine}skwasm.wasm", known["support"], known["wasm"]],
        "script": [f"{engine}canvaskit.js", f"{engine}canvaskit.wasm", known["script"]],
    }


def read_app(app):
    """All files of the web app. Whatever is wrong with them ends this here: a part is not what its name says, one that the app asks
    for is not there, or all of it was built of other code. Their dates say nothing about any of that."""
    files = {name: content for name, content in read_folder(app).items() if not name.endswith((".br", ".gz"))}
    remedy = "tool/build_web.sh makes it"
    page = files.get("index.html", b"").decode()
    [start] = re.findall(r'"(start\.[0-9a-f]{16}\.js)"', page) or sys.exit(f"There is no web app in {app}. {remedy}")
    folders = collections.defaultdict(dict)
    for name, content in files.items():
        folder, _, path = name.partition("/")
        if path:
            folders[folder][path] = content
        elif name != "index.html" and name_file(re.sub(r"\.[0-9a-f]{16}(?=\.)", "", name), content) != name:
            sys.exit(f"{name} in {app} is not what its name says. {remedy} anew")
    for folder, content in folders.items():
        if folder != f"{folder.partition('.')[0]}.{sign(content)}":
            sys.exit(f"The folder {folder} in {app} is not what its name says. {remedy} anew")

    if start not in files:
        sys.exit(f"The web app in {app} has no {start}. {remedy} anew")
    known = json.loads(re.match(rb"self\.everyfinFiles = (.*);\n", files[start])[1])
    made_of = known.pop("madeOf", None)
    known.pop("revision", None)
    ahead = list_ahead(page, start, known)
    asked = {*known.values(), *sum(ahead.values(), []), *re.findall(r'(?:src|href)="([^"]+)"', page)}
    if missing := sorted(name for name in asked if name.rstrip("/") not in files.keys() | folders.keys()):
        sys.exit(f"The web app in {app} has no {missing[0]}. {remedy} anew")
    if made_of != count_sources("app"):
        sys.exit(f"The web app in {app} is made of other code than this checkout has. {remedy} anew")
    return files, start, ahead


def make(app):
    """All files of the folder, by their names."""
    files, old, ahead = read_app(app)
    folders = {}
    for part in DATA:
        found = read_folder(SOURCE / part)
        folders[part] = f"{part}.{sign(found)}"
        files |= {f"{folders[part]}/{name}": content for name, content in found.items()}

    start = begin(folders) + files.pop(old)
    new = name_file("start.js", start)
    page = files["index.html"].decode()
    page = page.replace(f'"{old}"', f'"{new}"').replace("<title>Everyfin</title>", "<title>Everyfin, to try out</title>")
    ahead["all"] = [new if name == old else name for name in ahead["all"]]
    files |= {new: start, "index.html": page.encode(), "ahead.json": json.dumps(ahead).encode()}
    if too_large := [name for name, content in files.items() if len(content) > LARGEST_FILE]:
        sys.exit(f"too large for Cloudflare: {', '.join(too_large)}")
    return files


def write(files, folder):
    shutil.rmtree(folder, ignore_errors=True)
    for name, content in files.items():
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)


def build(app, folder):
    """Makes the folder, with a stamp that says of what it is made and which files it has."""
    files = make(app)
    made_of = {part: count_sources(part) for part in SOURCES} | {"files": count(files)}
    write(files | {STAMP: (json.dumps(made_of) + "\n").encode()}, folder)
    return files


def check(folder):
    """What infra/domain/site.tf asks as well before it puts anything online."""
    remedy = "tool/build_web.sh and tool/build_try.py make it"
    if not (folder / STAMP).exists():
        return f"There is no try-out in {folder}: {remedy}"
    files = read_folder(folder)
    made_of = json.loads(files.pop(STAMP))
    old = [part for part in SOURCES if made_of.get(part) != count_sources(part)]
    if old:
        return f"The try-out in {folder} is made of another {' and another '.join(old)} than this checkout has: {remedy} anew"
    return None if made_of.get("files") == count(files) else f"In {folder} are not the files that were made: {remedy} anew"


if __name__ == "__main__":
    arguments = sys.argv[1:]
    if arguments[:1] == ["--check"]:
        sys.exit(check(pathlib.Path(arguments[1]) if len(arguments) > 1 else FOLDER))
    if arguments[:1] == ["--count"] and arguments[1:] in [[part] for part in SOURCES]:
        sys.exit(print(count_sources(arguments[1])))
    if len(arguments) > 2 or any(argument.startswith("-") for argument in arguments):
        sys.exit(__doc__)
    folder = pathlib.Path(arguments[1]) if len(arguments) > 1 else FOLDER
    files = build(pathlib.Path(arguments[0]) if arguments else ROOT / "apps/client/build/web", folder)
    print(f"{len(files)} files, {sum(map(len, files.values())) / 1e6:.1f} MB in {folder}")
