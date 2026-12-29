#!/usr/bin/env python3
"""make_apple_keys.py [--look] <folder>   Makes what a build for TestFlight and for Apple's shop is signed with. It registers the ID of
the app at Apple, makes a certificate and two profiles there, and leaves them in the folder under the names that sign_apple.sh wants.
make_apple_keys.py --macos <folder>   Adds only the Mac profile and the certificate for the installer, using that ID and certificate.

To renew the profiles alone, put distribution.p12 and password in the folder. Otherwise start with an empty folder outside of
this repository, or one that does not exist yet. APPLE_SETUP_KEY, APPLE_SETUP_KEY_ID and APPLE_ISSUER_ID
come from files with these names in it, or from the environment, and never from the command line. docs/apple.md says what they are, and
where the rest goes afterwards.

When it has stopped halfway, run it again with the same folder: it goes on with what is there. It takes nothing away at Apple. With
--look it makes nothing either, and only says what Apple has."""
import base64, contextlib, datetime, fcntl, http.client, json, os, pathlib, re, secrets, signal, subprocess, sys, tempfile
import time, urllib.error, urllib.request

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import apple_answer, apple_profile

HERE = pathlib.Path(__file__).resolve().parent
REPOSITORY = HERE.parent.parent
NAME = "org.everyfin"
TITLE = "Everyfin"
# The only kind of ID that is there for the iPhone and the Apple TV alike:
# https://developer.apple.com/documentation/appstoreconnectapi/bundleidplatform
ALL_SYSTEMS = "UNIVERSAL"
KIND = "DISTRIBUTION"
INSTALLER = "MAC_INSTALLER_DISTRIBUTION"
LINKS = "ASSOCIATED_DOMAINS"
REPLACED = "replaced"
MOBILE = ("ios", "tvos")
PROFILES = {"ios": "IOS_APP_STORE", "tvos": "TVOS_APP_STORE", "macos": "MAC_APP_STORE"}
# Lies between a certificate and Apple's own.
BETWEEN = "https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer"
# As many as Apple names at once.
MOST = 200
GIVEN = {
    "APPLE_SETUP_KEY": r"-----BEGIN PRIVATE KEY-----\s.*\s-----END PRIVATE KEY-----",
    "APPLE_SETUP_KEY_ID": r"[A-Z0-9]+",
    "APPLE_ISSUER_ID": r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
}
MADE = ("distribution.p12", "password", *(f"{system}.mobileprovision" for system in MOBILE))
KEY = "key.pem"
HALF = ".half"
# Is there from the moment a certificate is asked for until Apple has answered. For so many seconds one that is not there may still come.
ASKED = "asked"
MAY_STILL_COME = 10 * 60


def openssl(*words, given=None):
    return subprocess.run(["openssl", *map(str, words)], input=given, check=True, capture_output=True).stdout


class Refused(SystemExit):
    """Apple has answered, and has made nothing."""


def fail(reason):
    sys.exit(reason)


def explain(code, reasons):
    if "REQUIRED_AGREEMENTS" in reasons:
        return ("An agreement is not accepted. The owner of the account finds it at the top of https://appstoreconnect.apple.com or of "
                "https://developer.apple.com/account. It can take a while until this counts.")
    if code == 401:
        return "The key, its ID and the issuer ID do not belong together, or the key was revoked, or the clock of this computer is wrong."
    if code == 403:
        return "This key may not do that. It has to be one of the Team Keys, with the access Admin."
    if code == 429 or code >= 500:
        return "Wait a while, and run this again with the same folder."
    return "Its reason is below."


def ask(purpose, path, filters={}, wanted=None):
    try:
        return apple_answer.ask(path, filters, wanted)
    except urllib.error.HTTPError as error:
        with error:
            content = error.read()
        try:
            reasons = "\n".join(f"{each['detail']} ({each['code']})" for each in json.loads(content)["errors"])
        except (ValueError, KeyError, TypeError):
            reasons = "nothing that can be read"
        end = Refused if error.code < 500 else SystemExit
        raise end(f"Apple refuses {purpose}. {explain(error.code, reasons)}\nApple says ({error.code}): {reasons}")
    except (OSError, http.client.HTTPException) as error:
        fail(f"Apple did not answer when asked for {purpose}: {error}\n"
             "Wait a minute, and run this again with the same folder. It finds what Apple has made all the same.")


