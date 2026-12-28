#!/usr/bin/env python3
"""Checks that a bundle gets into a test at Google Play and never to everybody, and that nothing is half done when something goes wrong.
Google is pretended by a small server on this computer, which keeps to what its documents say of an edit. The key is made for each run."""
import base64, contextlib, copy, csv, hashlib, http.server, io, json, os, pathlib, re, struct, subprocess, sys, tempfile, threading, time, unittest
import urllib.parse, zlib
from unittest import mock

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import describe_release, google_app

APP = "/androidpublisher/v3/applications/org.everyfin"
API = google_app.API
WHO = "everyfin@everyfin.iam.gserviceaccount.com"
TOKEN = "ya29.pretended"
OLDER, NUMBER = 31100000, 31190400
# In place of the code of an answer: none at all, none although Google has taken it, and half of one.
HANGS_UP, TAKES_IT, BREAKS_OFF = "hangs up", "takes it", "breaks off"
MOVED = "moved"
ONLY_DRAFT = (400, "Only releases with status draft may be created on draft app.")


def openssl(*words, given=None):
    return subprocess.run(["openssl", *map(str, words)], input=given, check=True, capture_output=True).stdout


def get_checksum(content):
    return hashlib.sha256(content).hexdigest()


def new_picture(width, height, colours=google_app.RGB, depth=8, extra=b""):
    head = b"IHDR" + struct.pack(">IIBBBBB", width, height, depth, colours, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + head + struct.pack(">I", zlib.crc32(head)) + extra


class Google(http.server.BaseHTTPRequestHandler):
    def answer(self, code, content=None, **headers):
        self.send_response(code)
        for name, value in headers.items():
            self.send_header(name.replace("_", "-"), value)
        self.end_headers()
        if content is not None:
            self.wfile.write(json.dumps(content).encode())

    def refuse(self, code, words, **details):
        self.answer(code, {"error": {"code": code, "message": words, **details}})

    def handle_one(self):
        google, (path, _, query) = self.server, self.path.partition("?")
        query = dict(urllib.parse.parse_qsl(query))
        length = int(self.headers["Content-Length"] or 0)
        trouble = google.find_trouble(self.command, path)
        if trouble and trouble[0] == BREAKS_OFF and "/upload" in path:
            # A part of the piece has arrived.
            google.arrived += self.rfile.read(trouble[1])
            self.close_connection = True
            return
        content = self.rfile.read(length)
        google.asked.append((self.command, path, query, content))
        if path == "/token":
            google.assertions.append(dict(urllib.parse.parse_qsl(content.decode())))
            code, words = trouble or (200, None)
            self.answer(code, {"error": words} if words else {"access_token": TOKEN, "expires_in": 3599})
            return
        if self.headers["Authorization"] != f"Bearer {TOKEN}":
            self.refuse(401, "Request had invalid authentication credentials.")
            return
        if trouble and trouble[0] == HANGS_UP:
            return
        if trouble and trouble[0] == MOVED:
            self.answer(302, Location=f"{google_app.API}/elsewhere")
            return
        if trouble and trouble[0] not in (TAKES_IT, BREAKS_OFF):
            self.refuse(*trouble)
            return
        if trouble:
            self.wfile = io.BytesIO()
        self.work(google, path, query, content)

    do_GET = do_POST = do_PUT = do_DELETE = handle_one

    def work(self, google, path, query, content):
        path, is_upload = path.removeprefix("/upload"), path.startswith("/upload")
        rest = path.removeprefix(APP)
        if rest == "/edits":
            google.edits = {f"edit-{len(google.edits) + 1}": copy.deepcopy(google.live)}
            self.answer(200, {"id": [*google.edits][0]})
            return
        if rest == "/dataSafety":
            google.safety = json.loads(content)["safetyLabels"]
            self.answer(200, {})
            return
        if releases := re.fullmatch(r"/tracks/([^/]+)/releases", rest):
            self.answer(200, {"releases": google.reviews.get(releases[1], [])})
            return
        edit, _, what = rest.removeprefix("/edits/").replace(":", "/:").partition("/")
        if edit not in google.edits:
            self.refuse(400, "This Edit has been deleted.")
            return
        there = google.edits[edit]
        if is_upload:
            self.take_file(google, there, what, query, content)
        elif self.command == "DELETE" and not what:
            google.edits = {}
            self.answer(204)
        elif what in (":validate", ":commit"):
            self.hand_in(google, there, what, query)
        elif what == "bundles":
            self.answer(200, {"bundles": there["bundles"]} if there["bundles"] else {})
        elif what == "tracks":
            self.answer(200, {"tracks": [{"track": name, "releases": releases} if releases else {"track": name} for name, releases in there["tracks"].items()]})
        elif what.startswith("tracks/"):
            wanted = json.loads(content)
            assert wanted["track"] == urllib.parse.unquote(what.partition("/")[2])
            # What is named is what changes: a draft takes the place of a draft, and leaves alone what people have.
            [release] = wanted["releases"]
            kept = [each for each in google.live["tracks"].get(wanted["track"], []) if release["status"] == "draft" != each["status"]]
            there["tracks"][wanted["track"]] = [*kept, release]
            self.answer(200, wanted)
        elif what.startswith("testers/"):
            test = what.partition("/")[2]
            if self.command == "PUT" and test in google_app.INTERNAL:
                self.refuse(403, "Cannot set tester group on an internal track.")
                return
            if self.command == "PUT":
                there["testers"][test] = json.loads(content)
            self.answer(200, there["testers"].get(test, {}))
        elif what == "listings":
            self.answer(200, {"listings": [*there["listings"].values()]} if there["listings"] else {})
        elif re.fullmatch("listings/[^/]+", what):
            there["listings"][what.partition("/")[2]] = json.loads(content)
            self.answer(200, json.loads(content))
        else:
            self.show_pictures(there, what)

    def show_pictures(self, there, what):
        _, language, kind = what.split("/")
        if self.command == "DELETE":
            there["pictures"].pop(kind, None)
        self.answer(200, {"images": [{"sha256": each} for each in there["pictures"].get(kind, [])]} if there["pictures"].get(kind) else {})

    def hand_in(self, google, there, what, query):
        if google.is_draft and any(each["status"] != "draft" and each not in google.live["tracks"].get(name, []) for name, releases in there["tracks"].items() for each in releases):
            self.refuse(*ONLY_DRAFT)
        elif what == ":validate":
            self.answer(200, {"id": "edit"})
        elif google.is_in_review:
            assert query["changesInReviewBehavior"] == "ERROR_IF_IN_REVIEW"
            self.refuse(400, "You already have changes in review.", details=[{"reason": "CHANGES_ALREADY_IN_REVIEW"}])
        elif google.wants_a_person and "changesNotSentForReview" not in query:
            self.refuse(400, "Changes cannot be sent for review automatically. Please set the query parameter changesNotSentForReview to true.")
        else:
            google.live, google.edits = there, {}
            self.answer(200, {"id": "edit"})

    def take_file(self, google, there, what, query, content):
        if self.command == "POST":
            assert query == {"uploadType": "resumable"} and not content
            google.arrived, google.size = b"", int(self.headers["X-Upload-Content-Length"])
            self.answer(200, Location=google.elsewhere or f"{google_app.API}{self.path}&upload_id=1")
            return
        part, _, size = self.headers["Content-Range"].removeprefix("bytes ").partition("/")
        assert int(size) == google.size
        if part != "*":
            start, end = map(int, part.split("-"))
            assert (start, end - start + 1) == (len(google.arrived), len(content)), part
            google.arrived += content
        if len(google.arrived) < google.size:
            self.answer(308, **({"Range": f"bytes=0-{len(google.arrived) - 1}"} if google.arrived else {}))
            return
        file = {"sha256": google.damage or get_checksum(google.arrived)}
        if what == "bundles":
            file["versionCode"] = int(google.arrived.split()[0])
            if any(each["versionCode"] == file["versionCode"] for each in there["bundles"]):
                self.refuse(403, f"Version code {file['versionCode']} has already been used. Try another version code.")
                return
            there["bundles"].append(file)
        else:
            kind = what.rpartition("/")[2]
            there["pictures"].setdefault(kind, []).append(file["sha256"])
            file = {"image": file}
        self.answer(200, file)

    def log_message(self, *_):
        pass


class Server(http.server.HTTPServer):
    def __init__(self):
        super().__init__(("127.0.0.1", 0), Google)
        self.asked, self.assertions, self.troubles, self.edits = [], [], [], {}
        self.live = {"tracks": {"production": [], "beta": [], "alpha": [], "internal": []}, "bundles": [], "listings": {}, "pictures": {}, "testers": {}}
        self.reviews, self.safety, self.arrived, self.size, self.damage, self.elsewhere = {}, None, b"", 0, None, None
        self.is_draft = self.is_in_review = self.wants_a_person = False

    def find_trouble(self, method, path):
        for each in self.troubles:
            if re.fullmatch(each[0], f"{method} {path}"):
                self.troubles.remove(each)
                return each[1:]
        return None


class Case(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key = openssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048").decode()

    def setUp(self):
        self.folder = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.bundle = self.folder / "everyfin.aab"
        self.bundle.write_bytes(b"%d and what is in the bundle, which is a few pieces long" % NUMBER)
        self.google = self.enterContext(Server())
        thread = threading.Thread(target=self.google.serve_forever, args=(0.01,))
        thread.start()
        self.addCleanup(thread.join)
        self.addCleanup(self.google.shutdown)
        here = f"http://127.0.0.1:{self.google.server_port}"
        self.enterContext(mock.patch.multiple(google_app, API=here, DOOR=f"{here}/token", PAUSES=(0,) * 5, PIECE=16))
        given = {"type": "service_account", "client_email": WHO, "private_key": self.key, "private_key_id": "a1b2"}
        self.enterContext(mock.patch.dict(os.environ, {"GOOGLE_PLAY_KEY": json.dumps(given)}))
        os.environ.pop("GITHUB_ACTIONS", None)

    def run_command(self, *words):
        """Returns why it ended badly, or None, and what it said."""
        reason, said = None, io.StringIO()
        with contextlib.redirect_stdout(said), contextlib.redirect_stderr(said):
            try:
                google_app.main([str(word) for word in words])
            except SystemExit as end:
                reason = str(end.code)
        everything = f"{said.getvalue()}{reason}"
        for secret in (TOKEN, *self.key.splitlines()[1:-1]):
            self.assertNotIn(secret, everything)
        # Whatever was asked for, nothing ever went to everybody.
        for method, path, *_ in self.google.asked:
            self.assertFalse(method != "GET" and re.search(r"/tracks/(production|beta|[^/]*(:|%3A))", path), path)
        self.assertFalse(any(self.google.live["tracks"].get(name) for name in ("production", "beta")))
        return reason, said.getvalue()

    def check_nothing_changed(self, before):
        self.assertEqual(self.google.live, before)
        self.assertEqual(self.google.edits, {})

    def read_asked(self, method, pattern):
        return [(query, content) for asked, path, query, content in self.google.asked if asked == method and re.search(pattern, path)]


class Sending(Case):
    def test_puts_a_bundle_into_a_test_with_what_is_new(self):
        reason, said = self.run_command("send", self.bundle, "internal")

        self.assertIsNone(reason)
        self.assertIn(f'Number {NUMBER} is in the test "internal".', said)
        self.assertEqual(self.google.live["bundles"], [{"versionCode": NUMBER, "sha256": get_checksum(self.bundle.read_bytes())}])
        [release] = self.google.live["tracks"]["internal"]
        self.assertEqual((release["versionCodes"], release["status"]), ([str(NUMBER)], "completed"))
        version = re.search(r"^version: (.+)$", (HERE.parent / "apps/client/pubspec.yaml").read_text(), re.M)[1]
        self.assertEqual(release["releaseNotes"], [{"language": "en-GB", "text": describe_release.find_news(describe_release.NEWS.read_text(), version)}])
        self.assertEqual(self.google.live["tracks"]["alpha"], [])

    def test_finds_each_test_by_its_name(self):
        self.google.live["tracks"]["friends and family"] = []
        for test, today, track in (("internal", {"qa": []}, "qa"), ("internal", {}, "internal"), ("alpha", {}, "alpha"), ("friends and family", None, "friends and family")):
            with self.subTest(test, today=today):
                if today is not None:
                    self.google.live["tracks"] = {"production": [], "beta": [], **today}
                self.google.live["bundles"] = []

                self.assertIsNone(self.run_command("send", self.bundle, test)[0])

                self.assertEqual(self.google.live["tracks"][track][0]["versionCodes"], [str(NUMBER)])
                self.google.live["tracks"] = {"production": [], "beta": [], "friends and family": []}

    def test_never_puts_anything_where_everybody_gets_it(self):
        self.google.live["bundles"] = [{"versionCode": NUMBER, "sha256": "another"}]
        for test in ("production", "Production", " production ", "beta", "tv:production", "tv:qa"):
            for words in (("send", self.bundle, test), ("move", NUMBER, test)):
                with self.subTest(words[0], test=test):
                    reason, _ = self.run_command(*words)

                    self.assertIn("only the owner of the account does that", reason)
                    self.assertEqual(self.google.asked, [])

    def test_knows_no_test_that_is_not_there(self):
        before = copy.deepcopy(self.google.live)

        reason, _ = self.run_command("send", self.bundle, "friends")

        self.assertIn('There is no test called "friends". There are: alpha, internal.', reason)
        self.check_nothing_changed(before)

    def test_leaves_a_draft_as_long_as_google_has_not_looked_through_the_app(self):
        by_hand = {"versionCodes": [str(OLDER)], "status": "completed"}
        # The draft from last time, which nobody has published.
        ours = {"versionCodes": ["31100001"], "status": "draft", "releaseNotes": [{"language": "en-GB", "text": "The first version for others to try."}]}
        self.google.live["tracks"]["internal"] = [by_hand, ours]
        self.google.is_draft = True

        reason, said = self.run_command("send", self.bundle, "internal")

        self.assertIsNone(reason)
        self.assertIn("as a draft", said)
        self.assertIn('"Publish"', said)
        first, second = self.google.live["tracks"]["internal"]
        self.assertEqual((first, second["versionCodes"], second["status"]), (by_hand, [str(NUMBER)], "draft"))
        self.assertEqual(len(self.google.live["bundles"]), 1)

    def test_throws_away_no_draft_that_a_person_wrote(self):
        self.google.live["bundles"] = [{"versionCode": OLDER, "sha256": "another"}]
        ours = google_app.read_notes()
        for notes in ([{"language": "en-GB", "text": "For the family."}], [*ours, {"language": "de-DE", "text": "Hallo"}], None):
            draft = {"name": "By hand", "versionCodes": ["31100001"], "status": "draft", **({"releaseNotes": notes} if notes else {})}
            self.google.live["tracks"]["internal"] = [{"versionCodes": ["31000000"], "status": "completed"}, draft]
            before = copy.deepcopy(self.google.live)
            for words in (("send", self.bundle, "internal"), ("move", OLDER, "internal")):
                for self.google.is_draft in (True, False):
                    with self.subTest(words[0], notes=notes, never_reviewed=self.google.is_draft):
                        reason, _ = self.run_command(*words)

                        self.assertIn("By hand (31100001), draft", str(reason))
                        self.assertIn("nothing was changed", reason)
                        self.check_nothing_changed(before)

    def test_a_number_that_google_has_already(self):
        self.google.live["bundles"] = [{"versionCode": NUMBER, "sha256": "another"}]
        before = copy.deepcopy(self.google.live)

        reason, _ = self.run_command("send", self.bundle, "internal")

        self.assertIn("takes no number twice", reason)
        self.assertIn("nothing was changed", reason)
        self.check_nothing_changed(before)

    def test_does_not_send_the_same_file_again(self):
        self.google.live["bundles"] = [{"versionCode": NUMBER, "sha256": get_checksum(self.bundle.read_bytes())}]

        self.assertIsNone(self.run_command("send", self.bundle, "alpha")[0])
        self.assertEqual(self.read_asked("POST", "^/upload"), [])
        self.assertEqual(self.google.live["tracks"]["alpha"][0]["versionCodes"], [str(NUMBER)])

        before = copy.deepcopy(self.google.live)
        reason, _ = self.run_command("send", self.bundle, "alpha")
        self.assertIn(f'The test "alpha" has number {NUMBER} already (completed), so nothing was changed.', reason)
        self.check_nothing_changed(before)

    def test_goes_on_where_the_line_broke_off(self):
        for troubles in (
            [("PUT /upload.*", BREAKS_OFF, 5)],
            [("PUT /upload.*", BREAKS_OFF, 0)],
            [("PUT /upload.*", HANGS_UP)],
            [("PUT /upload.*", TAKES_IT)] * 4,
            [("PUT /upload.*", 503, "Try again later.")] * 3,
            [("POST /upload.*", 503, "Try again later."), ("POST /token", 500, "internal_failure"), ("GET .*/tracks", HANGS_UP), ("POST .*:validate", 502, "Bad gateway")],
        ):
            with self.subTest(troubles[0]):
                self.google.live["bundles"], self.google.live["tracks"]["internal"] = [], []
                self.google.troubles = troubles

                self.assertIsNone(self.run_command("send", self.bundle, "internal")[0])

                self.assertEqual(self.google.troubles, [])
                self.assertEqual(self.google.live["bundles"][0]["sha256"], get_checksum(self.bundle.read_bytes()))

    def test_gives_up_when_nobody_answers_and_nothing_is_half_done(self):
        before = copy.deepcopy(self.google.live)
        for method, path in (("PUT", "/upload.*"), ("POST", "/upload.*"), ("GET", ".*/bundles"), ("PUT", ".*/tracks/internal"), ("POST", ".*:validate")):
            for trouble in ((HANGS_UP,), (500, "Internal error")):
                with self.subTest(path, trouble=trouble[0]):
                    self.google.troubles = [(f"{method} {path}", *trouble)] * 50

                    reason, _ = self.run_command("send", self.bundle, "internal")

                    self.assertIn("Google does not answer, and nothing was changed there", reason)
                    self.check_nothing_changed(before)

    def test_does_not_wait_for_a_google_that_never_takes_more(self):
        self.enterContext(mock.patch.object(google_app.Google, "send", autospec=True, side_effect=self.answer_the_same(google_app.Google.send)))

        reason, _ = self.run_command("send", self.bundle, "internal")

        self.assertIn("no more of the file arrives", reason)

    def answer_the_same(self, send):
        def answer(google, method, address, *words):
            if method == "PUT":
                raise google_app.urllib.error.HTTPError(address, 308, "Resume Incomplete", {"Range": "bytes=0-15"}, io.BytesIO())
            return send(google, method, address, *words)
        return answer

    def test_says_when_nobody_knows_whether_the_last_step_went_through(self):
        for trouble, count in ((TAKES_IT, 1), (HANGS_UP, 0)):
            with self.subTest(trouble):
                self.google.live["bundles"], self.google.live["tracks"]["internal"] = [], []
                self.google.troubles = [("POST .*:commit", trouble)]

                reason, _ = self.run_command("send", self.bundle, "internal")

                self.assertIn("nobody knows whether Google has all of this or none of it", reason)
                self.assertNotIn("nothing was changed", reason)
                self.assertEqual((len(self.google.live["bundles"]), len(self.google.live["tracks"]["internal"])), (count, count))

    def test_says_when_somebody_else_changed_the_app_meanwhile(self):
        before = copy.deepcopy(self.google.live)
        for trouble in ((400, "This Edit has been deleted."), (400, "The edit has expired, please create a new one."), (409, "Conflict")):
            for step in ("GET .*/tracks", "PUT .*/tracks/internal", "POST .*:commit"):
                with self.subTest(trouble, step=step):
                    self.google.troubles = [(step, *trouble)]

                    reason, _ = self.run_command("send", self.bundle, "internal")

                    self.assertRegex(reason, "nothing was changed there. Somebody .*Do it again")
                    self.check_nothing_changed(before)

    def test_takes_back_nothing_that_google_is_looking_through(self):
        before = copy.deepcopy(self.google.live)
        self.google.is_in_review = True

        reason, _ = self.run_command("send", self.bundle, "alpha")

        self.assertIn("still looking through an earlier change", reason)
        self.check_nothing_changed(before)

    def test_says_when_a_person_has_to_send_it_for_review(self):
        self.google.wants_a_person = True

        reason, said = self.run_command("send", self.bundle, "alpha")

        self.assertIsNone(reason)
        self.assertIn('"Send for review"', said)
        self.assertEqual(self.google.live["tracks"]["alpha"][0]["versionCodes"], [str(NUMBER)])

    def test_stops_when_another_file_has_arrived(self):
        before = copy.deepcopy(self.google.live)
        self.google.damage = "damaged"

        reason, _ = self.run_command("send", self.bundle, "internal")

        self.assertIn("is not everyfin.aab, so nothing was changed", reason)
        self.check_nothing_changed(before)

    def test_sends_the_file_nowhere_else(self):
        for place in ("https://example.org/upload", "http://www.googleapis.com/upload", "https://googleapis.com.example.org/"):
            with self.subTest(place):
                self.google.elsewhere = place

                self.assertIn("the file should go to", self.run_command("send", self.bundle, "internal")[0])

    def test_sends_nothing_where_others_can_read_along(self):
        """Also not to the very computer that it asks, when that names itself without the s."""
        sent = []

        def answer(_, method, address, *words):
            sent.append((method, address))
            return ({"Location": "http://androidpublisher.googleapis.com/upload?upload_id=1"}, b"") if method == "POST" else ({}, b"{}")

        with mock.patch.object(google_app, "API", API), mock.patch.object(google_app.Google, "send", answer), \
                mock.patch.object(google_app.Google, "let_in", return_value={}), self.assertRaisesRegex(google_app.Refused, "the file should go to"):
            google_app.Google().upload("/bundles", self.bundle, "application/octet-stream")

        self.assertEqual(sent, [("POST", f"{API}/upload/bundles?uploadType=resumable")])

    def test_follows_nobody_elsewhere_with_its_token(self):
        self.google.troubles = [("GET .*/tracks", MOVED)]

        self.assertIn("Google says (302)", self.run_command("send", self.bundle, "internal")[0])

        self.assertEqual(self.read_asked("GET", "elsewhere"), [])

    def test_says_what_helps(self):
        for code, words, meaning in (
            (401, "Request had invalid authentication credentials.", "Users and permissions"),
            (403, "The caller does not have permission", "Users and permissions"),
            (403, "The current user has insufficient permissions to perform the requested operation.", "Users and permissions"),
            (403, "Google Play Android Developer API has not been used in project 1 before or it is disabled.", "Google Cloud"),
            (404, "Package not found: org.everyfin.", '"Create app"'),
            (400, "Something new", "changed there. Google says (400): Something new"),
            # What it really said on 28 December 2026, with the code that also stands for a missing right.
            (403, "The app cannot declare 'android.hardware.type.automotive' device feature and 'com.google.android.gms.car.application' metadata at the same time.", "changed there. Google says (403): The app cannot"),
            (403, "Your APK or Android App Bundle is using permissions that require a privacy policy: (android.permission.CAMERA).", "changed there. Google says (403): Your APK"),
        ):
            with self.subTest(words):
                self.google.troubles = [("POST .*/edits", code, words)]

                reason, _ = self.run_command("send", self.bundle, "internal")

                self.assertIn(meaning, reason)
                self.assertEqual(len(reason.splitlines()), 1)

    def test_needs_the_bundle_and_what_is_new(self):
        self.assertIn("is not there", self.run_command("send", self.folder / "nothing.aab", "internal")[0])
        news = self.folder / "news.md"
        news.write_text("# What is new\n")
        with mock.patch.object(describe_release, "NEWS", news):
            self.assertIn("docs/news.md says nothing", self.run_command("send", self.bundle, "internal")[0])
        self.assertEqual(self.google.asked, [])

    def test_marks_what_github_shows_beside_the_run(self):
        self.google.is_draft = True
        with mock.patch.dict(os.environ, {"GITHUB_ACTIONS": "true"}):
            _, said = self.run_command("send", self.bundle, "internal")
            reason, _ = self.run_command("send", self.bundle, "production")

        self.assertTrue(said.startswith("::warning::"))
        self.assertTrue(reason.startswith("::error::"))


class Key(Case):
    def test_shows_google_who_asks(self):
        self.run_command("look")

        [wanted] = self.google.assertions
        self.assertEqual(wanted["grant_type"], "urn:ietf:params:oauth:grant-type:jwt-bearer")
        header, facts, signature = (base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)) for part in wanted["assertion"].split("."))
        self.assertEqual(json.loads(header), {"alg": "RS256", "typ": "JWT", "kid": "a1b2"})
        facts = json.loads(facts)
        self.assertEqual((facts["iss"], facts["scope"], facts["aud"]), (WHO, "https://www.googleapis.com/auth/androidpublisher", google_app.DOOR))
        self.assertTrue(time.time() < facts["exp"] <= facts["iat"] + 60 * 60)
        (self.folder / "signature").write_bytes(signature)
        (self.folder / "public.pem").write_bytes(openssl("pkey", "-pubout", given=self.key.encode()))
        openssl("dgst", "-sha256", "-verify", self.folder / "public.pem", "-signature", self.folder / "signature", given=wanted["assertion"].rpartition(".")[0].encode())

    def test_says_what_is_wrong_with_it(self):
        whole = json.loads(os.environ["GOOGLE_PLAY_KEY"])
        for given, reason in (
            ("", "has to be the whole file"),
            (self.key, "has to be the whole file"),
            ("[]", "has to be the whole file"),
            (json.dumps({"client_email": WHO}), "has to be the whole file"),
            (json.dumps(whole | {"private_key": self.key[:400]}), "is damaged"),
        ):
            with self.subTest(reason), mock.patch.dict(os.environ, {"GOOGLE_PLAY_KEY": given}):
                self.assertIn(reason, self.run_command("look")[0])
        self.assertEqual(self.google.asked, [])

    def test_says_when_google_does_not_know_it(self):
        self.google.troubles = [("POST /token", 400, "invalid_grant")]

        reason, _ = self.run_command("look")

        self.assertIn("Google does not let this key in", reason)
        self.assertIn("invalid_grant", reason)

    def test_repeats_nothing_of_a_wrong_command(self):
        for words in ((), ("send",), ("listing", "a", "b"), (self.key,)):
            with self.subTest(len(words)):
                self.assertIn("How far each test is", self.run_command(*words)[0])


