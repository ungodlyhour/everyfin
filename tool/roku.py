#!/usr/bin/env python3
"""Package Everyfin and operate a Roku in developer mode. See apps/roku/README.md."""
import argparse, io, json, os, pathlib, re, secrets, socket, sys, time, urllib.error, urllib.parse, urllib.request, zipfile
from xml.etree import ElementTree

sys.dont_write_bytecode = True
import look
import roku_art

ROOT = pathlib.Path(__file__).resolve().parents[1]
APP = ROOT / "apps/roku"
BUILD = ROOT / "build/roku"
CONTROL = "On Roku OS 14.1 or later set Settings > System > Advanced system settings > Control by mobile apps to Enabled."
DEVELOPER = "Enable developer mode on the Roku and its Development Application Installer, then check the forwarded port."
FACTS = ("model-number", "model-type", "software-version", "software-build", "ui-resolution", "video-mode",
         "supports-4k", "supports-hdr", "supports-hdr10", "supports-dolby-vision", "is-tv", "developer-enabled")


class Problem(Exception):
    pass


def trial_settings(address, account):
    if urllib.parse.urlsplit(address).scheme not in ("http", "https") or not urllib.parse.urlsplit(address).hostname:
        raise Problem("MEASURE needs a full HTTP or HTTPS address.")
    settings = {}
    if account:
        if account.resolve().is_relative_to(ROOT):
            raise Problem("Keep the test sign-in outside this repository.")
        settings = json.loads(account.read_bytes())
        if not isinstance(settings, dict) or not all(isinstance(v, str) and v for v in settings.values()):
            raise Problem("Use non-empty strings for the test sign-in.")
        fields = settings.keys() - {"itemId"}
        if fields not in ({"server", "token", "userId"}, {"server", "username", "password"}):
            raise Problem("Give server and either token and userId or username and password. Only itemId is optional.")
        if not re.fullmatch(r"https?://[^\s?#@]+", settings["server"]):
            raise Problem("Give the full test server address.")
        settings["server"] = settings["server"].rstrip("/")
    return {"post": address, **settings}


def package(measure="", account=None):
    if account and not measure:
        raise Problem("A test sign-in needs MEASURE.")
    files = {}
    keys = set()
    for pattern in ("manifest", "source/*.brs", "components/*.brs", "components/*.xml", "rules/*.brs", "images/icon*.png"):
        for path in APP.glob(pattern):
            data = path.read_bytes()
            if path.suffix in (".brs", ".xml"):
                source = data.decode()
                source = re.sub(r"(?m)^([ \t]*)'@trial (.*)\n", r"\1\2\n" if measure else "", source)
                source = source.replace("<!-- trial -->", '<script type="text/brightscript" uri="pkg:/measure/run.brs"/>' if measure else "")
                keys.update(re.findall(r"(?<!/)\bwords\.(\w+)", source))
                data = source.encode()
            files[path.relative_to(APP).as_posix()] = data
    if measure:
        files["measure/run.brs"] = (APP / "measure/run.brs").read_bytes()
        files["trial.json"] = json.dumps(trial_settings(measure, account), sort_keys=True).encode()
    client = ROOT / "apps/client"
    words = json.loads((client / "assets/i18n/en.json").read_bytes())
    files["words.json"] = json.dumps({k: words[k] for k in sorted(keys)}, ensure_ascii=False).encode()
    for font in look.FONTS.iterdir():
        if font.suffix in (".ttf", ".otf", ".txt"):
            files["fonts/" + font.name] = font.read_bytes()
    version = re.search(r"^version: (\d+)\.(\d+)\.(\d+)$", (ROOT / "apps/client/pubspec.yaml").read_text(), re.M)
    values = dict(zip(("major", "minor", "build"), version.groups()), background=look.read()["palette"]["background"])
    for name, value in values.items():
        files["manifest"] = files["manifest"].replace(f"@{name}@".encode(), value.encode())
    files.update(roku_art.pictures())
    files["images/start.png"] = (client / "webos/meta/start.png").read_bytes()
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w") as archive:
        for name, data in sorted(files.items()):
            archive.writestr(zipfile.ZipInfo(name), data, zipfile.ZIP_DEFLATED)
    if output.tell() > 4_000_000:
        raise Problem("The Roku package exceeds 4 MB.")
    return output.getvalue()


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def multipart(action, archive):
    boundary = secrets.token_hex(16)
    body = f'--{boundary}\r\nContent-Disposition: form-data; name="mysubmit"\r\n\r\n{action}\r\n'.encode()
    if archive is not None:
        body += (f'--{boundary}\r\nContent-Disposition: form-data; name="archive"; filename="app.zip"\r\n'
                 'Content-Type: application/zip\r\n\r\n').encode() + archive + b"\r\n"
    return body + f"--{boundary}--\r\n".encode(), {"Content-Type": "multipart/form-data; boundary=" + boundary}


