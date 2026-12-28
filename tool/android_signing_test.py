#!/usr/bin/env python3
"""Checks that a bundle for Google's shop is signed with a key of its own, that a build stops when that is the key of the app after all,
and that no stranger gets near either. What builds the app is pretended, and every key is made for each run."""
import os, pathlib, re, shutil, subprocess, sys, tempfile, textwrap, unittest, zipfile

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
MAKE = HERE / "toolchain/make_upload_key.py"
WORKFLOW = HERE.parent / ".github/workflows/play.yml"
NAMES = ("upload.jks", "key.properties", "upload_certificate.pem")
# Stands for the container that builds the app: it leaves what is wanted, and writes down which key it was given.
DOCKER = """#!/usr/bin/env bash
printf '%s\\n' "$@" >"$ASKED"
kind=flutter-apk/app-release.apk
[[ ${FOR_SHOPS:-} != yes ]] || kind=bundle/release/app-release.aab
built=$ROOT/.toolchain/android/apps/client/build
install -D "$BUILT" "$built/app/outputs/$kind"
grep -i permission "$ROOT/tool/toolchain/package_android.txt" | grep -vE 'INSTALL_PACKAGES|UPDATE_PACKAGES' |
  sed 's/.*/<uses-permission android:name="&" >/' >"$built/manifest.txt"
"""


def openssl(*words, given=None):
    return subprocess.run(["openssl", *map(str, words)], input=given, check=True, capture_output=True).stdout


def read_access(folder):
    return dict(line.split("=", 1) for line in (folder / "key.properties").read_text().splitlines())


class Keys(unittest.TestCase):
    def setUp(self):
        self.place = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.folder = self.place / "keys"

    def make(self, *words):
        done = subprocess.run([sys.executable, MAKE, *(words or [self.folder])], capture_output=True, text=True, timeout=120)
        said = done.stdout + done.stderr
        self.assertNotIn("Traceback", said)
        if (self.folder / "key.properties").exists():
            self.assertNotIn(read_access(self.folder)["storePassword"], said)
        return done.returncode, said

    def open_store(self, folder, *words):
        return openssl("pkcs12", "-in", folder / "upload.jks", "-passin", f"pass:{read_access(folder)['storePassword']}", *words)


class Making(Keys):
    def test_makes_a_key_that_google_takes(self):
        code, said = self.make()

        self.assertEqual(code, 0, said)
        self.assertEqual(sorted(file.name for file in self.folder.iterdir()), sorted(NAMES))
        self.assertEqual({file.stat().st_mode & 0o077 for file in (self.folder, *self.folder.iterdir())}, {0})
        access = read_access(self.folder)
        self.assertEqual((access["storeFile"], access["keyAlias"], access["keyPassword"]), ("upload.jks", "upload", access["storePassword"]))
        inside = self.open_store(self.folder, "-nocerts", "-nodes")
        self.assertIn(b"friendlyName: upload\n", inside)
        self.assertIn(b"(4096 bit", openssl("pkey", "-noout", "-text", given=inside))
        certificate = (self.folder / "upload_certificate.pem").read_bytes()
        self.assertEqual(openssl("pkey", "-pubout", given=inside), openssl("x509", "-noout", "-pubkey", given=certificate))
        # Google wants one that is good until October 2033 at the least.
        openssl("x509", "-noout", "-checkend", 7 * 365 * 24 * 60 * 60, given=certificate)
        self.assertIn(openssl("x509", "-noout", "-fingerprint", "-sha256", given=certificate).decode().strip().partition("=")[2], said)

    def test_makes_it_only_once(self):
        self.make()
        before = {file.name: file.read_bytes() for file in self.folder.iterdir()}

        code, said = self.make()

        self.assertEqual(code, 0, said)
        self.assertIn("was made before", said)
        self.assertEqual({file.name: file.read_bytes() for file in self.folder.iterdir()}, before)

    def test_begins_anew_when_it_stopped_halfway(self):
        self.make()
        (self.folder / "key.properties").unlink()

        code, said = self.make()

        self.assertEqual(code, 0, said)
        self.assertNotIn("was made before", said)
        self.open_store(self.folder, "-noout")

    def test_leaves_other_folders_alone(self):
        self.folder.mkdir()
        # The folder with the key of the app has this in it.
        (self.folder / "allsorts.jks").touch()
        for word, reason in ((self.folder, "allsorts.jks"), (HERE / "keys", "outside of this repository"), ("--help", "make_upload_key.py <folder>")):
            with self.subTest(reason):
                code, said = self.make(word)

                self.assertEqual(code, 1)
                self.assertIn(reason, said)
        self.assertEqual([file.name for file in self.folder.iterdir()], ["allsorts.jks"])


