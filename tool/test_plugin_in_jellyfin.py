#!/usr/bin/env python3
"""Has an administrator of a new Jellyfin server install the plugin, update it and take it off again.

Usage: test_plugin_in_jellyfin.py [version of Jellyfin]
Without a version it does so with each one that the plugin is meant for, one after the other. The servers run in containers
and are gone afterwards. The web app in it is the small one of the tests in C#, because only what the plugin does counts here.

One of the versions of the plugin has the features of the tests in it, and most of those miss a part of Jellyfin. What each
feature does is tried by a file of its own in tool/plugin_tests, which has a function `check(jellyfin)`. The page in the dashboard is
used in the browser that is installed, if there is one: Chromium or Chrome, with Node.js.
"""
import hashlib, http.client, importlib.util, json, os, pathlib, re, secrets, shutil, subprocess, sys, tempfile, time

sys.dont_write_bytecode = True  # Keeps the source folder clean.
ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.append(str(ROOT / "tool/test_server"))
import library

# The oldest one, the newest one that is like it, and the newest of all.
SERVERS = ["10.11.0", "10.11", "12.4"]
FEATURES = ROOT / "plugin/Everyfin.Tests/Features"
BROWSERS = ["chromium", "google-chrome", "chromium-browser"]
CHECKS = ROOT / "tool/plugin_tests"
OWN = ROOT / "plugin/Everyfin"
# What the plugin brings by itself, and which of that has a part on the page.
OWN_FEATURES = sorted(name for file in OWN.glob("*/*Feature.cs") for name in re.findall(r'\[Feature\("([^"]+)"', file.read_text()))
OWN_PARTS = [re.search(r'data-feature="([^"]+)"', file.read_text())[1] for file in sorted(OWN.glob("*/page.html"))]
DOES_NOT_FIT = "Does not work with this version of Jellyfin. The log says why."
WEB = ROOT / "plugin/Everyfin.Tests/web"
MAIN = "main.3f2a9c41d07be5a8.js"
NEWER_MAIN = "main.d07be5a83f2a9c41.js"
TYPES = {".html": "text/html", ".js": "text/javascript", ".mjs": "text/javascript", ".wasm": "application/wasm"}
FOR_EVER = "public, max-age=31536000, immutable"
# Takes subtitles out of a film no faster than it plays, but for as many seconds at its beginning as the file "slow" says. So a test can do something meanwhile.
# It makes downloads as slowly as the options in the file "pace" say.
# While there is a file "broken", the disk gives only the first half of each film, and then an error.
FFMPEG = """#!/bin/sh
case "$*" in
  *"/data/subtitles/"*) [ -e /config/slow ] && set -- -readrate 1 -readrate_initial_burst "$(cat /config/slow)" "$@" ;;
  *" head-"*) [ -e /config/pace ] && set -- $(cat /config/pace) "$@" ;;
  *) exec /usr/lib/jellyfin-ffmpeg/ffmpeg "$@" ;;
esac
if [ -e /config/broken ]; then
  for word; do
    case "$word" in file:*) head -c $(($(stat -c %s "${word#file:}") / 2)) "${word#file:}" >/tmp/half; word="concat:/tmp/half|/proc/self/mem" ;; esac
    set -- "$@" "$word"
    shift
  done
fi
exec /usr/lib/jellyfin-ffmpeg/ffmpeg "$@"
"""


def build(web, version, folder, **more):
    environment = os.environ | {"WEB": str(web), "PLUGIN_VERSION": version, "PLUGIN_BUILD": str(folder)} | more
    subprocess.run([ROOT / "tool/build_plugin.sh"], env=environment, check=True, stdout=subprocess.DEVNULL)
    # The addresses of the release, which is not there, become some of the server itself, which hands out what lies beside its page.
    catalogue = folder / "manifest.json"
    shutil.copy(ROOT / "plugin/package/everyfin.png", folder)
    catalogue.write_text(re.sub(r'"https://[^"]*/([^"/]+)"', r'"http://127.0.0.1:8096/web/catalogue/\1"', catalogue.read_text()))


