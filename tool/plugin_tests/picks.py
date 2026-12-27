"""What people who watch together are proposed: plugin/Everyfin/Picks. Four of them have accounts with other ages, tags and libraries, and the films
are ten minutes or an hour long and nearly empty. Whoever is in front of the device is signed in there, as the app does it."""
import json, secrets, subprocess, time, urllib.error, urllib.request, uuid

DEVICE = "living-room"
MINUTE = 600_000_000  # In the ticks that Jellyfin counts in.
LENGTH = 10  # Nobody goes on with what is shorter than five minutes.
HALF = LENGTH // 2


def check(jellyfin):
    media, password, people = jellyfin.config / "family", secrets.token_urlsafe(9), {}

    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def add(name, **policy):
        account = jellyfin.call("POST", "/Users/New", {"Name": name, "Password": password})
        limit(account["Id"], **policy)
        header = f'MediaBrowser Client="plugin-test", Device="{DEVICE}", DeviceId="{DEVICE}", Version="1"'
        token = send("/Users/AuthenticateByName", header, "POST", {"Username": name, "Pw": password})["AccessToken"]
        people[name] = account["Id"], f'{header}, Token="{token}"'

    def limit(person, **policy):
        jellyfin.call("POST", f"/Users/{person}/Policy", jellyfin.call("GET", f"/Users/{person}")["Policy"] | policy)

    def send(path, header, method="GET", content=None):
        request = urllib.request.Request(jellyfin.server.url + path, method=method, headers={"Authorization": header, "Content-Type": "application/json"},
                                         data=None if content is None else json.dumps(content).encode())
        with urllib.request.urlopen(request, timeout=60) as answer:
            said = answer.read()
        return json.loads(said) if said else None

    def ask(name, path, method="GET", content=None):
        return send(path, people[name][1], method, content)

    def pick(name, path="", method="GET", content=None):
        return ask(name, f"/everyfin/api/picks/1{path}", method, content)

    def gather(first, *others):
        """Each comes in with their own sign-in."""
        round = pick(first, method="POST")["id"]
        for name in others:
            pick(name, f"/{round}/people", "POST")
        return round

    def choose(round, kind="film", who="anna", more=""):
        """The titles that they are proposed, by name."""
        found, at = {}, 0
        while at is not None:
            said = pick(who, f"/{round}/titles?kind={kind}&from={at}{more}")
            for title in said["titles"]:
                expect(f"{names[title['id']]}, once more", found.get(names[title["id"]]), None)
                found[names[title["id"]]] = title
            at = said["next"]
        return found

    def film(path, minutes, picture=True, **facts):
        """Makes one with a picture beside it and with what is known of it."""
        target = media / f"{path}.mkv"
        target.parent.mkdir(parents=True, exist_ok=True)
        source = made.setdefault(minutes, target)
        if source is target:
            subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "lavfi", "-i", f"color=s=64x36:r=1:d={minutes * 60}",
                            "-c:v", "libx264", "-preset", "ultrafast", f"/config/family/{path}.mkv", "-frames:v", "1", "-update", "1", "/config/family/poster.jpg"], check=True)
        else:
            target.write_bytes(source.read_bytes())
        describe(target.with_suffix(".nfo"), "episodedetails" if "Season" in path else "movie", **facts)
        if picture and "Season" not in path:
            (target.parent / "poster.jpg").write_bytes((media / "poster.jpg").read_bytes())

    def series(name, *episodes, **facts):
        for number, more in enumerate(episodes, 1):
            film(f"series/{name}/Season 1/{name} S01E0{number}", LENGTH, title=f"{name} {number}", **more)
        film(f"series/{name}/Season 0/{name} S00E01", LENGTH, title=f"{name} special")
        describe(media / f"series/{name}/tvshow.nfo", "tvshow", title=name, **facts)
        (media / f"series/{name}/poster.jpg").write_bytes((media / "poster.jpg").read_bytes())

    def describe(file, kind, **facts):
        file.write_text(f"<{kind}>{''.join(f'<{key}>{value}</{key}>' for key, value in facts.items())}</{kind}>")

    def scan():
        jellyfin.server.run_tasks("RefreshLibrary")
        items = [item for name in ("tester", *people) for item in get(name, "Movie,Series,Episode")]
        return {item["Id"]: item["Name"] for item in items}

    def get(name, kinds):
        header = jellyfin.identity() if name == "tester" else people[name][1]
        return send(f"/Items?recursive=true&includeItemTypes={kinds}", header)["Items"]

    def play(name, title, minutes, version=None):
        """Plays it for so many minutes and stops, as a player says it."""
        facts = {"ItemId": title, "MediaSourceId": version or title, "PlaySessionId": "test"}
        ask(name, "/Sessions/Playing", "POST", facts)
        sessions = [session for session in jellyfin.call("GET", "/Sessions") if session["DeviceId"] == DEVICE and session.get("NowPlayingItem")]
        expect("who is in Jellyfin's session", [(session["UserId"], session["AdditionalUsers"]) for session in sessions], [(people[name][0], [])])
        ask(name, "/Sessions/Playing/Stopped", "POST", facts | {"PositionTicks": minutes * MINUTE})

    def has_seen(name, title):
        return ask(name, f"/Items/{title}?userId={people[name][0]}")["UserData"]["Played"]

    def until_seen(name, title):
        for _ in range(50):
            if has_seen(name, title):
                return
            time.sleep(0.1)
        raise AssertionError(f"{names[title]} does not count for {name}")

    # What there is, in two libraries of films and one of series.
    made = {}
    for name, more in {"For All": {"mpaa": "PG", "rating": 7, "genre": "Crime"}, "Grown Up": {"mpaa": "R"}, "Scary": {"mpaa": "G", "tag": "scary"}, "Seen": {"mpaa": "G", "genre": "Crime"},
                       "Begun": {"mpaa": "G"}, "Bare": {"mpaa": "G"}}.items():
        film(f"films/{name} (2020)/{name} (2020)", LENGTH, picture=name != "Bare", title=name, **more)
    film("films/Long (2020)/Long (2020)", 60, title="Long", mpaa="G")
    film("films/Brief (2020)/Brief (2020)", 4, title="Brief", mpaa="G")
    film("films/Cut (2020)/Cut (2020)", 60, title="Cut", mpaa="G")
    film("films/Cut (2020)/Cut (2020) - Cinema", LENGTH, title="Cut", mpaa="G")
    for version in "Bright", "Dark":
        film(f"films/Twice (2020)/Twice (2020) - {version}", LENGTH, title="Twice", mpaa="G")
    film("attic/Elsewhere (2020)/Elsewhere (2020)", LENGTH, title="Elsewhere", mpaa="G")
    film("films/Merged (2020)/Merged (2020)", 60, title="Merged", mpaa="G")
    film("attic/Merged Small (2020)/Merged Small (2020)", LENGTH, title="Merged", mpaa="G")
    series("Fresh", {}, {}, mpaa="TV-G", genre="Crime")
    series("Half Seen", {}, {}, mpaa="TV-G", genre="Crime")
    series("Tried", {}, {}, mpaa="TV-G")
    series("Hard Start", {"mpaa": "TV-MA"}, {"mpaa": "TV-G"}, mpaa="TV-G")
    asks_nobody = [{"Type": kind, "MetadataFetchers": [], "ImageFetchers": []} for kind in ("Movie", "Series", "Season", "Episode")]
    shelves = {"films": "movies", "attic": "movies", "series": "tvshows"}
    for folder, kind in shelves.items():
        jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": {"PathInfos": [{"Path": f"/config/family/{folder}"}], "TypeOptions": asks_nobody}}, name=f"family {folder}",
                      collectionType=kind, refreshLibrary="false")
    names = scan()
    open_to = [shelf["ItemId"] for shelf in jellyfin.call("GET", "/Library/VirtualFolders") if shelf["Name"] in ("family films", "family series")]

    # Anna may see everything, Ben two of the libraries, Kim what is for ten years and not scary, and Lea only what is tagged.
    add("anna")
    add("ben", EnableAllFolders=False, EnabledFolders=open_to)
    add("kim", MaxParentalRating=10, BlockedTags=["scary"])
    add("lea", AllowedTags=["scary"])
    names |= scan()
    find = {}
    for item, name in names.items():
        find.setdefault(name, []).append(item)
    merged = [item["Id"] for item in jellyfin.server.items("Movie", searchTerm="Merged")["Items"]]
    expect("the two files of a film in two libraries", len(merged), 2)
    jellyfin.call("POST", "/Videos/MergeVersions", ids=",".join(merged))
    names |= {item: "Merged" for item in merged}

    ask("ben", f"/UserPlayedItems/{find['Seen'][0]}?userId={people['ben'][0]}", "POST")
    ask("anna", f"/UserPlayedItems/{find['Seen'][0]}?userId={people['anna'][0]}", "POST")
    ask("ben", f"/UserPlayedItems/{find['Half Seen 2'][0]}?userId={people['ben'][0]}", "POST")
    play("kim", find["Begun"][0], HALF)
    play("kim", find["Tried 1"][0], HALF)

    def compare(what, who, film_names, series_names):
        round = gather(*who)
        expect(f"films for {what}", sorted(choose(round, who=who[0])), sorted(film_names))
        found = choose(round, "series", who[0])
        expect(f"series for {what}", sorted(found), sorted(series_names))
        expect(f"where they begin, for {what}", [names[title["start"]] for title in found.values()], [f"{name} 1" for name in found])
        return round

    expect("what an app hears", ask("kim", "/everyfin/api/about")["features"]["picks"], {"on": True, "v": [1]})
    both = {"For All", "Long", "Brief", "Cut", "Twice", "Merged"}
    compare("Anna alone", ["anna"], both | {"Grown Up", "Scary", "Begun", "Elsewhere"}, ["Fresh", "Half Seen", "Tried", "Hard Start"])
    compare("Anna and Ben", ["anna", "ben"], both | {"Grown Up", "Scary", "Begun"}, ["Fresh", "Tried", "Hard Start"])
    compare("Kim and Anna", ["kim", "anna"], both | {"Seen", "Elsewhere"} - {"Seen"}, ["Fresh", "Half Seen"])
    compare("Lea and Ben", ["lea", "ben"], ["Scary"], [])
    compare("Lea and Kim", ["lea", "kim"], [], [])
    round = compare("Anna, Ben and Kim", ["anna", "ben", "kim"], both, ["Fresh"])
    expect("somebody who is not among them", pick("lea", f"/{round}/titles?kind=film"), {"state": "gone"})
    short = choose(round, more="&minutes=15")
    expect("what is short enough", sorted(short), sorted(both - {"Long", "Merged"}))
    expect("the one version of a film that is", (short["Cut"]["versions"], len(choose(round)["Cut"]["versions"])), ([short["Cut"]["start"]], 2))
    found = choose(round)
    expect("why", (found["For All"]["why"], found["Long"]["why"]), ({"genre": None, "rating": 7}, {"genre": None, "rating": None}))
    expect("why, for two who have seen the same", choose(gather("anna", "ben"))["For All"]["why"], {"genre": "Crime", "rating": 7})

    # Every file of it that all of them may see, and no other.
    expect("the files of a film in two versions", len(found["Twice"]["versions"]), 2)
    expect("those of one that also lies where Ben may not look", len(found["Merged"]["versions"]), 1)
    without_ben = gather("anna", "kim")
    expect("the same, without Ben", len(choose(without_ben)["Merged"]["versions"]), 2)
    small = choose(without_ben, more="&minutes=15")["Merged"]
    expect("the one that is short enough of these two", ([small["start"]], small["versions"] == found["Merged"]["versions"]), (small["versions"], False))

    # Whoever has seen one of the versions has seen the film.
    ask("kim", f"/UserPlayedItems/{found['Twice']['versions'][1]}?userId={people['kim'][0]}", "POST")
    expect("a film that Kim has seen in its other version", "Twice" in choose(round), False)

    # Something changes between what they were shown and "Play".
    limit(people["kim"][0], MaxParentalRating=1)
    expect("a film that is not for Kim any more", pick("anna", f"/{round}/play", "POST", {"title": found["For All"]["id"]}), {"state": "not_for_you"})
    limit(people["kim"][0], MaxParentalRating=10)
    expect("one that they were not shown", pick("anna", f"/{round}/play", "POST", {"title": find["Seen"][0]}), {"state": "not_for_you"})

    # Seen to its end, it counts for all of them, and for nobody else.
    title = found["For All"]["id"]
    expect("playing it", pick("anna", f"/{round}/play", "POST", {"title": title}), {"state": "ready", "start": title, "versions": [title]})
    play("anna", title, HALF)
    time.sleep(1)
    expect("half of it", [has_seen(name, title) for name in ("anna", "ben", "kim")], [False] * 3)
    play("anna", title, LENGTH)
    for name in "anna", "ben", "kim":
        until_seen(name, title)
    expect("who was not there", jellyfin.call("GET", f"/Items/{title}", userId=jellyfin.call("GET", "/Users/Me")["Id"])["UserData"]["Played"], False)
    expect("the next choice", "For All" in choose(gather("anna", "ben", "kim")), False)

    # The next episode comes by itself, and does not count for the others. The one before it does.
    fresh = choose(round, "series")["Fresh"]
    start = pick("ben", f"/{round}/play", "POST", {"title": fresh["id"]})["start"]
    expect("the episode that starts", names[start], "Fresh 1")
    play("ben", start, LENGTH)
    play("ben", find["Fresh 2"][0], LENGTH)
    for name in "anna", "ben", "kim":
        until_seen(name, start)
    time.sleep(1)
    expect("the next episode", [has_seen(name, find["Fresh 2"][0]) for name in ("anna", "ben", "kim")], [False, True, False])

    # Kim may watch for half an hour today, and what Anna plays for both of them takes from it.
    def set_limits(zone="", **minutes):
        limits = {str(uuid.UUID(people[name][0])): {"minutes": much} for name, much in minutes.items()}
        expect("setting limits", jellyfin.call("POST", "/everyfin/api/settings/limits", {"zone": zone, "people": limits}), {"problem": None})

    evening = gather("anna", "kim")
    expect("what nobody has begun", sorted(choose(evening)), ["Brief", "Cut", "Elsewhere", "Long", "Merged"])
    set_limits("Europe/Berlin", kim=30)
    fits = choose(evening)
    expect("what is short enough for Kim's day", sorted(fits), ["Brief", "Cut", "Elsewhere", "Merged"])
    facts = {"ItemId": pick("anna", f"/{evening}/play", "POST", {"title": fits["Elsewhere"]["id"]})["start"], "PlaySessionId": "test"}
    ask("anna", "/Sessions/Playing", "POST", facts)
    time.sleep(2)
    ask("anna", "/Sessions/Playing/Progress", "POST", facts | {"PositionTicks": MINUTE})
    time.sleep(2)
    expect("whether it takes some of Kim's time", 1780 < ask("kim", "/everyfin/api/limits/1/me")["left"] < 1800, True)
    ask("anna", "/Sessions/Playing/Stopped", "POST", facts | {"PositionTicks": MINUTE})
    set_limits()

    # Jellyfin says of what is shorter than five minutes that it was seen, wherever somebody stops.
    brief = found["Brief"]["id"]
    pick("anna", f"/{round}/play", "POST", {"title": brief})
    play("anna", brief, 2)
    until_seen("anna", brief)
    time.sleep(1)
    expect("the first half of a short film", [has_seen(name, brief) for name in ("ben", "kim")], [False] * 2)
    play("anna", brief, 4)
    for name in "ben", "kim":
        until_seen(name, brief)

    # The version that lies where Ben may not look is not what they watch together, although the player names the same film.
    start, attic = found["Merged"]["start"], next(item for item in merged if item not in found["Merged"]["versions"])
    pick("anna", f"/{round}/play", "POST", {"title": found["Merged"]["id"]})
    play("anna", start, 60, version=attic)
    time.sleep(1)
    expect("a version that is not for Ben", [has_seen(name, start) for name in ("ben", "kim")], [False] * 2)

    # Whoever leaves has no part in what is playing.
    choose(round, more="&minutes=15")
    cut = pick("anna", f"/{round}/play", "POST", {"title": short["Cut"]["id"]})
    expect("the version that starts", (cut["start"], cut["versions"]), (short["Cut"]["start"], [short["Cut"]["start"]]))
    pick("kim", f"/{round}/people", "DELETE")
    play("anna", cut["start"], LENGTH)
    for name in "anna", "ben":
        until_seen(name, cut["start"])
    time.sleep(1)
    expect("a film that Kim has not stayed for", has_seen("kim", cut["start"]), False)
    pick("kim", f"/{round}/people", "POST")

    # Another film ends it, also when this one never began. In 10.11 each version is noted by itself, for whoever plays it and for the others alike.
    long = found["Long"]["id"]
    pick("anna", f"/{round}/play", "POST", {"title": long})
    play("anna", find["Seen"][0], LENGTH)
    time.sleep(11)
    play("anna", long, 60)
    until_seen("anna", long)
    time.sleep(1)
    expect("a film that Anna has seen alone in the end", [has_seen(name, long) for name in ("ben", "kim")], [False] * 2)

    # Nothing of this is left for whatever is tried next. Jellyfin 10.11 keeps titles whose library goes, so they go first, and other versions
    # of a film show only once the first one is gone.
    while items := jellyfin.server.items("Movie", "Series", "Episode")["Items"]:
        jellyfin.call("DELETE", f"/Items/{items[0].get('SeriesId') or items[0]['Id']}")
    for folder in shelves:
        jellyfin.call("DELETE", "/Library/VirtualFolders", name=f"family {folder}", refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    for person, _ in people.values():
        jellyfin.call("DELETE", f"/Users/{person}")
    subprocess.run(["rm", "-rf", str(media)], check=True)
