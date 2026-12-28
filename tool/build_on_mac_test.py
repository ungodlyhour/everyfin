#!/usr/bin/env python3
"""Checks that a build on the Mac finds everything there that it reads. The Mac is a folder here, and what builds is pretended."""
import os, pathlib, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
ROOT = pathlib.Path(__file__).resolve().parent.parent
# Runs what is meant for the Mac in the folder that stands for it.
SSH = """#!/usr/bin/env bash
shift
cd "$PRETENDED_MAC" && exec bash -c "$*"
"""
# Every build over there begins with this. It copies the code as a real one does, and leaves an app to bring back.
NICE = """#!/usr/bin/env bash
[[ $1 != */tool/build_*.sh ]] && exit
source "${1%/*}/env.sh" && copy_code "$root/.toolchain/copy" && mkdir -p "$root/apps/client/build/$KIND" && touch "$root/apps/client/build/$KIND/app"
"""


class OnTheMac(unittest.TestCase):
    def test_brings_all_of_the_code(self):
        for kind in ("ios", "tvos"):
            with self.subTest(kind), tempfile.TemporaryDirectory() as place:
                place = pathlib.Path(place)
                (place / "mac").mkdir()
                code = place / "code"
                subprocess.run(["git", "clone", "-q", "--shared", ROOT, code], check=True)
                subprocess.run(["rsync", "-a", "--exclude=.toolchain", f"{ROOT}/tool", code], check=True)
                for name, content in (("ssh", SSH), ("nice", NICE)):
                    (place / name).write_text(content)
                    (place / name).chmod(0o755)
                surroundings = os.environ | {"PATH": f"{place}:{os.environ['PATH']}", "MAC": "mac", "PRETENDED_MAC": str(place / "mac"), "KIND": kind}

                done = subprocess.run([code / f"tool/build_{kind}.sh"], env=surroundings, capture_output=True, text=True, timeout=120)

                self.assertEqual(done.returncode, 0, done.stderr)
                there = place / "mac/everyfin-build" / kind
                self.assertEqual(sorted(file.name for file in (there / ".toolchain/copy/plugin/examples").iterdir()),
                                 sorted(file.name for file in (ROOT / "plugin/examples").iterdir()))
                self.assertTrue((code / f"apps/client/build/{kind}/app").exists())


if __name__ == "__main__":
    unittest.main()