class Moving(Case):
    def setUp(self):
        super().setUp()
        notes = [{"language": "en-GB", "text": "What was tested."}]
        self.google.live["bundles"] = [{"versionCode": each, "sha256": str(each)} for each in (NUMBER, OLDER)]
        self.google.live["tracks"]["internal"] = [{"versionCodes": [str(NUMBER)], "status": "completed", "releaseNotes": notes}]

    def test_takes_what_was_tested_into_another_test(self):
        self.assertIsNone(self.run_command("move", NUMBER, "alpha")[0])

        self.assertEqual(self.google.live["tracks"]["alpha"], self.google.live["tracks"]["internal"])
        self.assertEqual(self.read_asked("POST", "^/upload"), [])

    def test_says_what_is_new_when_nobody_has_yet(self):
        self.assertIsNone(self.run_command("move", OLDER, "alpha")[0])

        self.assertEqual(self.google.live["tracks"]["alpha"][0]["releaseNotes"], google_app.read_notes())

    def test_knows_no_number_that_is_not_there(self):
        before = copy.deepcopy(self.google.live)

        reason, _ = self.run_command("move", 5, "alpha")

        self.assertIn(f"Google has no bundle with the number 5. It has: {OLDER}, {NUMBER}.", reason)
        self.check_nothing_changed(before)