class Jellyfin:
    def __init__(self, version, folder):
        self.version, self.name, self.config, self.catalogue = version, f"everyfin-plugin-test-{version}-{os.getpid()}", folder / "config", folder / "catalogue"
        self.cache, self.tools = folder / "cache", folder / "tools"
        # Docker would make the last one as somebody else.
        for made in (self.config, self.catalogue, self.cache, self.tools, self.config / "data/attachments"):
            made.mkdir(parents=True, exist_ok=True)
        (self.tools / "ffmpeg").write_text(FFMPEG)
        (self.tools / "ffmpeg").chmod(0o755)
        (self.tools / "ffprobe").symlink_to("/usr/lib/jellyfin-ffmpeg/ffprobe")
        self.base = ""
        self.server = library.Server(None)

    def start(self):
        subprocess.run(["docker", "run", "-d", "--name", self.name, "--user", str(os.getuid()), "-p", "127.0.0.1::8096", "-v", f"{self.config}:/config", "-v", f"{self.cache}:/cache",
                        "-v", f"{self.catalogue}:/jellyfin/jellyfin-web/catalogue:ro", "-v", f"{self.tools}:/tools:ro", "-e", "JELLYFIN_FFMPEG=/tools/ffmpeg",
                        # A small disk of its own, to be filled.
                        "--tmpfs", "/config/data/attachments:size=5200000000,mode=1777", f"jellyfin/jellyfin:{self.version}"], check=True, stdout=subprocess.DEVNULL)
        library.sign_in(self.server, self.find(), secrets.token_urlsafe(9))

    def find(self):
        """Docker gives it another address at each start."""
        self.address = subprocess.check_output(["docker", "port", self.name, "8096"], text=True).strip()
        self.server.url = f"http://{self.address}{self.base}"
        return self.server.wait_until_ready()

    def call(self, *arguments, **query):
        return self.server.call(*arguments, **query)

    def offer(self, folder):
        shutil.copytree(folder, self.catalogue, dirs_exist_ok=True)

    def log(self):
        return subprocess.run(["docker", "logs", self.name], check=True, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT).stdout

    def identity(self):
        """The header of whoever is signed in."""
        return f'{library.IDENTITY}, Token="{self.server.token}"'

    def make_key(self):
        self.call("POST", "/Auth/Keys", app="plugin-test")
        return self.call("GET", "/Auth/Keys")["Items"][0]["AccessToken"]

    def update(self):
        self.server.run_tasks("PluginUpdates")
        self.restart()

    def restart(self):
        # Jellyfin 10.11 tells everybody half a second later what somebody has watched, and falls over when it ends meanwhile.
        time.sleep(1)
        self.start_again(lambda: self.call("POST", "/System/Restart"))

    def restart_from_outside(self):
        self.start_again(lambda: subprocess.run(["docker", "restart", self.name], check=True, stdout=subprocess.DEVNULL))

    def move_to(self, base):
        """Into a folder of its address. Jellyfin answers nowhere until it starts again, so it cannot be asked to."""
        self.call("POST", "/System/Configuration/network", self.call("GET", "/System/Configuration/network") | {"BaseUrl": base})
        self.base = base
        self.restart_from_outside()

    def start_again(self, order):
        starts = self.log().count("Startup complete")
        order()
        wait_until(lambda: self.log().count("Startup complete") > starts, "Jellyfin starts again")
        self.find()

    def ask(self, path, method="GET", **headers):
        """Status, headers and content of an address below the server's own, just as they come. Nobody is signed in."""
        connection = http.client.HTTPConnection(self.address, timeout=60)
        connection.request(method, f"{self.base}/{path}", headers={name.replace("_", "-"): value for name, value in headers.items()})
        with connection.getresponse() as answer:
            return answer.status, answer.headers, answer.read()

    def installed(self):
        return [(plugin["Version"], plugin["Status"]) for plugin in self.call("GET", "/Plugins") if plugin["Name"] == "Everyfin"]

    def files(self):
        """Everything of the plugin, wherever it lies."""
        everything = [path.relative_to(self.config.parent) for place in (self.config, self.cache) for path in place.rglob("*")]
        return sorted(str(path) for path in everything if "everyfin" in path.name.lower() and path.suffix not in (".dll", ".png"))

    def complaints(self):
        """What the log says about the plugin that is no good news."""
        lines = [line.split(": ", 1)[1] for line in self.log().splitlines() if re.search(r"\[(ERR|FTL|WRN)\]", line)]
        return [line for line in lines if "everyfin" in line.lower()]


