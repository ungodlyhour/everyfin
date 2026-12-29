"""Inside test_appimage_update.sh. The version in each request to Jellyfin comes from the running app."""
import ctypes as c
import http.server, json, os, pathlib, re, select, shutil, ssl, subprocess, threading
from urllib.parse import urlsplit

import describe_release

work = pathlib.Path.cwd()
target = work / "Our films"
settings = work / ".local/share/org.everyfin/settings.json"
seen = threading.Event()
opened = threading.Event()
requests = []


def version(file):
    subprocess.run([file, "--appimage-extract", "org.everyfin.desktop"], check=True, stdout=subprocess.DEVNULL)
    entry = pathlib.Path("squashfs-root/org.everyfin.desktop").read_text()
    shutil.rmtree("squashfs-root")
    return re.search(r"^X-AppImage-Version=(.*)$", entry, re.MULTILINE)[1]


class Page(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path = urlsplit(self.path).path
        if self.server.server_port == 443:
            print("Releases", path, flush=True)
            requests.append(path)
            # Up to 0.9.0 it asks at the address from before the move.
            file = path.partition("/everyfin/releases/")[2]
            if file == "latest/download/newest.json":
                return self.answer(description)
            if file == f"download/v{after}/{name}":
                return self.answer(package.read_bytes())
            return self.send_error(404)
        if path == "/UserViews":
            identity = self.headers["Authorization"]
            if 'Token="test"' in identity:
                if f'Version="{before}"' in identity:
                    seen.set()
                if f'Version="{after}"' in identity:
                    opened.set()
            return self.answer({"Items": [], "TotalRecordCount": 0})
        if path == "/Users/Me":
            return self.answer({"Id": "viewer", "Name": "Viewer", "Policy": {}})
        if path == "/Items/Latest":
            return self.answer([{"Id": "one", "Name": "A film", "Type": "Movie"}])
        if path.startswith("/DisplayPreferences/"):
            return self.answer({"CustomPrefs": {}})
        if path in ("/UserItems/Resume", "/Shows/NextUp", "/Items"):
            return self.answer({"Items": [], "TotalRecordCount": 0})
        self.send_error(404)

    def answer(self, data):
        content = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream" if isinstance(data, bytes) else "application/json")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    def log_message(self, *args):
        pass


def serve(port):
    server = http.server.ThreadingHTTPServer(("127.0.0.1", port), Page)
    if port == 443:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain("local.crt", "local.key")
        server.socket = context.wrap_socket(server.socket, server_side=True)
    threading.Thread(target=server.serve_forever, daemon=True).start()


def wait_for_setting(condition):
    # FileStore publishes settings by rename. Wait for that event, including on a slow builder.
    libc = c.CDLL(None)
    fd = libc.inotify_init()
    assert libc.inotify_add_watch(fd, bytes(settings.parent), 0x80) >= 0  # IN_MOVED_TO
    try:
        while not condition(json.loads(settings.read_text())):
            if not select.select([fd], [], [], 35)[0]:
                raise AssertionError(f"Settings did not change. Release requests: {requests}")
            os.read(fd, 4096)
    finally:
        os.close(fd)


def running_mount(app):
    # Steam follows this process. The runtime replaces itself with AppRun on each start.
    assert app.poll() is None, f"Process {app.pid} exited with {app.returncode}"
    environment = pathlib.Path(f"/proc/{app.pid}/environ").read_bytes().split(b"\0")
    directory, = [os.fsdecode(entry[7:]) for entry in environment if entry.startswith(b"APPDIR=")]
    # /proc escapes whitespace and backslashes. Decode once: a literal backslash can precede digits.
    mounts = []
    for line in pathlib.Path("/proc/self/mounts").read_text().splitlines():
        _, path, kind, *_ = line.split()
        if kind == "fuse" or kind.startswith("fuse."):
            mounts.append(re.sub(r"\\(040|011|012|134)", lambda m: chr(int(m[1], 8)), path))
    assert mounts == [directory], (mounts, directory)
    print(f"Process {app.pid}, one mount at {directory}", flush=True)
    return pathlib.Path(directory)


def check_closed(mount, image):
    # Look also for descriptors inherited by a child, including those on a detached mount.
    for fd in pathlib.Path("/proc").glob("[0-9]*/fd/*"):
        try:
            path = pathlib.Path(os.readlink(fd).removesuffix(" (deleted)"))
            assert path != mount and mount not in path.parents, (fd, path)
            assert not os.path.samestat(fd.stat(), image), (fd, path)
        except (FileNotFoundError, ProcessLookupError):
            pass  # A descriptor closed while we looked.
    print("No open handles to the previous file or mount", flush=True)


def press_install():
    # Xvfb has no window manager to give the new window the keyboard.
    x = c.CDLL("libX11.so.6")
    x.XOpenDisplay.restype = c.c_void_p
    display = c.c_void_p(x.XOpenDisplay(None))
    children, count, root, parent = c.POINTER(c.c_ulong)(), c.c_uint(), c.c_ulong(), c.c_ulong()
    x.XQueryTree(display, x.XDefaultRootWindow(display), c.byref(root), c.byref(parent), c.byref(children), c.byref(count))
    for window in reversed(children[:count.value]):
        title = c.c_char_p()
        if x.XFetchName(display, window, c.byref(title)) and title.value == b"Everyfin":
            x.XSetInputFocus(display, window, 2, 0)
            x.XSync(display, 0)
            print("Pressing Install", flush=True)
            key = x.XKeysymToKeycode(display, 0xff0d)  # Return
            test = c.CDLL("libXtst.so.6")
            for down in (1, 0):
                test.XTestFakeKeyEvent(display, key, down, 0)
            x.XSync(display, 0)
            return
    raise AssertionError("Everyfin has no window")


if __name__ == "__main__":
    before, after = version(target), version(work / "Next")
    assert tuple(map(int, before.split("."))) < tuple(map(int, after.split("."))), (before, after)
    name = f"everyfin-{after}-x86_64.AppImage"
    release = work / "release"
    release.mkdir()
    package = (work / "Next").rename(release / name)
    description = describe_release.describe(release, after, "A new version.")
    serve(443)
    serve(8096)
    settings.parent.mkdir(parents=True)
    account = dict(serverId="home", serverName="Home", userId="viewer", userName="Viewer", token="test",
                   baseUrl="http://127.0.0.1:8096")
    settings.write_text(json.dumps({"accounts": json.dumps([account]), "active_account": "home/viewer"}))
    original = target.stat()
    with open("app.log", "wb") as log:
        app = subprocess.Popen([target], stdout=log, stderr=subprocess.STDOUT)
    try:
        assert seen.wait(20), f"No request from {before}"
        print(f"Running {before}", flush=True)
        previous = running_mount(app)
        wait_for_setting(lambda s: json.loads(s.get("new_version", "{}")).get("saidVersion") == after)
        press_install()
        assert opened.wait(60), f"No request from {after}, releases asked for {requests}"
        wait_for_setting(lambda s: not any(k.startswith("appimage_update:") for k in s))
        assert running_mount(app) != previous
        check_closed(previous, original)
        assert target.read_bytes() == package.read_bytes()
        assert len(requests) == 3 and not list(work.glob(".everyfin-update-*"))
        print(f"Running {after} in the same session, still signed in", flush=True)
    except Exception:
        print(pathlib.Path("app.log").read_text(errors="replace")[-2000:])
        raise
    finally:
        if app.poll() is None:
            app.terminate()
            app.wait(timeout=10)
