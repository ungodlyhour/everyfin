#!/usr/bin/env python3
"""Checks what notarise.py makes of everything that Apple's notary service can say, and that a release waits for no service that is away.
Apple's tools are pretended, because the real ones take nothing but what a certificate of Apple has signed."""
import json, os, pathlib, subprocess, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
KEY_ID, ISSUER = "TRY4567890", "57246542-96fe-1a63-e053-0824d011072a"
ID = "2efe2717-52ef-43a5-96dc-0797e4ca1041"
SENT = {"id": ID, "message": "Successfully uploaded file", "path": "/everyfin.dmg"}
AWAY = "Error: The operation couldn’t be completed. Operation not permitted"
# Both of Apple's tools are this one. Each question takes the next of the answers that are there for it, and the last one stays.
PRETENDED = '''#!/usr/bin/env python3
import json, pathlib, sys

here = pathlib.Path(__file__).parent
words = sys.argv[1:]
with (here / "asked.jsonl").open("a") as file:
    file.write(json.dumps(words) + "\\n")
name = words[1] if words[0] in ("notarytool", "stapler") else "codesign"
answers = json.loads((here / "answers.json").read_text())
code, said, wrong = answers[name].pop(0) if len(answers[name]) > 1 else answers[name][0]
(here / "answers.json").write_text(json.dumps(answers))
print(said if isinstance(said, str) else json.dumps(said))
print(wrong, file=sys.stderr)
sys.exit(code)
'''
# The command as it is, but it does not wait for real.
START = f"""
import sys
sys.dont_write_bytecode = True
sys.path.insert(0, {str(HERE / "toolchain")!r})
import notarise
notarise.time.sleep = lambda seconds: None
notarise.PATIENCE = int(sys.argv[1])
notarise.main(sys.argv[2:])
"""


def new_status(status):
    return 0, {"id": ID, "message": "Processing complete", "status": status}, ""


