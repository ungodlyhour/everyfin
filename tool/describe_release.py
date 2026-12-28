#!/usr/bin/env python3
"""Writes down what a release has: tool/describe_release.py <folder with its packages> <version>

Every copy of the app asks GitHub for this file, newest.json, to find out which version is the newest. It has the size
and the SHA-256 of every package, so that the app knows both before it fetches one, and what docs/news.md says about the
version. Whoever puts another package into a release has to make this file anew, or nobody can install that one.

notes.md beside it is for the page of the release. It says the same, and who the packages for LG TVs, cars and servers are for.
"""
import hashlib, json, pathlib, re, sys

NEWS = pathlib.Path(__file__).resolve().parent.parent / "docs" / "news.md"
CAR = (
    "`everyfin-car.apk` is only for films on the screen of a parked car with Android Auto: you install it by hand, Google does not "
    "support it, it has not worked in a real car yet, and everybody else takes `everyfin.apk`. "
    "[How that goes](https://github.com/zackpollard/everyfin/blob/main/docs/car.md#films-on-the-screen-of-a-parked-car-from-a-phone)"
)
SERVERS = (
    "`everyfin-jellyfin.zip` is for whoever runs a Jellyfin server, so that everybody can watch there in a browser. Nobody downloads it by "
    "hand: in the Dashboard, under Plugins and Manage Repositories, add "
    "`https://github.com/zackpollard/everyfin/releases/latest/download/manifest.json`, then install Everyfin. "
    "[How that goes](https://github.com/zackpollard/everyfin/blob/main/plugin/README.md#installing-it)"
)
LG = (
    "`everyfin.ipk` is for LG TVs with webOS 26. It is new and has run on one TV so far. In the Homebrew Channel of a TV, the repository to "
    "add is `https://github.com/zackpollard/everyfin/releases/latest/download/webos.json`. "
    "[How to install it](https://github.com/zackpollard/everyfin/blob/main/README.md#trying-it-on-an-lg-tv)"
)
LONGEST = 280  # More than that is no longer read on a TV, and the app cuts it off.


def find_news(text, version):
    """What is written below the number of the version, in one line."""
    part = re.search(rf"^## {re.escape(version)}$(.*?)(?=^## |\Z)", text, re.MULTILINE | re.DOTALL)
    news = " ".join(part[1].split()) if part else ""
    if len(news) > LONGEST:
        raise ValueError(f"What is new in {version} has {len(news)} letters, and {LONGEST} are the most")
    return news


def describe(folder, version, news):
    packages = sorted(folder.glob(f"everyfin-{version}*"))
    if not packages:
        raise ValueError(f"No package of {version} in {folder}")
    return {
        "version": version,
        "news": news,
        "files": {
            package.name: {"size": package.stat().st_size, "sha256": hashlib.sha256(package.read_bytes()).hexdigest()}
            for package in packages
        },
    }


def write_notes(news, files):
    parts = [news] if news else []
    parts += [words for ending, words in ((".ipk", LG), ("-jellyfin.zip", SERVERS), ("-car.apk", CAR)) if any(name.endswith(ending) for name in files)]
    return "\n\n".join(parts) + "\n"


if __name__ == "__main__":
    folder, version = pathlib.Path(sys.argv[1]), sys.argv[2]
    news = find_news(NEWS.read_text(), version)
    if not news:
        print(f"docs/news.md says nothing about {version}", file=sys.stderr)
    release = describe(folder, version, news)
    (folder / "newest.json").write_text(json.dumps(release, indent=2) + "\n")
    (folder / "notes.md").write_text(write_notes(news, release["files"]))
