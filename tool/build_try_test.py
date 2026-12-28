#!/usr/bin/env python3
"""tool/build_try.py, with a web app that has nothing in it."""
import json, pathlib, re, shutil, subprocess, sys, tempfile, unittest, unittest.mock

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import build_try
from pack_web import name_file, sign

# site/_headers has a browser keep these for ever.
KEPT = re.compile(r"^/try/(\w+)\.\*$", re.M)


def has_tofu():
    return bool(shutil.which("tofu")) and subprocess.run(["tofu", "version"], capture_output=True).returncode == 0


class BuildTryTest(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.app = self.folder / "web"
        self.build_app()

    def build_app(self, made_of=None):
        """As tool/pack_web.py names everything, from the code of this checkout unless [made_of] says another one."""
        shutil.rmtree(self.app, ignore_errors=True)
        self.main = self.save("main.wasm", b"the app")
        self.words = self.save_folder("content", {"assets/en.json": b"words"})
        letters = self.save_folder("letters", {"noto.woff2": b"letters"})
        self.engine = self.save_folder("engine", {f"{name}.{kind}": b"draws" for name in ("skwasm", "canvaskit") for kind in ("js", "wasm")})
        parts = {name: self.save(file, name.encode()) for name, file in {"support": "main.mjs", "script": "main.js", "hls": "hls.js"}.items()}
        self.parts = {"wasm": self.main, "engine": self.engine, "content": self.words, "letters": letters, **parts}
        known = {**self.parts, "revision": "1", "madeOf": made_of or build_try.count_sources("app")}
        self.start = self.save("start.js", f"self.everyfinFiles = {json.dumps(known)};\nthe app begins".encode())
        self.icon = self.save("icon.svg", b"an icon")
        self.write("index.html", f'<title>Everyfin</title><link rel="icon" href="{self.icon}"><link rel="preload" href="{self.words}assets/en.json" as="fetch"><script src="{self.start}"></script>'.encode())
        for name in (self.start, self.main):
            self.write(f"{name}.br", b"packed")
            self.write(f"{name}.gz", b"packed")

    def write(self, name, content):
        path = self.app / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)

    def save(self, name, content):
        self.write(named := name_file(name, content), content)
        return named

    def save_folder(self, name, files):
        for path, content in files.items():
            self.write(f"{name}.{sign(files)}/{path}", content)
        return f"{name}.{sign(files)}/"

    def assert_refused(self, reason):
        with self.assertRaisesRegex(SystemExit, reason):
            build_try.make(self.app)

    def test_the_app_stays_as_it_is_and_the_server_comes_before_it(self):
        files = build_try.make(self.app)
        self.assertEqual(files[self.main], b"the app")
        self.assertEqual(files[f"{self.words}assets/en.json"], b"words")
        [start] = [name for name in files if name.startswith("start.")]
        self.assertIn(f'src="{start}"', files["index.html"].decode())
        script = files[start].decode()
        self.assertTrue(script.endswith("the app begins"))
        self.assertNotRegex(script, r"(?m)^\s*(import|export)\b|^\s*//")

    def test_a_browser_can_fetch_in_advance_what_the_app_begins_with(self):
        files = build_try.make(self.app)
        ahead = json.loads(files["ahead.json"])
        [start] = [name for name in files if name.startswith("start.")]
        self.assertEqual(ahead["all"], [f"{self.words}assets/en.json", start, self.parts["hls"]])
        self.assertEqual(ahead["wasm"], [f"{self.engine}skwasm.js", f"{self.engine}skwasm.wasm", self.parts["support"], self.main])
        self.assertEqual(ahead["script"], [f"{self.engine}canvaskit.js", f"{self.engine}canvaskit.wasm", self.parts["script"]])
        for name in sum(ahead.values(), []):
            self.assertIn(name, files)

    def test_cloudflare_packs_files_by_itself(self):
        files = build_try.make(self.app)
        self.assertEqual([name for name in files if re.search(r"\.(br|gz)$", name)], [])

    def test_everything_but_the_page_has_a_checksum_in_its_name_and_is_kept(self):
        kept = set(KEPT.findall((build_try.ROOT / "site/_headers").read_text()))
        for name in build_try.make(self.app):
            if name not in ("index.html", "ahead.json"):
                self.assertRegex(name, r"^\w+\.[0-9a-f]{16}(\.|/)")
                self.assertIn(name.partition(".")[0], kept)

    def test_the_start_is_a_script_that_a_browser_can_read(self):
        files = build_try.make(self.app)
        path = self.folder / "begin.js"
        path.write_bytes(build_try.begin({}))
        if shutil.which("node"):
            subprocess.run(["node", "--check", path], check=True)
        self.assertGreater(len(files), 500)

    def test_nothing_that_cloudflare_would_refuse(self):
        files = build_try.make(self.app)
        self.assertLess(max(map(len, files.values())), build_try.LARGEST_FILE)
        with unittest.mock.patch.object(build_try, "LARGEST_FILE", 5):
            self.assert_refused("too large for Cloudflare: .*main")

    def test_an_app_of_other_code_is_noticed_however_new_its_files_are(self):
        self.build_app(made_of="another")
        self.assert_refused("made of other code than this checkout has")

    def test_an_app_that_does_not_say_what_it_is_made_of_is_refused(self):
        with unittest.mock.patch.object(build_try, "count_sources", return_value=None):
            self.build_app()
        self.assert_refused("made of other code than this checkout has")

    def test_an_app_with_a_part_missing_or_changed_is_refused(self):
        changes = {
            "its page": lambda: (self.app / "index.html").unlink(),
            "its start": lambda: (self.app / self.start).unlink(),
            "the app itself": lambda: (self.app / self.main).unlink(),
            "its icon": lambda: (self.app / self.icon).unlink(),
            "all of a folder": lambda: shutil.rmtree(self.app / self.words),
            "a file more in a folder": lambda: self.write(f"{self.words}more.json", b"more"),
            "another app under the same name": lambda: self.write(self.main, b"another"),
            "other words under the same name": lambda: self.write(f"{self.words}assets/en.json", b"others"),
        }
        for what, change in changes.items():
            with self.subTest(what):
                self.build_app()
                change()
                self.assert_refused("tool/build_web.sh makes it")

    def test_it_is_made_of_things_that_are_there(self):
        for part, paths in build_try.SOURCES.items():
            for path in paths:
                self.assertGreater(len(build_try.list_files(path)), 0, f"{part}: {path}")

    def test_a_folder_that_is_not_there_or_old_is_not_put_online(self):
        folder = self.folder / "try"
        self.assertIn("There is no try-out", build_try.check(folder))
        build_try.build(self.app, folder)
        self.assertIsNone(build_try.check(folder))
        stamp = folder / build_try.STAMP
        now = json.loads(stamp.read_text())
        for part in build_try.SOURCES:
            stamp.write_text(json.dumps(now | {part: "before"}))
            self.assertRegex(build_try.check(folder), f"another {part} than this checkout")

    def test_a_folder_with_a_part_missing_or_changed_is_not_put_online(self):
        folder = self.folder / "try"
        changes = {
            "no page": lambda: (folder / "index.html").unlink(),
            "no app": lambda: (folder / self.main).unlink(),
            "other words": lambda: (folder / f"{self.words}assets/en.json").write_text("others"),
            "a file more": lambda: (folder / "more.js").write_text("more"),
            "only the stamp": lambda: [shutil.rmtree(path) if path.is_dir() else path.unlink() for path in folder.iterdir() if path.name != build_try.STAMP],
        }
        for what, change in changes.items():
            with self.subTest(what):
                build_try.build(self.app, folder)
                change()
                self.assertIn("not the files that were made", build_try.check(folder))

    @unittest.skipUnless(has_tofu(), "there is no OpenTofu here")
    def test_what_puts_the_site_online_counts_in_the_same_way(self):
        """With only that part of infra/domain/site.tf, which needs no key and asks nobody."""
        text = (build_try.ROOT / "infra/domain/site.tf").read_text()
        counts = re.match(r"locals \{\n.*?\n\}\n", text, re.S)[0]
        folder, place = self.folder / "try", self.folder / "infra"
        for path, instead in {"${path.module}/../..": build_try.ROOT, "${local.root}/site/public/try": folder}.items():
            self.assertIn(path, counts)
            counts = counts.replace(path, str(instead))
        [condition] = re.findall(r"condition += (local\.try_made_of .*)", text)
        place.mkdir()
        (place / "main.tf").write_text(f'{counts}output "is_whole" {{\n  value = {condition}\n}}\n')
        subprocess.run(["tofu", "init", "-no-color"], cwd=place, check=True, capture_output=True)

        def is_let_through():
            plan = subprocess.run(["tofu", "plan", "-no-color"], cwd=place, check=True, capture_output=True, text=True).stdout
            return re.search(r"is_whole = (\w+)", plan)[1] == "true"

        self.assertFalse(is_let_through())
        build_try.build(self.app, folder)
        self.assertTrue(is_let_through())
        (folder / "index.html").unlink()
        self.assertFalse(is_let_through())


if __name__ == "__main__":
    unittest.main()