@contextlib.contextmanager
def sign_in(folder):
    given = {}
    for name, form in GIVEN.items():
        file = folder / name
        given[name] = (file.read_text(errors="replace") if file.is_file() else os.environ.get(name, "")).strip()
        if not given[name]:
            fail(f"{name} is neither a file in {folder} nor in the environment. See docs/apple.md")
        if not re.fullmatch(form, given[name], re.S):
            fail(f"{name} does not look like one. See docs/apple.md for what goes in there")
    # Whoever ends this from outside, or closes the terminal, would leave the key behind.
    for each in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(each, lambda *_: fail("Stopped from outside."))
    with tempfile.TemporaryDirectory() as place:
        key = pathlib.Path(place, f"AuthKey_{given['APPLE_SETUP_KEY_ID']}.p8")
        key.write_text(f"{given['APPLE_SETUP_KEY']}\n")
        if subprocess.run(["openssl", "pkey", "-in", key, "-noout"], capture_output=True).returncode:
            fail("APPLE_SETUP_KEY is damaged. It has to be the whole file from Apple, with all of its lines")
        os.environ |= {"KEY_ID": given["APPLE_SETUP_KEY_ID"], "ISSUER": given["APPLE_ISSUER_ID"], "API_PRIVATE_KEYS_DIR": place}
        yield


def write_whole(file, content):
    """Leaves no half of a file behind for the next run, which would take it for the whole."""
    half = file.with_name(f"{file.name}{HALF}")
    half.write_bytes(content)
    half.replace(file)


def find_id():
    found = ask("a look at the IDs", "/v1/bundleIds", {"filter[identifier]": NAME, "limit": MOST})
    # Apple also names those that only begin like it.
    return next((each for each in found if each["attributes"]["identifier"] == NAME), None)


def has_links(app):
    found = ask(f"the capabilities of {NAME}", f"/v1/bundleIds/{app['id']}/bundleIdCapabilities")
    return any(each["attributes"]["capabilityType"] == LINKS for each in found)


def enable_links(app, profiles, folder):
    # Apple invalidates both profiles, but may still call them active. Remember them even if the answer gets lost.
    replaced = folder / REPLACED
    if has_links(app):
        return set(replaced.read_text().splitlines()) if replaced.exists() else set()
    old = {each["id"] for group in profiles.values() for each in group}
    if old:
        write_whole(replaced, "\n".join(old).encode())
    ask(f"{LINKS} for {NAME}", "/v1/bundleIdCapabilities", wanted={
        "type": "bundleIdCapabilities",
        "attributes": {"capabilityType": LINKS},
        "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": app["id"]}}},
    })
    print(f"{LINKS} is on now.")
    return old


def get_content(certificate):
    return base64.b64decode(certificate["attributes"]["certificateContent"])


def get_end(thing):
    return thing["attributes"]["expirationDate"][:10]


def get_certificates(kind=KIND):
    today = f"{datetime.datetime.now(datetime.timezone.utc):%Y-%m-%d}"
    found = ask("a look at the certificates", "/v1/certificates", {"filter[certificateType]": kind, "limit": MOST})
    return [each for each in found if get_end(each) >= today]


def find_ours(certificates, folder):
    """Ours is the one that was made with the key in the folder. No other is of use to anybody who has only the folder."""
    key = folder / KEY
    if not key.exists():
        packed = folder / "distribution.p12"
        if not packed.exists():
            return None
        # When only the profiles need renewing, leave the key in the file that was kept for signing.
        try:
            saved = openssl("pkcs12", "-in", packed, "-passin", f"file:{folder / 'password'}", "-clcerts", "-nokeys")
            content = openssl("x509", "-outform", "der", given=saved)
        except subprocess.CalledProcessError:
            fail(f"The certificate in {packed} cannot be read. Check the file and its password.")
        return next((each for each in certificates if get_content(each) == content), None)
    public = openssl("pkey", "-in", key, "-pubout")
    return next((each for each in certificates if openssl("x509", "-inform", "der", "-noout", "-pubkey", given=get_content(each)) == public), None)


def get_profiles(system, name):
    """The account can have other apps, which are nobody's business here."""
    found = ask("a look at the profiles", "/v1/profiles", {"filter[profileType]": PROFILES[system], "limit": MOST})
    return [each for each in found if each["attributes"]["name"].startswith(name)]


def describe(certificate):
    return f"{certificate['attributes']['serialNumber']}, good until {get_end(certificate)}"


