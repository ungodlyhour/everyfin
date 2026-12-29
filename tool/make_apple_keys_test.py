#!/usr/bin/env python3
"""Checks that one command makes everything that sign_apple.sh wants, goes on after it stopped halfway, takes nothing away at Apple and
shows nobody a secret. Apple is pretended by a small server on this computer, and every key is made for each run."""
import base64, datetime, http.server, json, os, pathlib, plistlib, re, shutil, signal, subprocess, sys, tempfile, threading, time, unittest
import urllib.parse

sys.dont_write_bytecode = True  # Keeps the source folder clean.
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "toolchain"))
import make_apple_keys
import try_apple_keys as keys

KEY_ID = "TRY4567890"
ISSUER = "57246542-96fe-1a63-e053-0824d011072a"
BETWEEN = "/between.cer"
IDS, CERTIFICATES, PROFILES = "/v1/bundleIds", "/v1/certificates", "/v1/profiles"
CAPABILITIES = "/v1/bundleIdCapabilities"
# The days of Apple and of the tool are those of UTC, and it may be tomorrow here already.
TODAY = datetime.datetime.now(datetime.timezone.utc).date()
NEXT_YEAR = f"{TODAY + datetime.timedelta(days=365)}T10:00:00.000+00:00"
YESTERDAY = f"{TODAY - datetime.timedelta(days=1)}T10:00:00.000+00:00"
# What Apple does with a request instead of answering it: nothing at all, or what it was asked for, without a word about it.
HANGS_UP, MAKES_IT_AND_HANGS_UP, WAITS = "hangs up", "makes it and hangs up", "waits"
# The command as it is, but for who answers.
START = """
import sys
sys.path.insert(0, sys.argv[1])
sys.dont_write_bytecode = True
import apple_answer, make_apple_keys
apple_answer.API = sys.argv[2]
make_apple_keys.BETWEEN = sys.argv[2] + sys.argv[3]
make_apple_keys.main(sys.argv[4:])
"""


def new_refusal(code, name, detail):
    return code, {"errors": [{"status": str(code), "code": name, "title": "Refused", "detail": detail}]}


class Apple(http.server.BaseHTTPRequestHandler):
    def answer(self, content, code=200):
        self.send_response(code)
        self.end_headers()
        self.wfile.write(content if isinstance(content, bytes) else json.dumps(content).encode())

    def do_GET(self):
        path, _, query = self.path.partition("?")
        if path == BETWEEN:
            return self.answer(self.server.between) if self.server.between else self.answer(b"", 404)
        filters = dict(urllib.parse.parse_qsl(query))
        if path.endswith("/bundleIdCapabilities"):
            if filters:
                return self.answer({"errors": [{"title": "A parameter has an invalid value", "detail": "This relationship does not support this parameter.", "code": "PARAMETER_ERROR.ILLEGAL"}]}, 400)
            return self.handle_question("GET", path, filters, lambda: self.server.capabilities.get(path.split("/")[3], []))
        self.handle_question("GET", path, filters, lambda: [each for each in self.server.has[path] if self.fits(each["attributes"], filters)])

    def do_POST(self):
        wanted = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["data"]
        self.handle_question("POST", self.path, wanted, lambda: self.server.make(self.path, wanted))

    def handle_question(self, method, path, details, do):
        self.server.asked.append((method, path, details, self.headers["Authorization"]))
        does = self.server.refuses.get((method, path))
        if does == WAITS:
            self.server.reached.set()
            self.server.goes_on.wait()
        if does == HANGS_UP:
            return
        if isinstance(does, tuple):
            return self.answer(does[1], does[0])
        done = do()
        if does != MAKES_IT_AND_HANGS_UP:
            self.answer({"data": done})

    @staticmethod
    def fits(attributes, filters):
        """Apple also names what only begins with what it was asked for."""
        wanted = {name[len("filter["):-1]: value for name, value in filters.items() if name.startswith("filter[")}
        return all(any(str(attributes[name]).startswith(each) for each in value.split(",")) for name, value in wanted.items())

    def log_message(self, *_):
        pass


