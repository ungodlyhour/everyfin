#!/usr/bin/env python3
"""Writes what the Homebrew Channel of an LG TV reads about the app: tool/describe_webos.py <package>

That is webos.json, which somebody adds there once as a repository. Its address is always the same, because GitHub leads
releases/latest/download/webos.json to the newest release, so from then on they find each new version there. Its form is that of
https://repo.webosbrew.org/api/apps.json, as far as the Homebrew Channel (0.8.0) looks at it. Its list wants to know the size of the
whole list as well, and what a TV has to have, though no version so far uses either.
"""
import hashlib, json, pathlib, sys

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import webos_package

REPOSITORY = "ungodlyhour/everyfin"
PICTURE = "apps/client/webos/meta/largeIcon.png"


def describe(package):
    package = pathlib.Path(package)
    _, info, files, _ = webos_package.read(package)
    known = {
        "id": info["id"],
        "title": info["title"],
        "iconUri": f"https://raw.githubusercontent.com/{REPOSITORY}/v{info['version']}/{PICTURE}",
    }
    return {
        "paging": {"page": 1, "count": 1, "maxPage": 1, "itemsTotal": 1, "prevUrl": None, "nextUrl": None},
        "packages": [
            known
            | {
                "shortDescription": "Another app for Jellyfin: films, series, live TV, recordings, music, photos and books. It needs webOS 26.",
                "category": "homemedia",
                "requirements": {"webosRelease": ">=11.2"},
                # In here and not in a file of its own. So one question is enough, and both are always of the same version.
                "manifest": known
                | {
                    "version": info["version"],
                    "type": info["type"],
                    "sourceUrl": f"https://github.com/{REPOSITORY}",
                    "rootRequired": False,
                    "ipkUrl": f"https://github.com/{REPOSITORY}/releases/download/v{info['version']}/{package.name}",
                    "ipkHash": {"sha256": hashlib.sha256(package.read_bytes()).hexdigest()},
                    "ipkSize": package.stat().st_size,
                    "installedSize": sum(map(len, files.values())),
                },
            }
        ],
    }


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    print(json.dumps(describe(sys.argv[1]), indent=2))
