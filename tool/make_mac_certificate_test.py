#!/usr/bin/env python3
"""Checks that the request for Apple and what is made of its answer fit together, up to the script that signs, and that a certificate of
the wrong kind is found out before a build needs it. Apple is pretended, and every key is made for each run."""
import os, pathlib, shutil, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "toolchain"))
import make_mac_certificate
import try_apple_keys as keys

# The command as it is, but for where Apple's own certificate lies.
START = """
import sys
sys.path.insert(0, sys.argv[1])
sys.dont_write_bytecode = True
import make_mac_certificate
make_mac_certificate.BETWEEN = sys.argv[2]
make_mac_certificate.main(sys.argv[3:])
"""


class Making(unittest.TestCase):
    def setUp(self):
        self.place = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.folder = self.place / "keys"
        self.newer, self.older = (self.new_authority(name) for name in ("G2", "Apple Certification Authority"))

    def new_authority(self, name):
        folder = self.place / name
        folder.mkdir()
        keys.openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", 2, "-subj", f"/CN=Developer ID Certification Authority/OU={name}",
                     "-keyout", folder / "key.pem", "-out", folder / "certificate.pem")
        keys.openssl("x509", "-in", folder / "certificate.pem", "-outform", "der", "-out", folder / "certificate.cer")
        return folder

    def answer(self, authority=None, kind="Developer ID Application", request=None, form="der"):
        """What the owner does at Apple's page."""
        authority = authority or self.newer
        certificate = keys.openssl("x509", "-req", "-in", request or self.folder / make_mac_certificate.REQUEST, "-CA", authority / "certificate.pem", "-CAkey",
                                   authority / "key.pem", "-CAcreateserial", "-days", 2, "-subj", f"/CN={kind}: Nobody ({keys.TEAM})/OU={keys.TEAM}", "-outform", form)
        (self.folder / "developerID_application.cer").write_bytes(certificate)

    def run_command(self, *words):
        between = (self.newer / "certificate.cer").as_uri()
        done = subprocess.run([sys.executable, "-c", START, HERE / "toolchain", between, *(words or [self.folder])], capture_output=True, text=True, timeout=60)
        said = done.stdout + done.stderr
        self.assertNotIn("Traceback", said)
        for name in ("key.pem", "password"):
            if (self.folder / name).exists():
                self.assertFalse(any(line in said for line in (self.folder / name).read_text().splitlines() if not line.startswith("-----")))
        return done.returncode, said

    def test_makes_all_that_signing_wants(self):
        for form in ("der", "pem"):
            with self.subTest(form):
                shutil.rmtree(self.folder, ignore_errors=True)
                self.assertEqual(self.run_command()[0], 0)
                self.answer(form=form)

                code, said = self.run_command()

                self.assertEqual(code, 0, said)
                self.assertEqual({file.stat().st_mode & 0o077 for file in (self.folder, self.folder / "key.pem", *(self.folder / name for name in make_mac_certificate.MADE))}, {0})
                inside = keys.openssl("pkcs12", "-in", self.folder / "distribution.p12", "-passin", f"file:{self.folder / 'password'}", "-nokeys").decode()
                self.assertEqual(inside.count("BEGIN CERTIFICATE"), 2)
                self.assertEqual(self.sign().returncode, 0)

    def sign(self):
        """Runs the script that signs, with Apple's tools left out."""
        tools, app = self.place / "tools", self.place / "Everyfin.app"
        for folder in (tools, app / "Contents/Frameworks/App.framework"):
            folder.mkdir(parents=True, exist_ok=True)
        (app / "Contents/Frameworks/libmpv.dylib").touch()
        for tool in ("security", "codesign"):
            (tools / tool).write_text('#!/bin/sh\n[ "$1" != -i ] || cat >/dev/null\n')
            (tools / tool).chmod(0o755)
        environment = {"PATH": f"{tools}:{os.environ['PATH']}", "TMPDIR": str(self.place), "APPLE_KEYS": str(self.folder)}
        return subprocess.run([shutil.which("bash"), HERE / "toolchain/sign_apple.sh", app, "macos"], env=environment, capture_output=True, text=True, timeout=60)

    def test_says_where_the_owner_goes_and_asks_for_the_same_again(self):
        code, said = self.run_command()

        self.assertEqual((code, len(said.splitlines())), (0, 3))
        for word in ("https://developer.apple.com/account/resources/certificates/add", "Developer ID Application", "G2 Sub-CA", str(self.folder)):
            self.assertIn(word, said)
        request = self.folder / "Everyfin.certSigningRequest"
        before = request.read_bytes()
        self.assertTrue(before.startswith(b"-----BEGIN CERTIFICATE REQUEST-----"))
        self.assertEqual(self.run_command(), (0, said))
        self.assertEqual(request.read_bytes(), before)

    def test_takes_no_certificate_that_would_not_do(self):
        self.run_command()
        other = self.place / "other"
        keys.openssl("req", "-new", "-newkey", "rsa:2048", "-nodes", "-subj", "/CN=other", "-keyout", self.place / "other.pem", "-out", other)
        for changes, reason in (
            ({"authority": self.older}, "G2 Sub-CA"),
            ({"kind": "Developer ID Installer"}, 'another kind than "Developer ID Application"'),
            ({"request": other}, "was not made with the key"),
        ):
            with self.subTest(reason):
                self.answer(**changes)

                code, said = self.run_command()

                self.assertEqual(code, 1)
                self.assertIn(reason, said)
                self.assertFalse((self.folder / "distribution.p12").exists())

    def test_finds_ours_among_others(self):
        self.run_command()
        self.answer()
        keys.openssl("x509", "-in", self.newer / "certificate.pem", "-outform", "der", "-out", self.folder / "DeveloperIDG2CA.cer")

        code, said = self.run_command()

        self.assertEqual(code, 0, said)

    def test_leaves_other_folders_alone(self):
        self.folder.mkdir()
        (self.folder / "holiday.jpg").touch()
        for word, reason in ((self.folder, "holiday.jpg"), (HERE / "keys", "outside of this repository"), ("--help", "in two runs")):
            with self.subTest(reason):
                code, said = self.run_command(word)

                self.assertEqual(code, 1)
                self.assertIn(reason, said)
        self.assertEqual([file.name for file in self.folder.iterdir()], ["holiday.jpg"])
        self.assertFalse((HERE / "keys").exists())


if __name__ == "__main__":
    unittest.main()
