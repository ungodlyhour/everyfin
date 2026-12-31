#!/usr/bin/env python3
"""The packer and a local stand-in for the three ports of a Roku in developer mode."""
import contextlib, hashlib, http.server, io, json, pathlib, re, socketserver, sys, tempfile, threading, unittest, urllib.request, zipfile
from unittest.mock import patch

sys.dont_write_bytecode = True
import roku

PASSWORD = "example with spaces"
PICTURE = b"\xff\xd8\xffpicture"
INFO = b"""<device-info><serial-number>private</serial-number><user-device-name>private</user-device-name>
<model-number>3840X</model-number><developer-enabled>false</developer-enabled><software-version>14.1</software-version>
</device-info>"""


class Packages(unittest.TestCase):
    def test_regular_build_is_small_repeatable_and_contains_no_trial_or_unused_words(self):
        data = roku.package()
        self.assertEqual(data, roku.package())
        self.assertLess(len(data), 4_000_000)
        with zipfile.ZipFile(io.BytesIO(data)) as app:
            self.assertIn(b"ui_resolutions=hd,fhd", app.read("manifest"))
            self.assertIn("fonts/figtree-400.ttf", app.namelist())
            self.assertIn("fonts/figtree.txt", app.namelist())
            self.assertFalse(any(p.startswith(("test/", "measure/", "trial")) for p in app.namelist()))
            files = b"".join(app.read(p) for p in app.namelist() if p.endswith((".brs", ".xml")))
            self.assertNotRegex(files.lower(), b"trial|measure|report\\.presses")
            self.assertEqual(files.count(b"/Users/AuthenticateByName"), 1)
            self.assertIn(b"typing.voice.secureMode = typing.isSecret", files)
            version = re.search(r"^version: (\S+)$", (roku.ROOT / "apps/client/pubspec.yaml").read_text(), re.M)[1]
            manifest = app.read("manifest").decode()
            self.assertEqual(".".join(re.findall(r"^\w+_version=(\d+)$", manifest, re.M)), version)
            self.assertNotIn("@", manifest)
            self.assertTrue({f"images/fins{i}-{size}.png" for i in range(3) for size in ("hd", "fhd")} <= set(app.namelist()))
            words = json.loads(app.read("words.json"))
            self.assertIn("sign_in_code_title", words)
            self.assertIn("about", words)
            self.assertNotIn("connect_in_car", words)
            self.assertEqual(set(words), set(re.findall(r"(?<!/)\bwords\.(\w+)", files.decode())))

    def test_only_a_trial_can_take_a_sign_in_and_it_never_enters_the_next_build(self):
        with tempfile.TemporaryDirectory() as folder:
            account = pathlib.Path(folder) / "test.json"
            settings = {"server": "https://example.org", "username": "one", "password": PASSWORD, "itemId": "film"}
            account.write_text(json.dumps(settings))
            with self.assertRaises(roku.Problem):
                roku.package(account=account)
            url = "https://example.org/report"
            with zipfile.ZipFile(io.BytesIO(roku.package(url, account))) as app:
                self.assertEqual(json.loads(app.read("trial.json")), {"post": url, **settings})
                self.assertIn(b'pkg:/measure/run.brs', app.read("components/Everyfin.xml"))
                self.assertIn(b"beginTrial()", app.read("components/Everyfin.brs"))
            with zipfile.ZipFile(io.BytesIO(roku.package())) as app:
                self.assertNotIn(PASSWORD.encode(), b"".join(app.read(p) for p in app.namelist()))

    def test_an_in_tree_sign_in_or_bare_destination_is_rejected(self):
        with self.assertRaises(roku.Problem):
            roku.package("https://example.org", roku.APP / "account.json")
        with self.assertRaises(roku.Problem):
            roku.package("example.org")

    def test_a_token_or_manual_sign_in_also_works(self):
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder) / "test.json"
            path.write_text('{"server":"https://example.org/","userId":"user","token":"example"}')
            self.assertEqual(roku.trial_settings("http://example.org", path)["server"], "https://example.org")
            self.assertEqual(roku.trial_settings("http://example.org", None), {"post": "http://example.org"})


def digest(*parts):
    return hashlib.md5(":".join(parts).encode()).hexdigest()


class Requests(unittest.TestCase):
    def test_the_network_thread_uses_nothing_that_only_the_screen_has(self):
        def named(folder):
            return {name.lower() for p in (roku.APP / folder).glob("*.brs") for name in re.findall(r"(?mi)^\s*(?:sub|function) (\w+)\(", p.read_text())}
        beyond = (named("rules") | named("components")) - named("source")
        for file in (roku.APP / "source").glob("*.brs"):
            code = re.sub(r"(?m)\"[^\"\n]*\"|'.*$", "", file.read_text())
            self.assertEqual({name for name in re.findall(r"(?<![.\w])(\w+)\(", code) if name.lower() in beyond}, set(), file.name)

    def test_what_the_network_thread_does_itself_is_never_asked_of_a_server(self):
        app = roku.ROOT / "apps/roku"
        own = set(re.findall(r'request\.kind = "(\w+)"', (app / "source/main.brs").read_text()))
        asked = {kind for file in (app / "components").glob("*.brs") for kind in re.findall(r'\bask\("(\w+)"', file.read_text())}
        self.assertIn("preferences", own)
        self.assertIn("title", asked)
        self.assertEqual(own & asked, set())


