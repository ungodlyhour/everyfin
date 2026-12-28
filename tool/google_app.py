#!/usr/bin/env python3
"""google_app.py <what>   Sends the app for Android to the tests at Google Play, and its page in the shop. It never puts anything into the
shop for everybody: only the owner of the account does that, in the Play Console.

  look                   How far each test is.
  send <bundle> <test>   Puts everyfin.aab into a test, which is internal or the name of a closed one. The first closed one is called alpha.
  move <number> <test>   Puts a bundle into another test that Google has already.
  testers <group> <test> Lets everybody in a Google Group, which is an address, into a closed test, beside the groups that are in it.
  listing <pictures>     The texts of docs/google_play, and the pictures of that folder.
  safety <form>          The answers about data. The form is the file that the Play Console exports.

GOOGLE_PLAY_KEY in the environment is the whole file of the service account. It is never a word of the command line. docs/design.md says
which rights it has. Whatever goes wrong, nothing is half done: Google takes all changes of a run at once or none of them."""
import base64, contextlib, csv, hashlib, http.client, io, json, os, pathlib, re, struct, subprocess, sys, tempfile, time
import urllib.error, urllib.parse, urllib.request

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import describe_release

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEXTS = ROOT / "docs/google_play"
NAME = "org.everyfin"
LANGUAGE = "en-GB"
API = "https://androidpublisher.googleapis.com"
APP = f"/androidpublisher/v3/applications/{NAME}"
DOOR = "https://oauth2.googleapis.com/token"
RIGHT = "https://www.googleapis.com/auth/androidpublisher"
# In seconds. Google wants two minutes of patience for a bundle at the least, and a longer pause after each failure.
PATIENCE = 5 * 60
PAUSES = (1, 2, 4, 8, 16)
TOKEN_LIFETIME = 60 * 60
# Google takes a file in pieces that are multiples of 256 KB. Of what breaks off, one piece is sent again.
PIECE = 8 * 1024 * 1024

# Everybody can get these two, so they are never touched. A name with a colon is a track for one kind of device, which can never be undone.
FOR_EVERYBODY = ("production", "beta")
# The first is what Google answers, and the second what its documents say: https://developers.google.com/android-publisher/tracks
INTERNAL = ("internal", "qa")
CLOSED = "alpha"

# In letters: https://support.google.com/googleplay/android-developer/answer/9859152
LIMITS = {"title": 30, "short": 80, "full": 4000}
FIELDS = {"title": "title", "short": "shortDescription", "full": "fullDescription"}
# What Google calls each kind of picture, and where it is. https://support.google.com/googleplay/android-developer/answer/9866151
SINGLE = {"icon": ("icon.png", (512, 512)), "featureGraphic": ("feature-graphic.png", (1024, 500)), "tvBanner": ("tv-banner.png", (1280, 720))}
# How many there have to be, and how long the sides may be.
SCREENS = {
    "phoneScreenshots": ("phone", 2, (320, 3840)),
    "sevenInchScreenshots": ("tablet-7", 1, (1080, 7680)),
    "tenInchScreenshots": ("tablet-10", 1, (1080, 7680)),
    "tvScreenshots": ("android-tv", 1, (320, 3840)),
}
MOST_SCREENS = 8
LONGEST_SCREEN = 2.3  # Times as long as it is wide.
LARGEST = {"icon": 1024 * 1024}
LARGEST_OTHER = 8 * 1024 * 1024
RGB, RGBA = 2, 6

SAFETY = TEXTS / "data_safety.csv"


class Refused(Exception):
    """Google has answered, and does not want to."""

    def __init__(self, code, words):
        super().__init__(words)
        self.code, self.words = code, words


class Away(Exception):
    """There was no answer, or half of one."""


def fail(reason):
    sys.exit(f"{'::error::' if os.environ.get('GITHUB_ACTIONS') else ''}{reason}")


def warn(words):
    print(f"{'::warning::' if os.environ.get('GITHUB_ACTIONS') else ''}{words}", flush=True)


def encode(content):
    return base64.urlsafe_b64encode(content).rstrip(b"=")


