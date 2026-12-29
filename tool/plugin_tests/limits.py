"""Limits of time in a real server: plugin/Everyfin/Limits. Several people watch at once, as a file, in converted pieces and live TV, with
apps that stop when they are told to and with some that do not. Nobody waits for minutes: the feature "hurry" of the tests says how much
each has left. All of them have the same address, so that the server has to know whose a film is."""
import base64, datetime, http.client, http.server, itertools, json, os, socket, struct, subprocess, threading, time, urllib.error, uuid, zoneinfo

API = "/everyfin/api/limits/1"
PASSWORD = "only-for-this-test"
ZONE = "Europe/Berlin"  # Where they live. A day begins there at four in the morning.
FILM_SECONDS, EPISODE_SECONDS = 400, 480
RATE = 250_000  # Bytes a second, of the film as it is and of the channel.
TICKS = 10_000_000
LIBRARIES = {"movies": "films", "tvshows": "series", "music": "music"}
OVER, FINISH = "That's it for today. You can go on tomorrow.", "That's it for today. This episode may finish."
NOT_REPORTED = 30  # So long the server waits for a player to tell of a film.
# What an app says that can play nothing but this.
AS_IT_IS = {"DirectPlayProfiles": [{"Type": "Video"}, {"Type": "Audio"}], "TranscodingProfiles": []}
IN_PIECES = {"DirectPlayProfiles": [], "TranscodingProfiles": [
    {"Type": "Video", "Container": "ts", "VideoCodec": "h264", "AudioCodec": "aac", "Protocol": "hls", "Context": "Streaming"}]}


def expect(what, found, expected):
    assert found == expected, f"{what}: expected {expected!r}, found {found!r}"


def until(is_so, what, seconds=30):
    end = time.time() + seconds
    while not is_so():
        assert time.time() < end, f"Waited {seconds} seconds for this: {what}"
        time.sleep(0.05)


