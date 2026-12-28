#!/usr/bin/env python3
"""tool/build_try.py, with a web app that has nothing in it."""
import json, os, pathlib, re, shutil, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import build_try

# site/_headers has a browser keep these for ever.
KEPT = re.compile(r"^/try/(\w+)\.\*$", re.M)


class BuildTryTest(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.app = self.folder / "web"
        for name, text in {
            "index.html": '<title>Everyfin</title><script src="start.0123456789abcdef.js"></script>',
            "start.0123456789abcdef.js": "the app begins",
            "start.0123456789abcdef.js.br": "packed",
            "main.0123456789abcdef.wasm": "the app",
            "main.0123456789abcdef.wasm.gz": "packed",
            "letters.0123456789abcdef/noto.woff2": "letters",
            "content.0123456789abcdef/assets/en.json": "words",
        }.items():
            path = self.app / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)

    def test_the_app_stays_as_it_is_and_the_server_comes_before_it(self):
        files = build_try.make(self.app)
        self.assertEqual(files["main.0123456789abcdef.wasm"], b"the app")
        self.assertEqual(files["content.0123456789abcdef/assets/en.json"], b"words")
        [start] = [name for name in files if name.startswith("start.")]
        self.assertIn(f'src="{start}"', files["index.html"].decode())
        script = files[start].decode()
        self.assertTrue(script.endswith("the app begins"))
        self.assertNotRegex(script, r"(?m)^\s*(import|export)\b|^\s*//")

    def test_cloudflare_packs_files_by_itself(self):
        files = build_try.make(self.app)
        self.assertEqual([name for name in files if re.search(r"\.(br|gz)$", name)], [])

    def test_everything_but_the_page_has_a_checksum_in_its_name_and_is_kept(self):
        kept = set(KEPT.findall((build_try.ROOT / "site/_headers").read_text()))
        for name in build_try.make(self.app):
            if name != "index.html":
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
        self.assertLess(max(map(len, build_try.make(self.app).values())), build_try.LARGEST_FILE)
        (self.app / "main.0123456789abcdef.wasm").write_bytes(bytes(build_try.LARGEST_FILE + 1))
        with self.assertRaisesRegex(AssertionError, "too large for Cloudflare: .'main"):
            build_try.make(self.app)

    def test_an_app_that_is_older_than_its_code_is_noticed(self):
        code = self.folder / "main.dart"
        code.write_text("")
        os.utime(code, (1, 1))
        self.assertIsNone(build_try.find_newer(self.app, [code]))
        os.utime(self.app / "index.html", (0, 0))
        self.assertEqual(build_try.find_newer(self.app, [code]), code)

    def test_it_is_made_of_things_that_are_there(self):
        for part, paths in build_try.SOURCES.items():
            for path in paths:
                self.assertGreater(len(build_try.list_files(path)), 0, f"{part}: {path}")

    def test_a_folder_that_is_not_there_or_old_is_not_put_online(self):
        folder = self.folder / "try"
        self.assertIn("There is no try-out", build_try.check(folder))
        now = build_try.describe_sources()
        build_try.write({build_try.STAMP: json.dumps(now).encode()}, folder)
        self.assertIsNone(build_try.check(folder))
        for part in now:
            build_try.write({build_try.STAMP: json.dumps(now | {part: "before"}).encode()}, folder)
            self.assertRegex(build_try.check(folder), f"another {part} than this checkout")


if __name__ == "__main__":
    unittest.main()
