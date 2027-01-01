"""Subtitles that are ready before somebody asks for them: plugin/Everyfin/Subtitles. The feature "hurry" of the tests is there, so nothing
waits for minutes. The films are ten minutes long and nearly empty. Reading one takes a moment, or as long as the file "slow" says, and
ends in the middle while there is a file "broken"."""
import json, struct, subprocess, threading, time, urllib.error, urllib.request, uuid

LENGTH = 600
LONG_AGO = "2020-01-01T00:00:00.0000000Z"
AFTER_THE_END = LENGTH * 2
GOOD, OTHER = 1, 2  # The tracks, behind that of the picture.


def check(jellyfin):
    media = jellyfin.config / "media"
    slow, broken = jellyfin.config / "slow", jellyfin.config / "broken"

    def expect(what, found, expected):
        assert found == expected, f"{what}: expected {expected!r}, found {found!r}"

    def until(is_so, what, seconds=60):
        end = time.monotonic() + seconds
        while not is_so():
            assert time.monotonic() < end, f"Waited {seconds} seconds for this: {what}. The page says {state()!r}"
            time.sleep(0.1)

    def state():
        return jellyfin.call("GET", "/everyfin/api/settings")["features"]["subtitles"]["state"]

    def progress():
        return jellyfin.call("GET", "/everyfin/api/hurry/1/subtitles")

    def turn(is_on):
        expect("turning it on or off", jellyfin.call("POST", "/everyfin/api/settings/subtitles", {"isOn": is_on}), {"problem": None})

    def is_watched():
        return jellyfin.call("GET", "/everyfin/api/hurry/1/watching")["isSomebody"]

    def send(path, counts, method="GET"):
        """Asks Jellyfin for something while nobody watches, and says whether that is watching."""
        until(lambda: not is_watched(), "whoever was there has gone", 10)
        status, _, content = jellyfin.ask(path, method, Authorization=jellyfin.identity())
        expect(f"whether {path} counts", (status < 300, is_watched()), (True, counts))
        return content

    def film(path, *tracks, attachment=None):
        """Makes one with subtitles inside, or anew with others."""
        target = media / path
        target.parent.mkdir(parents=True, exist_ok=True)
        inputs, maps = [], ["-map", "0"]
        for at, track in enumerate(tracks, 1):
            (media / f"track{at}{track[0]}").write_bytes(track[1])
            inputs += ["-i", f"/config/media/track{at}{track[0]}"]
            maps += ["-map", str(at)]
        if attachment:
            (media / "font.ttf").write_bytes(attachment)
            maps += ["-attach", "/config/media/font.ttf", "-metadata:s:t", "mimetype=font/ttf"]
        subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                        "-f", "lavfi", "-i", f"color=s=64x36:r=1:d={LENGTH}", *inputs, *maps, "-c:v", "libx264", "-preset", "ultrafast", "-c:s", "copy",
                        "-t", str(LENGTH), f"/config/media/{path}"], check=True)

    def find():
        """The titles in here that Jellyfin has, and their IDs."""
        items = jellyfin.server.items("Movie", "Episode", fields="Path")["Items"]
        return {item["Name"].removesuffix(" (2020)"): item["Id"] for item in items if item["Path"].startswith("/config/media/")}

    def store(name):
        folder = str(uuid.UUID(ids[name]))
        return jellyfin.config / "data/subtitles" / folder[:2] / folder

    def there(name):
        """How large what Jellyfin has of each track is. Jellyfin 12 keeps a note beside each."""
        return {int(file.stem): file.stat().st_size for file in store(name).glob("*") if file.suffix != ".meta"}

    def readings(name):
        """How often Jellyfin has read the film for its subtitles."""
        return sum(name in line and "/data/subtitles/" in line and " -map " in line for line in jellyfin.log().splitlines())

    def ask(name, track, kind="srt"):
        """What an app gets that asks for subtitles: status and content."""
        request = urllib.request.Request(f"{jellyfin.server.url}/Videos/{ids[name]}/{ids[name]}/Subtitles/{track}/0/Stream.{kind}", headers={"Authorization": jellyfin.identity()})
        try:
            with urllib.request.urlopen(request, timeout=120) as answer:
                return answer.status, answer.read()
        except urllib.error.HTTPError as error:
            return error.code, b""

    def report(what, name, position=0, **more):
        stops = progress()["stops"] if what == "Playing/Stopped" else None
        jellyfin.call("POST", f"/Sessions/{what}", {"ItemId": ids[name], "MediaSourceId": ids[name], "PlaySessionId": "test", "PositionTicks": position * 10_000_000} | more)
        if stops is not None:
            until(lambda: progress()["stops"] > stops, "Jellyfin reports the end of playback")

    def is_read():
        """Whether an ffmpeg takes subtitles out right now."""
        found = subprocess.run(["docker", "exec", jellyfin.name, "sh", "-c", "cat /proc/[0-9]*/cmdline 2>/dev/null | tr '\\0' ' '"], text=True, stdout=subprocess.PIPE)
        return "-map 0:" in found.stdout

    def is_standing():
        """Whether that one stands still. None when there is none."""
        states = subprocess.run(["docker", "exec", jellyfin.name, "sh", "-c", "for one in /proc/[0-9]*; do grep -qz '^0:' $one/cmdline && cut -d' ' -f3 $one/stat; done 2>/dev/null"], text=True, stdout=subprocess.PIPE)
        return states.stdout.split()[0] == "T" if states.stdout else None

    def begin_anew(name):
        """Has it read a film again."""
        # Before that it may still be noting that the film is done, and would miss the files.
        until(lambda: state().startswith("Ready: 5 titles"), "all are ready")
        turn(False)
        for file in store(name).glob("*"):
            file.unlink()
        touch()
        turn(True)

    def begin_slowly(name, seconds):
        """The same, but it needs so long for that."""
        slow.write_text(str(LENGTH - seconds))
        begin_anew(name)
        until(lambda: is_read() and there(name), f"{name} is read")

    def touch():
        """Something has changed, so it looks again."""
        jellyfin.call("POST", f"/UserFavoriteItems/{ids['Old Film']}")

    def scan():
        jellyfin.server.run_tasks("RefreshLibrary")
        return find()

    # What there is: films that are begun, new and old, and a series of which the first episode was seen.
    turn(False)
    words = (".srt", make_words(LENGTH))
    films = {"Begun Film": [words, (".ass", make_styled(LENGTH))], "Quiet Film": [], "Old Film": [words], "New Film": [words]}
    for name, tracks in films.items():
        film(f"films/{name} (2020)/{name} (2020).mkv", *tracks, attachment=b"no real font" if name == "Begun Film" else None)
    for number in range(1, 7):
        film(f"series/Orbit (2020)/Season 1/Orbit S01E0{number}.mkv", words)
    asks_nobody = [{"Type": kind, "MetadataFetchers": [], "ImageFetchers": []} for kind in ("Movie", "Series", "Season", "Episode")]
    for kind, folder in ("movies", "films"), ("tvshows", "series"):
        jellyfin.call("POST", "/Library/VirtualFolders", {"LibraryOptions": {"PathInfos": [{"Path": f"/config/media/{folder}"}], "TypeOptions": asks_nobody}},
                      name=f"{folder} with subtitles", collectionType=kind, refreshLibrary="false")
    ids = scan()
    expect("the titles", len(ids), 10)
    me = jellyfin.call("GET", "/Users/Me")["Id"]
    for name, item in ids.items():
        if name != "New Film":
            jellyfin.call("POST", f"/Items/{item}", jellyfin.call("GET", f"/Items/{item}", userId=me) | {"DateCreated": LONG_AGO})
    first, *later = sorted(name for name in ids if "Film" not in name)
    jellyfin.call("POST", f"/UserPlayedItems/{ids[first]}")
    report("Playing", "Begun Film")
    report("Playing/Stopped", "Begun Film", LENGTH // 3)

    expect("what an app hears while it is off", jellyfin.call("GET", "/everyfin/api/about")["features"]["subtitles"], {"on": False, "v": [1]})
    expect("whether the queue waits for work while off", progress()["waiting"], False)
    expect("what is read while it is off", [name for name in ids if readings(name)], [])

    # Ready before somebody asks, and what is likely to be watched first is first.
    turn(True)
    expect("what an app hears", jellyfin.call("GET", "/everyfin/api/about")["features"]["subtitles"], {"on": True, "v": [1]})
    wanted = ["Begun Film", *later[:3], "New Film"]
    until(lambda: state().startswith("Ready: 5 titles"), "five titles are ready")
    order = [name for line in jellyfin.log().splitlines() if "/data/subtitles/" in line and " -map " in line for name in ids if get_file(name) in line]
    expect("what was read, in which order", order, wanted)
    until(lambda: not progress()["waiting"], "the queue is empty")
    expect("what was not wanted", [name for name in ids if name not in wanted and store(name).exists()], [])
    expect("its state", state(), "Ready: 5 titles, 1 MB.")
    for name in wanted:
        status, content = ask(name, GOOD)
        expect(f"{name}, asked for", (status, content.count(b" --> "), readings(name)), (200, LENGTH // 2 - 1, 1))
    expect("styled ones", (ask("Begun Film", OTHER, "ass")[0], readings("Begun Film")), (200, 1))
    folder = store("Begun Film").relative_to(jellyfin.config / "data/subtitles")
    fonts = subprocess.run(["docker", "exec", jellyfin.name, "cat", f"/config/data/attachments/{folder}/font.ttf"], stdout=subprocess.PIPE).stdout
    expect("the font of the styled ones", fonts, b"no real font")
    whole = there("New Film")

    # Somebody begins to watch, with a word and without one.
    begin_slowly("New Film", 30)
    copies = ["docker", "exec", "-d", jellyfin.name, "tail", "-f", f"/config/{next(store('New Film').glob('*.srt')).relative_to(jellyfin.config)}"]
    subprocess.run(copies, check=True)
    report("Playing", "Old Film")
    until(lambda: not is_read(), "it ends for whoever has pressed play", 3)
    until(lambda: there("New Film") == {}, "nothing is left of it", 1)
    expect("whether somebody else's process goes on", b" tail -f " in b" " + subprocess.check_output(["docker", "top", jellyfin.name]), True)
    until(lambda: progress()["loaded"], "the film has loaded")
    expect("what is read while somebody watches", (is_watched(), is_read()), (True, False))
    report("Playing/Stopped", "Old Film")
    until(is_read, "it begins anew", 10)
    status, headers, _ = jellyfin.ask(f"Videos/{ids['Old Film']}/stream?static=true", Range="bytes=0-99")
    expect("a film without a word", (status, headers["Content-Range"].split("/")[0], is_watched()), (206, "bytes 0-99", True))
    until(lambda: not is_read(), "it ends for whoever says nothing", 3)
    slow.unlink()
    until(lambda: there("New Film") == whole, "it is done in the end")

    # Whatever is part of a film counts, however it is sent, and nothing else does.
    old, ready, pieces = ids["Old Film"], ids["New Film"], f"MediaSourceId={ids['Old Film']}&DeviceId=pieces&PlaySessionId=pieces"
    playlist = send(f"Videos/{old}/main.m3u8?{pieces}&VideoCodec=h264&SegmentContainer=ts", counts=True).decode()
    piece = next(line for line in playlist.splitlines() if line and not line.startswith("#"))
    for path in f"Videos/{old}/{piece}", f"Videos/{old}/stream.mkv?static=true", f"Items/{old}/File", f"Items/{old}/Download", f"Videos/{ready}/{ready}/Subtitles/{GOOD}/0/Stream.srt":
        send(path, counts=True)
    send(f"Videos/ActiveEncodings?{pieces}", counts=False, method="DELETE")
    send(f"Videos/{old}/AdditionalParts", counts=False)

    # Whoever stops has stopped, but not somebody else with the same film who says nothing.
    report("Playing", "Old Film")
    jellyfin.ask(f"Videos/{old}/stream.mkv?static=true", Authorization=jellyfin.identity())
    report("Playing/Stopped", "Old Film")
    until(lambda: not is_watched(), "whoever has stopped watches no more", 1)
    jellyfin.ask(f"Videos/{old}/stream.mkv?static=true&DeviceId=tablet", Authorization=jellyfin.identity())
    report("Playing", "Old Film")
    report("Playing/Stopped", "Old Film")
    expect("whether somebody else goes on", is_watched(), True)

    # Whoever wants those that are being taken out gets them whole.
    begin_slowly("New Film", 6)
    status, content = ask("New Film", GOOD)
    expect("subtitles in the middle of it", (status, len(content)), (200, whole[GOOD]))
    until(lambda: not is_read(), "all is read", 30)
    expect("what is there of them", there("New Film"), whole)

    # The disk gives only half of the film, such as a share whose server is away for a moment. ffmpeg ends with 0 all the same.
    broken.touch()
    before = readings("New Film")
    begin_anew("New Film")
    until(lambda: readings("New Film") > before and "was not read to its end" in jellyfin.log(), "half of it is read")
    expect("what is left of the half", there("New Film"), {})
    broken.unlink()
    touch()
    until(lambda: there("New Film") == whole, "it is made once the disk is there again")

    # The server is killed in the middle.
    begin_slowly("New Film", 30)
    subprocess.run(["docker", "kill", jellyfin.name], check=True, stdout=subprocess.DEVNULL)
    half = there("New Film")
    assert half[GOOD] < whole[GOOD], f"Not in the middle: {half} of {whole}"
    slow.unlink()
    jellyfin.start_again(lambda: subprocess.run(["docker", "start", jellyfin.name], check=True, stdout=subprocess.DEVNULL))
    until(lambda: there("New Film") == whole, "it is made anew, and whole")
    expect("those, asked for", len(ask("New Film", GOOD)[1]), whole[GOOD])

    # The server is stopped in the middle.
    begin_slowly("New Film", 30)
    start = time.monotonic()
    subprocess.run(["docker", "stop", "-t", "20", jellyfin.name], check=True, stdout=subprocess.DEVNULL)
    expect("what is left when it ends", there("New Film"), {})
    assert time.monotonic() - start < 10, "It holds up the end of the server"
    slow.unlink()
    jellyfin.start_again(lambda: subprocess.run(["docker", "start", jellyfin.name], check=True, stdout=subprocess.DEVNULL))
    until(lambda: there("New Film") == whole, "it is made after the start")

    # One of the disks runs full in the middle: that of the fonts, which is small here.
    begin_slowly("New Film", 30)
    fill = ["docker", "exec", jellyfin.name, "sh", "-c"]
    subprocess.run([*fill, "head -c 300000000 /dev/zero > /config/data/attachments/fill"], check=True)
    until(lambda: not is_read(), "it ends for want of room", 5)
    slow.unlink()
    until(lambda: there("New Film") == {}, "nothing is left of it", 1)
    expect("what the page says", state().split(". ")[-1], "It goes on once 5 GB are free.")
    expect("whether the job still waits for room", progress()["waiting"], True)
    expect("what is read without room", is_read(), False)
    subprocess.run([*fill, "rm /config/data/attachments/fill"], check=True)
    until(lambda: there("New Film") == whole, "it goes on once there is room")

    # Tracks without a single line, of words and of pictures. Jellyfin alone reads the whole film again each time.
    late = (".srt", b"1\n%s --> %s\nLate\n\n" % (stamp(AFTER_THE_END), stamp(AFTER_THE_END + 1)))
    film("films/Empty Film (2020)/Empty Film (2020).mkv", words, late, (".sup", make_picture(1)), (".sup", make_picture(AFTER_THE_END)))
    ids = scan()
    until(lambda: state().startswith("Ready: 6 titles"), "the one with empty tracks is ready")
    before = readings("Empty Film")
    answers = [ask("Empty Film", *what) for what in ((1, "srt"), (2, "srt"), (2, "vtt"), (2, "js"), (3, "pgssub"), (4, "pgssub"))]
    expect("what an app gets", [status for status, _ in answers], [200] * 6)
    expect("the words of the good one, and of the empty one", (answers[0][1].count(b" --> "), json.loads(answers[3][1])["TrackEvents"][0]["Text"]), (LENGTH // 2 - 1, ""))
    expect("how often the film was read for that", readings("Empty Film") - before, 0)
    seen = progress()["seen"]
    touch()
    until(lambda: progress()["seen"] != seen and not progress()["waiting"], "the changed library has been checked")
    expect("how often it is read later", readings("Empty Film") - before, 0)

    # A file with subtitles is laid beside it, and Jellyfin gives all tracks inside another number. It would hand out the empty one for the good one.
    # The second one is a file as Jellyfin takes it apart by itself, but only when no track inside of the film is empty.
    beside = [media / f"films/Empty Film (2020)/Empty Film (2020).{ending}" for ending in ("de.srt", "en.mks")]
    beside[0].write_bytes(make_words(20))
    subprocess.run(["docker", "exec", jellyfin.name, "/usr/lib/jellyfin-ffmpeg/ffmpeg", "-loglevel", "error", "-i", "/config/media/track1.srt", "-c", "copy", "-f", "matroska",
                    f"/config/{beside[1].relative_to(jellyfin.config)}"], check=True)
    ids = scan()
    expect("the words of the good one, under its new number", ask("Empty Film", 3)[1].count(b" --> "), LENGTH // 2 - 1)
    until(lambda: state().startswith("Ready: 6 titles"), "it is ready with those beside it")
    expect("the words beside it", [ask("Empty Film", at)[1].count(b" --> ") for at in (0, 1)], [9, LENGTH // 2 - 1])
    for file in beside:
        file.unlink()
    ids = scan()
    expect("the words of the good one, under its old number", ask("Empty Film", 1)[1].count(b" --> "), LENGTH // 2 - 1)
    until(lambda: state().startswith("Ready: 6 titles"), "it is ready again")

    # The film is replaced by another one.
    film("films/New Film (2020)/New Film (2020).mkv", (".srt", make_words(LENGTH // 2)))
    ids = scan()
    until(lambda: 0 < there("New Film").get(GOOD, 0) < whole[GOOD], "those of the new one are ready")
    expect("those, asked for", ask("New Film", GOOD)[1].count(b" --> "), LENGTH // 4 - 1)

    # More than there is room for. What nobody wants any more goes, and nothing else does.
    jellyfin.call("POST", f"/UserPlayedItems/{ids[later[0]]}")
    until(lambda: there(later[3]), "the next episode but two is ready")
    assert there(later[0]), "What is not in the way stays"
    jellyfin.call("POST", "/everyfin/api/hurry/1/most", {"bytes": 1})
    jellyfin.call("POST", f"/UserPlayedItems/{ids[later[1]]}")
    until(lambda: not store(later[0]).exists() and not store(later[1]).exists(), "the oldest are gone")
    until(lambda: not progress()["waiting"], "there is no room for the next episode")
    expect("what is still wanted", ([bool(there(name)) for name in ("Begun Film", *later[2:4], "New Film")], there(later[4])), ([True] * 4, {}))
    jellyfin.call("POST", "/everyfin/api/hurry/1/most", {"bytes": 10_000_000_000})
    touch()
    until(lambda: there(later[4]), "it goes on once there is room")

    # The next episode, while somebody watches the one before it. All of these were seen already, so nothing else would make them ready.
    second, third = later[:2]
    ask(first, GOOD)
    slow.write_text(str(LENGTH - 30))
    # It is in there twice, and this is the second time.
    queue = {"NowPlayingQueue": [{"Id": ids[name], "PlaylistItemId": f"entry{at}"} for at, name in enumerate((first, later[3], first, second))], "PlaylistItemId": "entry2"}
    report("Playing", first, SubtitleStreamIndex=GOOD, **queue)
    expect("the subtitles for whoever has the film from elsewhere", ask(first, GOOD)[0], 200)
    until(lambda: progress()["loaded"], "the player has had time to load the episode")
    expect("what is read for them", (is_watched(), is_read(), there(second)), (True, False, {}))
    playing, is_over = [first], threading.Event()

    def load():
        """Their player takes a bit of the film every second."""
        while not is_over.wait(1):
            jellyfin.ask(f"Videos/{ids[playing[0]]}/stream.mkv?static=true", Range="bytes=0-99", Authorization=jellyfin.identity())

    loading = threading.Thread(target=load, daemon=True)
    loading.start()
    report("Playing/Progress", first, SubtitleStreamIndex=-1, **queue)
    until(lambda: progress().get("subtitles") is False and progress()["loaded"], "the episode goes out without subtitles")
    expect("what is read for whoever has no subtitles on", (is_watched(), is_read(), there(second)), (True, False, {}))
    report("Playing/Progress", first, SubtitleStreamIndex=GOOD, **queue)
    until(lambda: is_read() and there(second), "the next episode is read while they watch")
    # TrickleTests measures both intervals with its clock. Here the real ffmpeg must stop and go on.
    until(lambda: is_standing() is True, "the reader stands still")
    until(lambda: is_standing() is False, "the reader goes on")
    until(lambda: is_standing() is True, "the reader rests again")

    # Somebody else begins to watch, and goes again. Then they go on with that episode themselves, before its subtitles are there.
    jellyfin.ask(f"Videos/{old}/stream.mkv?static=true&DeviceId=tablet", Authorization=jellyfin.identity())
    until(lambda: not is_read(), "it ends for somebody else", 3)
    until(lambda: there(second) == {}, "nothing is left of it", 1)
    until(lambda: is_read() and there(second), "it begins anew once they are gone")
    playing[0] = second
    report("Playing", second, SubtitleStreamIndex=GOOD)
    until(lambda: there(second) == {}, "it ends when they go on", 3)
    slow.write_text(str(LENGTH - 5))
    until(lambda: there(third) == there(later[2]), "the one after that is ready")
    until(lambda: not is_read(), "that is all")
    before = readings(third)
    expect("whether they still watch", (is_watched(), there(second)), (True, {}))
    report("Playing", third, SubtitleStreamIndex=GOOD)
    status, content = ask(third, GOOD)
    expect("what they get when they go on", (status, content.count(b" --> "), readings(third) - before), (200, LENGTH // 2 - 1, 0))
    is_over.set()
    loading.join()
    report("Playing/Stopped", third)
    slow.unlink()
    # Which episode that is, and whether they still want the one that they passed over, is up to each Jellyfin.
    until(lambda: not progress()["waiting"], "what had to wait for them is ready, too")

    beside_subtitle_extract(jellyfin, ids, there, until, expect, readings, ask, turn, state)


def beside_subtitle_extract(jellyfin, ids, there, until, expect, readings, ask, turn, state):
    """Jellyfin's own plugin does the same for the whole library when somebody gives it a time. What one has done the other finds."""
    found = [package for package in jellyfin.call("GET", "/Packages") if package["name"] == "Subtitle Extract"]
    if not found:
        print(f"     {jellyfin.version}: not tried beside Subtitle Extract, because its catalogue does not answer")
        return
    turn(False)
    version = found[0]["versions"][0]["version"]
    jellyfin.call("POST", "/Packages/Installed/Subtitle%20Extract", assemblyGuid=found[0]["guid"], version=version)
    # Jellyfin 10.11.0 falls over when it is told to restart after it has looked through a library.
    jellyfin.restart_from_outside()
    before = {name: readings(name) for name in ids}
    (task,) = [task for task in jellyfin.call("GET", "/ScheduledTasks") if "xtract" in task["Name"] and "ubtitle" in task["Name"]]
    there_before = {name: there(name) for name in ids}
    expect("what is not ready", there_before["Old Film"], {})
    jellyfin.server.run_tasks(task["Key"])
    assert there("Old Film"), "Theirs has not done what is not ready"
    expect("what theirs has read of ours", [name for name in ids if there_before[name] and readings(name) > before[name]], [])
    for file in jellyfin.config.glob("data/everyfin/subtitles.json"):
        file.unlink()
    jellyfin.restart_from_outside()
    before = {name: readings(name) for name in ids}
    turn(True)
    until(lambda: state().startswith("Ready: 6 titles"), "ours has seen all of theirs")
    expect("what ours has read again", [name for name in ids if readings(name) > before[name]], [])


def get_file(name):
    return f"{name} (2020).mkv" if "Film" in name else f"{name}.mkv"


def stamp(second, mark=b","):
    return b"%02d:%02d:%02d%s000" % (second // 3600, second // 60 % 60, second % 60, mark)


def make_words(length):
    """A line every two seconds."""
    return b"".join(b"%d\n%s --> %s\nLine %d\n\n" % (at, stamp(at * 2), stamp(at * 2 + 1), at) for at in range(1, length // 2))


def make_styled(length):
    head = b"[Script Info]\nScriptType: v4.00+\n\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize\nStyle: Default,Arial,20\n\n[Events]\nFormat: Layer, Start, End, Style, Text\n"
    return head + b"".join(b"Dialogue: 0,%d:%02d:%02d.00,%d:%02d:%02d.00,Default,Line\n" % (*split(at), *split(at + 1)) for at in range(1, length, 2))


def split(second):
    return second // 3600, second // 60 % 60, second % 60


def make_picture(second):
    """Subtitles as on a disc, which say at this second that nothing is to be seen."""
    begin = struct.pack(">HHBHBBBB", 64, 36, 0x10, 0, 0x80, 0, 0, 0)
    return b"".join(b"PG" + struct.pack(">IIBH", second * 90000, 0, kind, len(content)) + content for kind, content in ((0x16, begin), (0x80, b"")))