class Installer(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def authorised(self):
        header = self.headers.get("Authorization", "")
        if not header.startswith("Digest "):
            return False
        auth = urllib.request.parse_keqv_list(urllib.request.parse_http_list(header[7:]))
        response = digest(digest("rokudev", "Roku", PASSWORD), "42", auth["nc"], auth["cnonce"], "auth", digest(self.command, self.path))
        return auth["username"] == "rokudev" and auth["uri"] == self.path and auth["response"] == response

    def do_GET(self):
        data = self.rfile.read(int(self.headers.get("Content-Length", "0")))
        if self.path.startswith(("/plugin_", "/pkgs/")) and not self.authorised():
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Digest realm="Roku", nonce="42", qop="auth"')
            self.end_headers()
            return
        self.server.requests.append((self.command, self.path, data))
        self.send_response(self.server.status)
        self.end_headers()
        self.wfile.write(self.server.answers.get(self.path, b""))

    do_POST = do_GET


class Console(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.sendall(b"Started\nAuthorization: test\n?api_key=example\nend")


class Device(unittest.TestCase):
    def serve(self, kind, handler):
        server = kind(("127.0.0.1", 0), handler)
        thread = threading.Thread(target=server.serve_forever, args=(0.01,))
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        return server

    def setUp(self):
        self.http = self.serve(http.server.HTTPServer, Installer)
        self.http.status = 200
        self.http.requests = []
        self.http.answers = {
            "/query/device-info": INFO,
            "/plugin_install": b"Install Success.",
            "/plugin_inspect": b'<img src="pkgs/dev.jpg?time=1">',
            "/pkgs/dev.jpg": PICTURE,
        }
        self.roku = roku.Roku("127.0.0.1", self.http.server_port, self.http.server_port)

    def test_only_public_model_and_software_facts_are_printed(self):
        self.assertEqual(self.roku.facts(), {"model-number": "3840X", "software-version": "14.1", "developer-enabled": "false"})
        with patch.object(sys, "argv", ["roku", "facts", "127.0.0.1", "--ecp-port", str(self.http.server_port)]):
            with contextlib.redirect_stdout(io.StringIO()) as out, contextlib.redirect_stderr(io.StringIO()) as err:
                roku.main()
        self.assertNotIn("private", out.getvalue())
        self.assertIn("developer mode", err.getvalue())

    def test_launch_and_keys_go_to_the_forwarded_control_port_in_order(self):
        self.roku.start()
        self.roku.keys(["Down", "Lit_/", "Select"])
        self.assertEqual(self.http.requests, [("POST", path, b"") for path in ("/launch/dev", "/keypress/Down", "/keypress/Lit_%2F", "/keypress/Select")])

    def test_a_refused_key_says_which_setting_to_change(self):
        self.http.status = 403
        with self.assertRaisesRegex(roku.Problem, "Control by mobile apps to Enabled"):
            self.roku.keys(["Select"])

    def test_an_unreachable_installer_says_how_to_enable_it(self):
        with patch.object(roku.socket, "create_connection", side_effect=ConnectionRefusedError):
            with self.assertRaisesRegex(roku.Problem, "Enable developer mode"):
                self.roku.installer("Delete", PASSWORD)

    def test_install_and_remove_use_digest_and_only_the_first_sends_a_package(self):
        self.roku.installer("Install", PASSWORD, b"app data")
        self.http.answers["/plugin_install"] = b"Delete Success."
        self.roku.installer("Delete", PASSWORD)
        first, second = self.http.requests
        self.assertEqual(first[:2], ("POST", "/plugin_install"))
        self.assertIn(b'name="mysubmit"\r\n\r\nInstall', first[2])
        self.assertIn(b'name="archive"; filename="app.zip"', first[2])
        self.assertIn(b"app data", first[2])
        self.assertIn(b"Delete", second[2])
        self.assertNotIn(b"archive", second[2])
        self.assertNotIn(PASSWORD.encode(), first[2])

    def test_a_wrong_password_and_a_failed_install_never_echo_private_text(self):
        with self.assertRaisesRegex(roku.Problem, "developer password") as failure:
            self.roku.installer("Install", "wrong example", b"zip")
        self.assertNotIn("wrong example", str(failure.exception))
        self.http.answers["/plugin_install"] = b"Install Failure: " + PASSWORD.encode()
        with self.assertRaisesRegex(roku.Problem, "refused") as failure:
            self.roku.installer("Install", PASSWORD, b"zip")
        self.assertNotIn(PASSWORD, str(failure.exception))

    def test_screenshot_is_fetched_with_digest_from_the_same_installer(self):
        self.assertEqual(self.roku.installer("Screenshot", PASSWORD), PICTURE)
        request, download = self.http.requests
        self.assertIn(b"Screenshot", request[2])
        self.assertEqual(download[:2], ("GET", "/pkgs/dev.jpg"))
        self.http.answers["/plugin_inspect"] = b"Not available"
        with self.assertRaisesRegex(roku.Problem, "menu"):
            self.roku.installer("Screenshot", PASSWORD)

    def test_password_comes_from_a_file_or_the_environment(self):
        with patch.dict(roku.os.environ, {"ROKU_PASSWORD": PASSWORD, "ROKU_PASSWORD_FILE": ""}):
            self.assertEqual(roku.installer_password(None), PASSWORD)
            self.assertEqual(roku.clean(PASSWORD.encode()), "[private]")
            with tempfile.TemporaryDirectory() as folder:
                path = pathlib.Path(folder) / "password"
                path.write_text("from file \n")
                self.assertEqual(roku.installer_password(path), "from file ")

    def test_console_ends_at_disconnect_and_hides_sign_in_lines(self):
        server = self.serve(socketserver.TCPServer, Console)
        device = roku.Roku("127.0.0.1", console_port=server.server_address[1])
        with contextlib.redirect_stdout(io.StringIO()) as out:
            device.log(2)
        self.assertEqual(out.getvalue(), "Started\n[private]\n[private]\nend\n")


if __name__ == "__main__":
    unittest.main()