class Inviting(Case):
    GROUP, FRIENDS = "everyfin-testers@googlegroups.com", "friends@googlegroups.com"

    def test_lets_a_group_test_beside_those_that_do_already(self):
        for test, there, after in (("alpha", [], [self.GROUP]), ("friends and family", [self.FRIENDS], [self.FRIENDS, self.GROUP])):
            with self.subTest(test):
                self.google.live["tracks"]["friends and family"] = []
                self.google.live["testers"] = {urllib.parse.quote(test): {"googleGroups": there}} if there else {}

                reason, said = self.run_command("testers", self.GROUP, test)

                self.assertIsNone(reason)
                self.assertIn(f'{", ".join(after)} can test "{test}" now', said)
                self.assertEqual(self.google.live["testers"], {urllib.parse.quote(test): {"googleGroups": after}})

    def test_changes_nothing_when_the_group_is_there(self):
        self.google.live["testers"]["alpha"] = {"googleGroups": [self.FRIENDS, self.GROUP]}
        before = copy.deepcopy(self.google.live)

        self.assertIn("Nothing was changed", self.run_command("testers", self.GROUP, "alpha")[1])

        self.assertEqual((self.read_asked("PUT", ""), self.read_asked("POST", "commit")), ([], []))
        self.check_nothing_changed(before)

    def test_only_closed_tests_have_groups(self):
        for test, reason in (("internal", "Internal testing"), ("qa", "Internal testing"), ("beta", "only the owner of the account"), ("production", "only the owner of the account")):
            with self.subTest(test):
                self.assertIn(reason, str(self.run_command("testers", self.GROUP, test)[0]))
        self.assertEqual(self.google.asked, [])


