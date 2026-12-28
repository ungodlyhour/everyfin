#!/usr/bin/env python3
"""Checks how Flutter's engine for LG TVs gets to GitHub with release_webos_engine.sh and from there with webos_engine.sh, and that nobody
takes its release for a version of the app. Docker, GitHub and Flutter are pretended, and the engine is a few letters."""
import fnmatch, hashlib, os, pathlib, pwd, re, shutil, subprocess, tempfile, unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
FILES = {"libflutter_engine.so": "for the TV", "icudtl.dat": "languages", "gen_snapshot": "for this PC"}
PROGRAMS = {
    # Makes what each step inside would leave.
    "docker": """echo "docker $*" >>"$HERE/asked"
case "$*" in
  *" make_engine") mkdir -p "$MADE/engine"; cp "$HERE"/good/* "$MADE/engine/" ;;
  *" fetch archive") mkdir -p "$MADE/kit" ;;
  *" make_program") mkdir -p "$MADE/program"; echo program >"$MADE/program/everyfin" ;;
esac""",
    # As curl does it: what it got goes into a file, and the answer to whoever asked. Without an address there it gets a no.
    "curl": """[ ! -e "$HERE/offline" ] || exit 6
while (($# > 1)); do [ "$1" != -o ] || out=$2; shift; done
echo "curl $1" >>"$HERE/asked"
file=$HERE/github/${1#https://github.com/zackpollard/everyfin/releases/download/}
if [ -f "$file" ]; then cp "$file" "$out"; printf 200; else echo "Not Found" >"$out"; printf 404; fi""",
    "gh": """printf '%s\\n' "$@" >"$HERE/release"
mkdir -p "$HERE/github/$3"
for file in "$@"; do [[ $file != */* || $file == */notes.md || ! -f $file ]] || cp "$file" "$HERE/github/$3/"; done""",
}