def sign(text, key):
    # The key goes in by a pipe, so that no file has it. The text is no secret.
    with tempfile.NamedTemporaryFile() as file:
        file.write(text)
        file.flush()
        done = subprocess.run(["openssl", "dgst", "-sha256", "-sign", "/dev/stdin", file.name], input=key.encode(), capture_output=True)
    if done.returncode:
        fail("The key in GOOGLE_PLAY_KEY is damaged. It has to be the whole file, as Google gave it out.")
    return done.stdout


def read_answer(content):
    try:
        return json.loads(content)
    except ValueError:
        raise Away("what came cannot be read") from None


def get_checksum(file):
    with file.open("rb") as content:
        return hashlib.file_digest(content, "sha256").hexdigest()


class Stay(urllib.request.HTTPRedirectHandler):
    """Goes nowhere else with the token. Google also answers with a code for "moved" when it has a part of a file."""

    def redirect_request(self, *_):
        return None


def read_refusal(error):
    with error:
        content = error.read()
    try:
        said = json.loads(content)
        reason = said["error"]
        words = f"{reason} ({said.get('error_description', '')})" if isinstance(reason, str) else str(reason["message"])
    except (ValueError, KeyError, TypeError):
        words = "nothing that can be read"
    return Refused(error.code, " ".join(words.split()))


class Google:
    def __init__(self):
        try:
            key = json.loads(os.environ.get("GOOGLE_PLAY_KEY", ""))
            self.who, self.key, self.key_id = str(key["client_email"]), str(key["private_key"]), str(key["private_key_id"])
        except (ValueError, KeyError, TypeError):
            fail("GOOGLE_PLAY_KEY has to be the whole file of the service account, as Google gave it out. docs/design.md says where it comes from.")
        self.line = urllib.request.build_opener(Stay)
        self.token, self.end = None, 0

    def send(self, method, address, content=None, headers={}):
        request = urllib.request.Request(address, content, headers, method=method)
        try:
            with self.line.open(request, timeout=PATIENCE) as answer:
                return answer.headers, answer.read()
        except urllib.error.HTTPError:
            raise
        except (OSError, http.client.HTTPException) as error:
            raise Away(str(error)) from None

    def insist(self, *words, pauses=None):
        """Asks again when nobody answers, or Google has trouble of its own. For what does no harm when it is asked twice."""
        for pause in (*(PAUSES if pauses is None else pauses), None):
            try:
                return self.send(*words)
            except urllib.error.HTTPError as error:
                refusal = read_refusal(error)
                if refusal.code < 500 and refusal.code != 429:
                    raise refusal from None
                trouble = Away(f"{refusal.code}, {refusal.words}")
            except Away as error:
                trouble = error
            if pause is None:
                raise trouble
            time.sleep(pause)

    def let_in(self):
        """https://developers.google.com/identity/protocols/oauth2/service-account#httprest"""
        now = int(time.time())
        if now > self.end - PATIENCE * 2:
            header = {"alg": "RS256", "typ": "JWT", "kid": self.key_id}
            facts = {"iss": self.who, "scope": RIGHT, "aud": DOOR, "iat": now, "exp": now + TOKEN_LIFETIME}
            text = b".".join(encode(json.dumps(part).encode()) for part in (header, facts))
            wanted = {"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": (text + b"." + encode(sign(text, self.key))).decode()}
            try:
                _, answer = self.insist("POST", DOOR, urllib.parse.urlencode(wanted).encode())
            except Refused as refusal:
                fail("Google does not let this key in. It was deleted, or the clock of this computer is wrong, or GOOGLE_PLAY_KEY is another file. "
                     f"Google says ({refusal.code}): {refusal.words}")
            said = read_answer(answer)
            self.token, self.end = said["access_token"], now + int(said["expires_in"])
        return {"Authorization": f"Bearer {self.token}"}

    def ask(self, method, path, wanted=None, pauses=None):
        content = None if wanted is None else json.dumps(wanted).encode()
        _, answer = self.insist(method, f"{API}{path}", content, {**self.let_in(), "Content-Type": "application/json"}, pauses=pauses)
        return read_answer(answer) if answer else {}

    def upload(self, path, file, kind):
        """In pieces, and goes on where a line broke off: https://developers.google.com/android-publisher/upload#resumable"""
        size = file.stat().st_size
        headers = {**self.let_in(), "X-Upload-Content-Type": kind, "X-Upload-Content-Length": str(size)}
        answer, _ = self.insist("POST", f"{API}/upload{path}?uploadType=resumable", b"", headers)
        place = answer["Location"] or ""
        scheme, host = urllib.parse.urlsplit(place)[:2]
        if (scheme, host) != urllib.parse.urlsplit(API)[:2] and not (scheme == "https" and host.endswith(".googleapis.com")):
            raise Refused(200, f"the file should go to {f'{scheme}://{host}' if host else 'no address at all'}")
        there, pauses = 0, iter(PAUSES)
        with file.open("rb") as content:
            while True:
                # Without knowing how much has arrived, this asks for that.
                piece, part = b"", "*"
                if there is not None and there < size:
                    content.seek(there)
                    piece = content.read(PIECE)
                    part = f"{there}-{there + len(piece) - 1}"
                headers = {**self.let_in(), "Content-Type": kind, "Content-Range": f"bytes {part}/{size}"}
                try:
                    return read_answer(self.send("PUT", place, piece, headers)[1])
                except urllib.error.HTTPError as error:
                    if error.code == 308:
                        arrived = error.headers["Range"]
                        error.close()
                        arrived = int(arrived.rpartition("-")[2]) + 1 if arrived else 0
                        if there is None or arrived > there:
                            pauses = iter(PAUSES) if there is not None else pauses
                            there = arrived
                            continue
                        trouble = Away("no more of the file arrives")
                    else:
                        trouble = read_refusal(error)
                        if trouble.code < 500 and trouble.code != 429:
                            raise trouble from None
                except Away as error:
                    trouble = error
                there = None
                pause = next(pauses, None)
                if pause is None:
                    raise Away(str(trouble))
                time.sleep(pause)