class Looking(Case):
    def test_says_how_far_each_test_is(self):
        self.google.live["tracks"]["internal"] = [{"name": "0.4.0", "versionCodes": [str(NUMBER)], "status": "completed"}, {"versionCodes": [str(OLDER)], "status": "draft"}]
        self.google.live["tracks"]["alpha"] = [{"name": "0.3.0", "versionCodes": [str(OLDER)], "status": "completed"}, {"name": "Later", "status": "draft"}]
        self.google.reviews["alpha"] = [{"releaseLifecycleState": "RELEASE_LIFECYCLE_STATE_IN_REVIEW", "activeArtifacts": [{"versionCode": OLDER}]}]
        before = copy.deepcopy(self.google.live)

        reason, said = self.run_command("look")

        self.assertIsNone(reason)
        self.assertEqual(said.splitlines(), [
            "production: nothing", "beta: nothing", f"alpha: 0.3.0 ({OLDER}), completed and in review; Later draft",
            f"internal: 0.4.0 ({NUMBER}), completed; ({OLDER}), draft",
        ])
        self.check_nothing_changed(before)

    def test_says_the_rest_when_google_does_not_speak_of_a_review(self):
        self.google.live["tracks"]["internal"] = [{"versionCodes": [str(NUMBER)], "status": "draft"}]
        self.google.troubles = [("GET .*/tracks/internal/releases", 404, "Not found")]

        reason, said = self.run_command("look")

        self.assertIsNone(reason)
        self.assertIn(f"internal: ({NUMBER}), draft", said)

    def test_says_when_there_is_nothing(self):
        self.google.live["tracks"].clear()

        self.assertIn("There is no test yet.", self.run_command("look")[1])


