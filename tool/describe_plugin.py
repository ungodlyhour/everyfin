#!/usr/bin/env python3
"""Writes what Jellyfin reads about the plugin, for tool/build_plugin.sh.

  tool/describe_plugin.py meta <version>                 what lies in the package: meta.json
  tool/describe_plugin.py catalogue <package> <version>  what an administrator adds to Jellyfin's repositories: manifest.json

The catalogue names one version, the one of its release. Its address is always the same, because GitHub leads
releases/latest/download/manifest.json to the newest release.
"""
import datetime, hashlib, json, pathlib, re, subprocess, sys

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import describe_release

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPOSITORY = "ungodlyhour/everyfin"
PICTURE = "everyfin.png"


def describe(version):
    # Older servers do not offer it to anybody, and newer ones do. There is no word for a newest one.
    oldest_server = re.search(r'"Jellyfin.Controller" Version="([^"]+)"', (ROOT / "plugin/Everyfin/Everyfin.csproj").read_text())[1]
    return {
        "guid": "8bb28105-4e1b-44b2-b182-183a628b20bf",
        "name": "Everyfin",
        "overview": "Watch in a browser with Everyfin",
        "description": "Puts Everyfin, another app for Jellyfin, on this server. Everybody with an account opens it in a browser, "
        'at the address of the server with "/everyfin" at its end.',
        "owner": "Everyfin",
        "category": "General",
        "imagePath": PICTURE,
        "version": ".".join((version.split(".") + ["0"])[:4]),
        "targetAbi": f"{oldest_server}.0",
    }


def catalogue(package, version, news, time):
    plugin = describe(version)
    return [
        {name: plugin[name] for name in ("guid", "name", "overview", "description", "owner", "category")}
        | {
            "imageUrl": f"https://raw.githubusercontent.com/{REPOSITORY}/v{version}/plugin/package/{PICTURE}",
            "versions": [
                {
                    "version": plugin["version"],
                    "changelog": news,
                    "targetAbi": plugin["targetAbi"],
                    "sourceUrl": f"https://github.com/{REPOSITORY}/releases/download/v{version}/{package.name}",
                    "checksum": hashlib.md5(package.read_bytes()).hexdigest(),
                    "timestamp": time,
                }
            ],
        }
    ]


def find_time():
    """When the code was last changed, so that the same code makes the same catalogue."""
    seconds = subprocess.check_output(["git", "-C", ROOT, "log", "-1", "--format=%ct"], text=True)
    return datetime.datetime.fromtimestamp(int(seconds), datetime.UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["meta", version]:
            result = describe(version)
        case ["catalogue", package, version]:
            news = describe_release.find_news(describe_release.NEWS.read_text(), version)
            result = catalogue(pathlib.Path(package), version, news, find_time())
        case _:
            sys.exit(__doc__)
    print(json.dumps(result, indent=2))
