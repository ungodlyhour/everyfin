#!/usr/bin/env python3
"""try_apple_keys.py <folder> [macos]   Makes a folder for APPLE_KEYS with shop and installer certificates and three profiles,
or with the argument macos just the certificate for a download. They are good for trying tool/toolchain/sign_apple.sh with
TRY_SIGNING=yes and for nothing else: Apple and its devices know none of them."""
import datetime, pathlib, plistlib, subprocess, sys

TEAM = "82V59FJ77X"
NAME = "org.everyfin"
PASSWORD = "only for trying"
SHOP, DOWNLOAD = "Apple Distribution", "Developer ID Application"
INSTALLER = "3rd Party Mac Developer Installer"
PLATFORMS = {"ios": ["iOS", "xrOS", "visionOS"], "tvos": ["tvOS"], "macos": ["OSX"]}


def openssl(*words, given=None):
    return subprocess.run(["openssl", *map(str, words)], input=given, check=True, capture_output=True).stdout


def write_certificate(folder, kind=SHOP, days=2):
    key, certificate = folder / "key.pem", folder / "certificate.pem"
    (folder / "request.cnf").write_text("[req]\ndistinguished_name=who\n[who]\n[ways]\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n")
    openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", days, "-config", folder / "request.cnf", "-extensions", "ways",
            "-subj", f"/UID={TEAM}/CN={kind}: Nobody ({TEAM})/OU={TEAM}/O=Nobody/C=GB", "-keyout", key, "-out", certificate)
    (folder / "password").write_text(f"{PASSWORD}\n")
    openssl("pkcs12", "-export", "-inkey", key, "-in", certificate, "-passout", f"pass:{PASSWORD}", "-out", folder / "distribution.p12")


def profile_file(system):
    return "macos.provisionprofile" if system == "macos" else f"{system}.mobileprovision"


def write_profile(folder, system, rights={}, domains="*", team=TEAM, **changes):
    profile = {
        "Name": "For trying",
        "TeamIdentifier": [team],
        "Platform": PLATFORMS[system],
        "ExpirationDate": datetime.datetime.now() + datetime.timedelta(days=2),
        "DeveloperCertificates": [openssl("x509", "-in", folder / "certificate.pem", "-outform", "der")],
        "Entitlements": {
            ("com.apple.application-identifier" if system == "macos" else "application-identifier"): f"{team}.{NAME}",
            "beta-reports-active": True,
            "com.apple.developer.team-identifier": team,
            "get-task-allow": False,
            "keychain-access-groups": [f"{team}.*", "com.apple.token"],
            **({"com.apple.developer.associated-domains": domains} if domains is not None else {}),
        } | rights,
    } | changes
    openssl("smime", "-sign", "-nodetach", "-binary", "-outform", "der", "-signer", folder / "certificate.pem", "-inkey", folder / "key.pem",
            "-out", folder / profile_file(system), given=plistlib.dumps(profile))


if __name__ == "__main__":
    folder = pathlib.Path(sys.argv[1])
    folder.mkdir(mode=0o700)
    if sys.argv[2:] == ["macos"]:
        write_certificate(folder, DOWNLOAD)
    else:
        write_certificate(folder)
        installer = folder / "installer"
        installer.mkdir()
        write_certificate(installer, INSTALLER)
        for system in PLATFORMS:
            write_profile(folder, system)