def wait_until(is_so, what, look=lambda: ""):
    for _ in range(240):
        if is_so():
            return
        time.sleep(0.5)
    sys.exit(f"Waited two minutes for this: {what}. {look()}")


def expect(what, found, expected):
    if found != expected:
        raise AssertionError(f"{what}: expected {expected!r}, found {found!r}")


def load(check):
    """Not by its name alone, because Python itself may know another one called requests."""
    kind = importlib.util.spec_from_file_location(check, CHECKS / f"{check}.py")
    module = importlib.util.module_from_spec(kind)
    kind.loader.exec_module(module)
    return module


def find_checks():
    # That of the features for tests comes first, because it wants a server in which nothing has happened.
    for file in sorted(CHECKS.glob("*.py"), key=lambda file: (file.stem != "echo", file.stem)):
        yield file.stem, load(file.stem).check


front = load("front")


def check_page(jellyfin, web, version):
    """Everybody gets the folder "web", and an administrator the entry in the menu."""
    status, headers, _ = jellyfin.ask("everyfin")
    expect("the address without a slash", (status, headers["Location"]), (302, "everyfin/"))
    expect("the first page", jellyfin.ask("everyfin/")[2], (web / "index.html").read_bytes())
    for file in sorted(web.iterdir()):
        name, kind = file.name, TYPES.get(file.suffix)
        if not kind:
            continue
        plain = file.read_bytes()
        cached = "no-cache" if name == "index.html" else FOR_EVER
        status, headers, content = jellyfin.ask(f"everyfin/{name}")
        expect(name, (status, headers["Content-Type"], headers["Cache-Control"], headers["Content-Encoding"], content), (200, kind, cached, None, plain))
        status, headers, content = jellyfin.ask(f"everyfin/{name}", "HEAD")
        expect(f"HEAD {name}", (status, headers["Content-Length"], content), (200, str(len(plain)), b""))
        status, headers, content = jellyfin.ask(f"everyfin/{name}", Range="bytes=2-4")
        expect(f"a part of {name}", (status, content), (206, plain[2:5]))
        for encoding, ending in {"br": ".br", "gzip": ".gz"}.items():
            packed = web / f"{name}{ending}"
            if packed.exists():
                status, headers, content = jellyfin.ask(f"everyfin/{name}", Accept_Encoding=encoding)
                expect(f"{name}{ending}", (status, headers["Content-Encoding"], headers["Vary"], content), (200, encoding, "Accept-Encoding", packed.read_bytes()))
    status, headers, _ = jellyfin.ask("everyfin/")
    expect("the policy", headers["Content-Security-Policy"].split(";")[0], "default-src 'self'")
    status, again, content = jellyfin.ask("everyfin/", If_None_Match=headers["ETag"])
    expect("a page that is known", (status, content), (304, b""))
    for path in ("everyfin/nothing.js", "everyfin/.build_id", "everyfin/%2e%2e/meta.json", "everyfin/..%2fmeta.json", "everyfin/..%5cmeta.json"):
        expect(path, jellyfin.ask(path)[0], 404)

    pages = jellyfin.call("GET", "/web/ConfigurationPages", enableInMainMenu="true")
    expect("the menu", [page["DisplayName"] for page in pages if page["Name"] == "Everyfin"], ["Everyfin"])
    expect("the version on the page", f"Version {version}<".encode() in jellyfin.ask("web/ConfigurationPage?name=Everyfin")[2], True)
    (plugin,) = [plugin for plugin in jellyfin.call("GET", "/Plugins") if plugin["Name"] == "Everyfin"]
    status, _, picture = jellyfin.ask(f"Plugins/{plugin['Id']}/{plugin['Version']}/Image")
    expect("the picture", (status, picture), (200, (ROOT / "plugin/package/everyfin.png").read_bytes()))
    return headers["ETag"]


