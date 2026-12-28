#!/usr/bin/env python3
"""Records what the try-out of the site answers from, off a server of one's own.

  tool/record_try.py <folder of a server that tool/test_server has made> <programmes.json>

It writes site/try/library.json, and into site/try/pictures, site/try/play and site/try/previews what belongs to that. The titles
are those of the server, and each has to lie in <folder>/media as an H.264 or AAC file whose every piece begins with a whole
picture. <programmes.json> has the names of each channel's programmes in their order, and under "minutes" how long each takes: what
library.json keeps as `Line` and `Minutes`.

Only what is named here goes along, so nothing of the PC does that the server runs on: no paths, no addresses, no accounts.
The program needs ffmpeg and magick."""
import datetime, hashlib, json, pathlib, re, shutil, subprocess, sys, unicodedata, urllib.parse, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
HERE = ROOT / "site/try"
PEOPLE = ["Alex", "Sam", "Robin", "Kim"]
WIDTHS = {"poster": (160, 320, 640), "cover": (160, 320, 640), "wide": (320, 640, 1280), "show": (320, 640, 1040), "logo": (400,), "face": (256,), "sign": (240,)}
KINDS = {"Movie": "poster", "Series": "poster", "Season": "poster", "MusicAlbum": "cover", "TvChannel": "sign"}
PIECE_SECONDS = {"Audio": 6}
VIDEO_PIECE_SECONDS = 3
PREVIEW_WIDTH = "240"

ITEM = """Name Id SortName PremiereDate EndDate DateCreated ProductionYear Overview Taglines Genres GenreItems Studios People RunTimeTicks
  CumulativeRunTimeTicks IndexNumber ParentIndexNumber IsFolder ParentId Type CollectionType MediaType SeriesName SeriesId SeasonId SeasonName
  SeriesPrimaryImageTag SeriesStudio ParentLogoItemId ParentLogoImageTag ParentBackdropItemId ParentBackdropImageTags ImageTags
  BackdropImageTags PrimaryImageAspectRatio ChildCount RecursiveItemCount Artists ArtistItems Album AlbumId AlbumPrimaryImageTag AlbumArtist
  AlbumArtists VideoType LocationType DisplayOrder Container Number ChannelNumber ChannelType""".split()
PROGRAMME = """Name SortName Overview Genres GenreItems ProductionYear ParentIndexNumber PrimaryImageAspectRatio IsMovie IsSeries IsSports IsNews
  IsKids IsLive""".split()
SOURCE = """Protocol Id Type Container Size Name RunTimeTicks SupportsTranscoding SupportsProbing VideoType Bitrate DefaultAudioStreamIndex""".split()
STREAM = """Codec CodecTag Language VideoRange VideoRangeType AudioSpatialFormat LocalizedDefault LocalizedExternal LocalizedLanguage
  LocalizedOriginal DisplayTitle IsAVC ChannelLayout BitRate BitDepth Channels SampleRate RefFrames IsDefault Height Width AverageFrameRate
  RealFrameRate ReferenceFrameRate Profile Type AspectRatio Index PixelFormat Level""".split()
PEOPLES_LANGUAGES = "ara bul ces cym dan deu ell eng est fas fin fra gle heb hin hrv hun ind isl ita jpn kor lav lit nld nor pol por ron rus slk slv spa srp swe tha tur ukr vie zho".split()


def pick(facts, names):
    """Without what says nothing, because a missing fact says the same to the app."""
    return {name: facts[name] for name in names if facts.get(name) not in (None, "", [], {}, False)}


def slug(name):
    plain = unicodedata.normalize("NFD", name).encode("ascii", "ignore").decode().lower()
    return re.sub("[^a-z0-9]+", "-", plain).strip("-")


def sign(name):
    """An ID that says nothing of the server."""
    return hashlib.md5(f"everyfin.org/try {name}".encode()).hexdigest()