class Listing(Case):
    def setUp(self):
        super().setUp()
        self.pictures = self.folder / "pictures"
        for name, content in {
            "icon.png": new_picture(512, 512, google_app.RGBA), "feature-graphic.png": new_picture(1024, 500), "tv-banner.png": new_picture(1280, 720),
            "phone/02-film.png": new_picture(1440, 2560, extra=b"2"), "phone/01-home.png": new_picture(1440, 2560, extra=b"1"),
            "tablet-7/01-home.png": new_picture(1920, 1080), "tablet-10/01-home.png": new_picture(2560, 1440), "android-tv/01-home.png": new_picture(1920, 1080, extra=b"tv"),
        }.items():
            self.write(name, content)

    def write(self, name, content):
        file = self.pictures / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_bytes(content)

    def test_sends_the_texts_and_every_picture_in_its_place(self):
        self.google.live["listings"]["en-GB"] = {"language": "en-GB", "title": "Old", "video": "https://example.org"}
        self.google.live["pictures"]["phoneScreenshots"] = ["old"]

        reason, said = self.run_command("listing", self.pictures)

        self.assertIsNone(reason)
        listing = self.google.live["listings"]["en-GB"]
        texts = {name: (HERE.parent / f"docs/google_play/{name}.txt").read_text().strip() for name in ("title", "short", "full")}
        self.assertEqual(listing, {"language": "en-GB", "video": "https://example.org", "title": "Everyfin", "shortDescription": texts["short"], "fullDescription": texts["full"]})
        self.assertEqual(self.google.live["pictures"], {
            kind: [get_checksum((self.pictures / name).read_bytes()) for name in names] for kind, names in {
                "icon": ["icon.png"], "featureGraphic": ["feature-graphic.png"], "tvBanner": ["tv-banner.png"],
                "phoneScreenshots": ["phone/01-home.png", "phone/02-film.png"], "sevenInchScreenshots": ["tablet-7/01-home.png"],
                "tenInchScreenshots": ["tablet-10/01-home.png"], "tvScreenshots": ["android-tv/01-home.png"],
            }.items()
        })
        self.assertIn("alt_texts.txt", said)

    def test_sends_only_what_is_new(self):
        self.run_command("listing", self.pictures)
        before = copy.deepcopy(self.google.live)
        self.google.asked.clear()

        self.assertIn("like this already", self.run_command("listing", self.pictures)[1])
        self.assertEqual((self.read_asked("PUT", ""), self.read_asked("POST", "commit")), ([], []))
        self.check_nothing_changed(before)

        self.write("tv-banner.png", new_picture(1280, 720, extra=b"new"))
        self.assertIn("The page in the shop has new: tvBanner.", self.run_command("listing", self.pictures)[1])
        self.assertEqual(len(self.read_asked("POST", "^/upload")), 1)

    def test_a_line_that_breaks_off_leaves_the_page_as_it_was(self):
        self.run_command("listing", self.pictures)
        before = copy.deepcopy(self.google.live)
        for each in ("phone/01-home.png", "phone/02-film.png"):
            self.write(each, new_picture(1440, 2560, extra=b"new" + each.encode()))
        self.google.troubles = [("PUT /upload.*", TAKES_IT)] * 50

        self.assertIn("nothing was changed", self.run_command("listing", self.pictures)[0])

        self.check_nothing_changed(before)

    def test_says_which_picture_google_would_not_take(self):
        for name, content, reason in (
            ("icon.png", None, "is missing"),
            ("icon.png", new_picture(512, 512), "with anything to look through"),
            ("icon.png", new_picture(512, 512, google_app.RGBA, extra=bytes(1024 * 1024)), "larger than Google takes, which is 1024 KB"),
            ("feature-graphic.png", new_picture(1024, 501), "has to be 1024 x 500"),
            ("tv-banner.png", new_picture(1280, 720, google_app.RGBA), "without anything to look through"),
            ("phone/02-film.png", None, "has 1 pictures, and Google takes 2 to 8"),
            ("phone/02-film.png", new_picture(1000, 2400), "2.3 times"),
            ("phone/02-film.png", b"GIF89a", "is no PNG"),
            ("tablet-7/01-home.png", new_picture(1000, 1700), "sides from 1080 to 7680"),
            ("android-tv/01-home.png", new_picture(3000, 3900), "sides from 320 to 3840"),
            ("android-tv/01-home.png", None, "has 0 pictures"),
        ):
            with self.subTest(name, reason=reason):
                before = (self.pictures / name).read_bytes()
                (self.pictures / name).unlink() if content is None else self.write(name, content)

                self.assertIn(reason, self.run_command("listing", self.pictures)[0])

                self.write(name, before)
        self.assertEqual(self.google.asked, [])


