"""The same six places seen by the owner, the helper, an administrator and somebody else."""
import concurrent.futures, datetime, queue, subprocess, uuid

from formats import write_pdf

from plugin_tests.limits import App, PASSWORD, Tuner, expect

API = "/everyfin/api/simple/1"


class Screen(App):
    def __init__(self, jellyfin, name):
        self.questions, self.plays, self.changes = queue.Queue(), queue.Queue(), queue.Queue()
        super().__init__(jellyfin, name, client="Everyfin")

    def hear(self, said):
        super().hear(said)
        if said["MessageType"] == "Play":
            self.plays.put(said["Data"])
        elif said["MessageType"] == "GeneralCommand":
            message = said["Data"]["Arguments"]
            if message.get("Everyfin") == "simple-ready":
                self.questions.put(message["Request"])
            elif message.get("Everyfin") in ("simple", "simple-switch"):
                self.changes.put(message["Everyfin"])


def check(jellyfin):
    def add(name):
        jellyfin.call("POST", "/Users/New", {"Name": name, "Password": PASSWORD})

    films = jellyfin.config / "simple"
    film = films / "Day (2020)/Day (2020).mkv"
    other = films / "Night (2020)/Night (2020).mkv"
    for file in (film, other):
        file.parent.mkdir(parents=True)
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi",
                    "-i", "color=s=64x36:r=1:d=600", "-c:v", "libx264", "-preset", "ultrafast", "/config/simple/Day (2020)/Day (2020).mkv"], check=True)
    other.write_bytes(film.read_bytes())
    other.with_suffix(".nfo").write_text("<movie><title>Night</title><tag>dark</tag></movie>")
    versions = films / "Dawn (2020)"
    versions.mkdir()
    for cut in ("Long", "Short"):
        (versions / f"Dawn (2020) - {cut}.mkv").write_bytes(film.read_bytes())
    season = jellyfin.config / "simple-series/Tides/Season 1"
    season.mkdir(parents=True)
    for number in range(1, 23):
        (season / f"Tides S01E{number:02}.mkv").write_bytes(film.read_bytes())
    books = jellyfin.config / "simple-books/Islands"
    books.mkdir(parents=True)
    write_pdf(books / "Islands.pdf", "Islands", [["One island"]])
    photos = jellyfin.config / "simple-photos/Sands"
    photos.mkdir(parents=True)
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error",
                    "-f", "lavfi", "-i", "color=s=64x36", "-frames:v", "1", "/config/simple-photos/Sands/Dune.jpg"], check=True)
    for folder, kind in (("simple", "movies"), ("simple-series", "tvshows"), ("simple-books", "books"), ("simple-photos", "homevideos")):
        options = {"PathInfos": [{"Path": f"/config/{folder}"}], "EnablePhotos": True,
                   "TypeOptions": [{"Type": item, "MetadataFetchers": [], "ImageFetchers": []} for item in ("Movie", "Series", "Season", "Episode", "Book")]}
        jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": options}, name=folder, collectionType=kind, refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    found = {item["Path"].split("/")[-1]: uuid.UUID(item["Id"]).hex for item in jellyfin.server.items("Movie", fields="Path")["Items"]
             if item["Path"].startswith("/config/simple/")}
    day, night = found[film.name], found[other.name]
    dawn = next(value for name, value in found.items() if name.startswith("Dawn"))
    episodes = [item for item in jellyfin.server.items("Episode", fields="Path")["Items"] if item["Path"].startswith("/config/simple-series/")]
    expect("more than one page of episodes", len(episodes), 22)
    series = uuid.UUID(episodes[0]["SeriesId"]).hex
    book = next(uuid.UUID(item["Id"]).hex for item in jellyfin.server.items("Book", fields="Path")["Items"] if item["Path"].endswith("/Islands.pdf"))
    pictures = next(uuid.UUID(item["Id"]).hex for item in jellyfin.server.items("PhotoAlbum", "Folder", fields="Path")["Items"]
                    if item.get("Path", "").endswith("/Sands"))
    for name in ("PageOwner", "PageHelper", "SomebodyElse"):
        add(name)
    helper = App(jellyfin, "PageHelper", is_heard=False)
    stranger = App(jellyfin, "SomebodyElse", is_heard=False)
    owner = Screen(jellyfin, "PageOwner")
    who, whom = uuid.UUID(helper.id).hex, uuid.UUID(owner.id).hex
    policy = jellyfin.call("GET", f"/Users/{whom}")["Policy"]
    policy |= {"BlockedTags": ["dark"], "EnableLiveTvAccess": True}
    jellyfin.call("POST", f"/Users/{whom}/Policy", policy)
    choice, page = f"/everyfin/api/care/1/people/{whom}", f"{API}/{whom}"
    saved = jellyfin.call("PUT", choice, {"rev": "", "helpers": [who]})

    empty = {"on": False, "subtitles": "off", "places": [None] * 6, "rev": 0}
    expect("empty", helper.ask("GET", page), (200, empty))
    hidden = stranger.ask("GET", f"{API}/{uuid.uuid4().hex}")
    expect("unknown", hidden[0], 404)
    expect("a stranger", stranger.ask("GET", page), hidden)
    change = {"rev": 0, "number": 6, "title": day, "words": "For Sunday"}
    expect("no changes", stranger.ask("PUT", page, change), hidden)
    expect("no play", stranger.ask("POST", page + "/play", {"title": day}), hidden)
    expect("a film the owner may not see", helper.ask("PUT", page, change | {"title": night}), (200, {"state": "not_visible"}))
    expect("no play either", helper.ask("POST", page + "/play", {"title": night}), (200, {"state": "not_visible"}))

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        put = pool.submit(helper.ask, "PUT", page, change)
        also = pool.submit(owner.ask, "PUT", page, {"rev": 0, "subtitles": "large"})
        results = [put.result(), also.result()]
        expect("two at once", sorted(status for status, _ in results), [200, 409])
        expect("both see the winner", [answer["rev"] for _, answer in results], [1, 1])
        expect("a message", owner.changes.get(timeout=10), "simple")
        if put.result()[0] == 409:
            expect("the helper tries again", helper.ask("PUT", page, change | {"rev": 1})[0], 200)
            expect("the replacement", owner.changes.get(timeout=10), "simple")
        current = owner.ask("GET", page)[1]
        place = current["places"][5]
        expect("new", (place["start"], place["from"], place["opened"]), (day, helper.name, False))
        opened = {"number": 6, "stamp": place["stamp"]}
        before = helper.ask("GET", page)
        expect("no watching information", sorted(before[1]["places"][5]), ["at", "stamp", "title", "words"])
        expect("the helper cannot open it", helper.ask("POST", page + "/opened", opened)[0], 404)
        expect("opened", owner.ask("POST", page + "/opened", opened)[1]["places"][5]["opened"], True)
        expect("only the owner knows", helper.ask("GET", page), before)
        enabled = jellyfin.call("PUT", page, {"rev": current["rev"], "on": True})
        expect("an administrator", enabled["on"], True)
        expect("the switch", owner.changes.get(timeout=10), "simple-switch")
        expect("about", owner.ask("GET", "/everyfin/api/about")[1]["features"]["simple"], {"on": True, "enabled": True, "v": [1]})

        def claim(title):
            playing = pool.submit(helper.ask, "POST", page + "/play", {"title": title})
            answer = f"{API}/ready/{owner.questions.get(timeout=10)}"
            expect("another person", stranger.ask("POST", answer), hidden)
            expect("only the answering tab", owner.ask("POST", answer), (200, {"state": "ready", "title": title}))
            expect("a second tab", owner.ask("POST", answer), hidden)
            expect("no details", playing.result(), (200, {"state": "sent"}))
            return owner.ask("GET", f"{API}/start/{title}")[1]

        expect("a series starts an episode", claim(series)["start"] in {uuid.UUID(item["Id"]).hex for item in episodes}, True)
        jellyfin.call("POST", f"/Users/{whom}/Policy", policy | {"EnableMediaPlayback": False})
        expect("no permission to play", helper.ask("POST", page + "/play", {"title": day}), (200, {"state": "not_visible"}))
        for title in (book, pictures):
            expect("opening needs no playback permission", claim(title)["start"], title)
        jellyfin.call("POST", f"/Users/{whom}/Policy", policy)
        expect("no foreground answer", helper.ask("POST", page + "/play", {"title": day}), (200, {"state": "away"}))
        expect("a late answer", owner.ask("POST", f"{API}/ready/{owner.questions.get(timeout=10)}"), hidden)
        expect("no play command on the socket", owner.plays.empty(), True)

    def put(number, title):
        revision = owner.ask("GET", page)[1]["rev"]
        return owner.ask("PUT", page, {"rev": revision, "number": number, "title": title})[1]["places"][number - 1]

    def progress(title, minutes, seconds):
        data = {"PlaybackPositionTicks": minutes * 600_000_000, "Played": False, "PlayCount": 1, "LastPlayedDate": f"2026-01-01T00:00:{seconds:02}Z"}
        expect("progress", owner.ask("POST", f"/UserItems/{title}/UserData", data)[0], 200)

    def batch():
        places = owner.ask("GET", page)[1]["places"]
        ids = {place[field] for place in places if place for field in ("title", "start", "programme") if place[field] not in (None, "carry")}
        items = owner.ask("GET", "/Items?ids=" + ",".join(ids))[1]["Items"]
        expect("one question for the whole page", {uuid.UUID(item["Id"]).hex for item in items}, ids)
        return places

    progress(day, 2, 1)
    expect("Carry on", put(1, "carry")["start"], day)
    library = next(item["ItemId"] for item in jellyfin.call("GET", "/Library/VirtualFolders") if item["Name"] == "simple")
    configuration = owner.ask("GET", "/Users/Me")[1]["Configuration"]
    expect("leave the library out", owner.ask("POST", "/Users/Configuration", configuration | {"LatestItemsExcludes": [library]})[0], 204)
    expect("no films from that library", batch()[0]["start"], None)
    expect("include the library again", owner.ask("POST", "/Users/Configuration", configuration)[0], 204)
    for second, episode in enumerate(episodes, 2):
        progress(episode["Id"], 2, second)
    expect("an episode is newest", batch()[0]["start"] != day, True)
    expect("leave out the series", owner.ask("PUT", f"/everyfin/api/watching/1/removed/{series}")[0], 200)
    expect("past all its episodes", batch()[0]["start"], day)

    sources = owner.ask("GET", f"/Items/{dawn}?userId={whom}")[1]["MediaSources"]
    alternate, = [uuid.UUID(source["Id"]).hex for source in sources if uuid.UUID(source["Id"]).hex != dawn]
    progress(dawn, 2, 30)
    if jellyfin.version.startswith("12"):
        progress(alternate, 3, 31)
    put(2, dawn)
    carry, fixed = batch()[:2]
    for place in (carry, fixed, owner.ask("GET", f"{API}/start/{dawn}")[1]):
        expect("the main ID is listed", place["start"], dawn)
        if jellyfin.version.startswith("12"):
            expect("the other file and its own position", (place["version"]["id"], place["version"]["positionTicks"]), (alternate, 1_800_000_000))
        else:
            expect("progress stays on the film", place["version"], None)
    progress(dawn, 4, 32)
    expect("the main film was played last", batch()[1]["version"], None)

    guide(jellyfin, film, put, batch)
    jellyfin.call("POST", f"/Items/{day}", jellyfin.call("GET", f"/Items/{day}") | {"Tags": ["dark"]})
    seen = owner.ask("GET", f"/Items?ids={day},{dawn}&enableUserData=false&enableImages=false")[1]["Items"]
    expect("checking kept titles after a tag changes", [uuid.UUID(item["Id"]).hex for item in seen], [dawn])
    expect("the newly restricted place", owner.ask("GET", page)[1]["places"][5], None)
    jellyfin.call("PUT", choice, {"rev": saved["rev"], "helpers": []})
    expect("taken off", helper.ask("GET", page), hidden)
    owner.line.close()
    for app in (owner, helper, stranger):
        jellyfin.call("DELETE", f"/Users/{app.id}")