class Server(http.server.HTTPServer):
    def __init__(self, folder):
        super().__init__(("127.0.0.1", 0), Apple)
        self.folder, self.asked, self.refuses = folder, [], {}
        self.reached, self.goes_on = threading.Event(), threading.Event()
        self.has = {IDS: [new_id(f"{keys.NAME}.dev")], CERTIFICATES: [], PROFILES: []}
        self.capabilities = {}
        self.domains = "*"
        # Signs certificates and profiles alike.
        keys.write_certificate(folder, kind="Between")
        self.between = keys.openssl("x509", "-in", folder / "certificate.pem", "-outform", "der")

    def handle_error(self, *details):
        # Whoever asked can have been ended before the answer.
        if not isinstance(sys.exception(), BrokenPipeError):
            super().handle_error(*details)

    def make(self, path, wanted):
        if path == CAPABILITIES:
            app = wanted["relationships"]["bundleId"]["data"]["id"]
            self.capabilities.setdefault(app, []).append(wanted)
            return wanted
        thing = {"type": wanted["type"], "id": f"{wanted['type']}-{len(self.has[path])}", "attributes": dict(wanted["attributes"])}
        if path == CERTIFICATES:
            thing["attributes"] |= self.sign(wanted["attributes"]["csrContent"], wanted["attributes"]["certificateType"])
        if path == PROFILES:
            [signed] = [each for each in self.has[CERTIFICATES] if each["id"] == wanted["relationships"]["certificates"]["data"][0]["id"]]
            [system] = [system for system, kind in make_apple_keys.PROFILES.items() if kind == wanted["attributes"]["profileType"]]
            keys.write_profile(self.folder, system, domains=self.domains, DeveloperCertificates=[base64.b64decode(signed["attributes"]["certificateContent"])])
            content = base64.b64encode((self.folder / keys.profile_file(system)).read_bytes()).decode()
            thing["attributes"] |= {"profileContent": content, "profileState": "ACTIVE", "expirationDate": NEXT_YEAR}
        self.has[path].append(thing)
        return thing

    def sign(self, request, kind):
        name = keys.INSTALLER if kind == "MAC_INSTALLER_DISTRIBUTION" else keys.SHOP
        content = keys.openssl("x509", "-req", "-CA", self.folder / "certificate.pem", "-CAkey", self.folder / "key.pem", "-CAcreateserial", "-days", 2,
                               "-subj", f"/CN={name}: Nobody ({keys.TEAM})/OU={keys.TEAM}", "-outform", "der", given=request.encode())
        serial = keys.openssl("x509", "-inform", "der", "-noout", "-serial", given=content).decode().strip().partition("=")[2]
        return {"certificateContent": base64.b64encode(content).decode(), "serialNumber": serial, "expirationDate": NEXT_YEAR}


def new_id(name):
    return {"type": "bundleIds", "id": name, "attributes": {"identifier": name, "platform": "UNIVERSAL"}}


