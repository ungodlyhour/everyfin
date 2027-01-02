#!/usr/bin/env python3
"""Checks what a release would find in a package: that the lists of what belongs in one know every file that comes with the app,
and that nothing in the app looks like an address in the network of whoever built it. A release is late to find out."""
import pathlib, re, unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
CLIENT = ROOT / "apps/client"
# Has to be what tool/release.sh looks for.
HOME = r"192\.168\.[0-9]+\.[0-9]+"


class PackageLists(unittest.TestCase):
    def test_linux_has_exactly_the_steam_pictures_in_the_bundle(self):
        pictures = CLIENT / "linux/steam"
        prefix = "usr/share/everyfin/steam/"
        files = sorted(prefix + file.relative_to(pictures).as_posix() for file in pictures.rglob("*") if file.is_file())
        self.assertEqual(len(files), 5)
        lines = (ROOT / "tool/toolchain/package_linux.txt").read_text().splitlines()
        self.assertEqual(lines, sorted(lines))
        self.assertEqual([line for line in lines if line.startswith(prefix)], files)

    def test_have_every_file_of_the_app(self):
        files = [file.relative_to(CLIENT).as_posix() for file in (CLIENT / "assets").rglob("*") if file.is_file()]
        lists = sorted((ROOT / "tool/toolchain").glob("package*.txt"))
        self.assertTrue(files and lists)

        for package in lists:
            lines = package.read_text().splitlines()
            missing = [file for file in files if not any(line.endswith(f"flutter_assets/{file}") for line in lines)]
            with self.subTest(package.name):
                self.assertEqual(missing, [])

    def test_know_what_the_app_for_the_screen_of_a_car_does_without(self):
        manifest = (CLIENT / "android/app/src/carApp/AndroidManifest.xml").read_text()
        wanted = [re.sub(r"^\.", "org.everyfin.", name) for name in re.findall(r'android:name="([^"]+)" tools:node="remove"', manifest)]
        self.assertTrue(wanted)

        list_ = (ROOT / "tool/toolchain/car_app.txt").read_text()
        for name in wanted:
            with self.subTest(name):
                self.assertIn(f'-A: name="{name}"', list_)

    def test_find_in_the_app_for_such_a_screen_what_both_have_in_the_same_order(self):
        """Android's tools begin with what its own manifest names. What moves with that would count as another one."""
        usual, car = (
            re.findall(
                r'<(?:activity|service|provider|receiver)\s+android:name="([^"]+)"([^>]*)>',
                (CLIENT / f"android/app/src/{of}/AndroidManifest.xml").read_text(),
            )
            for of in ("main", "carApp")
        )
        gone = {name for name, rest in car if 'tools:node="remove"' in rest}
        kept = [name for name, _ in usual if name not in gone]
        named = [name for name, _ in car if name in kept]
        self.assertTrue(named)
        self.assertEqual(named + [name for name in kept if name not in named], kept)

    def test_know_what_the_copy_for_old_ones_with_such_a_screen_has(self):
        manifest = (CLIENT / "android/app/src/formerCar/AndroidManifest.xml").read_text()
        [name] = re.findall(r'android:name="([^"]+)"', manifest)

        self.assertEqual((ROOT / "tool/toolchain/former_car.txt").read_text().splitlines()[0], f'+A: name="{name}"')

    def test_name_no_address_in_a_network_at_home(self):
        self.assertIn(HOME, (ROOT / "tool/release.sh").read_text())
        parts = [CLIENT / "assets", CLIENT / "lib", *(ROOT / "packages").glob("*/lib"), ROOT / "plugin/Everyfin", ROOT / "plugin/package"]
        texts = [file for part in parts for file in part.rglob("*") if file.suffix in {".dart", ".json", ".txt", ".cs", ".html"}]
        self.assertTrue(texts)

        self.assertEqual([file.relative_to(ROOT).as_posix() for file in texts if re.search(HOME, file.read_text())], [])


if __name__ == "__main__":
    unittest.main()
