#!/usr/bin/env python3
"""apple_answer.py <ipa|pkg> <ios|tvos|macos>   Waits until Apple has gone through a build that altool has sent, and ends well only when it can be
tried. The manual of altool lets its own --wait end as soon as Apple begins with that.

KEY_ID, ISSUER and API_PRIVATE_KEYS_DIR are the ones that altool got. What Apple is asked:
https://developer.apple.com/documentation/appstoreconnectapi/get-v1-apps-_id_-builduploads"""
import base64, http.client, json, os, pathlib, plistlib, re, subprocess, sys, time, urllib.error, urllib.parse, urllib.request, zipfile

API = "https://api.appstoreconnect.apple.com"
PLATFORMS = {"ios": "IOS", "tvos": "TV_OS", "macos": "MAC_OS"}
# In seconds. A token is made for one question.
PATIENCE = 30 * 60
PAUSE = 30
TOKEN_LIFETIME = 2 * 60


def join_numbers(der):
    """OpenSSL writes both numbers of a signature with their lengths before them, and Apple wants 32 bytes of each."""
    second = 4 + der[3]
    return b"".join(int.from_bytes(number, "big").to_bytes(32, "big") for number in (der[4:second], der[second + 2:]))


def encode(content):
    return base64.urlsafe_b64encode(content).rstrip(b"=")


def make_token():
    now = int(time.time())
    header = {"alg": "ES256", "kid": os.environ["KEY_ID"], "typ": "JWT"}
    facts = {"iss": os.environ["ISSUER"], "iat": now, "exp": now + TOKEN_LIFETIME, "aud": "appstoreconnect-v1"}
    token = b".".join(encode(json.dumps(part).encode()) for part in (header, facts))
    key = pathlib.Path(os.environ["API_PRIVATE_KEYS_DIR"], f"AuthKey_{os.environ['KEY_ID']}.p8")
    signature = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key], input=token, check=True, capture_output=True).stdout
    return (token + b"." + encode(join_numbers(signature))).decode()


def ask(path, filters={}, wanted=None):
    """Asks for what there is, or for something new when wanted says what that is."""
    query = f"?{urllib.parse.urlencode(filters)}" if filters else ""
    request = urllib.request.Request(f"{API}{path}{query}", headers={"Authorization": f"Bearer {make_token()}"})
    if wanted:
        request.data = json.dumps({"data": wanted}).encode()
        request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=60) as answer:
        return json.load(answer)["data"]


def get_state(facts, system):
    """Returns nothing for as long as Apple does not list the build."""
    name = facts["CFBundleIdentifier"]
    # A number that Apple has turned down may be sent once more, so there can be older ones.
    newest = {"filter[cfBundleVersion]": facts["CFBundleVersion"], "filter[platform]": PLATFORMS[system], "sort": "-uploadedDate", "limit": 1}
    for app in ask("/v1/apps", {"filter[bundleId]": name}):
        if app["attributes"]["bundleId"] == name:
            for upload in ask(f"/v1/apps/{app['id']}/buildUploads", newest):
                return upload["attributes"]["state"]
    return {}


def fail(reason):
    sys.exit(f"::error::{reason}")


def read_facts(package, system):
    # productbuild wraps this exact app. A pkg is not a zip file.
    if system == "macos":
        return plistlib.loads(pathlib.Path(package).with_name("Everyfin.app").joinpath("Contents/Info.plist").read_bytes())
    with zipfile.ZipFile(package) as files:
        [file] = [name for name in files.namelist() if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", name)]
        return plistlib.loads(files.read(file))


def wait(package, system):
    facts = read_facts(package, system)
    deadline = time.monotonic() + PATIENCE
    while True:
        state = {}
        try:
            state = get_state(facts, system)
        except urllib.error.HTTPError as error:
            with error:
                print(f"Apple answers {error.code}: {error.read().decode(errors='replace')}", flush=True)
            if error.code == 403:
                fail("The build was sent, but the key may not ask what becomes of it. App Store Connect says that under TestFlight.")
        except (OSError, http.client.HTTPException) as error:
            print(f"Apple cannot be reached: {error}", flush=True)
        if state.get("state") in ("COMPLETE", "FAILED"):
            break
        if time.monotonic() >= deadline:
            fail(f"Apple has not said within {PATIENCE // 60} minutes whether it takes the build. Look under TestFlight at App Store Connect before you send it again.")
        time.sleep(PAUSE)
    for kind in ("errors", "warnings"):
        for detail in state.get(kind) or []:
            print(f"{kind}: {detail['description']} ({detail['code']})", flush=True)
    if state["state"] == "FAILED":
        fail("Apple turned the build down. Its reasons are above.")


if __name__ == "__main__":
    wait(*sys.argv[1:])