class Tuner:
    """A channel that never ends, on the address that containers have of this PC."""

    def __init__(self, picture):
        address = subprocess.check_output(["docker", "network", "inspect", "bridge", "--format", "{{(index .IPAM.Config 0).Gateway}}"], text=True).strip()
        self.watching = 0
        tuner = self

        class Answer(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(200)
                self.send_header("Content-Type", "video/mp2t")
                self.end_headers()
                tuner.watching += 1
                try:
                    # As it comes from an aerial: no quicker than it is watched.
                    for second in itertools.count():
                        start = second * RATE % len(picture)
                        self.wfile.write(picture[start:start + RATE])
                        time.sleep(1 if second > 3 else 0.1)
                except OSError:
                    pass
                finally:
                    tuner.watching -= 1

            def log_message(self, *_):
                pass

        self.server = http.server.ThreadingHTTPServer((address, 0), Answer)
        self.server.daemon_threads = True
        self.url = "http://{}:{}/channel.ts".format(*self.server.server_address)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()


class App:
    """An app for Jellyfin of somebody. It hears what the server sends it, and obeys if it is one of those that do."""

    def __init__(self, jellyfin, name, obeys=True, is_heard=True, device=None, client="limits-test"):
        self.jellyfin, self.name, self.obeys, self.device = jellyfin, name, obeys, device or f"app-of-{name}"
        self.host = self.find_host(jellyfin)
        self.identity = f'MediaBrowser Client="{client}", Device="{self.device}", DeviceId="{self.device}", Version="1"'
        signed_in = self.ask("POST", "/Users/AuthenticateByName", {"Username": name, "Pw": PASSWORD})[1]
        self.token, self.id = signed_in["AccessToken"], signed_in["User"]["Id"]
        self.identity += f', Token="{self.token}"'
        self.orders, self.messages, self.events, self.is_stopped, self.title = [], [], [], threading.Event(), None
        self.is_paused = False
        if is_heard:
            self.ask("POST", "/Sessions/Capabilities/Full", {"PlayableMediaTypes": ["Video", "Audio"], "SupportedCommands": ["DisplayMessage"], "SupportsMediaControl": True})
            self.listen()

    @staticmethod
    def find_host(jellyfin):
        """The container itself. The way through a port of this PC keeps megabytes of a film that was cut long ago."""
        return subprocess.check_output(["docker", "inspect", "-f", "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}", jellyfin.name], text=True).strip()

    def open(self, *arguments, **more):
        """The answer, before anything of it is read. Jellyfin 10.11.0 trips now and then when two begin to play at the same moment."""
        for _ in range(5):
            answer = self.connect(*arguments, **more)
            if answer.status != 500:
                break
            answer.close()
            time.sleep(0.2)
        return answer

    def connect(self, method, path, content=None, signed_in=True, **headers):
        """The buffers are small, so what is not read is not there yet."""
        connection = http.client.HTTPConnection(self.host, 8096, timeout=60)
        connection.sock = socket.socket()
        connection.sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 65536)
        connection.sock.settimeout(60)
        connection.sock.connect((self.host, 8096))
        headers |= {"Content-Type": "application/json"} | ({"Authorization": self.identity} if signed_in else {})
        connection.request(method, self.jellyfin.base + path, None if content is None else json.dumps(content), headers)
        return connection.getresponse()

    def ask(self, method, path, content=None, signed_in=True, **headers):
        """Status and content."""
        with self.open(method, path, content, signed_in, **headers) as answer:
            said, kind = answer.read(), answer.headers["Content-Type"] or ""
            return answer.status, json.loads(said) if said and "json" in kind else said

    def listen(self):
        self.line = line = socket.create_connection((self.host, 8096))
        key = base64.b64encode(os.urandom(16)).decode()
        line.sendall(f"GET {self.jellyfin.base}/socket?deviceId={self.device} HTTP/1.1\r\nHost: {self.host}\r\nAuthorization: {self.identity}\r\nUpgrade: websocket\r\n"
                     f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n".encode())
        reader = line.makefile("rb")
        assert b" 101 " in reader.readline(), "The server does not talk to this app"
        while reader.readline().strip():
            pass

        def read():
            try:
                while True:
                    first, size = reader.read(2)
                    size &= 127
                    size = struct.unpack(">H", reader.read(2))[0] if size == 126 else struct.unpack(">Q", reader.read(8))[0] if size == 127 else size
                    content = reader.read(size)
                    if first & 15 == 1:
                        self.hear(json.loads(content))
            except (OSError, ValueError):
                pass

        threading.Thread(target=read, daemon=True).start()

    def hear(self, said):
        now, content = time.time(), said.get("Data")
        if said["MessageType"] == "ForceKeepAlive":
            # Whoever does not answer for a minute hears nothing more.
            answer = json.dumps({"MessageType": "KeepAlive"}).encode()
            self.line.sendall(bytes([129, 128 | len(answer), 0, 0, 0, 0]) + answer)
        if said["MessageType"] == "Playstate":
            self.orders.append((now, content["Command"]))
            if self.obeys and content["Command"] == "Stop":
                self.is_stopped.set()
        elif said["MessageType"] == "GeneralCommand" and content["Name"] == "DisplayMessage":
            self.messages.append((now, content["Arguments"]))

    def find(self, title, profile):
        """Asks how to play a title, as every app does."""
        return self.ask("POST", f"/Items/{title}/PlaybackInfo?userId={self.id}", {"UserId": self.id, "DeviceProfile": profile, "AutoOpenLiveStream": True,
                                                                               "EnableDirectPlay": profile is AS_IT_IS, "EnableDirectStream": False, "MaxStreamingBitrate": 100_000_000})[1]

    def report(self, what, at):
        self.ask("POST", f"/Sessions/Playing{what}", {"ItemId": self.title, "MediaSourceId": self.source["Id"], "PlaySessionId": self.playback, "PositionTicks": int(at * TICKS),
                                                       "LiveStreamId": self.source.get("LiveStreamId"), "IsPaused": self.is_paused, "CanSeek": True, "PlayMethod": "DirectPlay"})

    def play(self, title, profile, start=0, tells=True):
        """Begins to play, and goes on until it is stopped or gets nothing more. Everything that happens is noted with its time."""
        found = self.find(title, profile)
        if not found["MediaSources"]:
            self.events.append((time.time(), "refused to begin"))
            return
        self.title, self.source, self.playback = title, found["MediaSources"][0], found["PlaySessionId"]
        self.is_stopped.clear()
        load = self.load_pieces if self.source.get("TranscodingUrl") else self.load_file
        threads = [threading.Thread(target=self.guard, args=(load,), daemon=True)]
        if tells:
            self.report("", start)
            threads.append(threading.Thread(target=self.tell, args=(start,), daemon=True))
        for thread in threads:
            thread.start()

    def hold(self, title):
        """Has it paused and says so, and loads nothing."""
        self.title, self.source, self.playback, self.is_paused = title, {"Id": title}, None, True
        self.report("", 0)
        threading.Thread(target=self.tell, args=(0,), daemon=True).start()

    def guard(self, load):
        try:
            load()
        except (OSError, http.client.HTTPException) as error:
            self.events.append((time.time(), f"cut: {type(error).__name__}"))

    def tell(self, start):
        began = time.time()
        while not self.is_stopped.wait(1):
            self.report("/Progress", start + time.time() - began)
        self.report("/Stopped", start + time.time() - began)

    def note(self, content):
        self.events.append((time.time(), len(content)))

    def load_file(self):
        """No quicker than it is watched."""
        live = f"&LiveStreamId={self.source['LiveStreamId']}" if self.source.get("LiveStreamId") else ""
        with self.open("GET", f"/Videos/{self.title}/stream.ts?static=true&MediaSourceId={self.source['Id']}&PlaySessionId={self.playback}&DeviceId={self.device}{live}") as answer:
            if answer.status >= 300:
                self.events.append((time.time(), f"refused with {answer.status}"))
                return
            while not self.is_stopped.is_set():
                content = answer.read(RATE // 4)
                if not content:
                    self.events.append((time.time(), "cut" if answer.length else "ended"))
                    return
                self.note(content)
                time.sleep(0.25)

    def load_pieces(self):
        """Two pieces ahead. It asks for a list again and again while that has no end."""
        address, known, began, loaded = self.source["TranscodingUrl"], set(), time.time(), 0
        while not self.is_stopped.is_set():
            status, text = self.ask("GET", address)
            if status >= 300:
                self.events.append((time.time(), f"refused with {status}"))
                return
            lines = text.decode().splitlines()
            entries = [line for line in lines if line and not line.startswith("#")]
            if "#EXT-X-STREAM-INF" in text.decode():
                address = address.split("?")[0].rpartition("/")[0] + "/" + entries[0]
                continue
            lengths = [float(line.split(":")[1].split(",")[0]) for line in lines if line.startswith("#EXTINF")]
            for entry, length in zip(entries, lengths):
                if entry in known:
                    continue
                while loaded > time.time() - began + 6 and not self.is_stopped.is_set():
                    time.sleep(0.1)
                if self.is_stopped.is_set():
                    return
                known.add(entry)
                status, content = self.ask("GET", address.split("?")[0].rpartition("/")[0] + "/" + entry)
                if status >= 300:
                    self.events.append((time.time(), f"refused with {status}"))
                    return
                loaded += length
                self.note(content)
            if "#EXT-X-ENDLIST" in text.decode():
                self.events.append((time.time(), "ended"))
                return
            time.sleep(1)

    @property
    def end(self):
        """When and how its film ended. None while it goes on."""
        return next(((when, what) for when, what in self.events if isinstance(what, str)), None)

    @property
    def last(self):
        """When something of a film came for the last time."""
        return max((when for when, what in self.events if isinstance(what, int)), default=None)


def set_up(jellyfin):
    """Films, episodes, a song and a channel, as "name: ID", and what the channel comes from. They lie apart from those of the other tests."""
    media = jellyfin.config / "limited"

    def make(target, *what):
        (media / target).parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *what, f"/config/limited/{target}"], check=True)

    def picture(seconds):
        return ["-f", "lavfi", "-i", f"testsrc2=s=64x36:r=5:d={seconds}", "-f", "lavfi", "-i", f"sine=r=48000:d={seconds}",
                "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p", "-g", "10", "-c:a", "aac", "-b:a", "64k"]

    film = "films/Long Film (2020)/Long Film (2020).ts"
    # Filled up, so that it goes out for as long as it plays.
    make(film, *picture(FILM_SECONDS), "-muxrate", str(RATE * 8), "-f", "mpegts")
    for number in 1, 2:
        make(f"series/Short Ones (2020)/Season 1/Short Ones S01E0{number}.mkv", *picture(EPISODE_SECONDS))
    make("music/Ada/Songs/Song.mp3", "-f", "lavfi", "-i", "sine=d=60", "-metadata", "title=Song")
    asks_nobody = [{"Type": kind, "MetadataFetchers": [], "ImageFetchers": []} for kind in ("Movie", "Series", "Season", "Episode", "MusicAlbum", "MusicArtist", "Audio")]
    for kind, folder in LIBRARIES.items():
        jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": {"PathInfos": [{"Path": f"/config/limited/{folder}"}], "TypeOptions": asks_nobody}},
                      name=f"limited {folder}", collectionType=kind, refreshLibrary="false")
    tuner = Tuner((media / film).read_bytes())
    (media / "channels.m3u").write_text(f'#EXTM3U\n#EXTINF:-1 tvg-id="harbour" tvg-chno="1",Harbour One\n{tuner.url}\n')
    tuner.id = jellyfin.call("POST", "/LiveTv/TunerHosts", {"Type": "m3u", "Url": "/config/limited/channels.m3u", "FriendlyName": "Test tuner", "AllowStreamSharing": True})["Id"]
    jellyfin.server.run_tasks("RefreshLibrary")
    until(lambda: jellyfin.call("GET", "/LiveTv/Channels")["Items"], "the channel is there", 60)
    found = jellyfin.server.items("Movie", "Episode", "Audio", fields="Path")["Items"]
    titles = {item["Name"].removesuffix(" (2020)"): item["Id"] for item in found if item["Path"].startswith("/config/limited/")}
    return titles | {"Channel": jellyfin.call("GET", "/LiveTv/Channels")["Items"][0]["Id"]}, tuner


