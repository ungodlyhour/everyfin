#!/usr/bin/env python3
"""Checks what sign_apple.sh takes for Apple's shop, in which order it signs, and that nothing of the keys stays behind. Apple's tools
are pretended, and the certificate is made for each run. On a Mac .github/workflows/check-apple.yml does the same with the real ones."""
import datetime, json, os, pathlib, plistlib, re, shutil, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "toolchain"))
import try_apple_keys as keys

SIGN = HERE / "toolchain/sign_apple.sh"
WORKFLOWS = HERE.parent / ".github/workflows"
# Both of Apple's tools are this one. It writes down what it was asked, and where the keychains of whoever asked are.
PRETENDED = '''#!/usr/bin/env python3
import json, os, pathlib, sys

here = pathlib.Path(__file__).parent
name, words = pathlib.Path(sys.argv[0]).name, sys.argv[1:]
with (here / "asked.jsonl").open("a") as file:
    file.write(json.dumps([os.environ["HOME"], name, *words]) + "\\n")
if words[0] == "create-keychain":
    pathlib.Path(words[-1]).write_text("keys")
elif words[0] == "delete-keychain":
    pathlib.Path(words[-1]).unlink()
elif words[0] == "-dvv":
    print("Authority=Nobody", file=sys.stderr)
elif "--entitlements" in words:
    (here / "rights.plist").write_bytes(pathlib.Path(words[words.index("--entitlements") + 1]).read_bytes())
if (here / "fails").exists() and (here / "fails").read_text() in words:
    print((here / "says").read_text() if (here / "says").exists() else "", file=sys.stderr)
    sys.exit(1)
'''
CLOCK_AWAY = "Everyfin.app: The timestamp service is not available."