class Making(unittest.TestCase):
    def setUp(self):
        self.place = pathlib.Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.folder, self.rest, apple = (self.place / name for name in ("keys", "rest", "apple"))
        self.rest.mkdir()
        apple.mkdir()
        self.apple = self.enterContext(Server(apple))
        thread = threading.Thread(target=self.apple.serve_forever, args=(0.01,))
        thread.start()
        self.addCleanup(thread.join)
        self.addCleanup(self.apple.shutdown)
        self.key = keys.openssl("genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256").decode()
        self.given = {"APPLE_SETUP_KEY": self.key, "APPLE_SETUP_KEY_ID": KEY_ID, "APPLE_ISSUER_ID": ISSUER}

    def start_command(self, *words):
        environment = {"PATH": os.environ["PATH"], "TMPDIR": str(self.rest)} | self.given
        start = [sys.executable, "-c", START, HERE / "toolchain", f"http://127.0.0.1:{self.apple.server_port}", BETWEEN]
        return subprocess.Popen([*start, *(words or [self.folder])], env=environment, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

    def start_waiting(self):
        """Returns once it is at Apple, which answers when goes_on is set."""
        self.apple.reached.clear()
        self.apple.goes_on.clear()
        self.apple.refuses = {("GET", IDS): WAITS}
        command = self.start_command()
        self.assertTrue(self.apple.reached.wait(60))
        return command

    def run_command(self, *words):
        """Returns how it ended and all that it said. Whatever it says, no secret may be in it."""
        with self.start_command(*words) as done:
            said, _ = done.communicate(timeout=60)
        self.assertEqual([secret for secret in self.read_secrets() if secret in said], [])
        self.assertNotIn("Traceback", said)
        self.assertEqual(list(self.rest.iterdir()), [], "a key stayed behind")
        return done.returncode, said

    def read_secrets(self):
        texts = [self.given["APPLE_SETUP_KEY"], *(self.read(name) for name in ("key.pem", "password", "APPLE_SETUP_KEY", "installer/key.pem", "installer/password"))]
        # All of them begin alike, and each is another one after that.
        tokens = [authorization.split()[1].partition(".")[0] for *_, authorization in self.apple.asked]
        return [line for text in texts for line in text.splitlines() if line and not line.startswith("-----")] + tokens

    def read(self, name):
        file = self.folder / name
        return file.read_text() if file.exists() else ""

    def read_made(self):
        return [path for method, path, *_ in self.apple.asked if method == "POST"]

    def read_wanted(self, path):
        return [details for method, asked, details, _ in self.apple.asked if (method, asked) == ("POST", path)]

    def sign_app(self, system):
        """Runs the script that signs, with Apple's tools left out."""
        tools, app = self.place / "tools", self.place / "Everyfin.app"
        for folder in (tools, app):
            folder.mkdir(exist_ok=True)
        (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": keys.NAME}))
        for tool in ("security", "codesign"):
            (tools / tool).write_text('#!/bin/sh\n[ "$1" != -i ] || cat >/dev/null\n')
            (tools / tool).chmod(0o755)
        environment = {"PATH": f"{tools}:{os.environ['PATH']}", "TMPDIR": str(self.rest), "APPLE_KEYS": str(self.folder)}
        return subprocess.run([shutil.which("bash"), HERE / "toolchain/sign_apple.sh", app, system], env=environment, capture_output=True, text=True, timeout=60)

    def test_makes_all_that_signing_wants(self):
        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (0, [IDS, CERTIFICATES, CAPABILITIES, PROFILES, PROFILES]), said)
        for system in ("ios", "tvos"):
            done = self.sign_app(system)
            self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual({file.name for file in self.folder.iterdir()}, {"key.pem", *make_apple_keys.MADE})
        self.assertEqual({file.stat().st_mode & 0o077 for file in (self.folder, *self.folder.iterdir())}, {0})
        # With the certificate in between, or no Mac sees that it comes from Apple.
        inside = keys.openssl("pkcs12", "-in", self.folder / "distribution.p12", "-passin", f"file:{self.folder / 'password'}", "-nokeys").decode()
        self.assertEqual(inside.count("BEGIN CERTIFICATE"), 2)
        self.assertIn(keys.openssl("x509", "-in", self.apple.folder / "certificate.pem").decode(), inside)

    def test_adds_only_the_mac_and_uses_the_existing_certificate_for_the_app(self):
        self.assertEqual(self.run_command()[0], 0)
        (self.folder / "key.pem").unlink()
        saved = {file: file.read_bytes() for file in self.folder.iterdir()}
        self.apple.asked.clear()

        code, said = self.run_command("--macos", self.folder)

        self.assertEqual((code, self.read_made()), (0, [CERTIFICATES, PROFILES]), said)
        [app, installer] = self.apple.has[CERTIFICATES]
        self.assertEqual(installer["attributes"]["certificateType"], "MAC_INSTALLER_DISTRIBUTION")
        self.assertNotEqual(installer["attributes"]["csrContent"], app["attributes"]["csrContent"])
        [profile] = self.read_wanted(PROFILES)
        self.assertEqual(profile["attributes"]["profileType"], "MAC_APP_STORE")
        self.assertEqual(profile["relationships"]["certificates"]["data"], [{"type": "certificates", "id": app["id"]}])
        self.assertTrue((self.folder / "macos.provisionprofile").exists())
        self.assertEqual({file: file.read_bytes() for file in saved}, saved)
        self.assertNotEqual(self.read("password"), self.read("installer/password"))
        (self.folder / "installer/key.pem").unlink()
        self.apple.asked.clear()
        self.assertEqual(self.run_command("--macos", self.folder)[0], 0)
        self.assertEqual(self.read_made(), [])

    def test_a_lost_answer_makes_neither_another_installer_nor_another_profile(self):
        self.assertEqual(self.run_command()[0], 0)
        self.apple.asked.clear()
        for path in (CERTIFICATES, PROFILES):
            self.apple.refuses = {("POST", path): MAKES_IT_AND_HANGS_UP}
            self.assertEqual(self.run_command("--macos", self.folder)[0], 1)
        self.apple.refuses.clear()
        self.assertEqual(self.run_command("--macos", self.folder)[0], 0)
        self.assertEqual(self.read_made(), [CERTIFICATES, PROFILES])

    def test_the_mac_alone_never_registers_an_app_or_replaces_its_certificate(self):
        for app in (None, new_id(keys.NAME)):
            if app:
                self.apple.has[IDS].append(app)
            code, said = self.run_command("--macos", self.folder)
            self.assertEqual((code, self.read_made()), (1, []), said)

    def test_asks_for_no_more_than_the_app_needs(self):
        self.run_command()

        self.assertEqual(self.read_wanted(IDS), [{"type": "bundleIds", "attributes": {"identifier": "org.everyfin", "name": "Everyfin", "platform": "UNIVERSAL"}}])
        [certificate] = self.read_wanted(CERTIFICATES)
        self.assertEqual(certificate["attributes"]["certificateType"], "DISTRIBUTION")
        self.assertNotIn("PRIVATE KEY", json.dumps(certificate))
        self.assertEqual(self.read_wanted(CAPABILITIES), [{
            "type": "bundleIdCapabilities",
            "attributes": {"capabilityType": "ASSOCIATED_DOMAINS"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": self.apple.has[IDS][1]["id"]}}},
        }])
        profiles = self.read_wanted(PROFILES)
        self.assertEqual([each["attributes"]["profileType"] for each in profiles], ["IOS_APP_STORE", "TVOS_APP_STORE"])
        for each in profiles:
            self.assertEqual(each["relationships"], {
                "bundleId": {"data": {"type": "bundleIds", "id": self.apple.has[IDS][1]["id"]}},
                "certificates": {"data": [{"type": "certificates", "id": self.apple.has[CERTIFICATES][0]["id"]}]},
            })

    def test_takes_the_key_from_the_folder(self):
        self.folder.mkdir()
        for name, value in self.given.items():
            (self.folder / name).write_text(f"{value}\n")
        self.given = {"APPLE_SETUP_KEY": "not this one"}

        code, said = self.run_command()

        self.assertEqual(code, 0, said)

    def test_makes_nothing_twice(self):
        self.run_command()
        before = {name: (self.folder / name).read_bytes() for name in ("key.pem", "password", "ios.mobileprovision", "tvos.mobileprovision")}
        self.apple.asked.clear()

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (0, []), said)
        self.assertEqual({name: (self.folder / name).read_bytes() for name in before}, before)

    def test_goes_on_where_it_stopped(self):
        for path in (IDS, CERTIFICATES, CAPABILITIES, PROFILES):
            for trouble in (HANGS_UP, MAKES_IT_AND_HANGS_UP, new_refusal(500, "UNEXPECTED_ERROR", "Try again.")):
                with self.subTest(path, trouble=trouble):
                    shutil.rmtree(self.folder, ignore_errors=True)
                    self.apple.has = {IDS: [], CERTIFICATES: [], PROFILES: []}
                    self.apple.capabilities.clear()
                    self.apple.refuses = {("POST", path): trouble}
                    stopped, said = self.run_command()
                    self.assertEqual(stopped, 1)
                    self.assertIn("run this again with the same folder", said)
                    self.apple.refuses = {}
                    if path == CERTIFICATES and trouble != MAKES_IT_AND_HANGS_UP:
                        self.let_ten_minutes_pass()

                    code, said = self.run_command()

                    self.assertEqual(code, 0, said)
                    self.assertFalse((self.folder / "asked").exists())
                    self.assertEqual({path: len(things) for path, things in self.apple.has.items()}, {IDS: 1, CERTIFICATES: 1, PROFILES: 2})
                    self.assertEqual(self.sign_app("tvos").returncode, 0)

    def let_ten_minutes_pass(self):
        os.utime(self.folder / "asked", (time.time() - 601,) * 2)

    def test_asks_for_no_second_certificate_while_the_first_may_still_come(self):
        self.apple.refuses = {("POST", CERTIFICATES): MAKES_IT_AND_HANGS_UP}
        self.run_command()
        self.apple.refuses = {}
        # Apple does not name it at once.
        late, self.apple.has[CERTIFICATES] = self.apple.has[CERTIFICATES], []
        self.apple.asked.clear()

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (1, []))
        self.assertIn("It can still come", said)
        self.apple.has[CERTIFICATES] = late
        code, said = self.run_command()
        self.assertEqual((code, self.read_made()), (0, [CAPABILITIES, PROFILES, PROFILES]), said)

    def test_need_not_wait_after_a_refusal(self):
        self.apple.refuses = {("POST", CERTIFICATES): new_refusal(403, "FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED", "It has not been signed.")}
        self.run_command()
        self.apple.refuses = {}

        code, said = self.run_command()

        self.assertEqual(code, 0, said)

    def test_makes_another_profile_when_one_does_not_count_any_more(self):
        self.run_command()
        [ios, tvos] = self.apple.has[PROFILES]
        ios["attributes"]["profileState"] = "INVALID"

        code, said = self.run_command()

        self.assertEqual((code, len(self.apple.has[PROFILES])), (0, 3), said)
        self.assertEqual(self.apple.has[PROFILES][2]["attributes"]["name"], f"{ios['attributes']['name']} 2")

    def test_enabling_links_replaces_both_profiles_even_while_apple_still_calls_them_active(self):
        self.run_command()
        self.apple.capabilities.clear()
        self.apple.asked.clear()
        # Only these two files of the certificate were kept.
        packed = (self.folder / "distribution.p12").read_bytes()
        for name in ("key.pem", "ios.mobileprovision", "tvos.mobileprovision"):
            (self.folder / name).unlink()
        self.assertIn("ASSOCIATED_DOMAINS is off", self.run_command("--look", self.folder)[1])
        self.assertEqual(self.read_made(), [])
        self.apple.refuses = {("POST", CAPABILITIES): MAKES_IT_AND_HANGS_UP}
        self.assertEqual(self.run_command()[0], 1)
        self.apple.refuses.clear()

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (0, [CAPABILITIES, PROFILES, PROFILES]), said)
        self.assertEqual([each["attributes"]["profileType"] for each in self.read_wanted(PROFILES)], ["IOS_APP_STORE", "TVOS_APP_STORE"])
        self.assertEqual((self.folder / "distribution.p12").read_bytes(), packed)
        self.assertFalse((self.folder / "key.pem").exists())

    def test_a_damaged_or_expired_certificate_stops_before_turning_on_links(self):
        self.run_command()
        self.apple.capabilities.clear()
        self.apple.asked.clear()
        (self.folder / "key.pem").unlink()
        password = self.read("password")
        (self.folder / "password").write_text("something else")

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (1, []))
        self.assertIn("distribution.p12", said)
        (self.folder / "password").write_text(password)
        self.apple.has[CERTIFICATES][0]["attributes"]["expirationDate"] = YESTERDAY
        code, said = self.run_command()
        self.assertEqual((code, self.read_made()), (1, []))
        self.assertIn("no current certificate", said)

    def test_an_active_profile_without_links_is_no_use_for_ios(self):
        self.apple.domains = None
        code, said = self.run_command()
        self.assertEqual(code, 1)
        self.assertIn("does not allow applinks:everyfin.org", said)
        self.assertFalse((self.folder / "ios.mobileprovision").exists())
        self.apple.domains = ["applinks:everyfin.org"]
        self.apple.asked.clear()

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (0, [PROFILES, PROFILES]), said)
        self.assertEqual(self.sign_app("ios").returncode, 0)
        self.apple.asked.clear()
        self.assertEqual(self.run_command()[0], 0)
        self.assertEqual(self.read_made(), [])

    def test_leaves_no_key_behind_when_it_is_ended_from_outside(self):
        self.addCleanup(self.apple.goes_on.set)
        for ending in (signal.SIGTERM, signal.SIGHUP):
            with self.subTest(ending), self.start_waiting() as command:
                self.assertNotEqual(list(self.rest.iterdir()), [])
                command.send_signal(ending)
                command.communicate(timeout=60)

                self.assertEqual(list(self.rest.iterdir()), [])
                self.apple.goes_on.set()

    def test_only_one_at_a_time_makes_something(self):
        with self.start_waiting() as first:
            second = self.start_command()
            said, _ = second.communicate(timeout=60)
            self.apple.goes_on.set()
            first.communicate(timeout=60)

        self.assertEqual((second.returncode, first.returncode), (1, 0))
        self.assertIn("Another run is at work", said)
        self.assertEqual(len(self.apple.has[CERTIFICATES]), 1)

    def test_takes_no_half_of_a_key_for_the_whole(self):
        self.folder.mkdir()
        for name in ("key.pem", "password"):
            (self.folder / f"{name}.half").write_text("-----BEGIN")

        code, said = self.run_command()

        self.assertEqual((code, self.sign_app("ios").returncode), (0, 0), said)
        self.assertEqual({file.name for file in self.folder.iterdir()}, {"key.pem", *make_apple_keys.MADE})

    def test_stops_when_there_is_a_certificate_of_somebody_else(self):
        self.run_command()
        [theirs] = self.apple.has[CERTIFICATES]
        shutil.rmtree(self.folder)
        self.apple.asked.clear()

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (1, []))
        self.assertIn(f"{theirs['attributes']['serialNumber']}, good until {NEXT_YEAR[:10]}", said)
        self.assertIn("its key is not in this folder", said)

    def test_leaves_alone_what_else_the_owner_has(self):
        """The ID can be registered already, and the account can have other apps and a certificate for trying them."""
        others = {
            IDS: new_id("org.other"),
            CERTIFICATES: {"id": "other", "attributes": {"certificateType": "DEVELOPMENT", "serialNumber": "OTHER1", "expirationDate": NEXT_YEAR}},
            PROFILES: {"id": "other", "attributes": {"name": "Other app", "profileType": "IOS_APP_STORE", "profileState": "ACTIVE", "expirationDate": NEXT_YEAR}},
        }
        self.apple.has = {path: [json.loads(json.dumps(other))] for path, other in others.items()}
        self.apple.has[IDS].append(new_id(keys.NAME))
        self.apple.capabilities[keys.NAME] = [{"attributes": {"capabilityType": "PUSH_NOTIFICATIONS"}}]

        before = self.run_command("--look", self.folder)
        code, said = self.run_command()
        after = self.run_command("--look", self.folder)

        self.assertEqual((code, self.read_made()), (0, [CERTIFICATES, CAPABILITIES, PROFILES, PROFILES]), said)
        self.assertEqual({path: things[0] for path, things in self.apple.has.items()}, others)
        self.assertIn("Certificate: none", before[1])
        self.assertIn("Profile for ios: none", before[1])
        for name in ("org.other", "OTHER1", "Other app"):
            self.assertNotIn(name, before[1] + said + after[1])

    def test_makes_a_new_one_after_the_old_one_has_ended(self):
        self.run_command()
        [old] = self.apple.has[CERTIFICATES]
        old["attributes"]["expirationDate"] = YESTERDAY
        shutil.rmtree(self.folder)

        code, said = self.run_command()

        self.assertEqual((code, len(self.apple.has[CERTIFICATES])), (0, 2), said)
        names = [each["attributes"]["name"] for each in self.apple.has[PROFILES]]
        self.assertEqual(len(set(names)), 4, "Apple takes no name twice")
        self.assertEqual(self.sign_app("ios").returncode, 0)

    def test_says_what_apple_refuses(self):
        for method, path, refusal, what, why in (
            ("GET", IDS, new_refusal(403, "FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED", "It has not been signed."), "a look at the IDs", "An agreement is not accepted"),
            ("GET", IDS, new_refusal(401, "NOT_AUTHORIZED", "Provide a valid token."), "a look at the IDs", "do not belong together"),
            ("POST", IDS, new_refusal(403, "FORBIDDEN_ERROR", "The role does not allow it."), "the ID org.everyfin", "with the access Admin"),
            ("POST", IDS, new_refusal(409, "ENTITY_ERROR.ATTRIBUTE.INVALID", "This ID is not available."), "the ID org.everyfin", "Its reason is below"),
            ("POST", CERTIFICATES, new_refusal(409, "ENTITY_ERROR", "You have one already."), "the certificate", "Its reason is below"),
            ("POST", PROFILES, new_refusal(429, "RATE_LIMIT_EXCEEDED", "Too many."), "the profile for ios", "Wait a while"),
        ):
            with self.subTest(what, why=why):
                self.apple.refuses = {(method, path): refusal}

                code, said = self.run_command()

                self.assertEqual(code, 1)
                [error] = refusal[1]["errors"]
                for part in (f"Apple refuses {what}", why, f"Apple says ({refusal[0]}): {error['detail']} ({error['code']})"):
                    self.assertIn(part, said)

    def test_says_so_when_apple_makes_no_sense(self):
        self.apple.refuses = {("GET", IDS): (502, b"<html>")}

        code, said = self.run_command()

        self.assertEqual(code, 1)
        self.assertIn("Apple says (502): nothing that can be read", said)

    def test_takes_only_a_certificate_that_the_one_in_between_has_signed(self):
        other = self.place / "other"
        other.mkdir()
        keys.write_certificate(other, kind="Another one in between")
        right, self.apple.between = self.apple.between, keys.openssl("x509", "-in", other / "certificate.pem", "-outform", "der")

        code, said = self.run_command()

        self.assertEqual((code, (self.folder / "distribution.p12").exists()), (1, False))
        self.assertIn("Apple has signed the certificate with another one", said)
        self.apple.between = right
        self.assertEqual(self.run_command()[0], 0)
        self.assertEqual(len(self.apple.has[CERTIFICATES]), 1)

    def test_makes_nothing_without_the_certificate_in_between(self):
        self.apple.between = None

        code, said = self.run_command()

        self.assertEqual((code, self.read_made()), (1, []))
        self.assertIn("cannot be fetched", said)

    def test_looks_at_a_profile_before_a_build_does(self):
        self.run_command()
        [ios] = [each for each in self.apple.has[PROFILES] if each["attributes"]["profileType"] == "IOS_APP_STORE"]
        keys.write_profile(self.apple.folder, "ios")
        ios["attributes"]["profileContent"] = base64.b64encode((self.apple.folder / "ios.mobileprovision").read_bytes()).decode()

        code, said = self.run_command()

        self.assertEqual(code, 1)
        self.assertIn("does not know the certificate", said)

    def test_says_what_is_wrong_with_what_it_was_given(self):
        lines = self.key.splitlines(keepends=True)
        for name, value, reason in (
            ("APPLE_SETUP_KEY", "", "APPLE_SETUP_KEY is neither a file in"),
            ("APPLE_SETUP_KEY", "".join(lines[1:]), "APPLE_SETUP_KEY does not look like one"),
            ("APPLE_SETUP_KEY", "".join(lines[:1] + lines[2:]), "APPLE_SETUP_KEY is damaged"),
            ("APPLE_SETUP_KEY_ID", self.key, "APPLE_SETUP_KEY_ID does not look like one"),
            ("APPLE_ISSUER_ID", KEY_ID, "APPLE_ISSUER_ID does not look like one"),
        ):
            with self.subTest(reason):
                right, self.given[name] = self.given[name], value

                code, said = self.run_command()

                self.assertEqual((code, self.apple.asked), (1, []))
                self.assertIn(reason, said)
                self.given[name] = right

    def test_takes_only_a_folder_of_its_own(self):
        self.folder.mkdir()
        (self.folder / "holiday.jpg").touch()
        for words, reason in (
            ([self.folder], "has other things in it: holiday.jpg"),
            ([HERE / "keys"], "outside of this repository"),
            ([], "make_apple_keys.py [--look] <folder>"),
            ([self.folder, self.key], "make_apple_keys.py [--look] <folder>"),
        ):
            with self.subTest(reason):
                code, said = self.run_command(*words or ["--look"])

                self.assertEqual((code, self.apple.asked), (1, []))
                self.assertIn(reason, said)

    def test_a_look_changes_nothing(self):
        code, said = self.run_command("--look", self.folder)

        self.assertEqual((code, self.folder.exists(), self.read_made()), (0, False, []), said)
        for part in ("Apple asks for no agreement", "org.everyfin is not registered", "Certificate: none", "Profile for ios: none", "Profile for tvos: none"):
            self.assertIn(part, said)

    def test_a_look_names_what_is_there(self):
        self.run_command()
        self.apple.asked.clear()
        serial, end = self.apple.has[CERTIFICATES][0]["attributes"]["serialNumber"], NEXT_YEAR[:10]
        before = {file: file.read_bytes() for file in self.folder.iterdir()}

        code, said = self.run_command("--look", self.folder)

        self.assertEqual((code, self.read_made()), (0, []))
        self.assertEqual({file: file.read_bytes() for file in self.folder.iterdir()}, before)
        self.assertIn("org.everyfin is registered, for UNIVERSAL", said)
        self.assertIn("ASSOCIATED_DOMAINS is on", said)
        self.assertIn(f"Certificate: {serial}, good until {end}, made with the key in this folder", said)
        self.assertIn(f"Profile for tvos: Everyfin tvos {serial[-8:]}, ACTIVE, good until {end}", said)
        shutil.rmtree(self.folder)
        self.assertIn("not made with the key in this folder", self.run_command("--look", self.folder)[1])

    def test_a_look_says_that_an_agreement_is_missing(self):
        self.apple.refuses = {("GET", IDS): new_refusal(403, "FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED", "It has not been signed.")}

        code, said = self.run_command("--look", self.folder)

        self.assertEqual(code, 1)
        self.assertIn("An agreement is not accepted", said)
        self.assertNotIn("asks for no agreement", said)

    def test_knows_no_way_to_take_something_away(self):
        """The server here knows none either, so whoever builds one in has to come by."""
        for name in ("make_apple_keys.py", "apple_answer.py"):
            self.assertIsNone(re.search(r"DELETE|PATCH|method=", (HERE / "toolchain" / name).read_text()))


class Page(unittest.TestCase):
    def test_names_what_the_command_wants_and_makes(self):
        text = (HERE.parent / "docs/apple.md").read_text()
        for name in ("tool/toolchain/make_apple_keys.py <folder>", *make_apple_keys.GIVEN, *make_apple_keys.MADE):
            self.assertIn(name, text)


if __name__ == "__main__":
    unittest.main()
