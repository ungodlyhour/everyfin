"""What the feature of the tests does in a real server: plugin/Everyfin.Tests/Features/Echo. Its settings and notes go through
everything that can happen to those of any feature, and are there again at the end."""
import io, json, stat, time, urllib.error, zipfile


def make_backup(jellyfin, tries=5):
    """Jellyfin gives up on it when one of its tasks writes down how it went just then."""
    for left in reversed(range(tries)):
        try:
            return jellyfin.call("POST", "/Backup/Create", {"Metadata": False, "Trickplay": False, "Subtitles": False, "Database": False})["Path"]
        except urllib.error.HTTPError as error:
            if not left:
                raise AssertionError(f"No backup: {error.read()}") from error
        time.sleep(2)


def check(jellyfin):
    settings, note = jellyfin.config / "config/everyfin.json", jellyfin.config / "data/everyfin/echo.json"

    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def say():
        return jellyfin.call("GET", "/everyfin/api/echo/1/word")

    def save(word):
        return jellyfin.call("POST", "/everyfin/api/settings/echo", {"word": word, "times": 2, "isLoud": False})

    expect("the first word", say(), {"state": "ready", "word": "Hello", "said": 0})
    expect("settings that make no sense", (save(" "), settings.exists()), ({"problem": "It needs a word."}, False))
    expect("settings", (save("Ahoy"), say()["word"]), ({"problem": None}, "Ahoy Ahoy"))
    expect("who can read them", stat.S_IMODE(settings.stat().st_mode), 0o600)
    expect("the feature for an app", jellyfin.call("GET", "/everyfin/api/about")["features"]["echo"], {"on": True, "word": "Ahoy", "v": [1]})

    # Jellyfin's own requests pass by it.
    asked = [jellyfin.ask("System/Info/Public", X_Echo=what)[0] for what in ("refuse", "look")]
    expect("a request that it refuses, and one that it looks at", asked, [403, 200])
    expect("its line on the page", jellyfin.call("GET", "/everyfin/api/settings")["features"]["echo"]["state"], "1 answers looked at.")

    # Somebody has an account, and later has not.
    person = jellyfin.call("POST", "/Users/New", {"Name": "kim", "Password": "only-for-this-test"})["Id"]
    expect("a person", jellyfin.call("GET", f"/everyfin/api/echo/1/people/{person}"), {"state": "known"})
    of_kim = jellyfin.config / f"data/everyfin/people/{person}/echo.json"
    of_kim.parent.mkdir(parents=True)
    of_kim.write_text('{"times": 7}')
    jellyfin.call("POST", "/everyfin/api/echo/1/said", {"times": 3})
    jellyfin.call("DELETE", f"/Users/{person}")
    backup = make_backup(jellyfin)
    with zipfile.ZipFile(jellyfin.config / backup.removeprefix("/config/")) as inside:
        ours = [name for name in inside.namelist() if "everyfin" in name.lower()]
        expect("the backup", (ours, json.load(io.TextIOWrapper(inside.open(ours[0])))["echo"]["word"]), (["Config/everyfin.json"], "Ahoy"))
    jellyfin.restart()
    expect("after a restart", say(), {"state": "ready", "word": "Ahoy Ahoy", "said": 3})
    expect("what it wrote when it was told to stop", json.loads(note.read_text()), {"times": 1})
    expect("the notes of somebody who is gone", of_kim.parent.exists(), False)

    # As the button on the page does it.
    (jellyfin.cache / "everyfin/films").mkdir(parents=True)
    expect("deleting everything", jellyfin.call("DELETE", "/everyfin/api/settings"), {"problem": None})
    left = [path for path in jellyfin.files() if "plugins" not in path]
    expect("what is left", (left, jellyfin.call("GET", "/everyfin/api/about")["features"]["echo"]["on"]), ([], False))
    jellyfin.restart()
    left = [path for path in jellyfin.files() if "plugins" not in path]
    expect("after the next start", (left, say()), ([], {"state": "ready", "word": "Hello", "said": 0}))

    # Jellyfin starts again by itself when it brings back a backup.
    jellyfin.start_again(lambda: jellyfin.call("POST", "/Backup/Restore", {"ArchiveFileName": backup.rsplit("/", 1)[1]}))
    expect("what a backup brings back", (say()["word"], stat.S_IMODE(settings.stat().st_mode)), ("Ahoy Ahoy", 0o600))

    # What the plugin is updated and taken off with.
    save("Again")
    jellyfin.call("POST", "/everyfin/api/echo/1/said", {"times": 1})
    (jellyfin.cache / "everyfin/films").mkdir(parents=True)
