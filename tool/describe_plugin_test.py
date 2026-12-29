#!/usr/bin/env python3
"""Checks what tool/describe_plugin.py tells Jellyfin about the plugin."""
import pathlib, re, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import describe_plugin

ROOT = pathlib.Path(__file__).resolve().parent.parent


class Meta(unittest.TestCase):
    def test_names_the_plugin_as_its_code_does(self):
        code = (ROOT / "plugin/Everyfin/Plugin.cs").read_text()
        meta = describe_plugin.describe("0.2.0")

        self.assertIn(f'new("{meta["guid"]}")', code)
        self.assertIn(f'Name => "{meta["name"]}"', code)

    def test_has_the_version_as_dotnet_writes_it(self):
        self.assertEqual(describe_plugin.describe("0.2.0")["version"], "0.2.0.0")
        self.assertEqual(describe_plugin.describe("0.2.0.7")["version"], "0.2.0.7")

    def test_asks_for_the_version_of_jellyfin_that_it_is_built_against(self):
        built_against = re.search(r'"Jellyfin.Controller" Version="([^"]+)"', (ROOT / "plugin/Everyfin/Everyfin.csproj").read_text())[1]

        self.assertEqual(describe_plugin.describe("0.2.0")["targetAbi"], f"{built_against}.0")

    def test_shows_a_picture_that_is_in_the_package(self):
        self.assertTrue((ROOT / "plugin/package" / describe_plugin.describe("0.2.0")["imagePath"]).exists())


class Catalogue(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.package = pathlib.Path(folder.name) / "everyfin-0.2.0-jellyfin.zip"
        self.package.write_bytes(b"abc")

    def test_leads_to_the_package_in_its_release(self):
        (plugin,) = describe_plugin.catalogue(self.package, "0.2.0", "Films start sooner.", "2026-12-27T12:00:00Z")

        self.assertEqual(plugin["name"], "Everyfin")
        self.assertEqual(
            plugin["versions"],
            [
                {
                    "version": "0.2.0.0",
                    "changelog": "Films start sooner.",
                    "targetAbi": "10.11.0.0",
                    "sourceUrl": "https://github.com/ungodlyhour/everyfin/releases/download/v0.2.0/everyfin-0.2.0-jellyfin.zip",
                    # What "abc" has. Jellyfin knows no other kind.
                    "checksum": "900150983cd24fb0d6963f7d28e17f72",
                    "timestamp": "2026-12-27T12:00:00Z",
                }
            ],
        )

    def test_shows_a_picture_that_is_in_the_repository(self):
        (plugin,) = describe_plugin.catalogue(self.package, "0.2.0", "", "")
        address = "https://raw.githubusercontent.com/ungodlyhour/everyfin/v0.2.0/"

        self.assertTrue(plugin["imageUrl"].startswith(address))
        self.assertTrue((ROOT / plugin["imageUrl"].removeprefix(address)).exists())


if __name__ == "__main__":
    unittest.main()