class Safety(Case):
    """The rows are those of Google's form that this app has an answer for, and some that it has none for."""

    def write_form(self, name="form.csv", leave_out=(), more=()):
        with google_app.SAFETY.open(newline="") as file:
            ours = [(each["question"], each["answer"]) for each in csv.DictReader(file)]
        file = self.folder / name
        with file.open("w", newline="") as form:
            rows = [(*each, "", "MAYBE_REQUIRED", "Personal info\nName") for each in ours if each[0] not in leave_out]
            csv.writer(form).writerows([("Question ID (machine readable)", "Response ID", "Response value", "Answer requirement", "Label"), *rows, *more])
        return file

    def test_fills_in_the_form_of_google(self):
        form = self.write_form(more=[("PSL_DATA_TYPES_LOCATION", "PSL_APPROX_LOCATION", "TRUE", "MULTIPLE_CHOICE", "Location\nApproximate location")])

        self.assertIsNone(self.run_command("safety", form)[0])

        rows = {(row[0], row[1]): row[2:] for row in csv.reader(io.StringIO(self.google.safety))}
        self.assertEqual(rows["PSL_DATA_COLLECTION_COLLECTS_PERSONAL_DATA", ""], ["TRUE", "MAYBE_REQUIRED", "Personal info\nName"])
        self.assertEqual(rows["PSL_DATA_COLLECTION_ENCRYPTED_IN_TRANSIT", ""][0], "FALSE")
        self.assertEqual(rows["PSL_DATA_TYPES_LOCATION", "PSL_APPROX_LOCATION"][0], "")
        self.assertEqual(len(rows), len(form.read_text().split("MAYBE_REQUIRED")) - 1 + 2)

    def test_stops_when_the_form_has_changed(self):
        for form, reason in (
            (self.write_form("less.csv", leave_out=["PSL_HAS_OUTSIDE_APP_ACCOUNTS"]), "It does not have: PSL_HAS_OUTSIDE_APP_ACCOUNTS"),
            (self.write_form("more.csv", more=[("PSL_NEW", "", "", "REQUIRED", "New?")]), "does not have: PSL_NEW"),
            (self.bundle, "is not the form"),
        ):
            with self.subTest(reason):
                self.assertIn(reason, self.run_command("safety", form)[0])


