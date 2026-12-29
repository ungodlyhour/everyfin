#!/usr/bin/env python3
"""Checks what apple_app.py finds in a finished app, and that both of ours say what Apple wants to know. Only a Mac builds for
Apple, and its shop would be late to find out."""
import contextlib, io, pathlib, plistlib, re, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import apple_app

TOOL = pathlib.Path(__file__).with_name("apple_app.py")
CLIENT = TOOL.parent.parent / "apps/client"
# The folders that each app is made of, as its project has them.
APPS = {
    "ios": ("ios/Runner", "apple/shared", "apple/uikit", "apple/neighbours"),
    "tvos": ("tvos/Runner", "apple/shared", "apple/uikit", "apple/neighbours"),
}
# How Swift calls what Apple wants a reason for.
IN_SWIFT = {
    "FileTimestamp": r"\b(creationDate|modificationDate|fileModificationDate|contentModificationDate(Key)?|creationDateKey|(f|l|fstat)?stat\(|f?getattrlist\w*\()",
    "SystemBootTime": r"\b(systemUptime|mach_absolute_time)\b",
    "DiskSpace": r"\b(volume(Available|Total)Capacity\w*|systemFreeSize|systemSize|f?statv?fs\()",
    "ActiveKeyboards": r"\bactiveInputModes\b",
    "UserDefaults": r"\b(UserDefaults|AppStorage)\b",
}


def write_reasons(folder, **reasons):
    said = [{"NSPrivacyAccessedAPIType": f"NSPrivacyAccessedAPICategory{name}", "NSPrivacyAccessedAPITypeReasons": why} for name, why in reasons.items()]
    (folder / "PrivacyInfo.xcprivacy").write_bytes(plistlib.dumps({"NSPrivacyAccessedAPITypes": said}))


class FinishedApp(unittest.TestCase):
    def setUp(self):
        self.app = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory())) / "Everyfin.app"
        self.engine = self.app / "Frameworks/Flutter.framework"
        self.write(self.app, "Everyfin", "_malloc")
        self.write(self.engine, "Flutter", "_malloc")

    def write(self, folder, name, *names, **facts):
        folder.mkdir(parents=True, exist_ok=True)
        facts = {"ITSAppUsesNonExemptEncryption": False} | facts if folder == self.app else facts
        (folder / "Info.plist").write_bytes(plistlib.dumps({"CFBundleExecutable": name, **facts}))
        (folder / name).write_bytes(b"\0".join([b"\xcf\xfa\xed\xfe", *(each.encode() for each in names), b""]))

    def check(self, environment=None):
        done = subprocess.run([sys.executable, TOOL, self.app], capture_output=True, text=True, env=environment)
        return done.returncode, done.stdout + done.stderr

    def test_is_fine_when_nothing_needs_a_reason(self):
        self.assertEqual(self.check(), (0, ""))

    def test_is_fine_with_a_reason_for_everything(self):
        self.write(self.app, "Everyfin", "_NSURLVolumeTotalCapacityKey", "_OBJC_CLASS_$_NSUserDefaults")
        write_reasons(self.app, DiskSpace=["E174.1", "85F4.1"], UserDefaults=["CA92.1"])
        self.write(self.engine, "Flutter", "_stat", "systemUptime")
        write_reasons(self.engine, FileTimestamp=["C617.1"], SystemBootTime=["35F9.1"])

        self.assertEqual(self.check(), (0, ""))

    def test_names_what_has_no_reason(self):
        for name, category in (
            ("_fstat", "FileTimestamp"),
            ("_NSURLContentModificationDateKey", "FileTimestamp"),
            ("_mach_absolute_time", "SystemBootTime"),
            ("_NSURLVolumeAvailableCapacityForImportantUsageKey", "DiskSpace"),
            ("activeInputModes", "ActiveKeyboards"),
            ("_OBJC_CLASS_$_NSUserDefaults", "UserDefaults"),
        ):
            with self.subTest(name):
                self.write(self.app, "Everyfin", name)

                code, said = self.check()

                self.assertEqual(code, 1)
                self.assertIn(f"Everyfin uses {name}, and PrivacyInfo.xcprivacy gives no reason for {category}", said)

    def test_a_part_is_not_covered_by_the_reasons_of_the_app(self):
        self.write(self.app, "Everyfin", "_OBJC_CLASS_$_NSUserDefaults")
        write_reasons(self.app, UserDefaults=["CA92.1"])
        self.write(self.engine, "Flutter", "_OBJC_CLASS_$_NSUserDefaults")
        write_reasons(self.engine, FileTimestamp=["C617.1"])

        code, said = self.check()

        self.assertEqual(code, 1)
        self.assertEqual(said.count("gives no reason"), 1)
        self.assertIn("Flutter uses _OBJC_CLASS_$_NSUserDefaults", said)

    def test_the_app_gives_no_reason_for_what_it_leaves_alone(self):
        write_reasons(self.app, DiskSpace=["E174.1"])
        write_reasons(self.engine, FileTimestamp=["C617.1"])

        code, said = self.check()

        self.assertEqual(code, 1)
        self.assertIn("Everyfin gives a reason for DiskSpace, and uses nothing of it", said)
        self.assertNotIn("FileTimestamp", said)

    def test_the_app_says_whether_its_encryption_needs_papers(self):
        for answer, code in ((False, 0), (True, 0), ("NO", 1), ("", 1)):
            with self.subTest(answer):
                self.write(self.app, "Everyfin", ITSAppUsesNonExemptEncryption=answer)

                found, said = self.check()

                self.assertEqual((found, "does not say whether Apple needs papers about its encryption" in said), (code, code == 1))

    def test_github_builds_for_the_iphone_duo(self):
        for system, version, place, code in (
            ("iphoneos", "26.5", "CI", 1), ("iphoneos", "27.0", "CI", 1), ("iphoneos", "27.1", "CI", 0), ("iphoneos", "28.0", "CI", 0),
            ("iphoneos", "26.5", "home", 0), ("appletvos", "26.5", "CI", 0),
        ):
            with self.subTest(system=system, version=version, place=place):
                self.write(self.app, "Everyfin", DTPlatformName=system, DTPlatformVersion=version)

                found, said = self.check({"CI": "true"} if place == "CI" else {})

                self.assertEqual((found, "knows no iPhone Duo" in said), (code, code == 1))

    def test_a_name_inside_another_one_is_nothing(self):
        self.write(self.app, "Everyfin", "_statistics", "our_stat", "the systemUptime")

        self.assertEqual(self.check(), (0, ""))