class Edit:
    """Changes that only count together, once they are handed in: https://developers.google.com/android-publisher/edits"""

    def __init__(self, google):
        self.google = google
        self.path = f"{APP}/edits/{google.ask('POST', f'{APP}/edits', {})['id']}"
        self.is_open = True

    def ask(self, method, path, wanted=None, pauses=None):
        return self.google.ask(method, f"{self.path}{path}", wanted, pauses)

    def upload(self, path, file, kind):
        return self.google.upload(f"{self.path}{path}", file, kind)

    def hand_in(self):
        self.ask("POST", ":validate")
        # Google would otherwise take back what it is looking through at that moment, and begin anew.
        query = "changesInReviewBehavior=ERROR_IF_IN_REVIEW"
        try:
            try:
                self.ask("POST", f":commit?{query}", pauses=())
            except Refused as refusal:
                # After it has turned something down, Google wants a person to begin the next review.
                if "changesNotSentForReview" not in refusal.words:
                    raise
                self.ask("POST", f":commit?{query}&changesNotSentForReview=true", pauses=())
                warn('Google looks through this only when a person says so: in the Play Console, under "Publishing overview", press "Send for review".')
        except Away as trouble:
            fail(f"The line broke at the very last step ({trouble}), so nobody knows whether Google has all of this or none of it. "
                 "See with tool/google_app.py look, or in the Play Console, before you send it again.")
        self.is_open = False


@contextlib.contextmanager
def open_edit(google):
    edit = Edit(google)
    try:
        yield edit
    finally:
        if edit.is_open:
            # Google throws it away by itself after a while, so it does not matter when this fails.
            with contextlib.suppress(Refused, Away):
                edit.ask("DELETE", "", pauses=())


def check_test(test):
    if test.strip().casefold() in FOR_EVERYBODY or ":" in test:
        fail(f'"{test}" is not only for people who test. This never goes there: only the owner of the account does that, in the Play Console.')


def find_track(edit, test):
    tracks = {track["track"]: track for track in edit.ask("GET", "/tracks").get("tracks", [])}
    names = INTERNAL if test in INTERNAL else (test,)
    found = next((tracks[name] for name in names if name in tracks), None)
    if found:
        return found
    if test not in (*INTERNAL, CLOSED):
        fail(f'There is no test called "{test}". There are: {", ".join(sorted(set(tracks) - set(FOR_EVERYBODY))) or "none"}.')
    return {"track": names[0]}


