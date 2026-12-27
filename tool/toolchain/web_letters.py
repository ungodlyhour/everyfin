#!/usr/bin/env python3
"""Fetches the letters that Flutter takes from Google in a browser as soon as a text has one that the app's own typefaces do
not know, such as Chinese. The web app hands them out itself, so that no page of it asks anybody but the server.

  tool/toolchain/web_letters.py <folder of Flutter> <folder>

Prints one checksum of all of them, which tool/setup.sh compares."""
import concurrent.futures, hashlib, pathlib, re, sys, urllib.request

ENGINE = "engine/src/flutter/lib/web_ui/lib/src/engine"
SOURCE = "https://fonts.gstatic.com/s/"


def find_names(flutter):
    """What the engine of this Flutter may ask for, below the address that it is given."""
    texts = [path.read_text() for path in sorted((pathlib.Path(flutter) / ENGINE).rglob("*font*.dart"))]
    return sorted({name for text in texts for name in re.findall(r"[}']([\w/-]+(?:\.\d+)?\.woff2)'", text)})


def fetch(name, folder):
    path = folder / name
    if not path.exists():
        with urllib.request.urlopen(SOURCE + name, timeout=60) as answer:
            content = answer.read()
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
    return path.read_bytes()


def main(flutter, folder):
    folder, names = pathlib.Path(folder), find_names(flutter)
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        contents = list(pool.map(lambda name: fetch(name, folder), names))
    for path in [path for path in folder.rglob("*") if path.is_file() and path.relative_to(folder).as_posix() not in names]:
        path.unlink()
    total = hashlib.sha256()
    for name, content in zip(names, contents):
        total.update(f"{hashlib.sha256(content).hexdigest()}  {name}\n".encode())
    print(total.hexdigest())


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
