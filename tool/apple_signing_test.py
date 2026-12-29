#!/usr/bin/env python3
"""Checks what sign_apple.sh takes for Apple's shop, in which order it signs, and that nothing of the keys stays behind. Apple's tools
are pretended, and the certificate is made for each run. On a Mac .github/workflows/check-apple.yml does the same with the real ones."""
import datetime, io, json, os, pathlib, plistlib, re, shutil, subprocess, sys, tarfile, tempfile, textwrap, unittest, unittest.mock

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "toolchain"))
import try_apple_keys as keys

SIGN, PACK = HERE / "toolchain/sign_apple.sh", HERE / "toolchain/pack_mac.sh"
WORKFLOWS = HERE.parent / ".github/workflows"
PATIENCE = 10 * 60
DOMAINS = "com.apple.developer.associated-domains"
LINKS = "applinks:everyfin.org"
# All of Apple's tools but the clock are this one. It writes down what it was asked, and where the keychains of whoever asked are. What it signs says so
# from then on, and an image is a tar. Apple's clock answers by the letters in "clock", yes, no or by hanging, over and over.
PRETENDED = '''#!/usr/bin/env python3
import json, os, pathlib, sys

here = pathlib.Path(__file__).parent
name, words = pathlib.Path(sys.argv[0]).name, sys.argv[1:]
with (here / "seen.jsonl").open("a") as file:
    file.write(json.dumps(words) + "\\n")
if words == ["-i"]:
    import shlex
    words = shlex.split(sys.stdin.readline())
if name == "ditto":
    import shutil
    shutil.copytree(*words, symlinks=True)
with (here / "asked.jsonl").open("a") as file:
    file.write(json.dumps([os.environ["HOME"], name, *words]) + "\\n")
if name == "hdiutil":
    import tarfile
    busy = here / "busy"
    if busy.exists() and int(busy.read_text()):
        busy.write_text(str(int(busy.read_text()) - 1))
        pathlib.Path(words[-1]).write_text("half an image")
        if "-quiet" not in words:
            print("hdiutil: create failed - Resource busy", file=sys.stderr)
        sys.exit(1)
    with tarfile.open(words[-1], "w" if "-ov" in words else "x") as file:
        file.add(words[words.index("-srcfolder") + 1], ".")
elif words[0] == "create-keychain":
    pathlib.Path(words[-1]).write_text("keys")
elif words[0] == "delete-keychain":
    pathlib.Path(words[-1]).unlink()
elif words[0] == "-dvv":
    print("Authority=Apple Distribution: Jane Doe (TRY4567890)", file=sys.stderr)
elif "--entitlements" in words:
    (here / "rights.plist").write_bytes(pathlib.Path(words[words.index("--entitlements") + 1]).read_bytes())
if "--timestamp" in words:
    answers = (here / "clock").read_text()
    (here / "clock").write_text(answers[1:] + answers[0])
    if answers[0] == "h":
        import time
        time.sleep(20)
    if answers[0] == "n":
        print("Everyfin.app: The timestamp service is not available.", file=sys.stderr)
        sys.exit(1)
if (here / "fails").exists() and (here / "fails").read_text() in words:
    print((here / "says").read_text() if (here / "says").exists() else "", file=sys.stderr)
    sys.exit(1)
if "--sign" in words:
    who, signed = words[words.index("--sign") + 1], pathlib.Path(words[-1])
    if name == "productbuild":
        signed.touch()
    if signed.is_dir():
        (signed / "signature").write_text(who)
    else:
        mark = b"image signed by " if signed.suffix == ".dmg" else b"signed by "
        signed.write_bytes(signed.read_bytes().partition(mark)[0] + mark + who.encode())
'''
# Time passes only while somebody sleeps.
BEGIN = 1_800_000_000
TIME = {
    "date": '#!/bin/sh\ncat "${0%/*}/now"\n',
    "sleep": '#!/bin/sh\nnow=$(cat "${0%/*}/now")\necho $((now + $1)) >"${0%/*}/now"\n',
}
CLOCK_AWAY = "The timestamp service is not available."


def make_app_for_mac(app):
    """As Xcode and our own player leave it: with signatures that say nobody."""
    libraries, program = app / "Contents/Frameworks", app / "Contents/MacOS/Everyfin"
    for part in ("App", "FlutterMacOS"):
        (libraries / f"{part}.framework").mkdir(parents=True)
        (libraries / f"{part}.framework/signature").write_text("-")
    program.parent.mkdir()
    for file in (program, libraries / "libavcodec.dylib", libraries / "libmpv.dylib", libraries / "App.framework/App"):
        file.write_bytes(bytes.fromhex("cffaedfe0c000001") + b"signed by -")
    (app / "Contents/Info.plist").write_text("no program")