class Recorder:
    def __init__(self, folder):
        self.folder = folder
        self.state = json.loads((folder / "server.json").read_text())
        self.head = {"Authorization": f'MediaBrowser Client="record", Device="record", DeviceId="record", Version="1", Token="{self.state["token"]}"'}
        self.known = {}

    def ask(self, path, **query):
        address = f"{self.state['url']}{path}?{urllib.parse.urlencode(query, doseq=True)}"
        with urllib.request.urlopen(urllib.request.Request(address, headers=self.head), timeout=60) as answer:
            return answer.read()

    def get(self, path, **query):
        return json.loads(self.ask(path, **query))

    def picture(self, address, name, kind):
        """Keeps it in all widths and says what it is called."""
        content = self.ask(address)
        if content in self.known:
            return self.known[content]
        called = self.known[content] = [f"{name}-{kind}", *WIDTHS[kind]]
        for width in WIDTHS[kind]:
            quality = 82 if kind in ("logo", "sign") else 80 if width < 200 else 74 if width < 700 else 66
            to = HERE / "pictures" / f"{name}-{kind}-{width}.webp"
            subprocess.run(["magick", "-", "-resize", f"{width}x>", "-strip", "-define", "webp:method=6", "-quality", str(quality), to], input=content, check=True, stderr=subprocess.DEVNULL)
        return called

    def pictures_of(self, item, name, kind):
        found = {}
        if "Primary" in item.get("ImageTags", {}):
            found["Primary"] = self.picture(f"/Items/{item['Id']}/Images/Primary", name, kind)
        if "Logo" in item.get("ImageTags", {}):
            found["Logo"] = self.picture(f"/Items/{item['Id']}/Images/Logo", name, "logo")
        if item.get("BackdropImageTags"):
            found["Backdrop"] = self.picture(f"/Items/{item['Id']}/Images/Backdrop", f"{name}-behind", "wide")
        return found

    def pieces(self, item, name):
        """Cuts the file that the server has, without making anything anew."""
        file = self.folder / pathlib.PurePosixPath(item["Path"]).relative_to("/")
        to = HERE / "play" / name
        to.mkdir(parents=True)
        seconds = PIECE_SECONDS.get(item["Type"], VIDEO_PIECE_SECONDS)
        subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-i", file.resolve(), "-map", "0:v:0?", "-map", "0:a:0", "-c", "copy", "-map_metadata", "-1", "-fflags", "+bitexact",
                        "-f", "hls", "-hls_time", str(seconds), "-hls_segment_type", "fmp4", "-hls_playlist_type", "vod", "-hls_flags", "independent_segments",
                        "-hls_fmp4_init_filename", "begin.mp4", "-hls_segment_filename", "%d.m4s", "main.m3u8"], cwd=to, check=True)

    def previews(self, item, name):
        sheets = item.get("Trickplay", {}).get(item["Id"], {}).get(PREVIEW_WIDTH)
        if not sheets:
            return {}
        assert sheets["ThumbnailCount"] <= sheets["TileWidth"] * sheets["TileHeight"], f"{name} has more than one sheet"
        sheet = self.ask(f"/Videos/{item['Id']}/Trickplay/{PREVIEW_WIDTH}/0.jpg", mediaSourceId=item["Id"])
        subprocess.run(["magick", "-", "-strip", "-define", "webp:method=6", "-quality", "60", HERE / "previews" / f"{name}.webp"], input=sheet, check=True)
        return {"Trickplay": {item["Id"]: {PREVIEW_WIDTH: sheets}}}


def map_source(source):
    return {**pick(source, SOURCE), "MediaStreams": [pick(stream, STREAM) | {"Index": stream["Index"]} for stream in source["MediaStreams"]]}