class Building(Keys):
    """The script that builds, with the container and the player of discs pretended."""

    def setUp(self):
        super().setUp()
        self.root, self.asked = self.place / "code", self.place / "asked"
        for folder in ("apps", "packages", "third_party", "docs", "plugin/examples", "site/public/.well-known"):
            (self.root / folder).mkdir(parents=True)
        shutil.copy(HERE.parent / ".gitignore", self.root)
        for name in ("tool/env.sh", "tool/build_android.sh", "tool/toolchain/package_android.txt"):
            (self.root / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(HERE.parent / name, self.root / name)
        self.write_program(self.root / "tool/build_dolby_vision.sh", "#!/bin/sh\n")
        for chip in ("armeabi-v7a", "arm64-v8a", "pc"):
            library = self.root / f".toolchain/dolby_vision/{chip}/libdisc_dolby_vision.so"
            library.parent.mkdir(parents=True)
            library.touch()
        self.write_program(self.place / "tools/docker", DOCKER)
        self.app, self.upload = self.new_signer("app"), self.new_signer("upload")
        self.write_app_certificate(openssl("x509", "-in", self.app / "certificate.pem", "-noout", "-fingerprint", "-sha256").decode().strip().partition("=")[2])
        self.bundle = self.root / "apps/client/build/android/everyfin.aab"

    def write_program(self, file, content):
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content)
        file.chmod(0o755)

    def write_app_certificate(self, fingerprint):
        (self.root / "site/public/.well-known/assetlinks.json").write_text(f'[{{"target": {{"sha256_cert_fingerprints": ["{fingerprint}"]}}}}]\n')

    def new_signer(self, name):
        folder = self.place / name
        folder.mkdir()
        openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", 2, "-subj", f"/CN={name}", "-keyout", folder / "key.pem", "-out", folder / "certificate.pem")
        return folder

    def build(self, signer=None, **environment):
        """The signature lies in a bundle as Java's tool leaves it there."""
        built = self.place / "built"
        with zipfile.ZipFile(built, "w") as package:
            package.writestr("base/dex/classes.dex", "nothing")
            if signer:
                package.writestr("META-INF/UPLOAD.RSA", openssl("smime", "-sign", "-binary", "-outform", "der", "-signer", signer / "certificate.pem",
                                                                "-inkey", signer / "key.pem", given=b"what is in it"))
        settings = {name: value for name, value in os.environ.items() if name not in ("ANDROID_KEYS", "ANDROID_UPLOAD_KEYS", "FOR_SHOPS", "GOOGLE_CAST", "DEV_BRIDGE", "APP_SUFFIX")}
        settings |= {"PATH": f"{self.place / 'tools'}:{os.environ['PATH']}", "BUILD_NUMBER": "4711", "ROOT": str(self.root), "BUILT": str(built), "ASKED": str(self.asked)}
        done = subprocess.run([shutil.which("bash"), self.root / "tool/build_android.sh"], env=settings | {name: str(value) for name, value in environment.items()},
                              capture_output=True, text=True, timeout=60)
        return done.returncode, done.stdout + done.stderr

    def read_asked(self):
        return self.asked.read_text().splitlines() if self.asked.exists() else []

    def test_signs_a_bundle_with_the_upload_key(self):
        code, said = self.build(self.upload, FOR_SHOPS="yes", ANDROID_UPLOAD_KEYS=self.upload)

        self.assertEqual(code, 0, said)
        self.assertTrue(self.bundle.exists())
        self.assertIn(f"{self.upload}:/keys:ro", self.read_asked())
        self.assertIn("ANDROID_KEYS=/keys", self.read_asked())

    def test_signs_everything_else_with_the_key_of_the_app(self):
        code, said = self.build(self.app, ANDROID_KEYS=self.app)

        self.assertEqual(code, 0, said)
        self.assertIn(f"{self.app}:/keys:ro", self.read_asked())
        self.assertTrue(self.bundle.with_name("everyfin.apk").exists())

    def test_lets_people_sign_with_a_key_of_their_own(self):
        """docs/car.md says so. The names are those of Flutter's instructions."""
        (self.upload / "key.properties").write_text("storePassword=a\nkeyPassword=a\nkeyAlias=upload\nstoreFile=upload-keystore.jks\n")

        code, said = self.build(self.upload, ANDROID_KEYS=self.upload)

        self.assertEqual(code, 0, said)

    def test_gives_both_the_same_number(self):
        """By that, either copy goes over the other. Android and Google go by nothing else."""
        for signer, environment in ((self.upload, {"FOR_SHOPS": "yes", "ANDROID_UPLOAD_KEYS": self.upload}), (self.app, {"ANDROID_KEYS": self.app})):
            with self.subTest(environment):
                code, said = self.build(signer, **environment)

                self.assertEqual(code, 0, said)
                asked = self.read_asked()
                self.assertEqual(asked[asked.index("--build-number") + 1], "4711")

    def test_builds_nothing_with_the_wrong_one_of_the_two(self):
        self.make()
        for environment, reason in (
            ({"FOR_SHOPS": "yes", "ANDROID_KEYS": self.app}, "no bundle is ever signed with that"),
            ({"FOR_SHOPS": "yes", "ANDROID_KEYS": self.app, "ANDROID_UPLOAD_KEYS": self.upload}, "no bundle is ever signed with that"),
            ({"ANDROID_UPLOAD_KEYS": self.upload}, "only for what goes to Google's shop"),
            ({"ANDROID_KEYS": self.folder}, "has the upload key"),
            ({"ANDROID_KEYS": self.folder, "CAR_SCREEN": "yes"}, "has the upload key"),
        ):
            with self.subTest(environment):
                code, said = self.build(self.upload, **environment)

                self.assertEqual((code, self.read_asked()), (1, []))
                self.assertIn(reason, said)

    def test_stops_when_it_is_the_key_of_the_app_after_all(self):
        for signer, reason in ((self.app, "is signed with the key of the app"), (None, "Nobody can read who signed")):
            with self.subTest(reason):
                code, said = self.build(signer, FOR_SHOPS="yes", ANDROID_UPLOAD_KEYS=self.app)

                self.assertEqual(code, 1)
                self.assertIn(reason, said)
                self.assertFalse(self.bundle.exists())

    def test_stops_when_nobody_knows_which_key_the_app_has(self):
        self.write_app_certificate("")

        code, said = self.build(self.upload, FOR_SHOPS="yes", ANDROID_UPLOAD_KEYS=self.upload)

        self.assertEqual((code, self.bundle.exists()), (1, False))
        self.assertIn("does not say which certificate the app has", said)

    def test_our_site_names_the_certificate_of_the_app(self):
        self.assertRegex((HERE.parent / "site/public/.well-known/assetlinks.json").read_text(), r'"([0-9A-F]{2}:){31}[0-9A-F]{2}"')


