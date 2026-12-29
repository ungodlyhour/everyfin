#!/usr/bin/env python3
"""The next release reaches all three desktop repositories, including their checksums."""
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

import packages


class DesktopPackages(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.out = self.folder / "out"
        self.version = "7.8.9"
        self.mac = self.folder / "everyfin-7.8.9.dmg"
        self.mac.write_bytes(b"stapled")
        self.linux = self.folder / "everyfin-7.8.9-x86_64.AppImage"
        self.linux.write_bytes(b"linux")
        self.windows = self.folder / "everyfin-7.8.9-windows-x64.zip"
        with zipfile.ZipFile(self.windows, "w") as zip_file:
            zip_file.writestr("Everyfin/everyfin.exe", b"windows")
        self.catalogue = self.folder / "newest.json"
        files = {p.name: {"sha256": packages.sha(p)} for p in (self.linux, self.windows, self.mac)}
        self.catalogue.write_text(json.dumps(dict(version=self.version, files=files)))

    def test_all_three_point_to_the_same_release(self):
        packages.desktops(self.folder, self.out, self.version)
        base = f"{packages.GITHUB}/releases/download/v{self.version}/"
        cask = (self.out / "homebrew/Casks/everyfin.rb").read_text()
        self.assertIn(f'version "{self.version}"', cask)
        self.assertIn(f'sha256 "{packages.sha(self.mac)}"', cask)
        self.assertIn(base + self.mac.name, cask.replace("#{version}", self.version))
        bucket = json.loads((self.out / "scoop/bucket/everyfin.json").read_text())
        self.assertEqual(bucket["version"], self.version)
        self.assertEqual(bucket["architecture"]["64bit"], dict(url=base + self.windows.name, hash=packages.sha(self.windows)))
        self.assertIn("managed", bucket["pre_install"])
        arch = (self.out / "aur/.SRCINFO").read_text()
        self.assertIn(base + self.linux.name, arch)
        self.assertIn(packages.sha(self.linux), arch)

    def test_a_different_download_stops_the_release(self):
        self.mac.write_bytes(b"rebuilt")
        with self.assertRaisesRegex(ValueError, "newest.json"):
            packages.desktops(self.folder, self.out, self.version)
        self.assertFalse(self.out.exists())


if __name__ == "__main__":
    unittest.main()
