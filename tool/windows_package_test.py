#!/usr/bin/env python3
"""What Windows and the Store take from the manifest. The build tries the package itself on Windows."""
import json, math, pathlib, struct, unittest
import xml.etree.ElementTree as xml

CLIENT = pathlib.Path(__file__).resolve().parent.parent / "apps/client"
FOLDER = CLIENT / "windows/msix"
MANIFEST = xml.parse(FOLDER / "AppxManifest.xml")
UAP = "{http://schemas.microsoft.com/appx/manifest/uap/windows10}"
PROTOCOL = "{http://schemas.microsoft.com/appx/manifest/uap/windows10/3}"
RESTRICTED = "{http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities}"


class WindowsPackage(unittest.TestCase):
    def test_offers_the_desktop_app_on_the_same_computers_as_the_installer(self):
        self.assertEqual(MANIFEST.find("{*}Identity").get("ProcessorArchitecture"), "x64")
        system = MANIFEST.find(".//{*}TargetDeviceFamily")
        self.assertEqual((system.get("Name"), system.get("MinVersion")), ("Windows.Desktop", "10.0.17763.0"))
        app = MANIFEST.find(".//{*}Application")
        self.assertEqual((app.get("Executable"), app.get("EntryPoint")), ("everyfin.exe", "Windows.FullTrustApplication"))
        self.assertEqual(app.find(UAP + "VisualElements").get("DisplayName"), "Everyfin")
        self.assertEqual(MANIFEST.findtext("{*}Properties/{*}DisplayName"), "Everyfin")

    def test_offers_the_languages_people_can_choose(self):
        languages = json.loads((CLIENT / "assets/i18n/languages.json").read_text())
        self.assertCountEqual([item.get("Language") for item in MANIFEST.find("{*}Resources")], languages.keys())

    def test_only_asks_to_run_the_program_and_reach_servers_and_receivers(self):
        ordinary = "{http://schemas.microsoft.com/appx/manifest/foundation/windows10}Capability"
        self.assertCountEqual([(item.tag, item.get("Name")) for item in MANIFEST.find("{*}Capabilities")], [
            (ordinary, "internetClient"), (ordinary, "privateNetworkClientServer"), (RESTRICTED + "Capability", "runFullTrust"),
        ])

    def test_an_address_reaches_the_runner_as_its_first_argument(self):
        extension, = MANIFEST.find(".//{*}Application/{*}Extensions")
        self.assertEqual((extension.tag, extension.get("Category")), (PROTOCOL + "Extension", "windows.protocol"))
        self.assertEqual(extension.find(PROTOCOL + "Protocol").attrib, {"Name": "everyfin", "Parameters": '"%1"'})

    def test_windows_has_every_size_the_start_menu_store_and_taskbar_ask_for(self):
        pictures = {MANIFEST.findtext(".//{*}Logo")}
        for part in MANIFEST.iter():
            pictures.update(value for name, value in part.attrib.items() if name.endswith("Logo"))

        def check(name, width, height):
            png = (FOLDER / name.replace("\\", "/")).read_bytes()
            self.assertEqual(struct.unpack(">II", png[16:24]), (width, height), name)

        for name, width, height in (
            ("StoreLogo", 50, 50), ("Square44x44Logo", 44, 44), ("Square71x71Logo", 71, 71),
            ("Square150x150Logo", 150, 150), ("Wide310x150Logo", 310, 150), ("Square310x310Logo", 310, 310),
        ):
            self.assertIn(f"Assets\\{name}.png", pictures)
            for scale in (100, 125, 150, 200, 250, 300, 400):
                check(f"Assets/{name}.scale-{scale}.png", math.ceil(width * scale / 100), math.ceil(height * scale / 100))
        for side in (16, 20, 24, 30, 32, 36, 40, 44, 48, 60, 64, 72, 80, 96, 256):
            for form in ("", "_altform-unplated", "_altform-lightunplated"):
                check(f"Assets/Square44x44Logo.targetsize-{side}{form}.png", side, side)


if __name__ == "__main__":
    unittest.main()