def quote(name):
    return urllib.parse.quote(name, safe="")


def find_notes(version):
    return [{"language": LANGUAGE, "text": describe_release.find_news(describe_release.NEWS.read_text(), version)}]


def read_notes():
    version = re.search(r"^version: (\S+)$", (ROOT / "apps/client/pubspec.yaml").read_text(), re.M)[1]
    notes = find_notes(version)
    if not notes[0]["text"]:
        fail(f"docs/news.md says nothing about {version}, and the people who test would read that")
    return notes


def check_draft(track, test):
    """The next release takes the place of a draft. Nobody misses one that this tool left, and that one says what docs/news.md says."""
    ours = [find_notes(version) for version in re.findall(r"^## (.+)$", describe_release.NEWS.read_text(), re.M)]
    for draft in track.get("releases", []):
        if draft["status"] == "draft" and draft.get("releaseNotes") not in ours:
            fail(f'Somebody has written a draft for the test "{test}": {describe(draft, {})}. This would take its place, so nothing was changed. '
                 "Publish it in the Play Console, or discard it there, and do this again.")


def put(edit, test, number, notes):
    track = find_track(edit, test)
    there = next((each["status"] for each in track.get("releases", []) if str(number) in each.get("versionCodes", [])), None)
    if there:
        fail(f'The test "{test}" has number {number} already ({there}), so nothing was changed.')
    check_draft(track, test)
    release = {"versionCodes": [str(number)], "releaseNotes": notes}
    path = f"/tracks/{quote(track['track'])}"
    try:
        edit.ask("PUT", path, {"track": track["track"], "releases": [{**release, "status": "completed"}]})
        edit.hand_in()
    except Refused as refusal:
        # Before Google has looked through an app for the first time, only a person can give it to anybody.
        if "status draft" not in refusal.words:
            raise
        edit.ask("PUT", path, {"track": track["track"], "releases": [{**release, "status": "draft"}]})
        edit.hand_in()
        warn(f'Number {number} waits in the test "{test}" as a draft, because Google has never looked through this app. In the Play Console '
             'open "Test and release", "Testing" and that test, and there "Releases". Press "Edit" beside it, "Next" and "Publish".')
        return
    print(f'Number {number} is in the test "{test}".')


def send(file, test):
    check_test(test)
    file = pathlib.Path(file)
    if not file.is_file():
        fail(f"{file} is not there. FOR_SHOPS=yes tool/build_android.sh makes it.")
    checksum, notes = get_checksum(file), read_notes()
    with open_edit(Google()) as edit:
        bundles = edit.ask("GET", "/bundles").get("bundles", [])
        bundle = next((each for each in bundles if each["sha256"] == checksum), None) or edit.upload("/bundles", file, "application/octet-stream")
        if bundle["sha256"] != checksum:
            fail(f"What has arrived at Google is not {file.name}, so nothing was changed. Send it again.")
        put(edit, test, bundle["versionCode"], notes)


def move(number, test):
    check_test(test)
    with open_edit(Google()) as edit:
        numbers = [str(each["versionCode"]) for each in edit.ask("GET", "/bundles").get("bundles", [])]
        if number not in numbers:
            fail(f"Google has no bundle with the number {number}. It has: {', '.join(sorted(numbers, key=int)) or 'none'}.")
        releases = [each for track in edit.ask("GET", "/tracks").get("tracks", []) for each in track.get("releases", [])]
        # What people read about it where it is now.
        notes = next((each["releaseNotes"] for each in releases if number in each.get("versionCodes", []) and each.get("releaseNotes")), None)
        put(edit, test, number, notes or read_notes())


def add_testers(group, test):
    check_test(test)
    if test in INTERNAL:
        fail("Google takes groups for closed tests only. Who is in the internal one is on a list, which is made by hand: in the Play Console, "
             'under "Test and release", "Testing", "Internal testing", "Testers".')
    with open_edit(Google()) as edit:
        path = f"/testers/{quote(find_track(edit, test)['track'])}"
        groups = edit.ask("GET", path).get("googleGroups", [])
        if group in groups:
            print(f'{group} can test "{test}" already. Nothing was changed.')
            return
        groups.append(group)
        edit.ask("PUT", path, {"googleGroups": groups})
        edit.hand_in()
    print(f'{", ".join(groups)} can test "{test}" now.')


