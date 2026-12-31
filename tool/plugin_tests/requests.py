"""Requests in a real server, with a real Seerr of its own beside it: for an administrator, somebody with tags, somebody with an age limit,
somebody whom Seerr does not know, and somebody who does not get them. Seerr asks TMDB about titles, so this needs the internet."""
import concurrent.futures, http.client, json, secrets, shutil, subprocess, time
from test_plugin_in_jellyfin import wait_until

SEERR = "ghcr.io/seerr-team/seerr:v3.5.2"
API = "/everyfin/api/requests/1"
METROPOLIS, NOSFERATU = 19, 653
VERSIONS, PARTS = 11, 13


def ask(address, method, path, content=None, **headers):
    """Status and content, from whatever answers at this address."""
    connection = http.client.HTTPConnection(address, timeout=60)
    headers = {name.replace("_", "-"): value for name, value in headers.items()} | {"Content-Type": "application/json"}
    connection.request(method, path, None if content is None else json.dumps(content), headers)
    with connection.getresponse() as answer:
        said, kind = answer.read(), answer.headers["Content-Type"] or ""
        return answer.status, json.loads(said) if said and "json" in kind else said


def expect(what, found, expected):
    assert found == expected, f"{what}: expected {expected!r}, found {found!r}"


class Seerr:
    def __init__(self, jellyfin):
        self.jellyfin, self.name, self.cookie = jellyfin, f"{jellyfin.name}-seerr", ""
        subprocess.run(["docker", "run", "-d", "--name", self.name, "-p", "127.0.0.1::5055", "-v", "/app/config", SEERR], check=True, stdout=subprocess.DEVNULL)

    def find(self, container):
        """The address that a container has for the others."""
        return subprocess.check_output(["docker", "inspect", "-f", "{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}", container], text=True).strip()

    def call(self, method, path, content=None):
        """As the administrator."""
        status, said = ask(self.address, method, f"/api/v1/{path}", content, X_API_Key=self.key)
        assert status < 300, f"{method} {path}: {status} {said}"
        return said

    def wait(self):
        """Docker gives it other addresses at each start."""
        self.address = subprocess.check_output(["docker", "port", self.name, "5055"], text=True).strip()
        self.inside = f"http://{self.find(self.name)}:5055"
        for _ in range(120):
            try:
                if ask(self.address, "GET", "/api/v1/status")[0] == 200:
                    return
            except OSError:
                pass
            time.sleep(1)
        raise AssertionError("Seerr does not start")

    def set_up(self, password):
        self.wait()
        connection = http.client.HTTPConnection(self.address, timeout=60)
        host = {"hostname": self.find(self.jellyfin.name), "port": 8096, "useSsl": False, "urlBase": "", "serverType": 2, "email": "tester@example.org"}
        connection.request("POST", "/api/v1/auth/jellyfin", json.dumps({"username": "keeper", "password": password} | host), {"Content-Type": "application/json"})
        with connection.getresponse() as answer:
            # It keeps the session before it has said everything.
            said = answer.read()
            assert answer.status == 200, said
            session = {"Cookie": answer.headers["Set-Cookie"].split(";")[0]}
        expect("the end of Seerr's own setup", ask(self.address, "POST", "/api/v1/settings/initialize", **session)[0], 200)
        self.key = ask(self.address, "GET", "/api/v1/settings/main", **session)[1]["apiKey"]

    def people(self):
        return [person["displayName"] for person in self.call("GET", "user?take=50")["results"]]


def share_film(jellyfin, seerr, number, tag):
    """A film with this number at TMDB in a library of its own, with a tag, and known to Seerr as well. Returns its ID."""
    name = f"A film [tmdbid-{number}]"
    (jellyfin.config / "films" / name).mkdir(parents=True)
    # Seerr takes no film without a picture in it.
    picture = ["-loglevel", "error", "-f", "lavfi", "-i", "color=s=320x180:d=1", "-pix_fmt", "yuv420p"]
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", *picture, f"/config/films/{name}/{name}.mp4"], check=True)
    options = {"PathInfos": [{"Path": "/config/films"}], "EnableInternetProviders": False}
    jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": options}, name="Films", collectionType="movies", refreshLibrary="false")
    jellyfin.server.run_tasks("RefreshLibrary")
    (film,) = jellyfin.call("GET", "/Items", recursive="true", includeItemTypes="Movie")["Items"]
    jellyfin.call("POST", f"/Items/{film['Id']}", jellyfin.call("GET", f"/Items/{film['Id']}") | {"Tags": [tag]})
    seerr.call("POST", "settings/jellyfin/library/sync")
    for library in seerr.call("GET", "settings/jellyfin/library"):
        seerr.call("PUT", f"settings/jellyfin/library/{library['id']}", {"enabled": True})
    # It may say that it is through before it has begun, or have looked too early, so what counts is whether it knows the film.
    for _ in range(60):
        if not seerr.call("GET", "settings/jellyfin/sync")["running"]:
            seerr.call("POST", "settings/jellyfin/sync", {"start": True})
        time.sleep(1)
        if (seerr.call("GET", f"movie/{number}").get("mediaInfo") or {}).get("jellyfinMediaId") == film["Id"]:
            return film["Id"]
    raise AssertionError("Seerr does not find the film in the library")