class Workflow(Keys):
    def setUp(self):
        super().setUp()
        self.text = WORKFLOW.read_text()
        [self.job] = re.split(r"^  (?=[\w-]+:$)", self.text.partition("\njobs:\n")[2], flags=re.M)[1:]

    def read_step(self, name):
        [step] = re.findall(rf"- name: {name}\n(.*?)(?=^      - |\Z)", self.job, re.S | re.M)
        return step

    def run_step(self, name, **environment):
        script = textwrap.dedent(self.read_step(name).partition("run: |\n")[2])
        return subprocess.run([shutil.which("bash"), "-e", "-c", script], cwd=self.place, env={"PATH": os.environ["PATH"], "RUNNER_TEMP": str(self.place), **environment},
                              capture_output=True, text=True, timeout=60)

    def test_only_the_owner_sends_and_only_to_a_test(self):
        """That no stranger gets near a key of any workflow is looked at in tool/apple_signing_test.py."""
        self.assertIn("\n    if: github.triggering_actor == github.repository_owner\n", self.job)
        self.assertIn("\n    environment: release\n", self.job)
        self.assertRegex(self.text, r"\non:\n  workflow_dispatch:\n(    .*\n)+\n")
        [options] = re.findall(r"options: \[(.*)\]", self.text)
        self.assertEqual(options.split(", "), ["internal", "alpha"])
        self.assertNotIn("production", self.text)

    def test_our_papers_name_every_key(self):
        design = (HERE.parent / "docs/design.md").read_text()
        for name in {*re.findall(r"secrets\.(\w+)", self.text)}:
            self.assertIn(f"`{name}`", design)

    def test_builds_with_the_whole_history(self):
        """Without it there is no number, see build_number in tool/env.sh."""
        self.assertIn("fetch-depth: 0", self.job)

    def test_takes_out_a_key_that_the_build_can_use(self):
        self.make()
        store = openssl("base64", "-A", "-in", self.folder / "upload.jks").decode()

        done = self.run_step("Take out the upload key", KEYSTORE=store, PASSWORD=read_access(self.folder)["storePassword"])

        self.assertEqual((done.returncode, done.stdout, done.stderr), (0, "", ""))
        taken = self.place / "upload"
        self.assertEqual({file.stat().st_mode & 0o077 for file in (taken, *taken.iterdir())}, {0})
        self.assertEqual(read_access(taken), read_access(self.folder))
        self.assertEqual((taken / "upload.jks").read_bytes(), (self.folder / "upload.jks").read_bytes())
        self.assertIn('ANDROID_UPLOAD_KEYS="$RUNNER_TEMP/upload" tool/build_android.sh', self.job)

    def test_says_which_key_is_missing(self):
        whole = {"KEYSTORE": "a", "PASSWORD": "b", "GOOGLE": "c"}
        for missing, code in ((None, 0), ("GOOGLE", 1), ("KEYSTORE", 1), ("PASSWORD", 1)):
            with self.subTest(missing):
                done = self.run_step("See whether the keys are there", **{**whole, **({missing: ""} if missing else {})})

                self.assertEqual(done.returncode, code)
                self.assertEqual(done.stdout.startswith("::error::"), bool(code))

    def test_the_key_is_gone_before_anything_else_happens_to_the_bundle(self):
        steps = re.findall(r"^      - (?:name: |run: |uses: )(.+)$", self.job, re.M)
        order = [next(i for i, step in enumerate(steps) if word in step) for word in
                 ("See whether the keys", "actions/checkout", "See whether Google", "Take out", "tool/build_android.sh", "Take the key away", "actions/upload-artifact", "Send it")]
        self.assertEqual(order, sorted(order))
        self.assertIn("if: always()", self.read_step("Take the key away"))
        for step in ("See whether Google lets us in", "Send it"):
            self.assertIn("GOOGLE_PLAY_KEY: ${{ secrets.GOOGLE_PLAY_KEY }}", self.read_step(step))


if __name__ == "__main__":
    unittest.main()