def describe(release, reviews):
    numbers = release.get("versionCodes", [])
    review = next((reviews[number] for number in numbers if number in reviews), None)
    return " ".join(filter(None, [release.get("name"), f"({', '.join(numbers)})," if numbers else None, release["status"], review and f"and {review}"]))


def look():
    google = Google()
    with open_edit(google) as edit:
        tracks = edit.ask("GET", "/tracks").get("tracks", [])
    for track in tracks:
        name, releases = track["track"], track.get("releases", [])
        reviews = {}
        # It is good to know, and no reason to say nothing of the rest.
        with contextlib.suppress(Refused):
            found = google.ask("GET", f"{APP}/tracks/{quote(name)}/releases").get("releases", []) if releases else []
            reviews = {str(part["versionCode"]): each["releaseLifecycleState"].removeprefix("RELEASE_LIFECYCLE_STATE_").replace("_", " ").lower()
                       for each in found for part in each.get("activeArtifacts", [])}
        print(f"{name}: {'; '.join(describe(each, reviews) for each in releases) or 'nothing'}")
    if not tracks:
        print("There is no test yet.")


def read_texts():
    texts = {name: (TEXTS / f"{name}.txt").read_text().strip() for name in LIMITS}
    for name, text in texts.items():
        if not 0 < len(text) <= LIMITS[name]:
            fail(f"docs/google_play/{name}.txt has {len(text)} letters, and Google takes {LIMITS[name]} at most")
    return {FIELDS[name]: text for name, text in texts.items()}


def read_size(file, kind):
    content = file.read_bytes()
    if not content.startswith(b"\x89PNG\r\n\x1a\n"):
        fail(f"{file} is no PNG")
    if len(content) > LARGEST.get(kind, LARGEST_OTHER):
        fail(f"{file} is larger than Google takes, which is {LARGEST.get(kind, LARGEST_OTHER) // 1024} KB")
    width, height, depth, colours = struct.unpack(">IIBB", content[16:26])
    if (depth, colours) != (8, RGBA if kind == "icon" else RGB):
        fail(f"{file} has to be a PNG with 8 bits for each colour, and {'with' if kind == 'icon' else 'without'} anything to look through")
    return width, height


def find_pictures(folder):
    pictures = {}
    for kind, (name, size) in SINGLE.items():
        file = folder / name
        if not file.is_file():
            fail(f"{file} is missing")
        if read_size(file, kind) != size:
            fail(f"{file} has to be {size[0]} x {size[1]}")
        pictures[kind] = [file]
    for kind, (name, fewest, (shortest, longest)) in SCREENS.items():
        files = sorted((folder / name).glob("*.png"))
        if not fewest <= len(files) <= MOST_SCREENS:
            fail(f"{folder / name} has {len(files)} pictures, and Google takes {fewest} to {MOST_SCREENS}")
        for file in files:
            low, high = sorted(read_size(file, kind))
            if low < shortest or high > longest or high > low * LONGEST_SCREEN:
                fail(f"{file} is {low} x {high}. Google wants sides from {shortest} to {longest}, and none more than {LONGEST_SCREEN} times the other")
        pictures[kind] = files
    return pictures


def send_listing(folder):
    texts, pictures = read_texts(), find_pictures(pathlib.Path(folder))
    with open_edit(Google()) as edit:
        before = next((each for each in edit.ask("GET", "/listings").get("listings", []) if each["language"] == LANGUAGE), {})
        changed = []
        if any(before.get(field) != text for field, text in texts.items()):
            edit.ask("PUT", f"/listings/{LANGUAGE}", {**before, "language": LANGUAGE, **texts})
            changed.append("the texts")
        for kind, files in pictures.items():
            path = f"/listings/{LANGUAGE}/{kind}"
            there = [each["sha256"] for each in edit.ask("GET", path).get("images", [])]
            if there != [get_checksum(file) for file in files]:
                edit.ask("DELETE", path)
                for file in files:
                    edit.upload(path, file, "image/png")
                changed.append(kind)
        if not changed:
            print("The page in the shop is like this already. Nothing was sent.")
            return
        edit.hand_in()
    print(f"The page in the shop has new: {', '.join(changed)}. What the pictures show for people who cannot see them is only typed in by hand, "
          "from docs/google_play/alt_texts.txt.")


