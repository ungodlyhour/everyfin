#!/usr/bin/env python3
"""apple_profile.py <profile> <certificate> <app> <ios|tvos|macos>   Prints the rights that the app gets from a profile of Apple, as
its signature wants them. When Apple's shop would not take the app with this profile and this certificate, it says why instead."""
import datetime, json, pathlib, plistlib, subprocess, sys

SYSTEMS = {"ios": "iOS", "tvos": "tvOS", "macos": "OSX"}
RIGHTS = ("application-identifier", "beta-reports-active", "com.apple.developer.team-identifier", "get-task-allow")
DOMAINS = "com.apple.developer.associated-domains"
LINKS = "applinks:everyfin.org"
SITE = pathlib.Path(__file__).resolve().parents[2] / "site/public/.well-known/apple-app-site-association"
MAC = pathlib.Path(__file__).resolve().parents[2] / "apps/client/macos/Shop.entitlements"
MAC_ID = "com.apple.application-identifier"
TEAM = "com.apple.developer.team-identifier"


class MissingLinks(ValueError):
    """An old profile for the right app, from before it opened links."""


def signing_rights(content, certificate, name, system):
    # Apple has signed it. Whether that is in order is for Apple to say, and here it is only taken out.
    opened = subprocess.run(["openssl", "smime", "-verify", "-noverify", "-inform", "der"], input=content, capture_output=True)
    if opened.returncode:
        raise ValueError("is no profile of Apple")
    try:
        profile = plistlib.loads(opened.stdout)
    except plistlib.InvalidFileException:
        raise ValueError("does not contain a readable profile")
    for field in ("Entitlements", "TeamIdentifier", "Platform", "ExpirationDate", "DeveloperCertificates"):
        if field not in profile:
            raise ValueError(f"is missing {field}. See docs/apple.md")
    rights = profile["Entitlements"]
    if len(profile["TeamIdentifier"]) != 1:
        raise ValueError("must name one team")
    [team] = profile["TeamIdentifier"]
    mac = system == "macos"
    identifier = MAC_ID if mac else "application-identifier"
    if SYSTEMS[system] not in profile["Platform"] and not (mac and "macOS" in profile["Platform"]):
        raise ValueError(f"is for {', '.join(profile['Platform'])} and not for {SYSTEMS[system]}")
    if identifier not in rights:
        raise ValueError(f"has no {identifier}. Make a profile for the App Store for {system}")
    if rights[identifier] != f"{team}.{name}":
        raise ValueError(f"is for {rights[identifier]} and not for {team}.{name}")
    if "ProvisionedDevices" in profile or profile.get("ProvisionsAllDevices") or rights.get("get-task-allow") or rights.get("com.apple.security.get-task-allow"):
        raise ValueError("is not for the App Store")
    if profile["ExpirationDate"] < datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None):
        raise ValueError(f"ended on {profile['ExpirationDate']:%Y-%m-%d}")
    if certificate not in profile["DeveloperCertificates"]:
        raise ValueError("does not know the certificate. It was made with another one")
    taken = {right: rights[right] for right in RIGHTS if right in rights}
    if system in ("ios", "macos"):
        try:
            [app] = json.loads(SITE.read_text())["applinks"]["details"]
            [site_id] = app["appIDs"]
        except (OSError, ValueError, KeyError, TypeError):
            raise ValueError(f"cannot be checked because {SITE.name} must name one app")
        if TEAM not in rights:
            raise ValueError(f"has no {TEAM}. Make a profile for the App Store for {system}")
        if site_id != rights[identifier] or rights[TEAM] != team:
            raise ValueError(f"does not match the team and app in {SITE.name} ({site_id})")
        if mac:
            # TN3125: App Sandbox and hardened runtime rights are unrestricted. Only identity comes from the profile.
            sandbox = plistlib.loads(MAC.read_bytes())
            for key in sandbox:
                if key in rights and rights[key] is not True:
                    raise ValueError(f"does not allow {key}. Check the Mac App Store profile")
            return sandbox | {key: rights[key] for key in (MAC_ID, TEAM, "beta-reports-active") if key in rights}
        allowed = rights.get(DOMAINS)
        if allowed != "*" and not (isinstance(allowed, list) and ("*" in allowed or LINKS in allowed)):
            raise MissingLinks(f"does not allow {LINKS}. Make a new iOS profile with Associated Domains. See docs/apple.md")
        taken[DOMAINS] = [LINKS]
    return taken


if __name__ == "__main__":
    path, certificate, app, system = sys.argv[1:]
    bundle = pathlib.Path(app, "Contents") if system == "macos" else pathlib.Path(app)
    name = plistlib.loads((bundle / "Info.plist").read_bytes())["CFBundleIdentifier"]
    try:
        rights = signing_rights(pathlib.Path(path).read_bytes(), pathlib.Path(certificate).read_bytes(), name, system)
    except ValueError as error:
        sys.exit(f"{path} {error}")
    sys.stdout.buffer.write(plistlib.dumps(rights))