def add_versions(jellyfin):
    """Two versions of one film and two parts of another. The next library scan picks up both."""
    for film, labels in ((VERSIONS, (" - 1080p", " - 4K")), (PARTS, (" cd1", " cd2"))):
        name = f"Film [tmdbid-{film}]"
        (jellyfin.config / "films" / name).mkdir()
        for label, size in zip(labels, ("1920x1080", "3840x2160")):
            picture = ["-loglevel", "error", "-f", "lavfi", "-i", f"color=s={size}:r=1:d=1", "-pix_fmt", "yuv420p"]
            subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", *picture, f"/config/films/{name}/{name}{label}.mp4"], check=True)


def check_versions(jellyfin, seerr, say):
    """Seerr needs a default 4K server in its settings. It never has to ask it for anything."""
    setting = seerr.call("POST", "settings/radarr", {
        "name": "4K", "hostname": "127.0.0.1", "port": 7878, "apiKey": secrets.token_hex(16), "useSsl": False,
        "activeProfileId": 1, "activeProfileName": "4K", "activeDirectory": "/movies", "minimumAvailability": "released", "is4k": True, "isDefault": True,
    })
    expect("a separate 4K server", seerr.call("GET", "settings/public")["movie4kEnabled"], True)
    films = jellyfin.call("GET", "/Items", recursive="true", includeItemTypes="Movie", fields="ProviderIds,MediaSources")["Items"]

    def film(number):
        (item,) = [item for item in films if item["ProviderIds"].get("Tmdb") == str(number)]
        return item

    versions = film(VERSIONS)["MediaSources"]
    ids = {stream["Width"]: source["Id"] for source in versions for stream in source["MediaStreams"] if stream["Type"] == "Video"}
    expect("widths of the two versions", sorted(ids), [1920, 3840])
    parts = film(PARTS)["Id"]
    expect("a second part", len(jellyfin.call("GET", f"/Videos/{parts}/AdditionalParts")["Items"]), 1)
    copies = say("anna", f"/api/v1/movie/{VERSIONS}")[1]["mediaInfo"]
    expect("the two versions", (copies.get("status"), copies.get("jellyfinMediaId"), copies.get("status4k"), copies.get("jellyfinMediaId4k")),
           (5, ids[1920], 5, ids[3840]))
    split = say("anna", f"/api/v1/movie/{PARTS}")[1]["mediaInfo"]
    expect("a second part is no 4K version", (split["status"], split["jellyfinMediaId"], split.get("status4k", 1), split.get("jellyfinMediaId4k")), (5, parts, 1, None))
    seerr.call("DELETE", f"settings/radarr/{setting['id']}")


