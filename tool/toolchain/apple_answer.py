#!/usr/bin/env python3
"""apple_answer.py <upload ID>   Waits for Apple to accept the upload with the Delivery UUID that altool printed.

KEY_ID, ISSUER and API_PRIVATE_KEYS_DIR give access to the same key as for altool."""
import base64, http.client, json, os, pathlib, subprocess, sys, time, urllib.error, urllib.parse, urllib.request

API = "https://api.appstoreconnect.apple.com"
# In seconds. A token is made for one question.
PATIENCE = 60 * 60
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


def fail(reason):
    sys.exit(f"::error::{reason}")


def wait(upload):
    deadline = time.monotonic() + PATIENCE
    while True:
        state = {}
        try:
            state = ask(f"/v1/buildUploads/{upload}")["attributes"]["state"]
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
    if len(sys.argv) != 2 or not sys.argv[1]:
        sys.exit("Usage: apple_answer.py <upload ID>")
    wait(sys.argv[1])