class Texts(unittest.TestCase):
    """What stands in docs/google_play goes to Google as it is."""

    def test_are_as_long_as_google_takes_them(self):
        google_app.read_texts()
        for version in re.findall(r"^## (.+)$", describe_release.NEWS.read_text(), re.M):
            # https://support.google.com/googleplay/android-developer/answer/9859348
            self.assertLessEqual(len(describe_release.find_news(describe_release.NEWS.read_text(), version)), 500)
        for text, limit, reason in (("a" * 81, 80, "has 81 letters"), (" ", 80, "has 0 letters")):
            with self.subTest(reason), tempfile.TemporaryDirectory() as name, mock.patch.object(google_app, "TEXTS", pathlib.Path(name)):
                for each in google_app.LIMITS:
                    pathlib.Path(name, f"{each}.txt").write_text(text if each == "short" else "Everyfin")
                with self.assertRaisesRegex(SystemExit, reason):
                    google_app.read_texts()

    def test_have_nothing_left_open_and_nothing_that_google_forbids(self):
        for file in google_app.TEXTS.iterdir():
            self.assertNotRegex(file.read_text(), r"(?i)\[|\bgap\b|todo|password", file.name)
        full = (google_app.TEXTS / "full.txt").read_text()
        # Google wants this of an app for TVs: https://developer.android.com/training/tv/publishing/distribute
        self.assertIn("Android TV", full)
        for word in (r"\bbest\b", r"\bfree\b", r"#1", r"\btop\b", r"\bdownload now\b", r"[^\x00-\x7f]"):
            self.assertNotRegex(full.lower(), word)

    def test_every_picture_is_told_in_words_that_google_takes(self):
        lines = (google_app.TEXTS / "alt_texts.txt").read_text().splitlines()
        places = {name for name, *_ in (*google_app.SCREENS.values(), *google_app.SINGLE.values())}
        for line in lines:
            name, text = line.split("\t")
            self.assertIn(name.partition("/")[0], places)
            self.assertLessEqual(len(text), 140, name)
        self.assertEqual(len({line.partition("\t")[0] for line in lines}), len(lines))

    def test_say_the_same_about_data_everywhere(self):
        with google_app.SAFETY.open(newline="") as file:
            answers = {(each["question"], each["answer"]): each["value"] for each in csv.DictReader(file)}
        kinds = {answer for question, answer in answers if question.startswith("PSL_DATA_TYPES_")}
        self.assertEqual(len(kinds), 8)
        for kind in kinds:
            with self.subTest(kind):
                asked = [question.rpartition(":")[2] for question, _ in answers if question.startswith(f"PSL_DATA_USAGE_RESPONSES:{kind}:")]
                self.assertLessEqual({"PSL_DATA_USAGE_COLLECTION_AND_SHARING", "PSL_DATA_USAGE_EPHEMERAL", "DATA_USAGE_USER_CONTROL", "DATA_USAGE_COLLECTION_PURPOSE"}, set(asked))
                is_shared = answers.get((f"PSL_DATA_USAGE_RESPONSES:{kind}:PSL_DATA_USAGE_COLLECTION_AND_SHARING", "PSL_DATA_USAGE_ONLY_SHARED")) == "TRUE"
                self.assertEqual("DATA_USAGE_SHARING_PURPOSE" in asked, is_shared)
        self.assertEqual({question.split(":")[1] for question, _ in answers if ":" in question}, kinds)
        # Google's code for casting tells Google how it does, so the form says that from the version on that has it.
        has_google = "google_cast=${GOOGLE_CAST:-yes}" in (HERE / "env.sh").read_text()
        self.assertEqual("PSL_OTHER_PERFORMANCE" in kinds, has_google)


if __name__ == "__main__":
    unittest.main()