def check_series(jellyfin, say):
    """A scan completes the first season. Another removes its whole folder, leaving the series in place."""
    shows = jellyfin.config / "shows"
    season = shows / "Another name [tmdbid-1396]" / "Season 01"
    season.mkdir(parents=True)
    clip = next((jellyfin.config / "films").rglob("*.mp4"))
    first = season / "Another name S01E01.mp4"
    rest = season / "Another name S01E02-E07.mp4"
    shutil.copyfile(clip, first)
    options = {"PathInfos": [{"Path": "/config/shows"}], "EnableInternetProviders": False}
    jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": options}, name="Series", collectionType="tvshows", refreshLibrary="false")

    def episodes():
        return jellyfin.call("GET", "/Items", recursive="true", includeItemTypes="Episode")["Items"]

    def scan(files):
        """10.11.0 sometimes writes an episode down again while it takes it away. Its next scan finds out."""
        def is_right():
            jellyfin.server.run_tasks("RefreshLibrary")
            return len(episodes()) == files

        wait_until(is_right, f"{files} episodes in Jellyfin")

    def standing():
        status, title = say("anna", "/api/v1/tv/1396")
        expect("asking for the series", status, 200)
        here = title.get("mediaInfo") or {}
        seasons = {s["seasonNumber"]: s["status"] for s in here.get("seasons", []) if s["status"] in (4, 5)}
        return here.get("jellyfinMediaId"), here.get("status"), seasons

    def until_standing(expected, what):
        """Says what each of the two knows when it never comes to that."""
        numbers = ("SeriesId", "ParentIndexNumber", "IndexNumber", "IndexNumberEnd")
        wait_until(lambda: standing() == expected, what, lambda: (standing(), [{name: one.get(name) for name in numbers} for one in episodes()]))

    scan(1)
    (series,) = jellyfin.call("GET", "/Items", recursive="true", includeItemTypes="Series")["Items"]
    until_standing((series["Id"], 4, {1: 4}), "one episode of the first season")
    second = season.parent / "Season 02"
    second.mkdir()
    shutil.copyfile(clip, second / "Another name S02E01.mp4")
    shutil.copyfile(clip, rest)
    scan(3)
    until_standing((series["Id"], 4, {1: 5, 2: 4}), "all seven episodes of the first season")
    shutil.rmtree(season)
    scan(1)
    until_standing((series["Id"], 4, {2: 4}), "only the second season left")
    shutil.rmtree(second)
    scan(0)
    until_standing((None, None, {}), "no playable episode")


def check(jellyfin):
    seerr = Seerr(jellyfin)
    try:
        check_with(jellyfin, seerr)
    finally:
        subprocess.run(["docker", "rm", "-fv", seerr.name], stdout=subprocess.DEVNULL)