class Signing(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.tools, self.rest, self.keys, self.app = (self.folder / name for name in ("tools", "rest", "keys", "Everyfin.app"))
        for folder in (self.tools, self.rest, self.keys):
            folder.mkdir()
        for tool in ("security", "codesign", "sleep"):
            (self.tools / tool).write_text(PRETENDED)
            (self.tools / tool).chmod(0o755)
        for part in ("App", "Flutter"):
            (self.app / f"Frameworks/{part}.framework").mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": keys.NAME}))
        keys.write_certificate(self.keys)
        keys.write_profile(self.keys, "ios")
        keys.write_profile(self.keys, "tvos")

    def sign(self, system="ios", **names):
        environment = {"PATH": f"{self.tools}:{os.environ['PATH']}", "HOME": str(self.folder), "TMPDIR": str(self.rest), "APPLE_KEYS": str(self.keys)}
        done = subprocess.run([shutil.which("bash"), SIGN, self.app, system], env=environment | names, capture_output=True, text=True, timeout=60)
        return done.returncode, done.stdout + done.stderr

    def read_asked(self, tool):
        log = self.tools / "asked.jsonl"
        lines = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
        return [(home, words) for home, name, *words in lines if name == tool]

    def test_signs_from_the_inside_out(self):
        for system in ("ios", "tvos"):
            with self.subTest(system):
                code, said = self.sign(system)

                self.assertEqual(code, 0, said)
                signed = [words for _, words in self.read_asked("codesign") if "--sign" in words][-3:]
                self.assertEqual([pathlib.Path(words[-1]).name for words in signed], ["App.framework", "Flutter.framework", "Everyfin.app"])
                self.assertEqual(["--entitlements" in words for words in signed], [False, False, True])
                self.assertTrue(all("--timestamp" in words for words in signed))
                self.assertEqual((self.app / "embedded.mobileprovision").read_bytes(), (self.keys / f"{system}.mobileprovision").read_bytes())
                self.assertTrue(any("-R=anchor apple generic" in words for _, words in self.read_asked("codesign")))

    def test_asks_apple_nothing_for_a_try(self):
        code, said = self.sign(TRY_SIGNING="yes")

        self.assertEqual(code, 0, said)
        asked = [words for _, words in self.read_asked("codesign")]
        self.assertFalse(any("--timestamp" in words or "-R=anchor apple generic" in words for words in asked))
        self.assertEqual(sum("--timestamp=none" in words for words in asked), 3)

    def test_nothing_of_the_keys_stays_behind(self):
        for fails in ("none", "import", "--entitlements"):
            with self.subTest(fails):
                (self.tools / "fails").write_text(fails)

                code, said = self.sign()

                self.assertEqual(code == 0, fails == "none")
                self.assertEqual(self.read_asked("security")[-1][1][0], "delete-keychain")
                self.assertEqual(list(self.rest.iterdir()), [])
                self.assertNotIn(keys.PASSWORD, said)

    def test_leaves_the_keychains_of_whoever_signs_alone(self):
        self.sign()

        homes = {home for tool in ("security", "codesign") for home, _ in self.read_asked(tool)}
        self.assertEqual(len(homes), 1)
        self.assertNotIn(str(self.folder), homes)

    def test_waits_for_the_clock_of_apple_but_not_for_ever(self):
        (self.tools / "fails").write_text("--timestamp")
        (self.tools / "says").write_text(CLOCK_AWAY)

        code, said = self.sign()

        self.assertEqual((code, len(self.read_asked("sleep"))), (75, 9))
        self.assertIn(CLOCK_AWAY, said)
        self.assertEqual(list(self.rest.iterdir()), [])

    def test_does_not_wait_for_what_is_wrong(self):
        (self.tools / "fails").write_text("--timestamp")
        (self.tools / "says").write_text("resource fork, Finder information, or similar detritus not allowed")

        code, said = self.sign()

        self.assertEqual((code, self.read_asked("sleep")), (1, []))
        self.assertIn("detritus", said)

    def test_takes_no_profile_that_the_shop_would_not(self):
        yesterday = datetime.datetime.now() - datetime.timedelta(days=1)
        for changes, reason in (
            ({"Platform": ["tvOS"]}, "is for tvOS and not for iOS"),
            ({"ExpirationDate": yesterday}, f"ended on {yesterday:%Y-%m-%d}"),
            ({"DeveloperCertificates": [b"another one"]}, "does not know the certificate"),
            ({"ProvisionedDevices": ["ID-1"]}, "is not for the App Store"),
            ({"ProvisionsAllDevices": True}, "is not for the App Store"),
            ({"rights": {"get-task-allow": True}}, "is not for the App Store"),
            ({"rights": {"application-identifier": f"{keys.TEAM}.*"}}, f"is for {keys.TEAM}.* and not for {keys.TEAM}.{keys.NAME}"),
        ):
            with self.subTest(reason):
                keys.write_profile(self.keys, "ios", **changes)

                code, said = self.sign()

                self.assertEqual((code, self.read_asked("codesign"), self.read_asked("security")), (1, [], []))
                self.assertIn(reason, said)

    def test_says_what_is_missing_or_wrong(self):
        for name, content, reason in (
            ("ios.mobileprovision", b"nonsense", "is no profile of Apple"),
            ("ios.mobileprovision", None, "has no ios.mobileprovision"),
            ("password", b"another one", "The password does not open"),
            ("distribution.p12", None, "has no distribution.p12"),
        ):
            with self.subTest(reason):
                before = (self.keys / name).read_bytes()
                (self.keys / name).unlink() if content is None else (self.keys / name).write_bytes(content)

                code, said = self.sign()

                self.assertEqual((code, self.read_asked("codesign")), (1, []))
                self.assertIn(reason, said)
                (self.keys / name).write_bytes(before)

    def test_takes_no_certificate_of_another_kind(self):
        keys.write_certificate(self.keys, kind="Apple Development")
        keys.write_profile(self.keys, "ios")

        code, said = self.sign()

        self.assertEqual((code, self.read_asked("codesign")), (1, []))
        self.assertIn('of another kind than "Apple Distribution"', said)


class SigningForMac(Signing):
    """Of what is above, everything that does not need a profile."""

    test_signs_from_the_inside_out = test_takes_no_profile_that_the_shop_would_not = test_says_what_is_missing_or_wrong = None

    def setUp(self):
        super().setUp()
        shutil.rmtree(self.app)
        libraries, program = self.app / "Contents/Frameworks", self.app / "Contents/MacOS/Everyfin"
        for part in ("App", "FlutterMacOS"):
            (libraries / f"{part}.framework").mkdir(parents=True)
        program.parent.mkdir()
        for file in (program, libraries / "libavcodec.dylib", libraries / "libmpv.dylib", libraries / "App.framework/App"):
            file.write_bytes(bytes.fromhex("cffaedfe0c000001"))
        (self.app / "Contents/Info.plist").write_text("no program")
        keys.write_certificate(self.keys, kind=keys.DOWNLOAD)

    def sign(self, system="macos", **names):
        return super().sign(system, **names)

    def read_rights(self):
        return plistlib.loads((self.tools / "rights.plist").read_bytes())

    def test_signs_every_library_and_then_the_app(self):
        code, said = self.sign()

        self.assertEqual(code, 0, said)
        signed = [words for _, words in self.read_asked("codesign") if "--sign" in words]
        self.assertEqual([pathlib.Path(words[-1]).name for words in signed],
                         ["libavcodec.dylib", "libmpv.dylib", "App.framework", "FlutterMacOS.framework", "Everyfin.app"])
        self.assertTrue(all("--timestamp" in words and words[words.index("--options") + 1] == "runtime" for words in signed))
        self.assertEqual(["--entitlements" in words for words in signed], [False] * 4 + [True])
        self.assertEqual(self.read_rights(), {"com.apple.security.device.audio-input": True})
        # That of the kind, and not only one of Apple.
        self.assertTrue(any("certificate leaf[field.1.2.840.113635.100.6.1.13]" in word for _, words in self.read_asked("codesign") for word in words))

    def test_a_try_may_load_what_no_team_has_signed(self):
        self.sign(TRY_SIGNING="yes")

        self.assertEqual(self.read_rights(), {"com.apple.security.cs.disable-library-validation": True, "com.apple.security.device.audio-input": True})

    def test_overlooks_no_program(self):
        """macOS would end the app when it needs one that somebody else has signed."""
        overlooked = self.app / "Contents/Resources/helper"
        overlooked.parent.mkdir()
        overlooked.write_bytes(bytes.fromhex("cafebabe00000002"))
        (self.tools / "fails").write_text(str(overlooked))

        code, said = self.sign()

        self.assertEqual(code, 1)
        self.assertIn("Resources/helper has another signature", said)

    def test_signs_the_image_as_a_file(self):
        image = self.folder / "everyfin-1.0.0.dmg"
        image.write_bytes(b"image")
        self.app = image

        code, said = self.sign()

        self.assertEqual(code, 0, said)
        [signed] = [words for _, words in self.read_asked("codesign") if "--sign" in words]
        self.assertEqual(signed[-3:], ["--identifier", "org.everyfin.image", str(image)])
        self.assertIn("--timestamp", signed)
        self.assertNotIn("--options", signed)

    def test_takes_no_certificate_that_is_over(self):
        keys.write_certificate(self.keys, kind=keys.DOWNLOAD, days=1)

        code, said = self.sign()

        self.assertEqual((code, self.read_asked("codesign")), (1, []))
        self.assertIn("The certificate is over", said)

    def test_takes_no_certificate_of_another_kind(self):
        keys.write_certificate(self.keys)

        code, said = self.sign()

        self.assertEqual((code, self.read_asked("codesign")), (1, []))
        self.assertIn(f'of another kind than "{keys.DOWNLOAD}"', said)

    def test_asks_apple_nothing_for_a_try(self):
        code, said = self.sign(TRY_SIGNING="yes")

        self.assertEqual(code, 0, said)
        self.assertFalse(any("--timestamp" in words or "anchor apple" in word for _, words in self.read_asked("codesign") for word in words))


class Page(unittest.TestCase):
    def test_names_every_key_that_github_needs(self):
        asked = {name for file in ("testflight", "release") for name in re.findall(r"secrets\.(APPLE_\w+)", (WORKFLOWS / f"{file}.yml").read_text())}
        lines = (HERE.parent / "docs/apple.md").read_text().splitlines()
        self.assertEqual({name for line in lines if line.endswith("| yes |") for name in re.findall(r"`(APPLE_\w+)`", line)}, asked)


def read_jobs(name):
    return re.split(r"^  (?=[\w-]+:$)", (WORKFLOWS / f"{name}.yml").read_text().partition("\njobs:\n")[2], flags=re.M)[1:]


class Workflow(unittest.TestCase):
    def test_no_stranger_gets_near_a_key(self):
        """GitHub gives the secrets of an environment only to jobs that ask for it, and lets only main and version tags have this one."""
        for file in WORKFLOWS.iterdir():
            with self.subTest(file.name):
                content = file.read_text()
                self.assertEqual("secrets." in content, file.name in ("release.yml", "testflight.yml"))
                if "secrets." in content:
                    self.assertNotIn("pull_request", content)
                for job in read_jobs(file.stem):
                    self.assertLessEqual("secrets." in job, "\n    environment: release\n" in job, job.partition(":")[0])

    def test_only_the_owner_sends(self):
        """GitHub lets everybody who may write in the repository start a job by hand, and any part of a finished one again."""
        jobs = read_jobs("testflight")
        self.assertEqual([job.partition(":")[0] for job in jobs], ["keys", "send"])
        for job in jobs:
            self.assertIn("\n    if: github.triggering_actor == github.repository_owner\n", job)


if __name__ == "__main__":
    unittest.main()