class Mac(unittest.TestCase):
    def setUp(self):
        self.build = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.contents = self.build / "macos/Everyfin.app/Contents"
        self.resources = self.contents / "Resources"
        self.resources.mkdir(parents=True)
        self.facts = plistlib.loads((CLIENT / "macos/Info.plist").read_bytes()) | {
            "CFBundleIdentifier": "org.everyfin", "LSMinimumSystemVersion": "12.0", "CFBundleVersion": "31190400",
            "ITSAppUsesNonExemptEncryption": False, "CFBundleIconFile": "AppIcon",
        }

    def check(self, **changes):
        (self.contents / "Info.plist").write_bytes(plistlib.dumps(self.facts | changes))
        return list(apple_app.mac_faults(self.contents))

    def test_checks_the_finished_mac_app_before_signing(self):
        self.assertIn("no icon", self.check()[0])
        (self.resources / "AppIcon.icns").touch()
        self.assertEqual(self.check(), [])
        for key in self.facts.keys() & {"CFBundleIdentifier", "LSApplicationCategoryType", "LSMinimumSystemVersion",
                                       "CFBundleVersion", "ITSAppUsesNonExemptEncryption"}:
            with self.subTest(key):
                self.assertTrue(self.check(**{key: ""}))


class TestFlight(unittest.TestCase):
    def test_sending_fails_when_altool_gives_no_delivery_uuid(self):
        for line in ("Upload successful.", "Delivery UUID: unknown", "Other UUID: 12345678-1234-1234-1234-123456789abc"):
            with self.subTest(line), contextlib.redirect_stdout(io.StringIO()) as said, self.assertRaisesRegex(SystemExit, "Delivery UUID"):
                apple_app.upload([sys.executable, "-c", f"print({line!r})"])
            self.assertEqual(said.getvalue(), line + "\n")


class OurCode(unittest.TestCase):
    def test_gives_a_reason_for_what_it_uses_and_for_nothing_else(self):
        for system, folders in APPS.items():
            code = "\n".join(
                file.read_text() for folder in folders for file in (CLIENT / folder).glob("*.swift")
                if system != "tvos" or file.name != "VoiceInput.swift"
            )
            used = {name for name, pattern in IN_SWIFT.items() if re.search(pattern, code)}

            with self.subTest(system):
                file = CLIENT / system / "Runner/PrivacyInfo.xcprivacy"
                self.assertTrue(file.exists(), f"{file} is not there")
                said = plistlib.loads(file.read_bytes())
                reasons = {each["NSPrivacyAccessedAPIType"].removeprefix("NSPrivacyAccessedAPICategory"): each["NSPrivacyAccessedAPITypeReasons"] for each in said["NSPrivacyAccessedAPITypes"]}
                self.assertEqual(set(reasons), used)
                self.assertTrue(all(reasons.values()))
                self.assertEqual((said["NSPrivacyTracking"], said["NSPrivacyTrackingDomains"], said["NSPrivacyCollectedDataTypes"]), (False, [], []))

    def test_needs_no_papers_about_encryption(self):
        # Holds for as long as neither app is in the shop of France, see docs/design.md.
        for system in APPS:
            with self.subTest(system):
                facts = plistlib.loads((CLIENT / system / "Runner/Info.plist").read_bytes())
                self.assertIs(facts.get("ITSAppUsesNonExemptEncryption"), False)


if __name__ == "__main__":
    unittest.main()
