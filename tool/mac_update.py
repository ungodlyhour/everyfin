"""Run the real download on a disposable Mac. Only Everyfin gets the loopback HTTPS proxy."""
import contextlib, ctypes, hashlib, http.server, json, os, pathlib, plistlib, re, select, shutil
import signal, ssl, stat, subprocess, sys, tempfile, threading, time
from urllib.parse import urlsplit

here = pathlib.Path(__file__).resolve().parent
app = pathlib.Path.home() / "Applications/Everyfin.app"
data = pathlib.Path.home() / "Library/Application Support/org.everyfin"
settings = data / "settings.json"
releases = "/ungodlyhour/everyfin/releases"
page = f"{releases}/latest/download/newest.json"
limit = 240
cleanup_seconds = 25


def run(*args, timeout=45, **options):
    return subprocess.run(args, check=True, timeout=timeout, **options)


def certificate(work):
    config = work / "page.cnf"
    config.write_text("""[req]
distinguished_name=who
[who]
[server]
basicConstraints=critical,CA:FALSE
extendedKeyUsage=serverAuth
subjectAltName=DNS:github.com
""")
    cert = work / "page.pem"
    run("openssl", "req", "-newkey", "rsa:2048", "-nodes", "-x509", "-days", "1", "-sha256", "-config", config,
        "-extensions", "server", "-subj", "/CN=github.com", "-keyout", work / "page.key", "-out", cert,
        stderr=subprocess.PIPE)
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.load_cert_chain(cert, work / "page.key")
    return tls


@contextlib.contextmanager
def trusted_page(work):
    print("Trusting the temporary HTTPS certificate for github.com on this CI Mac")
    tls = certificate(work)
    cert = work / "page.pem"
    fingerprint = hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert.read_text())).hexdigest().upper()
    keychain = "/Library/Keychains/System.keychain"
    security = ["sudo", "-n", "security"]
    try:
        run(*security, "add-trusted-cert", "-d", "-r", "trustRoot", "-p", "ssl", "-s", "github.com", "-k", keychain, cert,
            timeout=15)
        yield tls
    finally:
        # Taking back the trust asks for a password. Without its certificate it is worth nothing, and this Mac is thrown away.
        print("Removing the temporary certificate")
        run(*security, "delete-certificate", "-Z", fingerprint, keychain, timeout=15)


def mounts(work):
    images = plistlib.loads(run("hdiutil", "info", "-plist", capture_output=True, timeout=5).stdout)["images"]
    for image in images:
        devices = image.get("system-entities", [])
        source = pathlib.Path(image.get("image-path", "")).resolve()
        if source.match(str(app.parent / ".everyfin-update-*/everyfin.dmg")):
            yield next(d["dev-entry"] for d in devices if re.fullmatch(r"/dev/disk\d+", d.get("dev-entry", "")))
            continue
        for device in devices:
            if "mount-point" in device:
                path = pathlib.Path(device["mount-point"]).resolve()
                if work in path.parents or path.match(str(app.parent / ".everyfin-update-*/mounted")):
                    yield path