def look(folder):
    app = find_id()
    print("The key works, and Apple asks for no agreement.")
    print(f"ID: {NAME} is {'registered, for ' + app['attributes']['platform'] if app else 'not registered'}")
    print(f"{LINKS} is {'on' if app and has_links(app) else 'off'}.")
    for kind, where, title in ((KIND, folder, "Certificate"), (INSTALLER, folder / "installer", "Installer")):
        certificates = get_certificates(kind)
        ours = find_ours(certificates, where)
        for each in certificates:
            print(f"{title}: {describe(each)}, {'made' if each is ours else 'not made'} with the key in this folder")
        if not certificates:
            print(f"{title}: none")
    for system in PROFILES:
        profiles = get_profiles(system, f"{TITLE} {system} ")
        for each in profiles:
            print(f"Profile for {system}: {each['attributes']['name']}, {each['attributes']['profileState']}, good until {get_end(each)}")
        if not profiles:
            print(f"Profile for {system}: none")


def get_id():
    app = find_id()
    if app:
        print(f"{NAME} is registered already.")
        return app
    app = ask(f"the ID {NAME}", "/v1/bundleIds", wanted={"type": "bundleIds", "attributes": {"identifier": NAME, "name": TITLE, "platform": ALL_SYSTEMS}})
    print(f"{NAME} is registered now.")
    return app


def get_certificate(folder, kind=KIND):
    asked = folder / ASKED
    certificates = get_certificates(kind)
    ours = find_ours(certificates, folder)
    if ours:
        asked.unlink(missing_ok=True)
        print(f"The certificate was made before: {describe(ours)}")
        return ours
    if (folder / "distribution.p12").exists() and not (folder / KEY).exists():
        fail("Apple has no current certificate matching distribution.p12. See docs/apple.md")
    if certificates:
        fail("\n".join((
            f"Apple has a {kind} certificate already, and its key is not in this folder:",
            *(f"  {describe(each)}" for each in certificates),
            "So no other was made. If its folder is still there, run this with that one. If its key is lost, the owner of the account has to",
            "revoke it at https://developer.apple.com/account/resources/certificates/list first. What is in the shop stays there.")))
    comes_until = asked.stat().st_mtime + MAY_STILL_COME if asked.exists() else 0
    if time.time() < comes_until:
        fail("Apple was asked for a certificate, and its answer got lost. It can still come, and a second one would be too many. "
             f"Run this again after {time.strftime('%H:%M', time.localtime(comes_until))}.")
    request = make_request(folder).decode()
    asked.touch()
    try:
        ours = ask("the certificate", "/v1/certificates", wanted={"type": "certificates", "attributes": {"certificateType": kind, "csrContent": request}})
    except Refused:
        asked.unlink()
        raise
    asked.unlink()
    print(f"The certificate is made: {describe(ours)}")
    return ours


def make_request(folder):
    if not (folder / KEY).exists():
        write_whole(folder / KEY, openssl("genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048"))
    return openssl("req", "-new", "-key", folder / KEY, "-subj", f"/CN={TITLE}")


def fetch_between(address):
    try:
        with urllib.request.urlopen(address, timeout=60) as answer:
            return answer.read()
    except (OSError, http.client.HTTPException) as error:
        fail(f"{address} cannot be fetched: {error}")


def is_signed_by(certificate, between):
    signed_by, name = (openssl("x509", "-inform", "der", "-noout", which, given=each) for which, each in (("-issuer_hash", certificate), ("-subject_hash", between)))
    return signed_by == name


def pack(folder, certificate, between):
    password = folder / "password"
    if not password.exists():
        write_whole(password, f"{secrets.token_hex(24)}\n".encode())
    both = b"".join(openssl("x509", "-inform", "der", given=each) for each in (certificate, between))
    write_whole(folder / "distribution.p12", openssl("pkcs12", "-export", "-inkey", folder / KEY, "-passout", f"file:{password}", given=both))


def profile_name(system, certificate):
    # Apple takes no name twice, and next year there is another certificate.
    return f"{TITLE} {system} {certificate['attributes']['serialNumber'][-8:]}"


def checked_content(system, profile, certificate):
    content = base64.b64decode(profile["attributes"]["profileContent"])
    apple_profile.signing_rights(content, get_content(certificate), NAME, system)
    return content