def fill_in(form):
    """Puts our answers into the form of today, so that a question that is new or gone does not go unnoticed."""
    with SAFETY.open(newline="") as file:
        answers = {(each["question"], each["answer"]): each["value"] for each in csv.DictReader(file)}
    with open(form, newline="", encoding="utf-8-sig") as file:
        head, *rows = csv.reader(file)
    if len(head) != 5 or any(len(row) != 5 for row in rows):
        fail(f"{form} is not the form about data that the Play Console exports")
    strange = sorted(":".join(filter(None, each)) for each in answers.keys() - {(row[0], row[1]) for row in rows})
    if strange:
        fail(f"Google's form has changed. It does not have: {', '.join(strange)}. Correct docs/google_play/data_safety.csv")
    for row in rows:
        row[2] = answers.get((row[0], row[1]), "")
    answered = {row[0] for row in rows if row[2]}
    open_ones = sorted({row[0] for row in rows if row[3] == "REQUIRED"} - answered)
    if open_ones:
        fail(f"Google wants an answer that docs/google_play/data_safety.csv does not have: {', '.join(open_ones)}")
    filled = io.StringIO()
    csv.writer(filled, lineterminator="\n").writerows([head, *rows])
    return filled.getvalue()


def send_safety(form):
    content = fill_in(form)
    Google().ask("POST", f"{APP}/dataSafety", {"safetyLabels": content})
    print("Google has the answers about data. Look through them once in the Play Console, under App content.")


def explain(refusal):
    words = refusal.words
    for sign_of, meaning in (
        (r"CHANGES_ALREADY_IN_REVIEW|already have changes in review",
         "Google is still looking through an earlier change. Wait until that is over, or take it back in the Play Console, under Publishing overview."),
        (r"has already been used", "Google takes no number twice. A newer commit has a higher one. To put the bundle that Google has into a test, use move."),
        (r"signed with the wrong key", "This bundle has another key than the first one had. Google knows one upload key, see docs/design.md."),
        (r"has not been used in project|is disabled", "The Google Play Android Developer API is switched off in the project at Google Cloud. Its owner turns it on there."),
        (r"Package not found", f'Google knows no app {NAME} yet. The owner of the account makes it in the Play Console, with "Create app".'),
        (r"(?i)\bedit\b.*\b(deleted|expired|committed|invalid|not found)\b", "Somebody changed the app in the Play Console, or another run did. Do it again."),
    ):
        if re.search(sign_of, words):
            return meaning
    if refusal.code == 409:
        return "Somebody else changed the same thing at that moment. Do it again."
    # A 403 is also what Google says of a bundle that it does not like.
    if refusal.code == 401 or re.search(r"(?i)does not have permission|insufficient permission", words):
        return ('The service account may not do that. Its rights are in the Play Console, under "Users and permissions", and docs/design.md says which it needs. '
                "New rights can take a while until they count.")
    return None


COMMANDS = {"look": (look, 0), "send": (send, 2), "move": (move, 2), "testers": (add_testers, 2), "listing": (send_listing, 1), "safety": (send_safety, 1)}


def main(words):
    command, count = COMMANDS.get(words[0] if words else None, (None, 0))
    if not command or len(words) != count + 1:
        # What was given is not repeated. It could be a key.
        fail(__doc__)
    try:
        command(*words[1:])
    except Refused as refusal:
        fail(" ".join(filter(None, ["Google refuses, and nothing was changed there.", explain(refusal), f"Google says ({refusal.code}): {refusal.words}"])))
    except Away as trouble:
        fail(f"Google does not answer, and nothing was changed there. Try again in a while. The last trouble was: {trouble}")


if __name__ == "__main__":
    main(sys.argv[1:])