class Engine(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.here = pathlib.Path(folder.name)
        self.made = self.here / "made"
        self.code = self.here / "code"
        self.recipe = self.code / "tool/toolchain"
        flutter = self.here / "flutter"
        for name, text in PROGRAMS.items():
            self.write(f"bin/{name}", f"#!/usr/bin/env bash\n{text}\n").chmod(0o755)
        for name, text in FILES.items():
            self.write(f"good/{name}", text)
        self.write("flutter/bin/cache/pkg/sky_engine/LICENSE", "Everybody may")
        self.git(flutter, "init", "--quiet")
        self.git(flutter, "commit", "--quiet", "--allow-empty", "--message", "Flutter")

        self.recipe.mkdir(parents=True)
        for name in (ROOT / "tool/toolchain").glob("*webos*"):
            shutil.copy(name, self.recipe)
        env = (ROOT / "tool/env.sh").read_text()
        self.write("code/tool/env.sh", re.sub("(?m)^flutter_commit=.*", f"flutter_commit={self.git(flutter, 'rev-parse', 'HEAD')}", env))
        sums = [f"{hashlib.sha256(text.encode()).hexdigest()}  engine/{name}\n" for name, text in FILES.items()]
        for name in ("webos_engine", "webos_4_engine"):
            self.write(f"code/tool/toolchain/{name}.sha256", "".join(sums))
        self.git(self.code, "init", "--quiet")
        self.land()
        self.key = self.run_it("webos_engine.sh", "key").stdout.strip()

    def write(self, name, text):
        file = self.here / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)
        return file

    def git(self, folder, *command):
        settings = {"GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull}
        who = ["-c", "user.name=Someone", "-c", "user.email=someone@example.org", "-c", "maintenance.auto=false"]
        return subprocess.run(["git", "-C", folder, *who, *command], check=True, capture_output=True, text=True, env={**os.environ, **settings}).stdout.strip()

    def land(self):
        self.git(self.code, "add", ".")
        self.git(self.code, "commit", "--quiet", "--message", "a change")
        self.git(self.code, "update-ref", "refs/remotes/origin/main", "HEAD")

    def run_it(self, script, *words, **environment):
        settings = {
            "HERE": self.here,
            "MADE": self.made,
            "WEBOS_ENGINE_ROOT": self.made,
            "OFFICIAL_FLUTTER_ROOT": self.here / "flutter",
            "PATH": f"{self.here / 'bin'}:{os.environ['PATH']}",
        }
        others = {name: value for name, value in os.environ.items() if name not in {"FOR_WEBOS_4", "FROM_SOURCE", "KEEP_SOURCE"}}
        return subprocess.run([self.recipe / script, *words], capture_output=True, text=True, env={**others, **settings, **environment})

    def asked(self):
        """What was asked of Docker and of GitHub since the last time."""
        file = self.here / "asked"
        lines = file.read_text().splitlines() if file.exists() else []
        file.unlink(missing_ok=True)
        return lines

    def has_made_it(self):
        return any(line.endswith(" make_engine") for line in self.asked())

    def files(self):
        return {name: (self.made / "engine" / name).read_text() for name in FILES}

    def release(self):
        """Makes the engine here, puts it on GitHub, and takes it away again here."""
        self.assertEqual(self.run_it("webos_engine.sh").returncode, 0)
        run = self.run_it("release_webos_engine.sh", "publish")
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        shutil.rmtree(self.made)
        self.asked()

    def test_is_made_here_where_github_has_none(self):
        run = self.run_it("webos_engine.sh")

        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertIn(f"no engine for LG TVs called {self.key}", run.stdout)
        self.assertTrue(self.has_made_it())
        self.assertEqual(self.files(), FILES)
        self.assertFalse((self.made / "source").exists())

    def test_comes_from_github_where_it_has_been_put(self):
        self.release()

        run = self.run_it("webos_engine.sh")

        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertFalse(self.has_made_it())
        self.assertEqual(self.files(), FILES)
        self.assertEqual((self.made / "engine/key").read_text().strip(), self.key)
        self.assertFalse((self.made / "engine.new").exists())

    def test_that_is_here_already_is_neither_fetched_nor_made(self):
        self.release()
        self.run_it("webos_engine.sh")
        self.asked()

        self.assertEqual(self.run_it("webos_engine.sh").returncode, 0)

        asked = self.asked()
        self.assertFalse([line for line in asked if line.startswith("curl") or line.endswith("make_engine")], asked)

    def test_is_made_here_for_whoever_wants_that(self):
        self.release()

        self.assertEqual(self.run_it("webos_engine.sh", FROM_SOURCE="yes").returncode, 0)

        asked = self.asked()
        self.assertFalse([line for line in asked if line.startswith("curl")])
        self.assertTrue([line for line in asked if line.endswith("make_engine")])

    def test_is_not_made_without_a_network_which_is_said(self):
        self.write("offline", "")

        run = self.run_it("webos_engine.sh")

        self.assertEqual(run.returncode, 1)
        self.assertIn("Is there a network?", run.stdout)
        self.assertFalse(self.has_made_it())

    def test_that_is_another_one_is_not_taken(self):
        self.release()
        self.write("other/engine/libflutter_engine.so", "from somebody else")
        for name in ("icudtl.dat", "gen_snapshot"):
            self.write(f"other/engine/{name}", FILES[name])
        subprocess.run(["tar", "-cJf", self.here / f"github/webos-engine-{self.key}/webos-engine.tar.xz", "-C", self.here / "other", "engine"], check=True)

        run = self.run_it("webos_engine.sh")

        self.assertEqual(run.returncode, 1)
        self.assertIn("none of it is used", run.stdout)
        self.assertFalse((self.made / "engine").exists())
        self.assertFalse(self.has_made_it())

    def test_for_webos_4_is_another_one_against_older_libraries(self):
        key = self.run_it("webos_engine.sh", "key", FOR_WEBOS_4="yes").stdout.strip()

        run = self.run_it("webos_engine.sh", FOR_WEBOS_4="yes")

        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertNotEqual(key, self.key)
        self.assertEqual((self.made / "engine/key").read_text().strip(), key)
        sources = (self.made / "recipe/webos_sources.txt").read_text()
        self.assertIn("libc6_2.24", sources)
        self.assertNotIn("libc6_2.28", sources)
        self.assertIn("kit archive", sources)
        self.assertIn("FcPatternGetWithBinding", (self.made / "recipe/webos_engine.patch").read_text())
        self.assertEqual(self.run_it("webos_engine.sh", "key").stdout.strip(), self.key)

    def test_goes_out_as_no_version_of_the_app_and_never_as_the_newest_release(self):
        self.release()

        words = (self.here / "release").read_text().splitlines()
        tag = words[2]
        self.assertEqual(words[:2], ["release", "create"])
        self.assertEqual(tag, f"webos-engine-{self.key}")
        # GitHub leads releases/latest, where every copy of the app looks, to the newest one that is none of these.
        self.assertIn("--prerelease", words)
        self.assertIn("--latest=false", words)
        self.assertEqual(words[words.index("--target") + 1], self.git(self.code, "rev-parse", "HEAD"))
        self.assertEqual({file.name for file in (self.here / "github" / tag).iterdir()}, {"webos-engine.tar.xz", "LICENSE", "SHA256SUMS"})
        # And no job makes a version of the app from this tag.
        workflow = (ROOT / ".github/workflows/release.yml").read_text()
        (versions,) = re.findall(r"tags: \['([^']+)'\]", workflow)
        self.assertTrue(fnmatch.fnmatch("v0.4.0", versions))
        self.assertFalse(fnmatch.fnmatch(tag, versions))

    def test_is_only_packed_without_the_word_for_more(self):
        self.run_it("webos_engine.sh")

        self.assertEqual(self.run_it("release_webos_engine.sh").returncode, 0)

        self.assertFalse((self.here / "release").exists())
        notes = (self.made / "release/notes.md").read_text()
        for known in (self.git(self.code, "rev-parse", "HEAD"), self.git(self.here / "flutter", "rev-parse", "HEAD"), "engine/gen_snapshot"):
            self.assertIn(known, notes)
        listed = subprocess.run(["tar", "-tJvf", self.made / "release/webos-engine.tar.xz"], check=True, capture_output=True, text=True).stdout
        self.assertEqual({line.split()[-1] for line in listed.splitlines()}, {"engine/", "LICENSE", *(f"engine/{name}" for name in FILES)})
        self.assertEqual({line.split()[1] for line in listed.splitlines()}, {"0/0"})

    def test_does_not_go_out_with_something_of_this_pc_or_of_lg_in_it(self):
        self.run_it("webos_engine.sh")
        for text in (f"{pwd.getpwuid(os.getuid()).pw_dir}/", "192.168.1.20", "LG Electronics"):
            with self.subTest(text):
                self.write("flutter/bin/cache/pkg/sky_engine/LICENSE", text)

                run = self.run_it("release_webos_engine.sh", "publish")

                self.assertEqual(run.returncode, 1)
                self.assertIn("LICENSE", run.stdout)
                self.assertFalse((self.here / "release").exists())

    def test_does_not_go_out_before_main_says_how_to_make_it(self):
        with (self.recipe / "webos_engine.patch").open("a") as patch:
            patch.write("another line\n")
        self.run_it("webos_engine.sh")

        run = self.run_it("release_webos_engine.sh", "publish")

        self.assertEqual(run.returncode, 1)
        self.assertIn("has to land first", run.stdout)
        self.assertFalse((self.here / "release").exists())
        self.land()
        self.assertEqual(self.run_it("release_webos_engine.sh", "publish").returncode, 0)


if __name__ == "__main__":
    unittest.main()