def get_profile(system, app, certificate, before, replaced):
    for each in before:
        if each["id"] in replaced or each["attributes"]["profileState"] != "ACTIVE":
            continue
        try:
            content = checked_content(system, each, certificate)
        except apple_profile.MissingLinks:
            continue
        print(f"The profile for {system} was made before.")
        return content
    name = profile_name(system, certificate)
    if before:
        name = f"{name} {len(before) + 1}"
    profile = ask(f"the profile for {system}", "/v1/profiles", wanted={
        "type": "profiles",
        "attributes": {"name": name, "profileType": PROFILES[system]},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": app["id"]}},
            "certificates": {"data": [{"type": "certificates", "id": certificate["id"]}]},
        },
    })
    print(f"The profile for {system} is made.")
    return checked_content(system, profile, certificate)


def make_mac(folder):
    app = find_id()
    if not app or app["attributes"]["platform"] != ALL_SYSTEMS:
        fail(f"Register {NAME} for all platforms first. See docs/apple.md")
    certificate = find_ours(get_certificates(), folder)
    if not certificate:
        fail("Apple has no current Apple Distribution certificate for this folder. Put distribution.p12 and password in it first. See docs/apple.md")
    installer = folder / "installer"
    make_folder(installer, (KEY, ASKED, "distribution.p12", "password").__contains__)
    prepare_certificate(installer, fetch_between(BETWEEN), INSTALLER)
    before = get_profiles("macos", profile_name("macos", certificate))
    file = folder / "macos.provisionprofile"
    try:
        write_whole(file, get_profile("macos", app, certificate, before, set()))
    except ValueError as error:
        fail(f"{file} {error}")
    print(f"{folder} has {file.name}, installer/distribution.p12 and installer/password. See docs/apple.md")


def prepare_certificate(folder, between, kind):
    certificate = get_certificate(folder, kind)
    content = get_content(certificate)
    if not is_signed_by(content, between):
        fail(f"Apple has signed the certificate with another one than {BETWEEN}. Look for it at https://www.apple.com/certificateauthority/, "
             "write its address into make_apple_keys.py, and run this again with the same folder.")
    if (folder / KEY).exists():
        pack(folder, content, between)
    return certificate


def make(folder):
    # Before anything is made that could be in vain.
    between = fetch_between(BETWEEN)
    app = get_id()
    certificate = prepare_certificate(folder, between, KIND)
    profiles = {system: get_profiles(system, profile_name(system, certificate)) for system in MOBILE}
    replaced = enable_links(app, profiles, folder)
    for system, before in profiles.items():
        file = folder / f"{system}.mobileprovision"
        try:
            write_whole(file, get_profile(system, app, certificate, before, replaced))
        except ValueError as error:
            fail(f"{file} {error}")
    print(f"{folder} has {', '.join(MADE)}.\ndocs/apple.md says where they go. Then delete the folder.")


@contextlib.contextmanager
def hold(folder):
    """Two at once would each find no certificate, and make one."""
    place = os.open(folder, os.O_RDONLY)
    try:
        fcntl.flock(place, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield
    except BlockingIOError:
        fail(f"Another run is at work in {folder}. Wait until it has ended.")
    finally:
        os.close(place)


def find_folder(words, usage):
    if len(words) != 1 or words[0].startswith("-"):
        # What was given is not repeated. It could be a key.
        fail(usage)
    folder = pathlib.Path(words[0]).resolve()
    if folder.is_relative_to(REPOSITORY):
        fail("The folder has to be outside of this repository, which everybody can read.")
    os.umask(0o077)
    return folder


def make_folder(folder, is_ours):
    folder.mkdir(exist_ok=True)
    strange = sorted(file.name for file in folder.iterdir() if not is_ours(file.name.removesuffix(HALF)))
    if strange:
        fail(f"{folder} has other things in it: {', '.join(strange)}. Take an empty folder.")


def main(words):
    option = words[0] if words and words[0] in ("--look", "--macos") else None
    folder = find_folder(words[1:] if option else words, __doc__)
    if option == "--look":
        with sign_in(folder):
            look(folder)
        return
    make_folder(folder, (*GIVEN, *MADE, KEY, ASKED, REPLACED, "macos.provisionprofile", "installer").__contains__)
    with hold(folder), sign_in(folder):
        if option == "--macos":
            make_mac(folder)
        else:
            make(folder)


if __name__ == "__main__":
    main(sys.argv[1:])