class Notarising(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.image = self.folder / "everyfin-1.0.0.dmg"
        self.image.write_bytes(b"image")
        self.key = self.folder / f"AuthKey_{KEY_ID}.p8"
        subprocess.run(["openssl", "genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256", "-out", self.key], check=True, capture_output=True)
        for tool in ("xcrun", "codesign"):
            (self.folder / tool).write_text(PRETENDED)
            (self.folder / tool).chmod(0o755)
        self.answers = {
            "codesign": [(0, "", "Authority=Developer ID Application: Nobody (TRY4567890)\nTimestamp=27 Dec 2026")],
            "submit": [(0, SENT, "")],
            "wait": [new_status("Accepted")],
            "log": [(0, {"status": "Accepted", "issues": None}, "")],
            "staple": [(0, "The staple and validate action worked!", "")],
            "validate": [(0, "The validate action worked!", "")],
        }

    def notarise(self, patience=60, key_id=KEY_ID, **answers):
        (self.folder / "answers.json").write_text(json.dumps(self.answers | answers))
        (self.folder / "asked.jsonl").unlink(missing_ok=True)
        environment = {"PATH": f"{self.folder}:{os.environ['PATH']}", "KEY_ID": key_id, "ISSUER": ISSUER, "API_PRIVATE_KEYS_DIR": str(self.folder)}
        done = subprocess.run([sys.executable, "-c", START, str(patience), self.image], env=environment, capture_output=True, text=True, timeout=60)
        return done.returncode, done.stdout + done.stderr

    def read_asked(self):
        lines = [json.loads(line) for line in (self.folder / "asked.jsonl").read_text().splitlines()]
        return [words[1] for words in lines if words[0] in ("notarytool", "stapler")]

    def test_attaches_the_ticket(self):
        code, said = self.notarise()

        self.assertEqual((code, self.read_asked()), (0, ["submit", "wait", "log", "staple", "validate"]), said)
        self.assertNotIn("::", said)

    def test_says_what_apple_did_not_like_about_what_it_took(self):
        code, said = self.notarise(log=[(0, {"status": "Accepted", "issues": [{"severity": "warning", "path": "a.dylib", "message": "Too old"}]}, "")])

        self.assertEqual((code, self.read_asked()[-1]), (0, "validate"), said)
        self.assertIn("Too old", said)

    def test_a_no_stops_the_release_and_shows_why(self):
        for status in ("Invalid", "Rejected"):
            with self.subTest(status):
                log = {"status": status, "issues": [{"severity": "error", "path": "a.dylib", "message": f"Not signed, says {ISSUER}"}]}

                code, said = self.notarise(wait=[new_status(status)], log=[(0, log, "")])

                self.assertEqual((code, self.read_asked()), (1, ["submit", "wait", "log"]), said)
                self.assertIn("a.dylib", said)
                self.assertIn("::error::", said)
                self.assertNotIn(ISSUER, said)

    def test_a_key_that_is_not_let_in_stops_the_release(self):
        for reason in ("Error: HTTP status code: 401. Unauthenticated.", "Error: HTTP status code: 403. A required agreement is missing or has expired."):
            with self.subTest(reason):
                code, said = self.notarise(submit=[(1, "", reason)])

                self.assertEqual((code, self.read_asked()), (1, ["submit"]), said)
                self.assertIn(reason, said)
                self.assertIn("::error::", said)

    def test_does_not_try_for_ever_what_never_works(self):
        code, said = self.notarise(submit=[(64, "", "Error: x.dmg must be a zip archive")])

        self.assertEqual((code, self.read_asked()), (1, ["submit"]), said)
        self.assertIn("must be a zip archive", said)

    def test_says_that_it_got_no_key(self):
        code, said = self.notarise(key_id="")

        self.assertEqual((code, self.read_asked()), (1, []), said)
        self.assertIn("KEY_ID", said)

    def test_says_that_the_key_is_damaged(self):
        self.key.write_text("\n")

        code, said = self.notarise()

        self.assertEqual((code, self.read_asked()), (1, []), said)
        self.assertIn("damaged", said)

    def test_goes_on_after_a_moment_without_apple(self):
        code, said = self.notarise(submit=[(1, "", AWAY), (1, "", "Error: HTTP status code: 503."), (0, SENT, "")], wait=[(1, "", AWAY), new_status("Accepted")])

        self.assertEqual((code, self.read_asked()), (0, ["submit", "submit", "submit", "wait", "wait", "log", "staple", "validate"]), said)

    def test_a_release_does_not_wait_for_ever(self):
        """The image is signed all the same, and macOS finds the ticket at Apple as soon as there is one."""
        slow = (1, {"id": ID, "message": "Timeout was reached before processing completed.", "status": "In Progress"}, "")
        for answers, last, reason in (
            ({"submit": [(1, "", AWAY)]}, "submit", "could not be sent"),
            ({"wait": [(1, "", AWAY)]}, "wait", "has not said"),
            ({"wait": [slow]}, "wait", "has not said"),
        ):
            with self.subTest(answers):
                code, said = self.notarise(patience=1, **answers)

                self.assertEqual((code, self.read_asked()[-1]), (0, last), said)
                self.assertIn("::warning::", said)
                self.assertIn(reason, said)
                self.assertEqual(ID in said, last == "wait")
                self.assertEqual(AWAY in said, "In Progress" not in said)

    def test_a_ticket_that_cannot_be_attached_stops_nothing(self):
        for answers in ({"staple": [(65, "", "Record not found")]}, {"validate": [(65, "", "does not have a ticket stapled to it")]}):
            with self.subTest(answers):
                code, said = self.notarise(patience=1, **answers)

                self.assertEqual(code, 0, said)
                self.assertIn("::warning::", said)
                self.assertIn("Apple has said yes", said)

    def test_a_ticket_can_come_a_moment_late(self):
        code, said = self.notarise(staple=[(65, "", "Record not found"), (0, "", "")])

        self.assertEqual((code, self.read_asked()[-3:]), (0, ["staple", "staple", "validate"]), said)
        self.assertNotIn("::", said)

    def test_sends_nothing_that_apple_has_not_given_a_certificate_for(self):
        for answer in ((1, "", "code object is not signed at all"), (0, "", "Signature=adhoc")):
            with self.subTest(answer):
                code, said = self.notarise(codesign=[answer])

                self.assertEqual((code, self.read_asked()), (0, []), said)
                self.assertIn("::warning::", said)


if __name__ == "__main__":
    unittest.main()