def check(jellyfin):
    titles, tuner = set_up(jellyfin)
    film, episode, last, song, channel = (titles[name] for name in ("Long Film", "Short Ones S01E01", "Short Ones S01E02", "Song", "Channel"))
    # Three ways to watch, each with an app that stops when it is told to, and with one that does not.
    ways = {"file": (film, AS_IT_IS), "pieces": (film, IN_PIECES), "channel": (channel, IN_PIECES)}
    obeying, defying = ([f"{way}-{how}" for way in ways] for how in ("obeys", "defies"))
    silent = ["silent-file", "silent-pieces", "silent-channel"]
    names = [*obeying, *defying, *silent, "nearly", "warned", "paused", "both", "tv", "parent"]
    ids = {name: str(uuid.UUID(jellyfin.call("POST", "/Users/New", {"Name": name, "Password": PASSWORD})["Id"])) for name in names}

    def set_limits(**minutes):
        """As the page does it, which has everybody. Whoever is not named here has no limit."""
        said = jellyfin.call("POST", "/everyfin/api/settings/limits", {"zone": ZONE, "people": {person: {"minutes": minutes.get(name)} for name, person in ids.items()}})
        expect("setting limits", said, {"problem": None})

    def leave(name, seconds):
        """With 0 nobody is told of the end, because nobody was watching."""
        jellyfin.call("POST", "/everyfin/api/hurry/1/left", {"person": ids[name], "seconds": seconds})

    def about(app):
        return app.ask("GET", "/everyfin/api/about")[1]["features"]["limits"]

    def stand(app):
        return app.ask("GET", f"{API}/me")[1]

    def load(path, app=None):
        """The status of an answer of which only the beginning is read. Without an app nobody says who it is for."""
        with (app or parent).open("GET", path, signed_in=app is not None) as answer:
            answer.read(1000)
            return answer.status

    # Nobody has a limit.
    parent = App(jellyfin, "parent")
    keeper = {"Authorization": jellyfin.identity()}
    expect("an app, before anybody has a limit", (about(parent), stand(parent)), ({"on": False, "minutes": None, "people": None, "away": None, "v": [1]}, {"state": "off", "minutes": None, "left": None, "next": None}))
    expect("a stranger", jellyfin.ask("everyfin/api/limits/1/me")[0], 401)

    limited = [name for name in names if name != "parent"]
    set_limits(**{name.replace(" ", ""): 100 for name in limited if name != "warned"}, warned=2)
    apps = {name: App(jellyfin, name, obeys=name not in defying) for name in limited}
    expect("an app of somebody with a limit", about(apps["tv"]), {"on": True, "minutes": 100, "people": None, "away": False, "v": [1]})
    expect("an administrator", json.loads(jellyfin.ask("everyfin/api/about", **keeper)[2])["features"]["limits"], {"on": True, "minutes": None, "people": len(limited), "away": None, "v": [1]})
    expect("somebody without one", about(parent)["on"], False)

    # All at once: the time of six people ends while a parent watches the same in every way, and three watch without a word.
    parents = [App(jellyfin, "parent", device=f"parent-{way}") for way in ways]
    apps["warned"].play(film, AS_IT_IS)
    apps["nearly"].play(episode, AS_IT_IS, start=EPISODE_SECONDS - 30)
    for way, name in zip(ways.values(), silent):
        apps[name].play(*way, tells=False)
    # A television tells of its film, and a phone of the same person has one of which nobody tells.
    phones = {name: App(jellyfin, name, device=f"phone-of-{name}") for name in ("paused", "both")}
    apps["paused"].hold(film)
    apps["both"].play(episode, AS_IT_IS)
    for phone in phones.values():
        phone.play(film, AS_IT_IS, tells=False)
    for app, way in zip(parents, ways.values()):
        app.play(*way)
    leave("nearly", 5)
    began = {}
    for name in obeying + defying:
        apps[name].play(*ways[name.split("-")[0]])
        leave(name, 10)
        began[name] = time.time()
    until(lambda: all(apps[name].orders for name in began), "all are told to stop", 40)
    until(lambda: all(apps[name].end for name in defying), "nothing more comes to those who go on", 40)
    for name in obeying + defying:
        app, order = apps[name], apps[name].orders[0][0]
        assert 7 < order - began[name] < 16, f"{name} was told to stop after {order - began[name]:.1f} seconds instead of 10"
        expect(f"what {name} was told", [said["Text"] for _, said in app.messages], [OVER])
        expect(f"the last thing that {name} was told", app.messages[0][1] | {"Text": ""}, {"Header": "Everyfin", "Text": "", "TimeoutMs": "10000", "Everyfin": "time"})
    for name in obeying:
        (when, how), order = apps[name].end or (None, None), apps[name].orders[0][0]
        # One that asks for the next piece in the moment in which it is told is refused that.
        assert when is None or (how == "refused with 403" and abs(when - order) < 1), f"{name}: {how} {when - order:.2f} seconds after the order"
        expect(f"whether {name} has stopped", apps[name].last < order + 2, True)
    for name, (how, soonest, latest) in zip(defying, [("cut", 9, 16), ("refused with 403", -1, 12), ("refused with 403", -1, 8)]):
        (when, what), order = apps[name].end, apps[name].orders[0][0]
        assert what.startswith(how) and soonest <= when - order <= latest, f"{name}: {what} {when - order:.1f} seconds after the order"
    expect("whoever may go on", [(app.end, app.orders, app.messages, app.last > time.time() - 8) for app in parents], [(None, [], [], True)] * 3)

    # Nothing begins again, in no app, and music goes on.
    app = apps["file-obeys"]
    expect("how they stand", {key: stand(app)[key] for key in ("state", "minutes", "left")}, {"state": "over", "minutes": 100, "left": 0})
    refused = {"MediaSources": [], "ErrorCode": "NotAllowed"}
    expect("another film and a channel", [app.find(title, profile) for title, profile in ((last, AS_IT_IS), (channel, IN_PIECES))], [refused] * 2)
    expect("a channel that is only opened", [app.ask("POST", f"/LiveStreams/Open{which}", {})[0] for which in ("", f"?itemId={channel}")], [403, 403])
    expect("a song", len(app.find(song, AS_IT_IS)["MediaSources"]), 1)
    # Told why only now and then, and it was told a moment ago.
    expect("how often they were told", len(app.messages), 1)
    expect("downloads", [load(f"/Items/{title}/Download", who) for who in (app, apps["tv"], parent) for title in (film, song)], [403, 200, 403, 200, 200, 200])

    # An episode of which 25 seconds were left may finish, and nothing else.
    app = apps["nearly"]
    expect("what somebody is told whose episode may finish", ([said["Text"] for _, said in app.messages], app.orders), ([FINISH], []))
    expect("how they stand", stand(app)["state"], "finishing")
    expect("another one, and the same one", [bool(app.find(title, AS_IT_IS)["MediaSources"]) for title in (last, episode)], [False, True])
    elsewhere = App(jellyfin, "nearly", device="phone-of-nearly")
    expect("the same one in another app", (elsewhere.find(episode, AS_IT_IS), load(f"/Videos/{episode}/stream?static=true&DeviceId={elsewhere.device}", elsewhere)), (refused, 403))

    # Whoever has little left when they begin.
    expect("what somebody with two minutes is told", [said["Text"] for _, said in apps["warned"].messages][:1], ["2 minutes left today."])

    # Those who say nothing pay for as much of a film as was sent to them. The whole answer comes at once, as to somebody who makes a copy.
    app = apps["tv"]
    before = stand(app)["left"]
    with app.open("GET", f"/Videos/{film}/stream?static=true", Range=f"bytes=0-{FILM_SECONDS // 2 * RATE - 1}") as answer:
        expect("half of a film", len(answer.read()), FILM_SECONDS // 2 * RATE)
    until(lambda: before - stand(app)["left"] >= FILM_SECONDS // 2 - 2, "the copy is paid for", NOT_REPORTED + 10)
    assert before - stand(app)["left"] < FILM_SECONDS // 2 + 10, f"A copy of {FILM_SECONDS // 2} seconds cost {before - stand(app)['left']}"
    for name, app in {**{name: apps[name] for name in silent}, **phones}.items():
        watched, cost = time.time() - next(when for when, _ in app.events), 6000 - stand(app)["left"]
        assert abs(watched - cost) < 12, f"{name} has watched {watched:.0f} seconds without a word and paid for {cost}"

    # Such an app is told to stop, too, although nobody has heard from it.
    leave("silent-file", 1)
    until(lambda: apps["silent-file"].orders, "an app that says nothing is told to stop", 10)

    # Nobody signs in for these. The app of Jellyfin for Android TV asks like this.
    address = f"/Videos/{last}/stream?static=true"
    apps["tv"].find(last, AS_IT_IS)
    leave("tv", 0)
    expect("a film that only somebody without time has asked for", load(address), 403)
    playback = parent.find(film, AS_IT_IS)["PlaySessionId"]
    expect("one that has the number of a parent", load(f"{address}&PlaySessionId={playback}"), 200)
    parent.find(last, AS_IT_IS)
    expect("one that a parent has asked for as well", load(address), 200)

    # Whoever watched a channel leaves it, and the tuner is free again.
    for app in [*parents, *apps.values(), *phones.values()]:
        app.is_stopped.set()
    jellyfin.call("POST", "/LiveStreams/Close", liveStreamId=apps["silent-channel"].source["LiveStreamId"])
    until(lambda: tuner.watching == 0, "the tuner is free")

    # More time counts at once. What was watched stays after a restart, and after another one that nobody was told of.
    set_limits(**{"tv": 200, "file-obeys": 100, "both": 100})
    app = apps["tv"]
    expect("a film after more time", (stand(app)["state"], len(app.find(film, AS_IT_IS)["MediaSources"])), ("on", 1))

    # An administrator gives somebody who waits in front of a film some more, with one press in their own app. It arrived twice.
    app, person = apps["file-obeys"], f"{API}/people/{ids['file-obeys']}"
    app.messages.clear()
    for _ in range(2):
        given = jellyfin.call("POST", f"{person}/today", {"more": 15, "order": "one"})["today"]
    # They had watched for a moment longer than they might. That is given with it, and not taken from it.
    expect("how they stand after 15 more minutes", (given["state"], given["left"], given["extra"] // 60), ("on", 900, 15))
    until(lambda: app.messages, "whoever waits hears of it", 10)
    expect("what they hear", [said["Text"] for _, said in app.messages], ["15 more minutes today."])
    expect("the film after that", len(app.find(film, AS_IT_IS)["MediaSources"]), 1)
    # Taking it back leaves nothing of that moment either, and the first press does not count again when it comes once more.
    for more, order, left in ((-15, "back", ("over", 0, 0)), (15, "one", ("over", 0, 0)), (15, "again", ("on", 900, 15))):
        given = jellyfin.call("POST", f"{person}/today", {"more": more, "order": order})["today"]
        expect(f"how they stand after {more} minutes named {order}", (given["state"], given["left"], given["extra"] // 60), left)

    # Whoever gets their first limit hears of it at once, also when it leaves nothing, and of the end of it.
    parent.messages.clear()
    for minutes, rev, words in ((0, "", "That's it for today."), (None, "0", "There is no limit today.")):
        jellyfin.call("PUT", f"{API}/people/{ids['parent']}", {"minutes": minutes, "rev": rev})
        until(lambda: len(parent.messages) == (1 if rev == "" else 2), "the word about their limit", 10)
        expect("what they hear of it", parent.messages[-1][1]["Text"], words)

    check_on_the_way(jellyfin, film, ids["both"])

    # Each day can have a time of its own, and whoever has not seen the last change does not overwrite it.
    seen = next(one for one in jellyfin.call("GET", f"{API}/people")["people"] if one["name"] == "file-obeys")
    today = (datetime.datetime.now(zoneinfo.ZoneInfo(ZONE)) - datetime.timedelta(hours=4)).strftime("%a").lower()
    others = {day: 0 for day in ("mon", "tue", "wed", "thu", "fri", "sat", "sun") if day != today}
    changed = jellyfin.call("PUT", person, {"minutes": 100, "days": others, "rev": seen["rev"]})
    expect("the days that they have", (changed["days"], changed["today"]["left"]), (others, 900))
    try:
        jellyfin.call("PUT", person, {"minutes": 5, "rev": seen["rev"]})
        raise AssertionError("Whoever has seen the limit before the last change has overwritten it")
    except urllib.error.HTTPError as error:
        expect("whoever has seen the one before", error.code, 409)
    for who in (parent, app):
        expect("somebody who is no administrator", (who.ask("GET", f"{API}/people")[0], who.ask("POST", f"{person}/today", {"more": 15, "order": "two"})[0]), (403, 403))
    app = apps["tv"]
    time.sleep(1)
    left = stand(app)["left"]
    jellyfin.restart_from_outside()
    app.host = App.find_host(jellyfin)
    expect("what is left after a restart", abs(stand(app)["left"] - left) <= 1, True)
    expect("what the page says", "file-obeys 100 of 115 minutes" in jellyfin.call("GET", "/everyfin/api/settings")["features"]["limits"]["state"], True)

    expect("what went wrong meanwhile", [line for line in jellyfin.complaints() if "counting" in line or "who watches" in line], [])
    clear(jellyfin, ids.values(), tuner)


def check_on_the_way(jellyfin, film, person):
    """Somebody with a limit may take films along on one device, which counts by itself."""
    phone, tablet = (App(jellyfin, "both", device=f"{kind}-of-both") for kind in ("phone", "tablet"))
    held = {}

    def count(app, *watched):
        answer = app.ask("POST", f"{API}/me/away", {"until": held.get(app), "watched": watched})[1]
        held[app] = answer["away"]["until"] if answer["away"] else None
        return answer

    plan = lambda app, sign: app.ask("POST", f"/Items/{film}/PlaybackInfo{sign}", {"DeviceProfile": AS_IT_IS})[1].get("ErrorCode")
    find = lambda: next(one for one in jellyfin.call("GET", f"{API}/people")["people"] if one["id"].replace("-", "") == person.replace("-", ""))

    def load(app):
        with app.open("GET", f"/Items/{film}/Download") as answer:
            answer.read(1000)
            return answer.status

    def choose(device):
        for app in phone, tablet:
            app.messages.clear()
        return jellyfin.call("PUT", f"{API}/people/{person}/device", {"device": device, "rev": find()["rev"]})["device"]

    expect("the devices before any app has said that it counts", find()["devices"], [])
    expect("what a device hears that nobody has chosen", [count(app)["away"] for app in (phone, tablet)], [None, None])
    expect("the devices", sorted(one["id"] for one in find()["devices"]), ["phone-of-both", "tablet-of-both"])
    expect("a film before one is chosen", [load(app) for app in (phone, tablet)], [403, 403])

    expect("the one that was chosen", choose("tablet-of-both"), {"id": "tablet-of-both", "name": "tablet-of-both"})
    until(lambda: tablet.messages, "the device hears of it", 10)
    expect("what it hears", [(said["Text"], said["Everyfin"]) for _, said in tablet.messages], [("Films can be downloaded on this device now.", "away")])
    expect("what the others hear", phone.messages, [])
    # One that only says that it is the tablet, with the sign-in of the phone.
    liar = App(jellyfin, "both", device="liar-of-both")
    liar.identity = liar.identity.replace("liar-of-both", "tablet-of-both")
    expect("a film on the one device, and on others", [load(app) for app in (tablet, phone, liar)], [200, 403, 403])
    expect("what apps are told", [app.ask("GET", "/everyfin/api/about")[1]["features"]["limits"]["away"] for app in (tablet, phone)], [True, False])

    expect("by what whoever lies counts", count(liar)["away"], None)

    # Pick a part of today well clear of the films that played a few minutes ago.
    grant = count(tablet)["away"]
    days = grant["days"]
    expect("for how many days it may count", len(days), 30)
    read = lambda value: datetime.datetime.fromisoformat(value.replace("Z", "+00:00"))
    today, tomorrow = (read(day["from"]) for day in days[:2])
    before = days[0]["left"]
    start = today if read(grant["now"]) - today > datetime.timedelta(hours=1) else today + datetime.timedelta(hours=2)

    def watched(at, seconds):
        return {"from": at.isoformat(), "to": (at + datetime.timedelta(seconds=seconds)).isoformat()}

    # Two stretches that overlap, a late one and one for tomorrow. It says the same again after the answer got lost.
    for _ in range(2):
        days = count(tablet, watched(today - datetime.timedelta(hours=2), 4000), watched(start, 400),
                     watched(start + datetime.timedelta(seconds=300), 300), watched(tomorrow, 60))["away"]["days"]
    assert before - 601 <= days[0]["left"] <= before - 600, f"600 seconds on the way cost {before - days[0]['left']}"
    expect("tomorrow", days[1]["minutes"] * 60 - days[1]["left"], 60)

    # The balance says which moments of the next report it already includes.
    covered = count(tablet, watched(start, 300))["away"]["covered"]
    assert any(read(part["from"]) == start + datetime.timedelta(seconds=300)
               and read(part["to"]) >= start + datetime.timedelta(seconds=600) for part in covered), covered

    # When the time is over nothing plays. How a film would be converted to take it along is told on the one device alone.
    expect("how they stand after all of it", count(tablet, {"from": days[0]["from"], "to": days[1]["from"]})["state"], "over")
    expect("a film to play", [plan(app, "") for app in (tablet, phone)], ["NotAllowed", "NotAllowed"])
    expect("a film to take along", [plan(app, "?everyfinCopy=true") for app in (tablet, phone, liar)], [None, "NotAllowed", "NotAllowed"])
    expect("the film itself", load(tablet), 200)

    # Whoever signs out there leaves it to nobody.
    tablet.ask("POST", "/Sessions/Logout")
    expect("the devices after that", (sorted(one["id"] for one in find()["devices"]), find()["device"]["id"]), (["phone-of-both"], "tablet-of-both"))
    expect("no device", choose(None), None)
    expect("how long the tablet could still play", find()["previousUntil"], grant["until"])
    for app in phone, liar:
        app.is_stopped.set()


def clear(jellyfin, people, tuner):
    """The tests after this one have films and people of their own."""
    jellyfin.call("POST", "/everyfin/api/settings/limits", {"zone": "", "people": {person: {} for person in people}})
    for person in people:
        jellyfin.call("DELETE", f"/Users/{person}")
    for folder in LIBRARIES.values():
        jellyfin.call("DELETE", "/Library/VirtualFolders", name=f"limited {folder}", refreshLibrary="false")
    jellyfin.call("DELETE", "/LiveTv/TunerHosts", id=tuner.id)
    tuner.server.shutdown()
    jellyfin.server.run_tasks("RefreshLibrary")