def check_with(jellyfin, seerr):
    password, tokens, ids = secrets.token_urlsafe(9), {}, {}

    def add(name, **policy):
        account = jellyfin.call("POST", "/Users/New", {"Name": name, "Password": password})
        ids[name] = account["Id"]
        jellyfin.call("POST", f"/Users/{account['Id']}/Policy", account["Policy"] | policy)
        identity = f'MediaBrowser Client="plugin-test", Device="{name}", DeviceId="{name}", Version="1"'
        tokens[name] = ask(jellyfin.address, "POST", f"{jellyfin.base}/Users/AuthenticateByName", {"Username": name, "Pw": password}, Authorization=identity)[1]["AccessToken"]

    def say(name, path, method="GET", content=None, **headers):
        return ask(jellyfin.address, method, f"{jellyfin.base}{API}{path}", content, Authorization=f'MediaBrowser Token="{tokens[name]}"', **headers)

    def request(name, film, **more):
        return say(name, "/api/v1/request", "POST", {"mediaType": "movie", "mediaId": film, "is4k": False} | more)

    def about(name):
        said = ask(jellyfin.address, "GET", f"{jellyfin.base}/everyfin/api/about", Authorization=f'MediaBrowser Token="{tokens[name]}"')[1]
        return said["features"]["requests"]["on"], said["features"]["requests"]["state"]

    def save(**settings):
        return jellyfin.call("POST", "/everyfin/api/settings/requests", {"address": seerr.inside, "key": seerr.key, "without": []} | settings)["problem"]

    def test(**settings):
        result = jellyfin.call("POST", "/everyfin/api/settings/requests/test", {"address": seerr.inside, "key": seerr.key, "without": []} | settings)
        assert seerr.key not in json.dumps(result), "The test shows the key"
        return result

    def on_page():
        return jellyfin.call("GET", "/everyfin/api/settings")["features"]["requests"]

    add("keeper", IsAdministrator=True)
    add("anna", BlockedTags=["ben"], AllowedTags=["anna"])
    add("ben")
    add("junior", MaxParentalRating=6)
    add("strict", BlockUnratedItems=["Movie"])
    seerr.set_up(password)
    expect("before it is set up", (about("anna"), say("anna", ""), say("anna", "/api/v1/auth/me")), ((False, "off"), (200, {"state": "off"}), (404, {"state": "off"})))

    # What the page says when something is wrong.
    path = f"{jellyfin.base}/everyfin/api/settings/requests/test"
    expect("testing without signing in", ask(jellyfin.address, "POST", path, {})[0], 401)
    expect("testing as anna", ask(jellyfin.address, "POST", path, {}, Authorization=f'MediaBrowser Token="{tokens["anna"]}"')[0], 403)
    works = "It works. This is Seerr 3.5.2, and it knows 1 person."
    before = on_page()
    expect("not connected yet", before["state"], "Not connected.")
    expect("testing before saving", test(), {"answer": works + " Save changes to use it.", "problem": None})
    expect("a wrong key when testing", test(key="nonsense"), {"answer": None, "problem": "Seerr does not take this key."})
    expect("nothing has changed", on_page(), before)
    expect("a wrong key", save(key="nonsense"), "Seerr does not take this key.")
    expect("this Jellyfin in place of Seerr", save(address="http://127.0.0.1:8096"), "There is no Seerr at http://127.0.0.1:8096.")
    expect("an address where nobody is", save(address="http://127.0.0.1:1"), "Nobody answers at http://127.0.0.1:1.")
    expect("the address of one of its pages", save(address=f"{seerr.inside}/settings/main"), None)
    expect("the address and the line on the page", (on_page()["settings"]["address"], on_page()["state"]), (seerr.inside, "Connected."))
    assert seerr.key not in json.dumps(on_page()), "The page shows the key"
    expect("testing with the saved key", test(key=""), {"answer": works, "problem": None})
    expect("another address", test(address="http://127.0.0.1:8096", key="")["problem"], "It needs the key of the Seerr at this address.")

    # Who asks.
    expect("whom Seerr knows", seerr.people(), ["keeper"])
    for child in ("junior", "strict"):
        expect(child, (about(child), say(child, ""), request(child, METROPOLIS)), ((False, "not_for_you"), (200, {"state": "not_for_you"}), (403, {"state": "not_for_you"})))
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        numbers = {said["id"] for status, said in pool.map(lambda _: say("anna", "/api/v1/auth/me"), range(8))}
    expect("somebody new who asks eight times at once", (len(numbers), sorted(seerr.people())), (1, ["anna", "keeper"]))
    me = say("anna", "/api/v1/auth/me", X_API_User="1", X_API_Key=seerr.key)[1]
    expect("who anna is, whatever her app says", (me["id"], sorted(me)), (numbers.pop(), ["displayName", "id", "jellyfinUserId", "permissions"]))
    settings = seerr.call("GET", "settings/main")
    seerr.call("POST", "settings/main", {"newPlexLogin": False})
    expect("ben, while Seerr takes nobody new", (about("ben"), say("ben", ""), say("ben", "/api/v1/auth/me"), "ben" in seerr.people()), ((True, "on"), (200, {"state": "unknown_there"}), (403, {"state": "unknown_there"}), False))
    seerr.call("POST", "settings/main", {"newPlexLogin": settings["newPlexLogin"]})
    # That he is unknown counts for 15 seconds.
    time.sleep(16)
    expect("ben, once it does", say("ben", ""), (200, {"state": "on"}))
    expect("how many Seerr knows now", test(key="")["answer"], "It works. This is Seerr 3.5.2, and it knows 3 people.")

    # Seerr asks Jellyfin about whoever is new, with a key that somebody may delete there.
    add("nora")
    jellyfin.call("DELETE", f"/Auth/Keys/{seerr.call('GET', 'settings/jellyfin')['apiKey']}")
    expect("nora, while Seerr cannot ask Jellyfin", (say("nora", ""), say("nora", "/api/v1/auth/me")), ((200, {"state": "unreachable"}), (424, {"state": "unreachable"})))
    expect("ben meanwhile, and the page", (say("ben", ""), on_page()["state"]), ((200, {"state": "on"}), "Seerr could not add somebody who is new there. Its log says why."))
    jellyfin.call("POST", "/Auth/Keys", app="Seerr")
    keys = [key["AccessToken"] for key in jellyfin.call("GET", "/Auth/Keys")["Items"] if key["AppName"] == "Seerr"]
    seerr.call("POST", "settings/jellyfin", {"apiKey": keys[-1]})
    expect("saving again", (save(key=""), on_page()["state"], say("nora", "")), (None, "Connected.", (200, {"state": "on"})))

    # What they hear and what they may do.
    status, made = request("ben", METROPOLIS, userId=1)
    expect("a request", (status, made["requestedBy"]["displayName"], made["media"]["tmdbId"]), (201, "ben", METROPOLIS))
    expect("the same again", request("anna", METROPOLIS)[0], 409)
    others = {name: say(name, f"/api/v1/movie/{METROPOLIS}")[1]["mediaInfo"]["requests"] for name in ("anna", "ben", "keeper")}
    expect("who asked for it", {name: [one.get("requestedBy", {}).get("displayName") for one in found] for name, found in others.items()}, {"anna": [None], "ben": ["ben"], "keeper": ["ben"]})
    assert "@" not in json.dumps(others) and "ben" not in json.dumps(others["anna"]), others
    path = f"/api/v1/request/{made['id']}"
    expect("what is not for anna to decide", [say("anna", path + step, method)[0] for step, method in (("/approve", "POST"), ("", "DELETE"))], [403, 403])
    expect("nothing but what is on the list", [say("keeper", f"/api/v1/{other}")[0] for other in ("user", "settings/main", "settings/jellyfin/users", "movie/../user", "movie%2F..%2Fuser")], [404] * 5)
    expect("a film that does not exist", say("anna", "/api/v1/movie/999999999"), (424, {"state": "failed"}))
    expect("keeper decides", say("keeper", path + "/decline", "POST")[1]["status"], 3)
    expect("that ben was refused", [len(say(name, f"/api/v1/movie/{METROPOLIS}")[1]["mediaInfo"]["requests"]) for name in ("anna", "ben")], [0, 1])
    expect("taking it back", say("keeper", path, "DELETE"), (204, b""))

    poster = say("anna", f"/api/v1/movie/{NOSFERATU}")[1]["posterPath"]
    status, picture = say("anna", f"/picture/w185{poster}")
    expect("a picture", (status, picture[:3], say("junior", f"/picture/w185{poster}")[0]), (200, b"\xff\xd8\xff", 403))

    # What is there, but kept from anna by its tag. Seerr knows nothing of tags.
    film = share_film(jellyfin, seerr, NOSFERATU, "ben")
    expect("who has the film in Jellyfin", [ask(jellyfin.address, "GET", f"{jellyfin.base}/Items/{film}", Authorization=f'MediaBrowser Token="{tokens[name]}"')[0] for name in ("anna", "ben")], [404, 200])
    expect("ben, who asks for it all the same", request("ben", NOSFERATU)[0], 201)
    there = {name: say(name, f"/api/v1/movie/{NOSFERATU}")[1]["mediaInfo"] for name in ("anna", "ben")}
    expect("that it is there", [(media["status"], media["jellyfinMediaId"]) for media in there.values()], [(5, film)] * 2)
    expect("who asked for it", [[one.get("requestedBy", {}).get("displayName") for one in media["requests"]] for media in there.values()], [[None], ["ben"]])

    # Seerr 3.5.2 can change the kind of server without signing in to Plex. Give it a library different from this one.
    seerr.call("DELETE", f"media/{there['ben']['id']}")
    seerr.call("POST", "settings/main", {"mediaServerType": 1})
    expect("Seerr now uses Plex", seerr.call("GET", "settings/public")["mediaServerType"], 1)
    everyone = {person["name"]: person["id"] for person in on_page()["settings"]["people"]}
    details = test(key="")["details"]
    choices = {person["name"]: person["account"] for person in details["users"]}
    expect("who can be chosen", sorted(choices), ["anna", "ben", "keeper", "nora"])
    expect("mail for the dashboard", next(person["email"] for person in details["users"] if person["name"] == "keeper"), "tester@example.org")
    expect("saving before matching", save(key=""), None)
    assert "Plex" in on_page()["state"]
    add("newcomer")
    expect("no automatic sign-in", (say("ben", ""), say("newcomer", ""), sorted(seerr.people())),
           ((200, {"state": "unknown_there"}), (200, {"state": "unknown_there"}), sorted(choices)))
    matching = details["matching"] | {"choices": {everyone[name]: choices["ben"] for name in ("anna", "nora", "junior", "ben")}}
    expect("two people share, one left out and one too young", save(key="", matching=matching, without=[everyone["ben"]]), None)
    expect("the two left out", [say(name, "") for name in ("ben", "junior")], [(200, {"state": "not_for_you"})] * 2)
    expect("what the app needs to connect", say("anna", "/api/v1/settings/public")[1]["mediaServerType"], 2)
    number = choices["ben"]["id"]
    for name in ("anna", "nora"):
        expect("who they are", say(name, "/api/v1/auth/me"), (200, {"id": number, "permissions": 32}))
        expect("their allowance", say(name, f"/api/v1/user/{number}/quota")[0], 200)
    add_versions(jellyfin)
    check_series(jellyfin, say)
    check_versions(jellyfin, seerr, say)
    expect("a film only in Jellyfin", say("anna", f"/api/v1/movie/{NOSFERATU}")[1]["mediaInfo"]["jellyfinMediaId"], film)
    status, made = request("nora", 603, userId=1)
    expect("asking as ben", (status, made["requestedBy"]), (201, {"id": number}))
    seerr.call("POST", f"media/{made['media']['id']}/available", {"is4k": False})
    plex = seerr.call("GET", "movie/603")["mediaInfo"]
    expect("only in Plex", (plex["status"], plex.get("jellyfinMediaId")), (5, None))
    here = say("anna", "/api/v1/movie/603")[1]["mediaInfo"]
    expect("what Seerr says for deciding", (here["seerrStatus"], here["seerrStatus4k"]), (plex["status"], plex["status4k"]))
    expect("what the other person sees", (here["status"], here["requests"][0]["status"], here["requests"][0]["requestedBy"]), (1, 2, {"id": number}))
    listed = say("anna", f"/api/v1/user/{number}/requests")[1]["results"]
    assert not any(word in json.dumps(listed) for word in ("displayName", "email", "username", "plexUsername")), "The app got a name or mail address"
    expect("how it stands in their list", next(one["media"]["status"] for one in listed if one["id"] == made["id"]), 1)
    jellyfin.restart_from_outside()
    expect("still matched", say("anna", ""), (200, {"state": "on"}))
    seerr.call("POST", "settings/main", {"mediaServerType": 3})
    expect("it now belongs to Emby", say("anna", ""), (200, {"state": "unknown_there"}))
    emby = test(key="")["details"]["matching"]
    expect("no matches carried over", emby["choices"], {})
    emby["choices"][everyone["anna"]] = choices["nora"]
    subprocess.run(["docker", "stop", seerr.name], check=True, stdout=subprocess.DEVNULL)
    expect("saving for Emby while away", save(key="", matching=emby), None)
    expect("saved for Emby", on_page()["settings"]["matching"], emby)
    subprocess.run(["docker", "start", seerr.name], check=True, stdout=subprocess.DEVNULL)
    seerr.wait()
    # Docker may have given its address to somebody else meanwhile.
    expect("back again", save(matching=emby | {"address": seerr.inside}), None)
    expect("matched again", say("anna", "/api/v1/auth/me")[1]["id"], choices["nora"]["id"])
    seerr.call("DELETE", f"user/{choices['nora']['id']}")
    expect("an account that has gone", request("anna", METROPOLIS), (403, {"state": "unknown_there"}))
    seerr.call("POST", "settings/main", {"mediaServerType": 2})
    expect("this Jellyfin again", (save(key=""), on_page()["settings"]["matching"], say("ben", "")), (None, None, (200, {"state": "on"})))

    # Its protection against foreign pages, which counts from its next start.
    seerr.call("POST", "settings/network", seerr.call("GET", "settings/network") | {"csrfProtection": True})
    subprocess.run(["docker", "stop", seerr.name], check=True, stdout=subprocess.DEVNULL)
    expect("while Seerr is off", (say("anna", "/api/v1/auth/me"), say("ben", "")), ((424, {"state": "unreachable"}), (200, {"state": "unreachable"})))
    everybody = {person["name"]: person["id"] for person in on_page()["settings"]["people"]}
    expect("who does not get it, set while Seerr is off", save(key="", without=[everybody["anna"], everybody["keeper"]]), None)
    expect("those", [about(name) for name in ("anna", "keeper", "ben")], [(False, "not_for_you"), (True, "not_for_you"), (True, "on")])
    subprocess.run(["docker", "start", seerr.name], check=True, stdout=subprocess.DEVNULL)
    seerr.wait()
    expect("the settings", save(without=[everybody["anna"]]), None)
    straight = {"X-API-Key": seerr.key, "X-API-User": "1"}
    expect("a change without proof", ask(seerr.address, "POST", "/api/v1/request", {"mediaType": "movie", "mediaId": METROPOLIS}, **straight)[1], {"message": "invalid csrf token"})
    expect("a request with it", (request("ben", METROPOLIS)[0], request("anna", NOSFERATU)[0]), (201, 403))

    # Jellyfin 10.11.0 falls over when it is told to restart after it has looked through a library.
    jellyfin.restart_from_outside()
    expect("after a restart", (say("ben", ""), say("anna", ""), on_page()["state"]), ((200, {"state": "on"}), (200, {"state": "not_for_you"}), "Connected."))
    for name in ids:
        jellyfin.call("DELETE", f"/Users/{ids[name]}")
    expect("who is left on the page", [person["name"] for person in on_page()["settings"]["people"]], ["tester"])