def guide(jellyfin, film, put, batch):
    tuner = Tuner(film.read_bytes())
    (jellyfin.config / "simple.m3u").write_text(f'#EXTM3U\n#EXTINF:-1 tvg-id="coast" tvg-chno="5",Coast\n{tuner.url}\n')
    now = datetime.datetime.now(datetime.timezone.utc)
    start, end = now - datetime.timedelta(hours=1), now + datetime.timedelta(hours=1)
    (jellyfin.config / "simple.xml").write_text(
        '<tv><channel id="coast"><display-name>Coast</display-name></channel>'
        f'<programme channel="coast" start="{start:%Y%m%d%H%M%S} +0000" stop="{end:%Y%m%d%H%M%S} +0000"><title>The Estuary</title></programme></tv>')
    host = jellyfin.call("POST", "/LiveTv/TunerHosts", {"Type": "m3u", "Url": "/config/simple.m3u", "FriendlyName": "Coast"})
    provider = jellyfin.call("POST", "/LiveTv/ListingProviders", {"Type": "xmltv", "Path": "/config/simple.xml"})
    try:
        jellyfin.server.run_tasks("RefreshGuide")
        channel = next(item for item in jellyfin.call("GET", "/LiveTv/Channels")["Items"] if item["Name"] == "Coast")
        programmes = jellyfin.call("GET", "/LiveTv/Programs", channelIds=channel["Id"], isAiring="true")["Items"]
        programme, = [uuid.UUID(item["Id"]).hex for item in programmes if item["Name"] == "The Estuary"]
        expect("on now", put(3, channel["Id"])["programme"], programme)
        expect("the guide and the page agree", batch()[2]["programme"], programme)
    finally:
        jellyfin.call("DELETE", "/LiveTv/ListingProviders", id=provider["Id"])
        jellyfin.call("DELETE", "/LiveTv/TunerHosts", id=host["Id"])
        tuner.server.shutdown()
