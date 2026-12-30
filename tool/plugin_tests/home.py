"""A single home request gives only titles that the caller can see."""
import subprocess
import uuid

from plugin_tests.limits import App, PASSWORD, expect


def check(jellyfin):
    folder = jellyfin.config / "home-films"
    folder.mkdir()
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error",
                    "-f", "lavfi", "-i", "color=s=64x36:r=1:d=600", "-c:v", "libx264", "/config/home-films/Island.mkv"], check=True)
    film = (folder / "Island.mkv").read_bytes()
    cuts = jellyfin.config / "home-cuts/Water (2020)"
    cuts.mkdir(parents=True)
    (cuts / "Water (2020) - Long.mkv").write_bytes(film)
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error",
                    "-i", "/config/home-films/Island.mkv", "-t", "420", "-c", "copy", "/config/home-cuts/Water (2020)/Water (2020) - Short.mkv"], check=True)
    season = jellyfin.config / "home-shows/Rain/Season 1"
    season.mkdir(parents=True)
    for index in range(1, 4):
        (season / f"Rain S01E{index:02}.mkv").write_bytes(film)
    folders = (("home-films", "Home films", "movies"), ("home-cuts", "Cuts", "movies"), ("home-shows", "Rain", "tvshows"))
    for directory, title, kind in folders:
        options = {"PathInfos": [{"Path": f"/config/{directory}"}],
                   "TypeOptions": [{"Type": item, "MetadataFetchers": [], "ImageFetchers": []} for item in ("Movie", "Series", "Season", "Episode")]}
        jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": options}, name=title, collectionType=kind, refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    name = "HomeReader"
    jellyfin.call("POST", "/Users/New", {"Name": name, "Password": PASSWORD})
    app = App(jellyfin, name, is_heard=False)
    path = "/everyfin/api/home/1"
    status, home = app.ask("GET", path)
    expect("reading home", status, 200)
    expect("complete library list", home.get("allLibraries"), True)
    status, views = app.ask("GET", "/UserViews")
    expect("reading libraries", status, 200)
    kinds = {"movies", "tvshows", "music", "boxsets", "playlists"}
    assert [(v["id"], v["name"], v["collectionType"].lower()) for v in home["libraries"]
            if v["collectionType"].lower() in kinds] == [
                (v["Id"], v["Name"], v["CollectionType"]) for v in views["Items"] if v.get("CollectionType") in kinds]
    films = next(row["items"] for row in home["rows"] if row["kind"] == "latest_in" and row["library"] == "Home films")
    assert 1 <= len(films) <= 20
    island = next(item for item in films if item["name"] == "Island")
    status, title = app.ask("GET", "/Items/" + island["id"])
    expect("a visible card", (status, title["Name"], island["type"]), (200, "Island", "Movie"))
    settings = "/DisplayPreferences/usersettings?client=emby&userId=" + app.id
    preferences = app.ask("GET", settings)[1]
    preferences["CustomPrefs"].update({f"homesection{i}": "none" for i in range(10)})
    expect("choosing no rows", app.ask("POST", settings, preferences)[0], 204)
    expect("no rows", app.ask("GET", path), (200, {"rows": [], "allLibraries": True, "libraries": home["libraries"]}))
    preferences["CustomPrefs"]["homesection0"] = "latestmedia"
    expect("choosing only new titles", app.ask("POST", settings, preferences)[0], 204)
    expect("the chosen library", "Home films" in [row["library"] for row in app.ask("GET", path)[1]["rows"]], True)
    policy = jellyfin.call("GET", f"/Users/{app.id}")["Policy"]
    libraries = {folder["Name"]: folder["ItemId"] for folder in jellyfin.call("GET", "/Library/VirtualFolders")}
    movies = [libraries["Home films"], libraries["Cuts"]]
    shows = libraries["Rain"]
    jellyfin.call("POST", f"/Users/{app.id}/Policy", policy | {"EnableAllFolders": False, "EnabledFolders": [*movies, shows]})
    preferences["CustomPrefs"].update(homesection0="resume", homesection1="nextup", homesection2="latestmedia")
    expect("choosing watching and latest", app.ask("POST", settings, preferences)[0], 204)
    compare_home(app, movies, shows, jellyfin.version)
    jellyfin.call("POST", f"/Users/{app.id}/Policy", policy | {"EnableAllFolders": False, "EnabledFolders": []})
    expect("no libraries", app.ask("GET", path), (200, {"rows": [], "allLibraries": True, "libraries": []}))

    jellyfin.call("DELETE", f"/Users/{app.id}")
    for directory, title, _ in folders:
        for sample in (jellyfin.config / directory).rglob("*.mkv"):
            sample.unlink()
        jellyfin.call("DELETE", "/Library/VirtualFolders", name=title, refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")


def compare_home(app, movies, shows, version):
    """The same person's shelves from the calls in core's Home and from the single answer."""
    def get(path):
        status, body = app.ask("GET", path)
        expect(path, status, 200)
        return body

    def mark(item, finished=False):
        data = {"PlaybackPositionTicks": 0 if finished else 1_800_000_000, "Played": finished, "PlayCount": 1, "LastPlayedDate": "2026-01-01T00:00:30Z"}
        expect("progress", app.ask("POST", f"/UserItems/{item}/UserData", data)[0], 200)

    def ids(items):
        return sorted(uuid.UUID(item["Id"]).hex for item in items)

    episodes = sorted(get("/Items?recursive=true&includeItemTypes=Episode")["Items"], key=lambda item: item["IndexNumber"])
    mark(episodes[0]["Id"], True)
    mark(episodes[2]["Id"])
    main, = ids(get("/Items?recursive=true&includeItemTypes=Movie&parentId=" + movies[1])["Items"])
    sources = get("/Items/" + main)["MediaSources"]
    other, = [item for item in ids(sources) if item != main]
    # Older servers have one position for the whole film.
    played = other if version.startswith("12") else main
    mark(played)
    upcoming = "/Shows/NextUp?enableResumable=false&limit=20&enableTotalRecordCount=false"
    expect("the series has a next episode", ids(get(upcoming)["Items"]), ids([episodes[1]]))
    config = get("/Users/Me")["Configuration"] | {"GroupedFolders": movies, "LatestItemsExcludes": [shows]}
    expect("two together and one left out", app.ask("POST", "/Users/Configuration", config)[0], 204)
    view, = [view for view in get("/UserViews")["Items"] if view.get("CollectionType") == "movies"]
    latest = ids(get("/Items/Latest?limit=20&parentId=" + view["Id"]))
    expect("films from both folders", len(latest), 2)
    resume = get("/UserItems/Resume?mediaTypes=Video&limit=20&enableTotalRecordCount=false")["Items"]
    following = get(upcoming)["Items"]
    rows = get("/everyfin/api/home/1")["rows"]
    found = [(row.get("library", row["kind"]), sorted(item["id"] for item in row["items"])) for row in rows]
    expect("core offers the file with progress", ids(resume), [played])
    expect("the series is left out", ids(following), [])
    # Home opens the main title, where the player selects this cut again.
    expect("Resume, Next up and New in", found, [("continue_watching", [main]), (view["Name"], latest)])
    card, = rows[0]["items"]
    expect("position on the cut in use", card["userData"]["playbackPositionTicks"], resume[0]["UserData"]["PlaybackPositionTicks"])
    expect("length of that cut", card["runTimeTicks"], resume[0]["RunTimeTicks"])
    if played != main:
        mark(main)
        expect("two positions still give one film", [item["id"] for item in get("/everyfin/api/home/1")["rows"][0]["items"]], [main])
    expect("leave out every library", app.ask("POST", "/Users/Configuration", config | {"LatestItemsExcludes": [*movies, shows, view["Id"]]})[0], 204)
    expect("nothing to show", get("/everyfin/api/home/1")["rows"], [])
