#!/usr/bin/env python3
"""tool/pack_web.py, with a build that has nothing in it."""
import gzip, json, pathlib, re, shutil, sys, tempfile, unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).parent))
import pack_web

# The plugin has a browser keep a file for ever when this fits its address, see WebFolder.cs.
KEPT = re.compile(r"(^|[/._-])[0-9a-f]{8,}([/._-]|$)")
FONTS = [
    {"family": "Figtree", "fonts": [{"asset": "assets/fonts/Figtree.ttf"}]},
    {"family": "Roboto", "fonts": [{"asset": "fonts/fallback/Roboto-Regular.ttf"}]},
]


class PackWebTest(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        self.built, self.letters = self.folder / "built", self.folder / "letters"
        for kind in ("js", "mjs", "wasm"):
            self.write(f"main.dart.{kind}", kind)
        for name in pack_web.ENGINE:
            self.write(f"canvaskit/{name}", name)
        self.write("canvaskit/skwasm.js.symbols", "left out")
        self.write("flutter.js", "flutter\n//# sourceMappingURL=flutter.js.map")
        self.write("assets/FontManifest.json", json.dumps(FONTS))
        self.write("assets/AssetManifest.bin.json", "")
        self.write("assets/assets/fonts/Figtree.ttf", "Figtree")
        self.write("assets/fonts/fallback/Roboto-Regular.ttf", "Roboto")
        for name in ("languages", "en"):
            self.write(f"assets/assets/i18n/{name}.json", name)
        self.hls = self.folder / "hls"
        (self.hls / "dist").mkdir(parents=True)
        (self.hls / "LICENSE").write_text("a licence")
        (self.hls / "dist/hls.min.js").write_text("hls\n//# sourceMappingURL=hls.min.js.map")
        self.letters.mkdir()
        (self.letters / "noto.woff2").write_text("noto")
        (self.letters / "roboto").mkdir()
        (self.letters / "roboto/roboto.woff2").write_text("roboto")

    def write(self, name, text):
        path = self.built / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def make(self):
        return pack_web.make(self.built, self.letters, self.hls, "1", "the code")

    def find(self, made, start):
        return next(name for name in made if name.startswith(start))

    def test_everything_but_the_page_is_kept_for_ever(self):
        self.assertEqual([name for name in self.make() if not KEPT.search(name)], ["index.html"])

    def test_the_same_build_has_the_same_names(self):
        self.assertEqual(self.make(), self.make())

    def test_another_name_only_for_what_has_changed(self):
        before = self.make()
        self.write("main.dart.wasm", "another")
        after = self.make()
        gone = sorted(name.split(".")[0] for name in before.keys() - after.keys())
        self.assertEqual(gone, ["main", "start"])

    def test_a_change_in_a_folder_changes_its_name(self):
        before = self.make()
        self.write("assets/assets/fonts/Figtree.ttf", "another")
        self.assertNotEqual(self.find(before, "content."), self.find(self.make(), "content."))

    def test_the_page_asks_for_what_is_there(self):
        made = self.make()
        page = made["index.html"].decode()
        asked = re.findall(r'(?:src|href)="([^"]+)"', page)
        self.assertEqual([name for name in asked if name not in made], [])
        self.assertIn(self.find(made, "content.") .split("/")[0] + "/assets/assets/fonts/Figtree.ttf", asked)
        self.assertEqual([word for word in ("BACKGROUND", "PRELOADS", "ICON -->") if word in page], [])

    def test_the_script_of_the_page_comes_last_in_a_package(self):
        """By which the plugin sees that all of it was unpacked. tool/toolchain/plugin.sh packs in the order of the names."""
        self.assertRegex(max(self.make()), r"^start\.")

    def test_the_page_works_in_any_folder_and_with_the_rules_of_the_plugin(self):
        page = self.make()["index.html"].decode()
        self.assertNotRegex(page, r'(?:src|href)="(/|https?:)')
        # No script may stand in the page itself.
        self.assertNotRegex(page, r"<script(?![^>]* src=)|\son\w+=")

    def test_flutter_does_not_fetch_a_typeface_that_no_text_has(self):
        made = self.make()
        manifest = json.loads(next(content for name, content in made.items() if name.endswith("/FontManifest.json")))
        self.assertEqual([family["family"] for family in manifest], ["Figtree", "Roboto"])
        self.assertEqual(manifest[1]["fonts"], manifest[0]["fonts"])
        self.assertEqual([name for name in made if "roboto" in name.lower()], [])
        self.assertEqual(made["index.html"].count(b"Figtree.ttf"), 1)

    def test_the_start_knows_the_names(self):
        made = self.make()
        start = made[self.find(made, "start.")].decode()
        known = json.loads(re.match(r"self.everyfinFiles = (.*);", start)[1])
        for part in ("wasm", "support", "script", "hls"):
            self.assertIn(known[part], made)
        for part in ("engine", "content", "letters"):
            self.assertTrue(any(name.startswith(known[part]) for name in made), part)
        self.assertEqual(known["madeOf"], "the code")
        self.assertNotIn("sourceMappingURL", start)

    def test_the_player_for_pieces_comes_with_its_licence(self):
        made = self.make()
        self.assertEqual(made[self.find(made, "hls.")], b"hls")
        self.assertEqual(next(content for name, content in made.items() if name.endswith("assets/assets/licences/hls.txt")), b"a licence")

    def test_the_first_three_shapes_of_the_icon_are_its_fins(self):
        """The page brings them out by their place, from the last to the first."""
        colours = json.loads((pathlib.Path(__file__).parent / "icon.json").read_text())["colours"]["sunset"]
        shapes = re.findall(r'<path [^>]*fill="([^"]*)"', (pack_web.PAGE / "icon.svg").read_text())
        self.assertEqual(shapes[:3], [colours[f"{size}Fin"] for size in ("large", "middle", "small")])

    def test_refuses_parts_that_it_does_not_know(self):
        self.write("main.dart.js_1.part.js", "")
        self.assertRaises(SystemExit, self.make)

    @unittest.skipUnless(shutil.which("brotli"), "there is no brotli here")
    def test_packs_what_is_not_packed(self):
        folder = self.folder / "web"
        pack_web.write({"start.js": b"start" * 99, "letters/noto.woff2": b"noto"}, folder)
        self.assertEqual(sorted(path.name for path in folder.rglob("*") if path.is_file()), ["noto.woff2", "start.js", "start.js.br", "start.js.gz"])
        self.assertEqual(gzip.decompress((folder / "start.js.gz").read_bytes()), b"start" * 99)


if __name__ == "__main__":
    unittest.main()