def installer_password(path):
    if not path:
        path = os.environ.get("ROKU_PASSWORD_FILE")
    password = pathlib.Path(path).read_text().rstrip("\r\n") if path else os.environ.get("ROKU_PASSWORD")
    if not password:
        raise Problem("Set ROKU_PASSWORD or supply --password-file with the developer password.")
    return password


class Roku:
    def __init__(self, host, web_port=80, ecp_port=8060, console_port=8085):
        if not re.fullmatch(r"[a-zA-Z0-9.\-]+", host):
            raise Problem("Give a host or IPv4 address without a scheme. Use the port options for forwarding.")
        self.web = f"http://{host}:{web_port}"
        self.ecp = f"http://{host}:{ecp_port}"
        self.console = host, console_port

    def request(self, path, *, password=None, body=None, headers=None):
        installing = password is not None
        root = self.web if installing else self.ecp
        handlers = [urllib.request.ProxyHandler({}), NoRedirect()]
        if installing:
            passwords = urllib.request.HTTPPasswordMgrWithDefaultRealm()
            passwords.add_password(None, root + "/", "rokudev", password)
            handlers.append(urllib.request.HTTPDigestAuthHandler(passwords))
        request = urllib.request.Request(root + path, data=body, headers=headers or {})
        try:
            with urllib.request.build_opener(*handlers).open(request, timeout=30 if installing else 6) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            error.close()
            if installing and error.code == 401:
                raise Problem("Check the developer password for rokudev (ROKU_PASSWORD or --password-file).") from None
            hint = DEVELOPER if installing else CONTROL
            if path == "/launch/dev":
                hint += " Check that the app is installed in developer mode."
            raise Problem(f"HTTP {error.code}. {hint}") from None
        except OSError:
            hint = DEVELOPER if installing else "Check the control port. " + CONTROL
            raise Problem("No answer. " + hint) from None

    def facts(self):
        data = ElementTree.fromstring(self.request("/query/device-info"))
        return {key: data.findtext(key) for key in FACTS if data.findtext(key)}

    def start(self):
        self.request("/launch/dev", body=b"")

    def keys(self, keys):
        for key in keys:
            self.request("/keypress/" + urllib.parse.quote(key, safe=""), body=b"")

    def installer(self, action, password, archive=None):
        path = "/plugin_inspect" if action == "Screenshot" else "/plugin_install"
        body, headers = multipart(action, archive)
        html = self.request(path, password=password, body=body, headers=headers).decode(errors="replace")
        if action == "Screenshot":
            match = re.search(r"\bpkgs/[\w.-]+\.(?:png|jpe?g)\b", html, re.I)
            if not match:
                raise Problem("Open the sideloaded app on a menu. The installer cannot capture video.")
            data = self.request("/" + match[0], password=password)
            if not data.startswith((b"\xff\xd8\xff", b"\x89PNG\r\n\x1a\n")):
                raise Problem("The installer did not return a picture.")
            return data
        if re.search("identical", html, re.I):
            raise Problem("The same package is already installed. Use start.")
        if re.search(r"failed|failure|error:|compile error|invalid (?:package|archive)", html, re.I):
            raise Problem("Installer refused the operation. Check the package and the Roku console with log.")
        if not re.search(r"success|application (?:received|installed|deleted)|install complete", html, re.I):
            raise Problem("The installer did not confirm the operation. Check developer mode and the console with log.")

    def log(self, seconds):
        try:
            with socket.create_connection(self.console, timeout=5) as stream:
                end = time.monotonic() + seconds
                pending = b""
                while (remaining := end - time.monotonic()) > 0:
                    stream.settimeout(remaining)
                    try:
                        part = stream.recv(8192)
                    except TimeoutError:
                        break
                    if not part:
                        break
                    lines = (pending + part).split(b"\n")
                    pending = lines.pop()
                    for line in lines:
                        print(clean(line), flush=True)
                if pending:
                    print(clean(pending))
        except OSError:
            raise Problem("No console. " + DEVELOPER) from None