class Tools(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.tools, self.rest, self.keys, self.app = (self.folder / name for name in ("tools", "rest", "keys", "Everyfin.app"))
        for folder in (self.tools, self.rest, self.keys):
            folder.mkdir()
        for tool, content in (dict.fromkeys(("security", "codesign", "ditto", "hdiutil", "productbuild", "pkgutil"), PRETENDED) | TIME).items():
            (self.tools / tool).write_text(content)
            (self.tools / tool).chmod(0o755)
        self.set_clock("y")

    def run_script(self, script, *words, **names):
        environment = {"PATH": f"{self.tools}:{os.environ['PATH']}", "HOME": str(self.folder), "TMPDIR": str(self.rest), "APPLE_KEYS": str(self.keys)}
        done = subprocess.run([shutil.which("bash"), script, *words], env=environment | names, capture_output=True, text=True, timeout=60)
        return done.returncode, done.stdout + done.stderr

    def read_asked(self, tool):
        log = self.tools / "asked.jsonl"
        lines = [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []
        return [(home, words) for home, name, *words in lines if name == tool]

    def read_seen(self):
        """What everybody on a Mac can read: the words behind each program."""
        return [word for line in (self.tools / "seen.jsonl").read_text().splitlines() for word in json.loads(line)]

    def set_clock(self, answers):
        (self.tools / "clock").write_text(answers)
        (self.tools / "now").write_text(str(BEGIN))

    def read_time(self):
        """How many seconds have passed for the script."""
        return int((self.tools / "now").read_text()) - BEGIN


class Signing(Tools):
    def setUp(self):
        super().setUp()
        for part in ("App", "Flutter"):
            (self.app / f"Frameworks/{part}.framework").mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": keys.NAME}))
        keys.write_certificate(self.keys)
        keys.write_profile(self.keys, "ios")
        keys.write_profile(self.keys, "tvos")

    def sign(self, system="ios", **names):
        return self.run_script(SIGN, self.app, system, **names)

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
                rights = plistlib.loads((self.tools / "rights.plist").read_bytes())
                self.assertEqual(rights.get(DOMAINS), [LINKS] if system == "ios" else None)
                self.assertNotIn("keychain-access-groups", rights)

    def test_tells_a_public_log_no_name(self):
        code, said = self.sign()
        self.assertEqual(code, 0, said)
        self.assertIn("is signed by Apple Distribution\n", said)
        self.assertNotIn("Jane Doe", said)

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

    def test_waits_for_the_clock_of_apple(self):
        self.set_clock("nnny")

        code, said = self.sign()

        self.assertEqual(code, 0, said)
        self.assertGreater(self.read_time(), 0)

    def test_does_not_wait_for_ever(self):
        for clock in ("n", "n" * 16 + "y"):
            with self.subTest(clock):
                self.set_clock(clock)

                code, said = self.sign()

                self.assertEqual((code, self.read_time()), (75, PATIENCE))
                self.assertIn(CLOCK_AWAY, said)
                self.assertEqual(list(self.rest.iterdir()), [])

    def test_ends_a_tool_that_hangs(self):
        self.set_clock("h")

        code, said = self.sign(SIGNING_SINCE=str(BEGIN - PATIENCE + 1))

        self.assertEqual(code, 75, said)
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
            ({"domains": None}, "does not allow applinks:everyfin.org"),
            ({"domains": []}, "does not allow applinks:everyfin.org"),
            ({"domains": ["applinks:example.org"]}, "does not allow applinks:everyfin.org"),
            ({"team": "TRY4567890"}, "apple-app-site-association"),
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


class Links(Tools):
    def test_asks_only_for_our_own_links_whatever_the_profile_allows(self):
        (self.app / "Frameworks/App.framework").mkdir(parents=True)
        (self.app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": keys.NAME}))
        keys.write_certificate(self.keys)
        for domains in (["*"], [LINKS, "applinks:example.org"]):
            keys.write_profile(self.keys, "ios", domains=domains)

            code, said = self.run_script(SIGN, self.app, "ios")

            self.assertEqual(code, 0, said)
            self.assertEqual(plistlib.loads((self.tools / "rights.plist").read_bytes())[DOMAINS], [LINKS])

    def test_the_simulator_opens_the_same_links_without_a_profile(self):
        rights = plistlib.loads((HERE.parent / "apps/client/ios/Simulator.entitlements").read_bytes())
        self.assertEqual(rights["application-identifier"], f"{keys.TEAM}.{keys.NAME}")
        self.assertEqual(rights["keychain-access-groups"], ["SIMULATED.org.everyfin"])
        self.assertEqual(rights[DOMAINS], [LINKS])


class SigningForMac(Signing):
    """Of what is above, everything that does not need a profile."""

    test_signs_from_the_inside_out = test_takes_no_profile_that_the_shop_would_not = test_says_what_is_missing_or_wrong = None

    def setUp(self):
        super().setUp()
        shutil.rmtree(self.app)
        make_app_for_mac(self.app)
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

    def test_shows_nobody_a_password(self):
        password = "it's \"only\" \\for\\ $trying `it`"
        with unittest.mock.patch.object(keys, "PASSWORD", password):
            keys.write_certificate(self.keys, kind=keys.DOWNLOAD)

        code, said = self.sign()

        self.assertEqual(code, 0, said)
        asked = [words for _, words in self.read_asked("security")]
        given = {words[0]: words[words.index(mark) + 1] for words in asked for mark in ("-p", "-k", "-P") if mark in words}
        self.assertEqual(given["import"], password)
        self.assertEqual({given[name] for name in ("create-keychain", "unlock-keychain", "set-key-partition-list")}, {given["create-keychain"]})
        for secret in (password, given["create-keychain"]):
            self.assertFalse(any(secret in word for word in self.read_seen()))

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


class MacShop(Tools):
    def setUp(self):
        super().setUp()
        make_app_for_mac(self.app)
        self.package = self.folder / "everyfin-1.0.0.pkg"
        (self.app / "Contents/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": keys.NAME}))
        keys.write_certificate(self.keys)
        keys.write_profile(self.keys, "macos", rights={"com.apple.security.cs.allow-jit": True})
        (self.keys / "macos.provisionprofile").chmod(0o600)
        self.installer = self.keys / "installer"
        self.installer.mkdir()
        keys.write_certificate(self.installer, keys.INSTALLER)

    def sign(self, **names):
        return self.run_script(SIGN, self.app, "macos", self.package, FOR_SHOPS="yes", **names)

    def test_the_app_and_all_its_libraries_have_one_signature_and_the_package_another(self):
        code, said = self.sign()

        self.assertEqual(code, 0, said)
        self.assertNotIn("Nobody", said)
        self.assertNotIn(keys.PASSWORD, self.read_seen())
        signatures = read_signatures(self.app)
        self.assertEqual(sorted(signatures), Packing.PARTS)
        self.assertEqual(len(set(signatures.values())), 1)
        self.assertNotIn("-", signatures.values())
        self.assertEqual((self.app / "Contents/embedded.provisionprofile").read_bytes(), (self.keys / "macos.provisionprofile").read_bytes())
        # Apple takes no package with something in it that only its owner can read, as the keys are.
        self.assertEqual([file.name for file in self.app.rglob("*") if file.stat().st_mode & 0o044 != 0o044], [])
        rights = plistlib.loads((self.tools / "rights.plist").read_bytes())
        self.assertEqual(rights, {
            "com.apple.application-identifier": f"{keys.TEAM}.{keys.NAME}",
            "com.apple.developer.team-identifier": keys.TEAM,
            "beta-reports-active": True,
            "com.apple.security.app-sandbox": True,
            "com.apple.security.network.client": True,
            "com.apple.security.network.server": True,
            "com.apple.security.device.microphone": True,
            "com.apple.security.device.audio-input": True,
        })
        [(_, words)] = self.read_asked("productbuild")
        self.assertTrue(words[words.index("--sign") + 1].startswith(keys.INSTALLER))
        self.assertEqual(words[-4:], ["--component", str(self.app), "/Applications", str(self.package)])
        self.assertTrue(self.read_asked("pkgutil"))
        self.assertEqual(list(self.rest.iterdir()), [])

    def test_a_try_keeps_the_sandbox_without_exceptions_and_packs_without_a_signature(self):
        code, said = self.sign(TRY_SIGNING="yes")
        self.assertEqual(code, 0, said)
        rights = plistlib.loads((self.tools / "rights.plist").read_bytes())
        self.assertTrue(rights["com.apple.security.app-sandbox"])
        self.assertFalse(any("security.cs." in name for name in rights))
        # It would refuse a certificate that no Mac trusts.
        self.assertEqual(self.read_asked("productbuild")[0][1], ["--quiet", "--component", str(self.app), "/Applications", str(self.package)])
        self.assertIn("without a signature", said)

    def test_no_installer_from_another_team_or_of_another_kind(self):
        for kind, team, why in ((keys.DOWNLOAD, keys.TEAM, "Mac Installer Distribution"), (keys.INSTALLER, "OTHER", "same team")):
            with self.subTest(kind), unittest.mock.patch.object(keys, "TEAM", team):
                keys.write_certificate(self.installer, kind)
                code, said = self.sign()
                self.assertEqual((code, self.read_asked("codesign")), (1, []))
                self.assertIn(why, said)

    def test_the_profile_must_allow_this_mac_app(self):
        for changes, why in (
            ({"Platform": ["iOS"]}, "is for iOS"),
            ({"Entitlements": {"application-identifier": f"{keys.TEAM}.{keys.NAME}"}}, "has no com.apple.application-identifier"),
            ({"Entitlements": {"com.apple.application-identifier": f"{keys.TEAM}.{keys.NAME}"}}, "has no com.apple.developer.team-identifier"),
            ({"rights": {"com.apple.application-identifier": "other"}}, "is for other"),
            ({"rights": {"com.apple.security.get-task-allow": True}}, "is not for the App Store"),
            ({"rights": {"com.apple.security.network.server": False}}, "does not allow com.apple.security.network.server"),
            ({"rights": {"com.apple.developer.team-identifier": "other"}}, "does not match the team"),
            ({"DeveloperCertificates": []}, "does not know the certificate"),
        ):
            with self.subTest(why):
                keys.write_profile(self.keys, "macos", **changes)
                code, said = self.sign()
                self.assertEqual((code, self.read_asked("security")), (1, []))
                self.assertIn(why, said)

    def test_the_package_cannot_go_unsigned(self):
        (self.tools / "fails").write_text("/Applications")
        code, said = self.sign()
        self.assertEqual((code, list(self.rest.iterdir())), (1, []))
        self.assertIn("productbuild", said)
        (self.installer / "password").unlink()
        code, said = self.sign()
        self.assertEqual(code, 1)
        self.assertIn("has no installer/password", said)


def read_signatures(folder):
    """Who has signed what, by its name."""
    of_folders = {file.parent.name: file.read_text() for file in folder.rglob("signature")}
    return of_folders | {file.name: file.read_bytes().partition(b"signed by ")[2].decode() for file in folder.rglob("*.dylib")}


class Packing(Tools):
    PARTS = ["App.framework", "Everyfin.app", "FlutterMacOS.framework", "libavcodec.dylib", "libmpv.dylib"]

    def setUp(self):
        super().setUp()
        self.built = self.folder / "built"
        self.app, self.image = self.built / "Everyfin.app", self.built / "everyfin-1.0.0.dmg"
        make_app_for_mac(self.app)
        keys.write_certificate(self.keys, kind=keys.DOWNLOAD)

    def pack(self, **names):
        return self.run_script(PACK, self.app, self.image, **names)

    def read_image(self):
        """Who has signed what is in it, and the image itself."""
        content, _, who = self.image.read_bytes().partition(b"image signed by ")
        with tempfile.TemporaryDirectory() as opened, tarfile.open(fileobj=io.BytesIO(content)) as file:
            file.extractall(opened, filter="tar")
            self.assertEqual(os.readlink(f"{opened}/Applications"), "/Applications")
            return read_signatures(pathlib.Path(opened)), who.decode()

    def check_signed_by_nobody(self):
        self.assertEqual(read_signatures(self.app), dict.fromkeys(self.PARTS, "-"))
        self.assertEqual(self.read_image(), (dict.fromkeys(self.PARTS, "-"), ""))
        self.assertTrue(any("--verify" in words for _, words in self.read_asked("codesign")[-1:]))
        self.check_nothing_stays_behind()

    def check_nothing_stays_behind(self):
        self.assertEqual({file.name for file in self.built.iterdir()}, {self.app.name, self.image.name})
        self.assertEqual(list(self.rest.iterdir()), [])

    def test_signs_the_app_and_the_image_around_it(self):
        code, said = self.pack()

        self.assertEqual(code, 0, said)
        self.assertNotIn("::warning::", said)
        signatures, who = self.read_image()
        self.assertRegex(who, "^[0-9A-F]{40}$")
        self.assertEqual((signatures, read_signatures(self.app)), (dict.fromkeys(self.PARTS, who),) * 2)
        self.check_nothing_stays_behind()

    def test_signs_everything_or_nothing(self):
        """Apple's clock goes away before the first signature, among the libraries, before the app, or before the image."""
        for before in (0, 1, len(self.PARTS) - 1, len(self.PARTS)):
            with self.subTest(before):
                shutil.rmtree(self.built)
                make_app_for_mac(self.app)
                self.set_clock("y" * before + "n" * 100)

                code, said = self.pack()

                self.assertEqual(code, 0, said)
                self.assertIn("::warning::Apple's clock is away", said)
                self.check_signed_by_nobody()

    def test_the_app_and_its_image_wait_no_longer_than_one_of_them(self):
        for clock in ("n" * 5 + "y", "n" * 16 + "y"):
            with self.subTest(clock):
                shutil.rmtree(self.built)
                make_app_for_mac(self.app)
                self.set_clock(clock)

                code, said = self.pack()

                self.assertEqual(code, 0, said)
                self.assertLessEqual(self.read_time(), PATIENCE)

    def test_without_a_certificate_nobody_signs_it(self):
        code, said = self.pack(APPLE_KEYS="")

        self.assertEqual((code, self.read_asked("security")), (0, []), said)
        self.assertNotIn("::warning::", said)
        self.check_signed_by_nobody()

    def test_makes_the_image_again_when_the_mac_is_busy(self):
        for changes in ({}, {"APPLE_KEYS": ""}):
            with self.subTest(changes):
                shutil.rmtree(self.built)
                make_app_for_mac(self.app)
                (self.tools / "busy").write_text("2")

                code, said = self.pack(**changes)

                self.assertEqual(code, 0, said)
                self.assertEqual(said.count("Resource busy"), 2)
                self.assertEqual(self.read_image()[0], read_signatures(self.app))
                self.check_nothing_stays_behind()

    def test_says_why_there_is_no_image(self):
        (self.tools / "busy").write_text("9")

        code, said = self.pack()

        self.assertEqual((code, len(self.read_asked("hdiutil"))), (1, 3), said)
        self.assertIn("Resource busy", said)
        self.assertEqual(list(self.built.iterdir()), [self.app])

    def test_makes_no_image_of_a_development_version(self):
        self.image = ""
        for changes in ({}, {"APPLE_KEYS": ""}):
            with self.subTest(changes):
                code, said = self.pack(**changes)

                self.assertEqual((code, self.read_asked("hdiutil")), (0, []), said)
                self.assertEqual(list(self.built.iterdir()), [self.app])

    def test_stops_when_something_is_wrong(self):
        (self.keys / "password").write_text("another one")

        code, said = self.pack()

        self.assertEqual(code, 1)
        self.assertIn("The password does not open", said)
        self.assertEqual(list(self.built.iterdir()), [self.app])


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
                self.assertEqual("secrets." in content, file.name in ("play.yml", "release.yml", "testflight.yml"))
                if "secrets." in content:
                    self.assertNotIn("pull_request", content)
                for job in read_jobs(file.stem):
                    self.assertLessEqual("secrets." in job, "\n    environment: release\n" in job, job.partition(":")[0])

    def test_sending_one_system_needs_only_its_own_keys(self):
        job = read_jobs("testflight")[0]
        check = textwrap.dedent(job.partition("run: |")[2])
        common = {"APPLE_CERTIFICATE", "APPLE_CERTIFICATE_PASSWORD", "APPLE_UPLOAD_KEY", "APPLE_UPLOAD_KEY_ID", "APPLE_ISSUER_ID"}
        mac = {"APPLE_PROFILE_MACOS", "APPLE_MAC_INSTALLER", "APPLE_MAC_INSTALLER_PASSWORD"}
        mobile = {"APPLE_PROFILE_IOS", "APPLE_PROFILE_TVOS"}
        for system, own in (("ios", {"APPLE_PROFILE_IOS"}), ("tvos", {"APPLE_PROFILE_TVOS"}), ("both", mobile), ("macos", mac), ("all", mobile | mac)):
            for missing in (None, *own, *common):
                with self.subTest(system=system, missing=missing):
                    given = {key: "present" for key in common | own if key != missing}
                    done = subprocess.run(["bash", "-e", "-c", check], env={"SYSTEM": system} | given, capture_output=True, text=True)
                    self.assertEqual(done.returncode, int(missing is not None), done.stderr)
                    if missing:
                        self.assertIn(missing, done.stdout)

    def test_only_the_owner_sends(self):
        """GitHub lets everybody who may write in the repository start a job by hand, and any part of a finished one again."""
        jobs = read_jobs("testflight")
        self.assertEqual([job.partition(":")[0] for job in jobs], ["keys", "send", "answer"])
        for job in jobs[:2]:
            self.assertIn("\n    if: github.triggering_actor == github.repository_owner\n", job)
        self.assertIn("\n    if: github.triggering_actor == github.repository_owner && !cancelled() && needs.send.result != 'skipped'\n", jobs[2])


if __name__ == "__main__":
    unittest.main()
