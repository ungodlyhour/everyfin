#!/usr/bin/env python3
"""Checks the upload and the wait for Apple with a local server and a key made for each run."""
import base64, contextlib, http.server, io, json, os, pathlib, re, shutil, subprocess, sys, tempfile, textwrap, threading, time, unittest
from unittest import mock

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "toolchain"))
import apple_answer

UPLOAD = "12345678-1234-4567-89ab-123456789abc"
KEY_ID = "TRY4567890"
ISSUER = "57246542-96fe-1a63-e053-0824d011072a"
# In place of the code of an answer: no answer at all, and half of one.
HANGS_UP, BREAKS_OFF = "hangs up", "breaks off"


def openssl(*words, given=None):
    return subprocess.run(["openssl", *map(str, words)], input=given, check=True, capture_output=True).stdout


def new_state(state, **details):
    return 200, {"id": UPLOAD, "attributes": {"state": {"state": state} | details}}


def new_refusal(code, detail):
    return code, {"errors": [{"detail": detail}]}


class Apple(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.server.asked.append((self.path, self.headers["Authorization"]))
        answers = self.server.answers
        code, content = answers.pop(0) if len(answers) > 1 else answers[0]
        if code == HANGS_UP:
            return
        self.send_response(200 if code == BREAKS_OFF else code)
        if code == BREAKS_OFF:
            self.send_header("Content-Length", "1000")
        self.end_headers()
        self.wfile.write(json.dumps({"data": content} if code == 200 else content).encode())

    def log_message(self, *_):
        pass


class Answer(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.key = self.folder / f"AuthKey_{KEY_ID}.p8"
        self.key.write_bytes(openssl("genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256"))
        self.apple = self.enterContext(http.server.HTTPServer(("127.0.0.1", 0), Apple))
        self.apple.asked = []
        thread = threading.Thread(target=self.apple.serve_forever, args=(0.01,))
        thread.start()
        self.addCleanup(thread.join)
        self.addCleanup(self.apple.shutdown)
        self.enterContext(mock.patch.multiple(apple_answer, API=f"http://127.0.0.1:{self.apple.server_port}", PAUSE=0.01))
        self.enterContext(mock.patch.dict(os.environ, {"KEY_ID": KEY_ID, "ISSUER": ISSUER, "API_PRIVATE_KEYS_DIR": str(self.folder)}))

    def wait(self, *answers):
        """Returns why it ended badly, or None, and what it said before."""
        self.apple.answers = list(answers)
        reason = None
        with contextlib.redirect_stdout(io.StringIO()) as said:
            try:
                apple_answer.wait(UPLOAD)
            except SystemExit as end:
                reason = str(end.code)
        return reason, said.getvalue()

    def test_waits_until_apple_has_it_ready(self):
        warning = {"code": "90725", "description": "Built with an old SDK."}

        reason, said = self.wait(new_refusal(404, "Not found."), new_state("PROCESSING"), new_state("COMPLETE", errors=None, warnings=[warning]))

        self.assertIsNone(reason)
        self.assertEqual([path for path, _ in self.apple.asked], [f"/v1/buildUploads/{UPLOAD}"] * 3)
        self.assertIn("Built with an old SDK. (90725)", said)

    def test_fails_with_the_reasons_of_apple(self):
        errors = [{"code": "90683", "description": "A purpose string is missing."}, {"code": "90035", "description": "Invalid signature."}]

        reason, said = self.wait(new_state("PROCESSING"), new_state("FAILED", errors=errors))

        self.assertIn("Apple turned the build down", reason)
        self.assertIn("A purpose string is missing. (90683)", said)
        self.assertIn("Invalid signature. (90035)", said)

    def test_does_not_wait_forever(self):
        self.enterContext(mock.patch.object(apple_answer, "PATIENCE", 0.1))
        for answer in (new_state("PROCESSING"), new_refusal(404, "Not found."), new_refusal(500, "Try again later.")):
            with self.subTest(answer):
                reason, _ = self.wait(answer)

                self.assertIn("has not said", reason)

    def test_says_the_last_trouble_when_it_gives_up(self):
        self.enterContext(mock.patch.object(apple_answer, "PATIENCE", 0))

        _, said = self.wait(new_refusal(500, "Try again later."))

        self.assertIn("Try again later.", said)

    def test_trouble_on_the_way_is_no_answer(self):
        for code in (401, 429, 500, HANGS_UP, BREAKS_OFF):
            with self.subTest(code):
                reason, _ = self.wait(new_refusal(code, "Try again later."), new_state("COMPLETE"))

                self.assertIsNone(reason)

    def test_goes_on_without_a_way_to_apple(self):
        # Nobody listens there.
        self.enterContext(mock.patch.multiple(apple_answer, API="http://127.0.0.1:1", PATIENCE=0))

        reason, said = self.wait(new_state("COMPLETE"))

        self.assertIn("has not said", reason)
        self.assertIn("cannot be reached", said)

    def test_ends_at_once_when_the_key_may_not_know(self):
        reason, said = self.wait(new_refusal(403, "The role does not allow it."), new_state("COMPLETE"))

        self.assertIn("key", reason)
        self.assertIn("The role does not allow it.", said)
        self.assertEqual(len(self.apple.asked), 1)

    def test_shows_apple_who_asks(self):
        self.wait(new_state("COMPLETE"))

        [scheme, token] = self.apple.asked[0][1].split()
        header, facts, signature = (base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)) for part in token.split("."))
        self.assertEqual((scheme, json.loads(header)), ("Bearer", {"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}))
        facts = json.loads(facts)
        self.assertEqual((facts["iss"], facts["aud"]), (ISSUER, "appstoreconnect-v1"))
        # Apple takes none that is good for more than 20 minutes.
        self.assertTrue(time.time() < facts["exp"] <= facts["iat"] + 20 * 60)
        self.assertEqual(len(signature), 64)
        # OpenSSL wants both numbers in as few bytes as they take, with their lengths before them.
        numbers = [int.from_bytes(half, "big") for half in (signature[:32], signature[32:])]
        parts = b"".join(bytes([2, len(part)]) + part for part in (number.to_bytes(number.bit_length() // 8 + 1, "big") for number in numbers))
        (self.folder / "signature").write_bytes(bytes([0x30, len(parts)]) + parts)
        (self.folder / "public.pem").write_bytes(openssl("pkey", "-in", self.key, "-pubout"))
        given = token.rpartition(".")[0].encode()
        said = subprocess.run(["openssl", "dgst", "-sha256", "-verify", self.folder / "public.pem", "-signature", self.folder / "signature"], input=given, capture_output=True)
        self.assertEqual(said.returncode, 0, said)

    def test_a_short_number_in_a_signature_is_filled_up(self):
        for der, numbers in (("3006020101020102", (1, 2)), ("300802020080020200ff", (0x80, 0xFF))):
            with self.subTest(der):
                self.assertEqual(apple_answer.join_numbers(bytes.fromhex(der)), b"".join(number.to_bytes(32, "big") for number in numbers))


class Step(unittest.TestCase):
    """Run the two steps with altool and Apple pretended."""

    def setUp(self):
        self.workflow = (HERE.parent / ".github/workflows/testflight.yml").read_text()
        self.folder = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.tools = self.folder / "tool/toolchain"
        self.tools.mkdir(parents=True)
        shutil.copy(HERE / "apple_app.py", self.tools.parent)
        self.output = self.folder / "output"
        self.output.touch()

    def run_step(self, name, system, code, upload=""):
        [step] = re.findall(rf"- name: {name}\n.*?run: \|\n((?: {{10}}[^\n]*\n)+)", self.workflow, re.S)
        keys = self.folder / "upload"
        environment = {"PATH": f"{self.tools}:{os.environ['PATH']}", "SYSTEM": system, "KEY": "secret", "KEY_ID": KEY_ID,
                       "ISSUER": ISSUER, "API_PRIVATE_KEYS_DIR": str(keys), "GITHUB_OUTPUT": str(self.output), "UPLOAD": upload}
        done = subprocess.run(["bash", "-e", "-c", textwrap.dedent(step)], cwd=self.folder, env=environment, capture_output=True, text=True, timeout=60)
        self.assertEqual(done.returncode, code, done.stderr)
        self.assertFalse(keys.exists())
        return done.stdout + done.stderr

    def test_the_mac_reports_only_successful_uploads(self):
        for system, code in (("ios", 0), ("tvos", 1), ("macos", 0)):
            with self.subTest(system):
                ending = "pkg" if system == "macos" else "ipa"
                package = self.folder / f"apps/client/build/{system}/everyfin-1.0.0.{ending}"
                package.parent.mkdir(parents=True)
                package.touch()
                package.with_suffix(".dmg").touch()
                delivery = UPLOAD.upper() if system == "macos" else UPLOAD
                tool = self.tools / "xcrun"
                tool.write_text(f'#!/bin/sh\ncat "$API_PRIVATE_KEYS_DIR"/*\necho "xcrun $*"\necho "Delivery UUID: {delivery}" >&2\nexit {code}\n')
                tool.chmod(0o755)

                said = self.run_step("Send it", system, code)

                platform = " --platform macos" if system == "macos" else ""
                self.assertIn(f"secret\nxcrun altool --upload-package {package}{platform} --api-key {KEY_ID} --api-issuer {ISSUER}\nDelivery UUID: {delivery}", said)
                self.assertIn(system + ": ${{ steps.send.outputs." + system + " }}", self.workflow)
        self.assertEqual(self.output.read_text(), f"ios={UPLOAD}\nmacos={UPLOAD.upper()}\n")

    def test_ubuntu_waits_for_what_was_sent_and_fails_for_what_was_not(self):
        answer = self.workflow.split("\n  answer:\n")[1]
        self.assertIn("strategy: &systems\n      fail-fast: false", self.workflow)
        self.assertIn("strategy: *systems", answer)
        self.assertIn("UPLOAD: ${{ needs.send.outputs[matrix.system] }}", answer)
        self.assertNotIn("\n        if:", answer)
        tool = self.tools / "apple_answer.py"
        for code in (0, 1):
            tool.write_text(f'#!/bin/sh\ncat "$API_PRIVATE_KEYS_DIR"/*\necho "$*"\nexit {code}\n')
            tool.chmod(0o755)
            self.assertEqual(self.run_step("Wait for Apple", "ios", code, UPLOAD), f"secret\n{UPLOAD}\n")
        self.assertIn("No upload ID for tvos", self.run_step("Wait for Apple", "tvos", 1))


if __name__ == "__main__":
    unittest.main()
