#!/usr/bin/env python3
"""apple_profile.py <profile> <certificate> <app> <ios|tvos>   Prints the rights that the app gets from a profile of Apple, as
its signature wants them. When Apple's shop would not take the app with this profile and this certificate, it says why instead."""
import datetime, json, pathlib, plistlib, subprocess, sys

SYSTEMS = {"ios": "iOS", "tvos": "tvOS"}
RIGHTS = ("application-identifier", "beta-reports-active", "com.apple.developer.team-identifier", "get-task-allow")
DOMAINS = "com.apple.developer.associated-domains"
LINKS = "applinks:everyfin.org"
SITE = pathlib.Path(__file__).resolve().parents[2] / "site/public/.well-known/apple-app-site-association"


class MissingLinks(ValueError):
    """An old profile for the right app, from before it opened links."""


def signing_rights(content, certificate, name, system):
    # Apple has signed it. Whether that is in order is for Apple to say, and here it is only taken out.
    opened = subprocess.run(["openssl", "smime", "-verify", "-noverify", "-inform", "der"], input=content, capture_output=True)
    if opened.returncode:
        raise ValueError("is no profile of Apple")
    profile = plistlib.loads(opened.stdout)
    rights = profile["Entitlements"]
    [team] = profile["TeamIdentifier"]
    if SYSTEMS[system] not in profile["Platform"]:
        raise ValueError(f"is for {', '.join(profile['Platform'])} and not for {SYSTEMS[system]}")
    if rights["application-identifier"] != f"{team}.{name}":
        raise ValueError(f"is for {rights['application-identifier']} and not for {team}.{name}")
    if "ProvisionedDevices" in profile or profile.get("ProvisionsAllDevices") or rights.get("get-task-allow"):
        raise ValueError("is not for the App Store")
    if profile["ExpirationDate"] < datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None):
        raise ValueError(f"ended on {profile['ExpirationDate']:%Y-%m-%d}")
    if certificate not in profile["DeveloperCertificates"]:
        raise ValueError("does not know the certificate. It was made with another one")
    taken = {right: rights[right] for right in RIGHTS if right in rights}
    if system == "ios":
        try:
            [app] = json.loads(SITE.read_text())["applinks"]["details"]
            [identifier] = app["appIDs"]
        except (OSError, ValueError, KeyError, TypeError):
            raise ValueError(f"cannot be checked because {SITE.name} must name one app")
        if identifier != rights["application-identifier"] or rights.get("com.apple.developer.team-identifier") != team:
            raise ValueError(f"does not match the team and app in {SITE.name} ({identifier})")
        allowed = rights.get(DOMAINS)
        if allowed != "*" and not (isinstance(allowed, list) and ("*" in allowed or LINKS in allowed)):
            raise MissingLinks(f"does not allow {LINKS}. Make a new iOS profile with Associated Domains. See docs/apple.md")
        taken[DOMAINS] = [LINKS]
    return taken


if __name__ == "__main__":
    path, certificate, app, system = sys.argv[1:]
    name = plistlib.loads(pathlib.Path(app, "Info.plist").read_bytes())["CFBundleIdentifier"]
    try:
        rights = signing_rights(pathlib.Path(path).read_bytes(), pathlib.Path(certificate).read_bytes(), name, system)
    except ValueError as error:
        sys.exit(f"{path} {error}")
    sys.stdout.buffer.write(plistlib.dumps(rights))
