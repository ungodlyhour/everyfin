#!/usr/bin/env python3
"""Checks what tool/describe_webos.py tells the Homebrew Channel of an LG TV about the app."""
import hashlib, pathlib, re, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import describe_release, describe_webos, webos_package_test

ROOT = pathlib.Path(__file__).resolve().parent.parent
INFO = {"title": "Everyfin", "type": "native"}


class Repository(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.package = pathlib.Path(folder.name) / "everyfin-0.2.0.ipk"
        self.package.write_bytes(webos_package_test.make_package(info=INFO))
        self.repository = describe_webos.describe(self.package)
        (self.app,) = self.repository["packages"]

    def test_leads_to_the_package_in_its_release(self):
        data = self.package.read_bytes()
        manifest = self.app["manifest"]

        self.assertEqual(manifest["ipkUrl"], "https://github.com/zackpollard/everyfin/releases/download/v0.2.0/everyfin-0.2.0.ipk")
        # The TV throws away what has another one, and compares it letter by letter.
        self.assertEqual(manifest["ipkHash"], {"sha256": hashlib.sha256(data).hexdigest()})
        self.assertEqual(manifest["ipkSize"], len(data))

    def test_has_the_version_that_the_tv_says_of_the_app_later(self):
        # The Homebrew Channel offers an update wherever the two differ.
        self.assertEqual((self.app["manifest"]["id"], self.app["manifest"]["version"]), ("org.everyfin", "0.2.0"))

    def test_has_all_that_the_homebrew_channel_needs(self):
        for part, names in (
            (self.app, ("id", "title", "iconUri", "shortDescription")),
            (self.app["manifest"], ("id", "title", "iconUri", "version", "type", "sourceUrl", "rootRequired", "installedSize")),
        ):
            for name in names:
                with self.subTest(name):
                    self.assertIsNotNone(part.get(name))
        self.assertEqual(self.repository["paging"]["itemsTotal"], len(self.repository["packages"]))

    def test_shows_a_picture_that_is_in_the_repository(self):
        address = "https://raw.githubusercontent.com/zackpollard/everyfin/v0.2.0/"

        self.assertTrue(self.app["iconUri"].startswith(address))
        self.assertTrue((ROOT / self.app["iconUri"].removeprefix(address)).exists())

    def test_is_at_the_address_that_people_are_told(self):
        for text in (describe_release.LG, (ROOT / "README.md").read_text()):
            self.assertEqual(set(re.findall(r"https://[^`\s)]+/webos\.json", text)), {"https://github.com/zackpollard/everyfin/releases/latest/download/webos.json"})


if __name__ == "__main__":
    unittest.main()