def check_frame(jellyfin, version):
    """What an app and the page hear when nobody has set anything."""
    expect("a stranger", jellyfin.ask("everyfin/api/about")[0], 401)
    about = jellyfin.call("GET", "/everyfin/api/about")
    expect("what an app hears", (about["plugin"], sorted(about["features"])), (version, OWN_FEATURES))
    settings = jellyfin.call("GET", "/everyfin/api/settings")["features"]
    expect("what the page hears", {name: feature.get("problem") for name, feature in settings.items()}, dict.fromkeys(OWN_FEATURES))
    key = jellyfin.make_key()
    expect("an API key, which is nobody", [jellyfin.ask(f"everyfin/api/{path}", Authorization=f'MediaBrowser Token="{key}"')[0] for path in ("about", "settings")], [403, 200])


def use_page(jellyfin, version, *more):
    browser = next((path for path in map(shutil.which, BROWSERS) if path), None)
    if not (browser and shutil.which("node")):
        print(f"     {jellyfin.version}: the page was not used, because there is no browser here")
        return
    # Node.js 20 has what speaks with the browser only when it is asked for that.
    line = subprocess.check_output(["node", "-e", "globalThis.WebSocket || console.log('--experimental-websocket')"], text=True).split()
    user = jellyfin.call("GET", "/Users/Me")["Id"]
    subprocess.run(["node", *line, ROOT / "tool/plugin_page.mjs", browser, jellyfin.server.url, jellyfin.server.token, user, version, *more], check=True)
    if not more:
        expect("only the two refused saves", jellyfin.complaints(), ["Everyfin did not save the Seerr connection"] * 2)
    print(f"ok   {jellyfin.version}: the page in the dashboard, {'with' if more else 'without'} features")


def check_features(jellyfin, before):
    """Most of them miss a part of Jellyfin. The server, the web app and the rest go on."""
    # Not in 10.11.0, and in every later one.
    is_first = jellyfin.call("GET", "/System/Info/Public")["Version"] == "10.11.0"
    failing = {"lost-member": None if is_first else DOES_NOT_FIT, "lost-method": DOES_NOT_FIT, "lost-parameter": DOES_NOT_FIT, "lost-service": DOES_NOT_FIT,
               "worker": "Stopped because of an error, until Jellyfin starts again. The log says more.",
               "clumsy": "Its settings cannot be shown. The log says why."}
    wait_until(lambda: any(line.startswith("worker") for line in jellyfin.complaints()), "the worker fails")
    about = jellyfin.call("GET", "/everyfin/api/about")["features"]
    expect("one that cannot describe itself", about["clumsy"], {"on": False, "v": [1, 2]})
    page = jellyfin.ask("web/ConfigurationPage?name=Everyfin")[2].decode()
    expect("the parts of the page", re.findall(r'data-feature="([^"]+)"', page), ["lost-method", "echo", *OWN_PARTS])
    settings = jellyfin.call("GET", "/everyfin/api/settings")["features"]
    expect("what the page hears", {name: feature.get("problem") for name, feature in settings.items()}, failing | dict.fromkeys(["echo", "hurry", "hurry-nights", "slow", *OWN_FEATURES]))
    for headers in ({}, {"X-Clumsy-Later": "yes"}):
        expect("Jellyfin's own page", jellyfin.ask("web/index.html", **headers)[0], 200)
        expect("Jellyfin's own answer", jellyfin.ask("System/Info/Public", **headers)[0], 200)
    status, content = [jellyfin.ask("everyfin/api/clumsy/1/fails", Authorization=jellyfin.identity())[at] for at in (0, 2)]
    expect("an answer that fails", (status, content), (424, b'{"state":"failed"}'))
    # The log comes a moment after the answer.
    wait_until(lambda: any(line.startswith("clumsy") for line in jellyfin.complaints()), "the last one fails")
    said = {line.split(" of Everyfin has failed")[0] for line in jellyfin.complaints()[before:]}
    expect("who is in the log", said, {name for name, problem in failing.items() if problem})