def copy_app(source, destination):
    print("Copying", source.name, "to", destination)
    if source.is_dir():
        mode = stat.S_IMODE(source.stat().st_mode)
        run("ditto", source, destination)
    else:
        mount = destination.parent / "mounted"
        run("hdiutil", "attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount, source)
        try:
            bundle = mount / "Everyfin.app"
            mode = stat.S_IMODE(bundle.stat().st_mode)
            run("ditto", bundle, destination)
        finally:
            run("hdiutil", "detach", mount)
    # A fresh copy from the image gives the owner on this Mac.
    return version(destination), (mode, destination.stat().st_uid)


def version(bundle):
    info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    if info["CFBundleIdentifier"] != "org.everyfin":
        raise ValueError("Expected an Everyfin download")
    return info["CFBundleShortVersionString"]


def different_signer(work, bundle):
    print("Signing a copy with a different certificate bearing the same team name")
    keys = work / "other-keys"
    run(sys.executable, here / "toolchain/try_apple_keys.py", keys, "macos")
    run(here / "toolchain/sign_apple.sh", bundle, "macos",
        env=dict(os.environ, APPLE_KEYS=str(keys), TRY_SIGNING="yes", FOR_SHOPS="no"))
    run("codesign", "--verify", "--deep", "--strict", bundle)
    image = work / "other.dmg"
    run("hdiutil", "create", "-srcfolder", bundle.parent, "-volname", "Other", "-fs", "HFS+", "-format", "ULMO", image)
    return image


class Page(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, value):
        binary = isinstance(value, bytes)
        body = value if binary else json.dumps(value).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream" if binary else "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


class Release(Page):
    def do_GET(self):
        print("Serving", self.path)
        if self.path not in (page, self.server.download):
            return self.send_error(404)
        self.answer(self.server.manifest if self.path == page else self.server.image)
        self.server.requests.append(self.path)
        self.server.changed.set()


class Jellyfin(Page):
    # The proxy has no upstream connection. Only the two release paths exist inside the tunnel.
    def do_CONNECT(self):
        if self.path != "github.com:443":
            return self.send_error(403)
        self.send_response_only(200, "Connection Established")
        self.end_headers()
        self.connection.settimeout(15)
        with self.server.tls.wrap_socket(self.connection, server_side=True) as tls:
            Release(tls, self.client_address, self.server)

    def do_GET(self):
        path = urlsplit(self.path).path
        if path == "/UserViews":
            identity = self.headers.get("Authorization", "")
            version = re.search(r'Version="([^"]+)"', identity)
            if version and 'Token="test"' in identity:
                print("Signed-in request from", version[1])
                self.server.signed_in.add(version[1])
                self.server.changed.set()
        if path == "/Users/Me":
            return self.answer({"Id": "viewer", "Name": "Viewer", "Policy": {}})
        if path == "/Items/Latest":
            return self.answer([{"Id": "one", "Name": "A film", "Type": "Movie"}])
        if path.startswith("/DisplayPreferences/"):
            return self.answer({"CustomPrefs": {}})
        if path in ("/UserViews", "/UserItems/Resume", "/Shows/NextUp", "/Items"):
            return self.answer({"Items": [], "TotalRecordCount": 0})
        self.send_error(404)


@contextlib.contextmanager
def release(tls, after, image, broken):
    name = f"everyfin-{after}.dmg"
    contents = image.read_bytes()
    facts = dict(size=len(contents), sha256=hashlib.sha256(contents).hexdigest())
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Jellyfin) as server:
        server.tls = tls
        server.download = f"{releases}/download/v{after}/{name}"
        server.manifest = dict(version=after, files={name: facts})
        server.image = bytes([contents[0] ^ 1]) + contents[1:] if broken else contents
        server.signed_in = set()
        server.requests = []
        server.changed = threading.Event()
        print("Serving Jellyfin and the release on loopback port", server.server_port)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            yield server
        finally:
            server.shutdown()


def running():
    result = subprocess.run(["pgrep", "-x", "Everyfin"], capture_output=True, timeout=5)
    if result.returncode not in (0, 1):
        result.check_returncode()
    return [int(pid) for pid in result.stdout.split()]


def executable(pid):
    path = ctypes.create_string_buffer(4096)
    if ctypes.CDLL("/usr/lib/libproc.dylib").proc_pidpath(pid, path, len(path)) > 0:
        return pathlib.Path(os.fsdecode(path.value))


def stop():
    previous = str(app.parent / ".everyfin-update-*/Everyfin.app/Contents/MacOS/Everyfin")
    for pid in running():
        path = executable(pid)
        if path is None or (app not in path.parents and not path.match(previous)):
            continue
        with contextlib.closing(select.kqueue()) as queue:
            try:
                queue.control([select.kevent(pid, filter=select.KQ_FILTER_PROC, flags=select.KQ_EV_ADD,
                                             fflags=select.KQ_NOTE_EXIT)], 0)
                os.kill(pid, signal.SIGTERM)
                if not queue.control([], 1, 5) and executable(pid) == path:
                    os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass


def write_viewer(port):
    account = dict(serverId="home", serverName="Home", userId="viewer", userName="Viewer", token="test",
                   baseUrl=f"http://127.0.0.1:{port}")
    settings.write_text(json.dumps(dict(accounts=json.dumps([account]), active_account="home/viewer",
                                        app_icon="moonlight")))


def wait_for(server, what, condition):
    print("Waiting for", what)
    until = time.monotonic() + 55
    while time.monotonic() < until:
        state = json.loads(settings.read_text())
        notes = json.loads(state.get("new_version", "{}"))
        if condition(state, notes):
            return state
        server.changed.wait(0.1)
        server.changed.clear()
    raise TimeoutError(f"No {what}. Release requests: {server.requests}")


def clean(state):
    return not any(app.parent.glob(".everyfin-update-*")) and not any(k.startswith("mac_update:") for k in state)


