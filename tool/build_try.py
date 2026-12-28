#!/usr/bin/env python3
"""Makes the folder where anybody can try the app on the site: the web app that tool/build_web.sh has built, with a Jellyfin that is
only pretended inside of its page.

  tool/build_try.py [<web app> [<folder>]]   By itself from apps/client/build/web into site/public/try, which git leaves out.
  tool/build_try.py --check [<folder>]       Says whether the folder is there and made of this very checkout.

The app is taken as it is. Only its start gets something before it: site/try/server and site/try/library.json, as one script. What
else lies in site/try is copied, in folders whose names have a checksum of what is in them, so that a browser can keep it for ever."""
import hashlib, json, pathlib, re, shutil, sys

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


def describe_sources():
    """infra/domain/site.tf counts in the same way, and puts nothing online that was made of anything else."""
    lines = {part: [f"{hashlib.sha256((ROOT / name).read_bytes()).hexdigest()} {name}" for path in paths for name in list_files(path)] for part, paths in SOURCES.items()}
    return {part: hashlib.sha256("\n".join(sorted(all_of_it)).encode()).hexdigest() for part, all_of_it in lines.items()}


def find_newer(app, sources):
    """What has been changed since the web app was built, or None."""
    built = (app / "index.html").stat().st_mtime
    return next((path for path in sources if path.stat().st_mtime > built), None)


def make(app):
    """All files of the folder, by their names."""
    files = {name: content for name, content in read_folder(app).items() if not name.endswith((".br", ".gz"))}
    folders = {}
    for part in DATA:
        found = read_folder(SOURCE / part)
        folders[part] = f"{part}.{sign(found)}"
        files |= {f"{folders[part]}/{name}": content for name, content in found.items()}

    [old] = [name for name in files if re.fullmatch(r"start\.[0-9a-f]{16}\.js", name)]
    start = begin(folders) + files.pop(old)
    new = name_file("start.js", start)
    page = files["index.html"].decode()
    assert page.count(f'"{old}"') == 1, "index.html does not ask for the start of the app"
    page = page.replace(f'"{old}"', f'"{new}"').replace("<title>Everyfin</title>", "<title>Everyfin, to try out</title>")
    files |= {new: start, "index.html": page.encode()}
    too_large = [name for name, content in files.items() if len(content) > LARGEST_FILE]
    assert not too_large, f"too large for Cloudflare: {too_large}"
    return files


def write(files, folder):
    shutil.rmtree(folder, ignore_errors=True)
    for name, content in files.items():
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)


def check(folder):
    made_of = folder / STAMP
    if not made_of.exists():
        return f"There is no try-out in {folder}: tool/build_web.sh and tool/build_try.py make it"
    old = [name for name, now in describe_sources().items() if json.loads(made_of.read_text()).get(name) != now]
    return f"The try-out in {folder} is made of another {' and another '.join(old)} than this checkout has: tool/build_web.sh and tool/build_try.py make it anew" if old else None


if __name__ == "__main__":
    arguments = sys.argv[1:]
    if arguments[:1] == ["--check"]:
        sys.exit(check(pathlib.Path(arguments[1]) if len(arguments) > 1 else FOLDER))
    if len(arguments) > 2 or any(argument.startswith("-") for argument in arguments):
        sys.exit(__doc__)
    app = pathlib.Path(arguments[0]) if arguments else ROOT / "apps/client/build/web"
    folder = pathlib.Path(arguments[1]) if len(arguments) > 1 else FOLDER
    if not (app / "index.html").exists():
        sys.exit(f"There is no web app in {app}. tool/build_web.sh makes it")
    if newer := find_newer(app, [ROOT / name for path in SOURCES["app"] for name in list_files(path)]):
        sys.exit(f"The web app in {app} is older than {newer.relative_to(ROOT)}. tool/build_web.sh makes it anew")
    files = make(app)
    write(files | {STAMP: (json.dumps(describe_sources()) + "\n").encode()}, folder)
    print(f"{len(files)} files, {sum(map(len, files.values())) / 1e6:.1f} MB in {folder}")
