"""Films that are made smaller in quiet hours, for phones to load: plugin/Everyfin/Downloads. The features "hurry" and "hurry-nights" of
the tests are there, so nothing waits for minutes. The films are five minutes long and small, so one is made in seconds, or in as many as the
file "pace" has it take."""
import datetime, http.client, json, pathlib, subprocess, time, urllib.error, urllib.request, uuid

LENGTH = 300
RATE = "24000/1001"
# As many times faster than it plays. ffmpeg 8 would then be slower still, unless it may catch up.
SLOWLY = {"10": "-readrate 20", "12": "-readrate 20 -readrate_catchup 2000"}
PICTURES = 7193  # In so many seconds at this rate.
ALWAYS = {"isOn": True, "room": 50, "from": "00:00", "to": "00:00", "zone": "Etc/UTC"}
OFF = {**ALWAYS, "isOn": False}
API = "/everyfin/api/downloads/1"
EXAMPLES = pathlib.Path(__file__).resolve().parents[2] / "plugin/examples/downloads"


def check(jellyfin):
    media, pace, broken = jellyfin.config / "media/night", jellyfin.config / "pace", jellyfin.config / "broken"
    place, small = "/cache/everyfin/downloads", "/config/data/attachments"
    media.mkdir(parents=True, exist_ok=True)

    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def until(is_so, what, seconds=60):
        end = time.time() + seconds
        while not is_so():
            assert time.time() < end, f"Waited {seconds} seconds for this: {what}. The page says {state()!r}"
            time.sleep(0.1)

    def inside(*command, **more):
        return subprocess.run(["docker", "exec", jellyfin.name, *command], check=True, text=True, stdout=subprocess.PIPE, **more).stdout

    def state():
        return jellyfin.call("GET", "/everyfin/api/settings")["features"]["downloads"]["state"]

    def save(settings):
        return jellyfin.call("POST", "/everyfin/api/settings/downloads", settings)["problem"]

    def film(name, pictures="testsrc2", sound=()):
        """With sound that every device plays, and one that hardly any does. The picture begins half a second after them."""
        target = media / f"{name} (2020)" / f"{name} (2020).mkv"
        target.parent.mkdir(exist_ok=True)
        inside("/usr/lib/jellyfin-ffmpeg/ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", f"{pictures}=s=320x180:r={RATE}:d={LENGTH}", "-f", "lavfi", "-i", f"sine=440:d={LENGTH}",
               "-filter_complex", "[0]setpts=PTS+12[picture]", "-map", "[picture]", "-map", "1", "-map", "1", "-c:v", "libx264", "-preset", "ultrafast", "-g", "48", "-pix_fmt", "yuv420p",
               "-c:a:0", "aac", "-ac:a:0", "2", "-c:a:1", "dca", "-strict", "-2", "-ac:a:1", "2", *sound, f"/config/{target.relative_to(jellyfin.config)}")
        return target

    def scan():
        jellyfin.server.run_tasks("RefreshLibrary")
        return {item["Name"].removesuffix(" (2020)"): item["Id"] for item in jellyfin.server.items("Movie", fields="Path")["Items"] if "/media/night/" in item["Path"]}

    class Phone:
        """A device of somebody. Without a name it is that of the administrator."""

        def __init__(self, device, name=None):
            self.identity = f'MediaBrowser Client="test", Device="{device}", DeviceId="{device}", Version="1"'
            password = "a night"
            if name:
                self.person = jellyfin.call("POST", "/Users/New", {"Name": name, "Password": password})
                self.token = self.ask("POST", "/Users/AuthenticateByName", {"Username": name, "Pw": password})[1]["AccessToken"]
            else:
                self.token = jellyfin.server.token
            self.identity += f', Token="{self.token}"'

        def ask(self, method, path, body=None, **headers):
            request = urllib.request.Request(jellyfin.server.url + path, method=method, data=None if body is None else json.dumps(body).encode(),
                                             headers={"Authorization": self.identity, "Content-Type": "application/json", **headers})
            try:
                with urllib.request.urlopen(request, timeout=60) as answer:
                    status, content = answer.status, answer.read()
            except urllib.error.HTTPError as error:
                status, content = error.code, error.read()
            return status, json.loads(content) if content[:1] == b"{" else content

        def may(self, **rights):
            jellyfin.call("POST", f"/Users/{self.person['Id']}/Policy", jellyfin.call("GET", f"/Users/{self.person['Id']}")["Policy"] | rights)

        def order(self, title, **more):
            status, said = self.ask("POST", f"{API}/orders", wish(title, **more))
            return said["id"] if status == 200 else (status, said["state"])

        def orders(self):
            return {order["id"]: order for order in self.ask("GET", f"{API}/orders")[1]["orders"]}

        def state_of(self, order):
            return self.orders()[order]["state"]

        def load(self, order, **headers):
            return self.ask("GET", f"{API}/orders/{order}/file", **headers)

    def wish(title, **more):
        return {"source": ids.get(title, "0" * 32), "codec": "h264", "height": 90, "width": 160, "bitrate": 800_000, "sound": 1, "soundCodecs": ["aac"], "channels": 2} | more

    def lines(word):
        """What was made of pictures, by the lines of ffmpeg."""
        return [line for line in inside("sh", "-c", "cat /proc/[0-9]*/cmdline 2>/dev/null | tr '\\0' ' '").split("-nostdin") if word in line]

    def is_made():
        return bool(lines(" head-"))

    def pieces():
        return sorted(int(name[:-4]) for name in inside("sh", "-c", f"cd {place} && ls * || true", stderr=subprocess.DEVNULL).split() if name[:-4].isdigit() and name.endswith(".mp4"))

    def first_piece():
        """The number of the piece that it has begun with."""
        (line,) = lines(" head-")
        return int(line.split(" -start_number ")[1].split()[0])

    def there():
        """What lies on the disk: films, and the folders of those that are being made."""
        return inside("sh", "-c", f"ls {place} || true", stderr=subprocess.DEVNULL).split()

    def begin_slowly(phone, title, **more):
        """Orders something, and returns once a piece of it is there and the next one is on its way."""
        pace.write_text(SLOWLY[jellyfin.version[:2]])
        order = phone.order(title, **more)
        until(lambda: is_made() and pieces(), "the first piece is there")
        return order

    def look(content):
        """What is in a film: streams, and when each picture is shown."""
        (media / "look.mp4").write_bytes(content)
        probe = ["/usr/lib/jellyfin-ffmpeg/ffprobe", "-v", "error", "-of", "json"]
        streams = json.loads(inside(*probe, "-show_entries", "stream=codec_name,width,height,channels", "/config/media/night/look.mp4"))["streams"]
        pictures = json.loads(inside(*probe, "-select_streams", "v:0", "-show_entries", "packet=pts_time", "/config/media/night/look.mp4"))["packets"]
        (media / "look.mp4").unlink()
        return [[stream.get(key) for key in ("codec_name", "width", "height", "channels") if stream.get(key)] for stream in streams], sorted(float(one["pts_time"]) for one in pictures)

    def expect_whole(what, content):
        """Every picture is there once, from the first to the last, as far behind the sound as in the film."""
        _, shown = look(content)
        gaps = [after - before for before, after in zip(shown, shown[1:])]
        expect(f"{what}, its pictures", (len(shown), round(max(gaps), 2), round(min(gaps), 2)), (PICTURES, 0.04, 0.04))
        assert 0.47 < shown[0] < 0.55, f"{what} begins with a picture at {shown[0]}"

    for name, pictures in {"Night Film": "testsrc2", "Late Film": "testsrc", "Third Film": "smptebars"}.items():
        film(name, pictures)
    nobody = [{"Type": "Movie", "MetadataFetchers": [], "ImageFetchers": []}]
    jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": {"PathInfos": [{"Path": "/config/media/night"}], "TypeOptions": nobody}}, name="films at night", collectionType="movies", refreshLibrary="false")
    ids = scan()
    expect("the titles", len(ids), 3)
    # Somebody has asked for subtitles, which would go first.
    jellyfin.call("POST", "/everyfin/api/settings/subtitles", {"isOn": False})
    mine, anna, ben = Phone("tablet"), Phone("phone-of-anna", "anna"), Phone("phone-of-ben", "ben")

    # Off at first.
    expect("what an app hears", anna.ask("GET", "/everyfin/api/about")[1]["features"]["downloads"], {"on": False, "state": "off", "v": [1]})
    expect("what an app gets", [anna.ask(method, f"{API}/{path}", body)[0] for method, path, body in
                                (("GET", "orders", None), ("POST", "orders", wish("Night Film")), ("POST", "forecast", wish("Night Film")), ("DELETE", "orders/x", None), ("GET", "orders/x/file", None))], [404] * 5)
    expect("turning it on without room", save({**ALWAYS, "room": None}), "Say how much room they may take, in GB.")
    expect("a clock that is not there", save({**ALWAYS, "zone": "Mars/Base"}), "This server does not know the time zone Mars/Base.")
    expect("turning it on", save({**ALWAYS, "zone": "Europe/Berlin"}), None)
    about = anna.ask("GET", "/everyfin/api/about")[1]["features"]["downloads"]
    expect("what an app hears now", {name: about[name] for name in ("on", "state", "from", "to", "zone")}, {"on": True, "state": "on", "from": "00:00", "to": "00:00", "zone": "Europe/Berlin"})
    expect("whether it makes H.264", "h264" in about["codecs"], True)

    # Two people want the same.
    forecast = anna.ask("POST", f"{API}/forecast", wish("Night Film"))
    expect("what comes of it", (forecast[0], {name: forecast[1][name] for name in ("codec", "width", "height")}), (200, {"codec": "h264", "width": 160, "height": 90}))
    expect("what nobody has ordered", anna.orders(), {})
    first, again, other = anna.order("Night Film"), anna.order("Night Film"), ben.order("Night Film")
    expect("the same order twice, and that of somebody else", (first == again, first == other), (True, False))
    until(lambda: (anna.state_of(first), ben.state_of(other)) == ("made", "made"), "it is made for both")
    expect("how often it was made", there(), [f"{name}" for name in there() if name.endswith(".mp4")][:1])
    status, content = anna.load(first)
    streams, _ = look(content)
    expect("the film", (status, streams), (200, [["h264", 160, 90], ["aac", 2]]))
    expect("its size", anna.orders()[first]["size"], len(content))
    expect_whole("the film", content)
    expect("that of somebody else", ben.load(other)[1] == content, True)
    expect("an order of somebody else", (anna.load(other)[0], mine.orders()), (404, {}))
    expect("the page", state(), "0 waiting, 1 ready. 0 GB used.")

    # A load that breaks off goes on.
    connection = http.client.HTTPConnection(jellyfin.address, timeout=60)
    connection.request("GET", f"{jellyfin.base}{API}/orders/{first}/file", headers={"Authorization": anna.identity})
    answer = connection.getresponse()
    tag, half = answer.headers["ETag"], answer.read(len(content) // 2)
    connection.close()
    rest = anna.load(first, Range=f"bytes={len(half)}-", **{"If-Range": tag})
    expect("the rest of it", (rest[0], half + rest[1] == content), (206, True))
    expect("the rest of another one", anna.load(first, Range=f"bytes={len(half)}-", **{"If-Range": '"another"'})[0], 200)
    edition = lambda name: anna.ask("GET", f"{API}/orders/{first}/file?edition={name}")
    expect("the edition that it tells of", edition(anna.orders()[first]["edition"])[0], 200)
    expect("one that is gone", edition("another"), (409, {"state": "made"}))
    expect("what is left for whoever has it", anna.ask("DELETE", f"{API}/orders/{first}")[1], {"orders": []})
    expect("what is left for the other one", ben.load(other)[0], 200)
    ben.ask("DELETE", f"{API}/orders/{other}")
    expect("what lies there once both have it", there(), [])

    # Somebody begins to watch.
    order = begin_slowly(anna, "Night Film")
    expect("its state", (anna.state_of(order), state()), ("making", "1 waiting, 0 ready. 0 GB used."))
    report = lambda what: jellyfin.call("POST", f"/Sessions/{what}", {"ItemId": ids["Late Film"], "MediaSourceId": ids["Late Film"], "PlaySessionId": "test", "PositionTicks": 0})
    report("Playing")
    until(lambda: not is_made(), "it ends for whoever has pressed play", 3)
    had = pieces()
    time.sleep(3)
    expect("what is made while somebody watches", (is_made(), pieces()), (False, had))
    expect("its state then", anna.state_of(order), "waiting")
    report("Playing/Stopped")
    until(is_made, "it goes on", 10)

    # The server is killed in the middle. It goes on after the last whole piece. Its system has ended ffmpeg first, which so ends its list as if
    # that were the whole film.
    until(lambda: len(pieces()) > len(had), "another piece is there")
    whole = pieces()
    subprocess.run(["docker", "kill", "--signal", "STOP", jellyfin.name], check=True, stdout=subprocess.DEVNULL)
    inside("sh", "-c", "kill -TERM $(pidof ffmpeg); while pidof ffmpeg; do sleep 0.1; done")
    expect("how many lists are ended", inside("sh", "-c", f"cat {place}/*/list-*.m3u8").count("#EXT-X-ENDLIST"), 1)
    jellyfin.start_again(lambda: subprocess.run(["sh", "-c", f"docker kill {jellyfin.name} && docker start {jellyfin.name}"], check=True, stdout=subprocess.DEVNULL))
    until(is_made, "it goes on after the start", 30)
    assert first_piece() >= len(whole) > 1, f"It began at {first_piece()}, and {whole} were there"

    # The server is stopped in the middle.
    until(lambda: len(pieces()) > len(whole), "one more piece is there")
    start = time.time()
    subprocess.run(["docker", "stop", "-t", "20", jellyfin.name], check=True, stdout=subprocess.DEVNULL)
    assert time.time() - start < 10, "It holds up the end of the server"
    jellyfin.start_again(lambda: subprocess.run(["docker", "start", jellyfin.name], check=True, stdout=subprocess.DEVNULL))
    pace.unlink(missing_ok=True)
    until(lambda: anna.state_of(order) == "made", "it is made in the end")
    expect_whole("a film that was broken off three times", anna.load(order)[1])
    expect("what is left of its pieces", len(there()), 1)

    # Rights, as they are at that moment: when it is loaded, when it is ordered, and while it is made.
    for right in ("EnableContentDownloading", "EnablePlaybackRemuxing", "EnableVideoPlaybackTranscoding"):
        anna.may(**{right: False})
        expect(f"without {right}", (anna.load(order), anna.state_of(order), anna.order("Late Film"), anna.ask("GET", "/everyfin/api/about")[1]["features"]["downloads"]["on"]),
               ((403, {"state": "not_for_you"}), "not_for_you", (403, "not_for_you"), False))
        anna.may(**{right: True})
    expect("with all of them again", anna.load(order)[0], 200)
    limit = lambda minutes: expect("a limit of time", jellyfin.call("POST", "/everyfin/api/settings/limits",
                                   {"zone": "Etc/UTC", "people": {str(uuid.UUID(anna.person["Id"])): {"minutes": minutes}}}), {"problem": None})
    limit(60)
    expect("with a limit of time", (anna.load(order), anna.order("Late Film")), ((403, {"state": "not_for_you"}), (403, "not_for_you")))
    limit(None)
    expect("without it", anna.load(order)[0], 200)
    anna.may(EnableAudioPlaybackTranscoding=False)
    expect("sound that would change, and sound that stays", (anna.order("Late Film", sound=2), anna.load(order)[0]), ((403, "not_for_you"), 200))
    anna.may(EnableAudioPlaybackTranscoding=True)
    anna.may(EnableAllFolders=False, EnabledFolders=[])
    expect("a title that they may not see, and none at all", (anna.load(order), anna.order("Late Film"), anna.order("Nothing")), ((403, {"state": "gone"}), (403, "gone"), (403, "gone")))
    anna.may(EnableAllFolders=True)
    anna.ask("DELETE", f"{API}/orders/{order}")
    order = begin_slowly(anna, "Late Film", sound=2)
    anna.may(EnableVideoPlaybackTranscoding=False)
    until(lambda: not is_made(), "it ends once nobody may have it", 5)
    time.sleep(3)
    expect("what is made without the right", (is_made(), anna.state_of(order)), (False, "not_for_you"))
    anna.may(EnableVideoPlaybackTranscoding=True)
    until(is_made, "it goes on with the right", 10)
    pace.unlink()

    # One that nobody wants any more, while it is made.
    anna.ask("DELETE", f"{API}/orders/{order}")
    until(lambda: not is_made() and there() == [], "it ends, and nothing is left", 5)

    # The disk runs full: a small one, in place of the one that they were on.
    inside("sh", "-c", f"rmdir {place} && mkdir {small}/films && ln -s {small}/films {place}")
    order = begin_slowly(anna, "Late Film", sound=2)
    inside("sh", "-c", f"head -c 170000000 /dev/zero > {small}/fill")
    until(lambda: not is_made(), "it ends for want of room", 5)
    had = pieces()
    time.sleep(3)
    expect("what is made without room", (is_made(), pieces(), anna.state_of(order)), (False, had, "no_room"))
    inside("rm", f"{small}/fill")
    until(is_made, "it goes on once there is room", 10)
    pace.unlink()
    until(lambda: anna.state_of(order) == "made", "it is made")
    status, content = anna.load(order)
    expect("sound that no device plays", look(content)[0], [["h264", 160, 90], ["aac", 2]])
    expect_whole("a film that had no room", content)

    # The disk of the film gives only half of it. ffmpeg ends with 0 all the same.
    broken.touch()
    third = anna.order("Third Film")
    until(lambda: anna.state_of(third) == "failed", "it is given up")
    expect("a film that was given up", (anna.load(third), [name for name in there() if not name.endswith(".mp4")]), ((409, {"state": "failed"}), []))
    broken.unlink()
    time.sleep(3)
    expect("what is not tried again by itself", anna.state_of(third), "failed")
    expect("the same order again", anna.order("Third Film"), third)
    until(lambda: anna.state_of(third) == "made", "it is made once the disk is there again")

    # Outside of its hours it waits, and meanwhile one film is replaced and another one deleted. Both were made before, in another quality.
    now = datetime.datetime.now(datetime.timezone.utc)
    begin = (now + datetime.timedelta(hours=2)).replace(second=0, microsecond=0)
    expect("other hours", save({**ALWAYS, "from": begin.strftime("%H:%M"), "to": (begin + datetime.timedelta(hours=1)).strftime("%H:%M")}), None)
    waiting = {title: anna.order(title, bitrate=700_000) for title in ("Third Film", "Late Film", "Night Film")}
    time.sleep(3)
    orders = anna.orders()
    expect("what waits", [orders[one]["state"] for one in waiting.values()], ["waiting"] * 3)
    ready = [datetime.datetime.fromisoformat(orders[one]["readyAt"]) for one in waiting.values()]
    assert begin < ready[0] <= ready[1] <= ready[2] < begin + datetime.timedelta(hours=1), f"Ready at {ready}, from {begin} on"
    film("Late Film", "smptehdbars")
    (media / "Third Film (2020)/Third Film (2020).mkv").unlink()
    expect("always again", save(ALWAYS), None)
    until(lambda: anna.state_of(waiting["Night Film"]) == "made", "the one that is still there is made")
    expect("what Jellyfin has not looked at yet", {title: anna.state_of(one) for title, one in waiting.items()}, {"Third Film": "waiting", "Late Film": "waiting", "Night Film": "made"})
    scan()
    expect("what waited", {title: anna.state_of(one) for title, one in waiting.items()}, {"Third Film": "gone", "Late Film": "changed", "Night Film": "made"})
    expect("what was made", [anna.load(one) for one in (third, order)], [(403, {"state": "gone"}), (409, {"state": "changed"})])
    anew = anna.order("Late Film", bitrate=700_000)
    until(lambda: anna.state_of(anew) == "made", "the new file is made when it is ordered again")
    expect("what is on the disk", len(there()), 2)

    # A version in a library that somebody may not see. Jellyfin 10.11 names it all the same.
    hidden = media.parent / "hidden/Night Film (2020)"
    hidden.mkdir(parents=True)
    (hidden / "Night Film (2020).mkv").hardlink_to(media / "Night Film (2020)/Night Film (2020).mkv")
    jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": {"PathInfos": [{"Path": "/config/media/hidden"}], "TypeOptions": nobody}}, name="hidden films", collectionType="movies", refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    (secret,) = [item["Id"] for item in jellyfin.server.items("Movie", fields="Path")["Items"] if "/media/hidden/" in item["Path"]]
    jellyfin.call("POST", "/Videos/MergeVersions", ids=f"{ids['Night Film']},{secret}")
    seen = [folder["ItemId"] for folder in jellyfin.call("GET", "/Library/VirtualFolders") if folder["Name"] == "films at night"]
    anna.may(EnableAllFolders=False, EnabledFolders=seen)
    expect("a version that they may not see", (anna.order("Night Film", source=secret), anna.load(waiting["Night Film"])[0]), ((403, "gone"), 200))

    # Turned off, nothing is left.
    expect("turning it off", save(OFF), None)
    expect("what is left", (there(), anna.ask("GET", f"{API}/orders"), anna.ask("GET", f"{API}/orders/{anew}/file")), ([], (404, {"state": "off"}), (404, {"state": "off"})))
    (jellyfin.cache / "everyfin/downloads").unlink()

    # Nothing of this is left for whatever is tried next. Jellyfin 10.11 keeps titles whose library goes, so they go first.
    while items := jellyfin.server.items("Movie")["Items"]:
        jellyfin.call("DELETE", f"/Items/{items[0]['Id']}")
    for library in ("films at night", "hidden films"):
        jellyfin.call("DELETE", "/Library/VirtualFolders", name=library, refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    for phone in (anna, ben):
        jellyfin.call("DELETE", f"/Users/{phone.person['Id']}")
    subprocess.run(["rm", "-rf", str(media), str(media.parent / "hidden")], check=True)