def try_with(server, folder, older, tested, newer):
    folder.mkdir()
    jellyfin = Jellyfin(server, folder)
    try:
        jellyfin.start()
        expect("a server without the plugin", (jellyfin.ask("everyfin/")[0], jellyfin.ask("everyfin/api/about")[0]), (404, 404))

        jellyfin.offer(older["folder"])
        jellyfin.call("POST", "/Repositories", [*jellyfin.call("GET", "/Repositories"), {"Name": "Everyfin", "Url": "http://127.0.0.1:8096/web/catalogue/manifest.json", "Enabled": True}])
        (package,) = [package for package in jellyfin.call("GET", "/Packages") if package["name"] == "Everyfin"]
        jellyfin.call("POST", "/Packages/Installed/Everyfin", assemblyGuid=package["guid"], version=package["versions"][0]["version"])
        jellyfin.restart()
        expect("the plugins", jellyfin.installed(), [(older["version"], "Active")])
        tag = check_page(jellyfin, older["web"], older["version"].removesuffix(".0"))
        check_frame(jellyfin, older["version"].removesuffix(".0"))
        expect("what is kept without a feature", jellyfin.files(), [f"config/plugins/Everyfin_{older['version']}"])
        print(f"ok   {server}: installed")
        use_page(jellyfin, older["version"].removesuffix(".0"))

        before = len(jellyfin.complaints())
        jellyfin.offer(tested["folder"])
        jellyfin.update()
        expect("the plugins", jellyfin.installed(), [(tested["version"], "Active")])
        check_page(jellyfin, tested["web"], tested["version"])
        check_features(jellyfin, before)
        print(f"ok   {server}: what misses a part of Jellyfin is off, and the rest goes on")
        # It deletes everything in the end.
        use_page(jellyfin, tested["version"], "--features")
        jellyfin.restart()
        for name, check in find_checks():
            check(jellyfin)
            print(f"ok   {server}: {name}")

        kept = [path for path in jellyfin.files() if "plugins" not in path]
        jellyfin.offer(newer["folder"])
        jellyfin.update()
        expect("the plugins", jellyfin.installed(), [(newer["version"], "Active")])
        expect("what is there", jellyfin.files(), sorted([*kept, f"config/plugins/Everyfin_{newer['version']}"]))
        expect("a page from before the update", jellyfin.ask("everyfin/", If_None_Match=tag)[0], 200)
        expect("a file from before the update", jellyfin.ask(f"everyfin/{MAIN}")[0], 404)
        check_page(jellyfin, newer["web"], newer["version"])
        print(f"ok   {server}: updated, and what was kept stays")

        expect("the server's own address, after the update", front.look(jellyfin), (302, "everyfin/", "no-store"))
        jellyfin.move_to("/films")
        check_page(jellyfin, newer["web"], newer["version"])
        check_frame(jellyfin, newer["version"])
        expect("the server's own address, from its folder", front.look(jellyfin), (302, "everyfin/", "no-store"))
        expect("Jellyfin's own page, in the folder", jellyfin.ask("web/")[0], 200)
        jellyfin.base = ""
        found = {path: front.look(jellyfin, path)[1] for path in ("", "films", "web/", "elsewhere")}
        jellyfin.base = "/films"
        expect("addresses outside of the folder", found, {"": "films/everyfin/", "films": "films/everyfin/", "web/": "../films/web/", "elsewhere": "films/web/"})
        print(f"ok   {server}: in a folder of the address, as behind many a proxy")

        # Jellyfin cannot delete the files now, and does so when it starts again.
        before = len(jellyfin.complaints())
        (web,) = jellyfin.config.rglob(f"Everyfin_{newer['version']}/web")
        for held in (web.parent, web):
            held.chmod(0o500)
        jellyfin.call("DELETE", f"/Plugins/{package['guid']}/{newer['version']}")
        expect("the files, before the restart", (web / "index.html").exists(), True)
        expect("a plugin that was taken off, before the restart", jellyfin.ask("everyfin/")[0], 404)
        expect("the server's own address, before the restart", front.look(jellyfin), (302, "web/", None))
        expect("what it has kept, before the restart", jellyfin.files(), [f"config/plugins/Everyfin_{newer['version']}"])
        for held in (web.parent, web):
            held.chmod(0o700)
        jellyfin.restart()
        expect("the plugins", (jellyfin.installed(), jellyfin.files()), ([], []))
        expect("a server without the plugin", (jellyfin.ask("everyfin/")[0], jellyfin.ask("everyfin/api/about")[0]), (404, 404))
        expect("the server's own address, without the plugin", front.look(jellyfin), (302, "web/", None))
        expect("what Jellyfin complained about", jellyfin.complaints()[before:], [f"Unable to delete /config/plugins/Everyfin_{newer['version']}, so marking as deleteOnStartup."])
        print(f"ok   {server}: removed, and nothing left behind")
    except BaseException:
        print("\n".join(jellyfin.log().splitlines()[-40:]), file=sys.stderr)
        # Jellyfin can die without a word of it in its log. How it ended tells a crash from a slow answer.
        print("the server's process:", subprocess.run(["docker", "inspect", "-f", "{{json .State}}", jellyfin.name], text=True, capture_output=True).stdout.strip(), file=sys.stderr)
        raise
    finally:
        subprocess.run(["docker", "rm", "-fv", jellyfin.name], stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    toolchain = ROOT / ".toolchain"
    toolchain.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=toolchain, prefix="plugin-test-") as folder:
        folder = pathlib.Path(folder)
        web = folder / "web"
        shutil.copytree(WEB, web)
        (web / "index.html").write_text((WEB / "index.html").read_text().replace(MAIN, NEWER_MAIN))
        for file in web.glob(f"{MAIN}*"):
            file.rename(web / file.name.replace(MAIN, NEWER_MAIN))
        older = {"version": "0.1.0.0", "folder": folder / "older", "web": WEB}
        tested = {"version": "0.1.0.1", "folder": folder / "tested", "web": WEB}
        newer = {"version": "0.1.0.2", "folder": folder / "newer", "web": web}
        build(older["web"], "0.1.0", older["folder"])
        # Whatever else lies where the package lands stays there, also the web app that goes into it.
        shutil.copytree(older["web"], folder / "again/web")
        build(folder / "again/web", "0.1.0", folder / "again")
        first, second = [hashlib.sha256((built / "everyfin-0.1.0-jellyfin.zip").read_bytes()).hexdigest() for built in (older["folder"], folder / "again")]
        expect("the package, built a second time", second, first)
        expect("what lies beside the package", sorted(path.name for path in (folder / "again").iterdir()), ["everyfin-0.1.0-jellyfin.zip", "everyfin.png", "manifest.json", "web"])
        build(tested["web"], tested["version"], tested["folder"], PLUGIN_FEATURES=str(FEATURES))
        build(newer["web"], newer["version"], newer["folder"])
        for server in sys.argv[1:] or SERVERS:
            try_with(server, folder / server, older, tested, newer)