def clean(line):
    text = line.decode(errors="replace").rstrip()
    password = os.environ.get("ROKU_PASSWORD")
    if (password and password in text) or re.search("password|authorization|token|api_?key|secret|digest", text, re.I):
        return "[private]"
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("package")
    build.add_argument("-o", "--output", type=pathlib.Path)
    build.add_argument("--account", type=pathlib.Path, help="external JSON sign-in for a MEASURE build")
    for name in ("facts", "install", "start", "keys", "picture", "log", "remove"):
        command = commands.add_parser(name)
        command.add_argument("address")
        command.add_argument("--web-port", type=int, default=80)
        command.add_argument("--ecp-port", type=int, default=8060)
        command.add_argument("--console-port", type=int, default=8085)
        if name in ("install", "picture", "remove"):
            command.add_argument("--password-file", type=pathlib.Path)
        if name == "install":
            command.add_argument("archive", type=pathlib.Path, nargs="?", default=BUILD / "Everyfin.zip")
        if name == "keys":
            command.add_argument("keys", nargs="+")
        if name == "picture":
            command.add_argument("output", type=pathlib.Path, nargs="?", default=BUILD / "screen.jpg")
        if name == "log":
            command.add_argument("--seconds", type=float, default=10)
    args = parser.parse_args()
    if args.command == "package":
        measure = os.environ.get("MEASURE", "")
        output = args.output or BUILD / ("trial.zip" if measure else "Everyfin.zip")
        if args.account and output.resolve().is_relative_to(ROOT) and not output.resolve().is_relative_to(BUILD):
            raise Problem("Keep the private zip outside the repository or in build/roku.")
        data = package(measure, args.account)
        output.parent.mkdir(parents=True, exist_ok=True)
        with open(output, "wb", opener=lambda path, flags: os.open(path, flags, 0o600)) as file:
            if args.account and hasattr(os, "fchmod"):
                os.fchmod(file.fileno(), 0o600)
            file.write(data)
        print(f"{output} ({len(data):,} bytes)")
        return
    roku = Roku(args.address, args.web_port, args.ecp_port, args.console_port)
    if args.command == "facts":
        facts = roku.facts()
        print(json.dumps(facts, indent=2))
        if facts.get("developer-enabled") == "false":
            print(DEVELOPER, file=sys.stderr)
    elif args.command == "keys":
        roku.keys(args.keys)
    elif args.command == "start":
        roku.start()
    elif args.command == "log":
        roku.log(args.seconds)
    else:
        password = installer_password(args.password_file)
        if args.command == "picture":
            image = roku.installer("Screenshot", password)
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_bytes(image)
            print(args.output)
        elif args.command == "install":
            roku.installer("Install", password, args.archive.read_bytes())
            print("Installed")
        else:
            roku.installer("Delete", password)
            print("Removed")


if __name__ == "__main__":
    try:
        main()
    except (Problem, OSError, ValueError, ElementTree.ParseError) as error:
        sys.exit(str(error))