def trial(work, tls, before, after, image, case, permissions=None):
    print("Checking", case)
    run("ditto", work / "old.app", app)
    original = app.stat()
    with release(tls, after, image, case == "damaged download") as server:
        write_viewer(server.server_port)
        print("Opening", before, "with the signed-in viewer")
        run("open", "--env", f"https_proxy=127.0.0.1:{server.server_port}", "--env", "no_proxy=127.0.0.1", app)
        wait_for(server, f"the offer of {after} in {before}",
                 lambda _, notes: before in server.signed_in and notes.get("saidVersion") == after)
        first, = running()
        print("Pressing Return once on Install")
        run("swift", here / "device/mac_return.swift", str(first))
        wait_for(server, "the image request", lambda *_: server.download in server.requests)
        assert server.requests == [page, page, server.download], server.requests
        success = case == "success"
        expected = after if success else before
        if success:
            state = wait_for(server, f"the signed-in home page of {after} and cleanup",
                             lambda state, _: after in server.signed_in and clean(state))
            print("Checking that other accounts can open the app")
            mode, owner = permissions
            installed = app.stat()
            assert stat.S_IMODE(installed.st_mode) == mode and mode & 0o005 == 0o005, (installed, oct(mode))
            assert installed.st_uid == owner == os.getuid() and installed.st_gid == app.parent.stat().st_gid, installed
            assert (app / "Contents/MacOS/Everyfin").stat().st_mode & stat.S_IXOTH
        else:
            state = wait_for(server, "the refused download to go away",
                             lambda state, notes: notes.get("wish") is None and clean(state))
            assert json.loads(state["new_version"]).get("hopelessVersion") == (after if case == "other signer" else None)
        print("Checking the version, process, icon, sign-in and mounted images")
        pid, = running()
        assert (pid != first) == success and executable(pid) == app / "Contents/MacOS/Everyfin"
        assert version(app) == expected and os.path.samestat(original, app.stat()) != success
        assert state["app_icon"] == "moonlight" and state["active_account"] == "home/viewer"
        assert clean(state) and not list(mounts(work))
        run("codesign", "--verify", "--deep", "--strict", app)
        print(expected, "is open, signed in and clean")
        stop()
        shutil.rmtree(app)


def check(work, old, new):
    before, _ = copy_app(old, work / "old.app")
    other = work / "foreign/Everyfin.app"
    other.parent.mkdir()
    after, permissions = copy_app(new, other)
    assert tuple(map(int, before.split("."))) < tuple(map(int, after.split("."))), (before, after)
    foreign = different_signer(work, other)
    with trusted_page(work) as tls:
        trial(work, tls, before, after, new, "success", permissions)
        trial(work, tls, before, after, new, "damaged download")
        trial(work, tls, before, after, foreign, "other signer")


def expired(*args):
    # Leave time inside the four minutes to restore trust, capture the screen and stop the app.
    signal.signal(signal.SIGALRM, signal.SIG_DFL)
    signal.alarm(cleanup_seconds)
    raise TimeoutError("The Mac update check reached its time limit")


def main():
    if not os.environ.get("CI") or sys.platform != "darwin":
        sys.exit("Only a disposable CI Mac can run this check. It changes system trust and the user's settings.")
    old, new = (pathlib.Path(arg).resolve(strict=True) for arg in sys.argv[1:])
    if running() or os.path.lexists(app) or os.path.lexists(data) or any(app.parent.glob(".everyfin-update-*")):
        sys.exit("Use a fresh CI account without Everyfin or its settings")
    signal.signal(signal.SIGALRM, expired)
    signal.alarm(limit - cleanup_seconds)
    app.parent.mkdir(exist_ok=True)
    data.mkdir(mode=0o700, parents=True)
    work = pathlib.Path(tempfile.mkdtemp(prefix="everyfin-update-", dir=os.environ["TMPDIR"])).resolve()
    try:
        check(work, old, new)
    except BaseException:
        shots = pathlib.Path(os.environ.get("SHOTS", "."))
        shots.mkdir(parents=True, exist_ok=True)
        print("Saving the screen in", shots)
        subprocess.run(["screencapture", "-x", shots / "mac-update.png"], timeout=5)
        raise
    finally:
        stop()
        for mount in mounts(work):
            run("hdiutil", "detach", mount, timeout=5)
        if app.exists():
            shutil.rmtree(app)
        shutil.rmtree(data)
        shutil.rmtree(work)
        signal.alarm(0)
    print("The Mac update works")


if __name__ == "__main__":
    main()