def main(folder, programmes):
    server = Recorder(folder)
    for part in ("pictures", "play", "previews"):
        shutil.rmtree(HERE / part, ignore_errors=True)
        (HERE / part).mkdir(parents=True)

    users = {user["Name"]: user for user in server.get("/Users")}
    people = [{"Name": name, "Id": sign(name), "Picture": server.picture(f"/UserImage?userId={users[name]['Id']}&x=", slug(name), "face")} for name in PEOPLE]
    alex = users[PEOPLE[0]]
    alex_id = alex["Id"]

    views = []
    for view in server.get("/UserViews", userId=alex_id)["Items"]:
        views.append(pick(view, ITEM) | {"Pictures": server.pictures_of(view, f"library-{slug(view['Name'])}", "wide")})
    home = {kind: next((view["Id"] for view in views if view["Name"] == name), None) for kind, name in
            {"Movie": "Films", "Series": "Series", "MusicArtist": "Music", "BoxSet": "Collections", "Playlist": "Playlists"}.items()}

    items = []
    order = ["Movie", "Series", "Season", "Episode", "MusicArtist", "MusicAlbum", "Audio", "BoxSet", "Playlist"]
    listed = server.get("/Items", userId=alex_id, recursive="true", includeItemTypes=",".join(order), sortBy="SortName")["Items"]
    recordings = {view["Id"] for view in views if view["Name"] == "Recordings"}
    for short in sorted(listed, key=lambda item: order.index(item["Type"])):
        full = server.get(f"/Items/{short['Id']}", userId=alex_id)
        if "/recordings/" in (full.get("Path") or ""):
            continue
        name = slug(" ".join(filter(None, [full.get("Album") if full["Type"] == "Audio" else full.get("SeriesName"), full["Name"]])))
        item = pick(full, ITEM) | {"ParentId": home.get(full["Type"]) or full.get("ParentId")}
        if full["Type"] == "MusicArtist":
            # What the server knows about them comes from somebody else's site.
            for fact in ("Overview", "Genres", "GenreItems"):
                item.pop(fact, None)
        item["Pictures"] = server.pictures_of(full, name, KINDS.get(full["Type"], "wide"))
        if full.get("MediaSources"):
            item |= {"Source": map_source(full["MediaSources"][0]), "Plays": name} | server.previews(full, name)
            server.pieces(full, name)
        if full["Type"] in ("BoxSet", "Playlist"):
            inside = server.get(f"/Playlists/{full['Id']}/Items", userId=alex_id) if full["Type"] == "Playlist" else server.get("/Items", userId=alex_id, parentId=full["Id"])
            item["Holds"] = [entry["Id"] for entry in inside["Items"]]
        items.append(item)

    channels = []
    for channel in server.get("/LiveTv/Channels", userId=alex_id)["Items"]:
        channels.append(pick(channel, ITEM) | {"Pictures": server.pictures_of(channel, f"channel-{slug(channel['Name'])}", "sign"), "Line": programmes[channel["Name"]]})
    shown, episodes = {}, []
    for short in server.get("/LiveTv/Programs", userId=alex_id, limit=5000)["Items"]:
        if short["Name"] not in shown:
            full = server.get(f"/LiveTv/Programs/{short['Id']}", userId=alex_id)
            shown[short["Name"]] = pick(full, PROGRAMME) | {"Pictures": server.pictures_of(full, f"tv-{slug(short['Name'])}", "show"), "Minutes": full["RunTimeTicks"] // 600_000_000}
        if short.get("EpisodeTitle") and short["EpisodeTitle"] not in episodes:
            episodes.append(short["EpisodeTitle"])
    for name, programme in shown.items():
        programme["Minutes"] = programmes["minutes"][name]

    def named(path, **query):
        return [pick(item, ("Name", "Id", "Type")) for item in server.get(path, userId=alex_id, **query)["Items"]]

    used = {genre["Id"] for item in items for genre in item.get("GenreItems", [])}
    makers = {person["Id"] for item in items if item["Type"] == "Movie" for person in item.get("People", [])}
    for item in items:
        # The server also lists every composer as somebody who had a hand in their own songs.
        if item["Type"] in ("MusicAlbum", "Audio"):
            item.pop("People", None)
    library = {
        "server": {"Id": sign("server"), "ServerName": "Home", "Version": server.get("/System/Info/Public")["Version"], "ProductName": "Jellyfin Server", "StartupWizardCompleted": True},
        "people": people,
        "configuration": alex["Configuration"],
        "policy": alex["Policy"],
        "views": views,
        "items": items,
        "genres": [genre for genre in named("/Genres") if genre["Id"] in used],
        "musicGenres": [genre for genre in named("/MusicGenres") if genre["Id"] in used],
        "studios": named("/Studios"),
        "makers": [person for person in named("/Persons") if person["Id"] in makers],
        "channels": channels,
        "programmes": shown,
        "episodes": sorted(episodes),
        # Of a client that nobody has, so nobody has set anything there.
        "display": pick(server.get("/DisplayPreferences/usersettings", userId=alex_id, client="record"), ("SortBy", "PrimaryImageHeight", "PrimaryImageWidth", "CustomPrefs", "ScrollDirection", "ShowBackdrop", "SortOrder")),
        "cultures": [culture for culture in server.get("/Localization/Cultures") if culture["ThreeLetterISOLanguageName"] in PEOPLES_LANGUAGES],
    }
    text = json.dumps(library, ensure_ascii=False, indent=1)
    assert not re.search(r"/media/|/config|https?://|\b\d{1,3}(\.\d{1,3}){3}\b", text), "something of the server is left in it"
    (HERE / "library.json").write_text(text + "\n")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(pathlib.Path(sys.argv[1]).resolve(), json.loads(pathlib.Path(sys.argv[2]).read_text()))
