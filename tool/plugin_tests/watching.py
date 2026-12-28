"""What every app sees after someone takes a title out of Continue watching or Next up."""
import json, secrets, subprocess, time, urllib.request, uuid


def check(jellyfin):
    media = jellyfin.config / "watching"
    # Asked for everything, Jellyfin 12 also names seasons and series that somebody is in the middle of.
    resume, next_up = "/UserItems/Resume?mediaTypes=Video", "/Shows/NextUp"
    settings = "/everyfin/api/settings/watching"

    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def ask(path, method="GET", body=None):
        request = urllib.request.Request(jellyfin.server.url + path, method=method, headers={"Authorization": header, "Content-Type": "application/json"},
                                         data=None if body is None else json.dumps(body).encode())
        with urllib.request.urlopen(request, timeout=60) as answer:
            content = answer.read()
        return json.loads(content) if content else None

    def play(title):
        facts = {"ItemId": title, "MediaSourceId": title, "PlaySessionId": uuid.uuid4().hex}
        ask("/Sessions/Playing", "POST", facts)
        ask("/Sessions/Playing/Stopped", "POST", facts | {"PositionTicks": 300 * 10_000_000})

    def change(title, remove=True, changed=True):
        answer = ask(f"/everyfin/api/watching/1/removed/{title}?userId={admin}", "PUT" if remove else "DELETE")
        expect("what the app hears", answer, {"state": "removed" if remove else "restored", "changed": changed})

    def row(path, *expected):
        page = ask(path)
        expect(path, (sorted(item["Id"] for item in page["Items"]), page["TotalRecordCount"]), (sorted(expected), len(expected)))

    def until_back(title):
        # Jellyfin tells plugins on another thread.
        for _ in range(100):
            if any(item["Id"] == title for item in ask(resume)["Items"]):
                return
        raise AssertionError(f"{title} did not come back")

    def position(title):
        data = ask(f"/Items/{title}?userId={person}")["UserData"]
        return data.get("PlaybackPositionTicks", 0), data["Played"]

    # A film left halfway and a series with the first episode seen.
    film = media / "films/Along (2020)/Along (2020).mkv"
    film.parent.mkdir(parents=True)
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi",
                    "-i", "color=s=64x36:r=1:d=600", "-c:v", "libx264", "-preset", "ultrafast", "/config/watching/films/Along (2020)/Along (2020).mkv"], check=True)
    versions = ["East (2020)", "West (2020)"]
    for name in versions:
        copy = media / "films" / name / f"{name}.mkv"
        copy.parent.mkdir(parents=True)
        copy.write_bytes(film.read_bytes())
    season = media / "series/Away/Season 1"
    season.mkdir(parents=True)
    for number in (1, 2):
        (season / f"Away S01E0{number}.mkv").write_bytes(film.read_bytes())
    options = [{"Type": kind, "MetadataFetchers": [], "ImageFetchers": []} for kind in ("Movie", "Series", "Season", "Episode")]
    for folder, kind in (("films", "movies"), ("series", "tvshows")):
        jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": {"PathInfos": [{"Path": f"/config/watching/{folder}"}], "TypeOptions": options}},
                      name=f"watching {folder}", collectionType=kind, refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    files = {item["Path"].split("/")[-1]: item for item in jellyfin.server.items("Movie", "Episode", fields="Path")["Items"] if item["Path"].startswith("/config/watching/")}
    movie = files[film.name]["Id"]
    first, second = [files[f"Away S01E0{number}.mkv"]["Id"] for number in (1, 2)]
    series = files["Away S01E01.mkv"]["SeriesId"]
    admin = jellyfin.call("GET", "/Users/Me")["Id"]
    password = secrets.token_urlsafe(9)
    person = jellyfin.call("POST", "/Users/New", {"Name": "watcher", "Password": password})["Id"]
    header = 'MediaBrowser Client="plugin-test", Device="Screen", DeviceId="watching", Version="1"'
    token = ask("/Users/AuthenticateByName", "POST", {"Username": "watcher", "Pw": password})["AccessToken"]
    header += f', Token="{token}"'
    legacy = f"/Users/{person}/Items/Resume?mediaTypes=Video"
    library = f"/Items?userId={person}&recursive=true&includeItemTypes=Movie&filters=IsResumable&sortBy=DatePlayed&sortOrder=Descending"
    old_library = f"/Users/{person}/Items?Recursive=true&IncludeItemTypes=Movie&Filters=IsResumable&SortBy=DatePlayed&SortOrder=Descending"
    browsing = library.replace("DatePlayed", "SortName")
    expect("offered", ask("/everyfin/api/about")["features"]["watching"], {"on": True, "v": [1]})
    play(movie)
    ask(f"/UserPlayedItems/{first}?userId={person}", "POST")
    jellyfin.call("POST", f"/UserPlayedItems/{first}", userId=admin)
    row(resume, movie)
    row(legacy, movie)
    row(next_up, second)
    before = position(movie), position(first), position(second)
    expect("film still to finish", before[0], (300 * 10_000_000, False))
    row(library, movie)
    change(movie)
    change(movie, changed=False)
    row(library)
    row(old_library)
    row(browsing, movie)
    change(second)
    row(resume)
    row(legacy)
    row(next_up)
    row(f"{next_up}?seriesId={series}", second)
    for who in (admin, person):
        items = jellyfin.call("GET", next_up, userId=who)["Items"]
        expect("whose list the administrator asks for", any(item["Id"] == second for item in items), who == admin)
    expect("places and watched marks", (position(movie), position(first), position(second)), before)
    change(second, False)
    change(second, False, changed=False)
    row(next_up, second)
    change(series)
    row(next_up)
    jellyfin.restart()
    ask("/everyfin/api/about")
    row(resume)
    row(next_up)
    jellyfin.call("POST", settings, {"isOn": False})
    row(resume, movie)
    row(next_up, second)
    jellyfin.call("POST", settings, {"isOn": True})
    row(resume)
    play(second)
    until_back(second)
    row(resume, second)
    change(second)
    row(resume)
    play(movie)
    until_back(movie)
    row(resume, movie)
    change(second, False)
    row(resume, movie, second)

    # Whichever Jellyfin puts first, the other takes its place and never comes again on the next page.
    front, back = [item["Id"] for item in ask(resume)["Items"]]
    change(front)
    row(resume + "&limit=1", back)
    last = ask(resume + "&startIndex=1&limit=1")
    expect("end of the filtered list", (last["StartIndex"], last["TotalRecordCount"], last["Items"]), (1, 1, []))
    change(front, False)
    change(movie)
    # Jellyfin 10.11.0 tells everybody half a second later what somebody has watched, and falls over when that is gone by then.
    time.sleep(1)
    jellyfin.call("DELETE", f"/Items/{movie}")
    note = jellyfin.config / "data/everyfin/people" / uuid.UUID(person).hex / "watching.json"

    def until_empty(what):
        for _ in range(100):
            if json.loads(note.read_text()) == []:
                return
            ask(resume)
        expect(what, json.loads(note.read_text()), [])

    until_empty("the deleted film is forgotten")
    jellyfin.call("DELETE", f"/Items/{series}")

    # Keep both IDs from before the merge. Only one may be listed afterwards.
    cuts = [files[f"{name}.mkv"]["Id"] for name in versions]
    jellyfin.call("POST", "/Videos/MergeVersions", ids=",".join(cuts))
    main = next(item["Id"] for item in jellyfin.server.items("Movie")["Items"] if item["Id"] in cuts)
    other = next(cut for cut in cuts if cut != main)
    change(other)
    play(main)
    until_empty("playing the main version brings the other back")
    change(other, False, changed=False)
    jellyfin.call("DELETE", f"/Videos/{main}/AlternateSources")
    for cut in cuts:
        jellyfin.call("DELETE", f"/Items/{cut}")
    for folder in ("films", "series"):
        jellyfin.call("DELETE", "/Library/VirtualFolders", name=f"watching {folder}", refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    jellyfin.call("DELETE", f"/Users/{person}")
