#!/usr/bin/env python3
"""apple_app.py <app>   Says what Apple's shop would turn a finished app down for, before it goes there.

apple_app.py --send <ios|tvos|macos>   Sends the package we just signed.

Some functions could tell one device from another, so Apple takes an app that uses one of them only with the reason in a file
PrivacyInfo.xcprivacy. The app has one, and so has every library in it that uses any, because the one of the app does not count
for them. What a program uses is among the names that it asks the system for, and nothing but names is read here. The list is
Apple's: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api"""
import os, pathlib, plistlib, re, subprocess, sys

sys.dont_write_bytecode = True
BUILD = pathlib.Path(__file__).resolve().parent.parent / "apps/client/build"
FILE = "PrivacyInfo.xcprivacy"
FOLDING_IOS = [27, 1]
NAMES = {
    "FileTimestamp": """_stat _fstat _lstat _fstatat _getattrlist _getattrlistbulk _fgetattrlist _getattrlistat _NSFileCreationDate
        _NSFileModificationDate _NSURLContentModificationDateKey _NSURLCreationDateKey fileModificationDate""",
    "SystemBootTime": "_mach_absolute_time systemUptime",
    "DiskSpace": """_statfs _fstatfs _statvfs _fstatvfs _NSFileSystemFreeSize _NSFileSystemSize _NSURLVolumeAvailableCapacityKey
        _NSURLVolumeAvailableCapacityForImportantUsageKey _NSURLVolumeAvailableCapacityForOpportunisticUsageKey _NSURLVolumeTotalCapacityKey""",
    "ActiveKeyboards": "activeInputModes",
    "UserDefaults": "_OBJC_CLASS_$_NSUserDefaults",
}


def find_faults(bundle, is_ours):
    facts = plistlib.loads((bundle / "Info.plist").read_bytes())
    program = facts["CFBundleExecutable"]
    # Without an answer Apple keeps a build back until somebody has gone through its questions.
    if is_ours and not isinstance(facts.get("ITSAppUsesNonExemptEncryption"), bool):
        yield f"{program} does not say whether Apple needs papers about its encryption"
    # With an older one Swift leaves out what follows the fold of an iPhone Duo, and says nothing. At home that may be so.
    if is_ours and "CI" in os.environ and facts.get("DTPlatformName") == "iphoneos":
        if [int(part) for part in facts["DTPlatformVersion"].split(".")] < FOLDING_IOS:
            yield f"{program} was built for iOS {facts['DTPlatformVersion']}, which knows no iPhone Duo"
    # Every name in a program ends with a zero, and begins after one.
    names = {part for part in (bundle / program).read_bytes().split(b"\0") if part.isascii()}
    file = bundle / FILE
    said = plistlib.loads(file.read_bytes())["NSPrivacyAccessedAPITypes"] if file.exists() else []
    reasons = {each["NSPrivacyAccessedAPIType"].removeprefix("NSPrivacyAccessedAPICategory") for each in said if each["NSPrivacyAccessedAPITypeReasons"]}
    for category, candidates in NAMES.items():
        used = [name for name in candidates.split() if name.encode() in names]
        if used and category not in reasons:
            yield f"{program} uses {', '.join(used)}, and {FILE} gives no reason for {category}"
        # What others say about their library is theirs to know.
        if is_ours and category in reasons and not used:
            yield f"{program} gives a reason for {category}, and uses nothing of it"


def mac_faults(contents):
    # Apple's list of required reason APIs does not apply to macOS.
    facts = plistlib.loads((contents / "Info.plist").read_bytes())
    for key, value in {
        "CFBundleIdentifier": "org.everyfin",
        "LSApplicationCategoryType": "public.app-category.entertainment",
        "LSMinimumSystemVersion": "12.0",
        "ITSAppUsesNonExemptEncryption": False,
    }.items():
        if facts.get(key) != value:
            yield f"The Mac app needs {key} set to {value}"
    if not re.fullmatch(r"[1-9][0-9]*", facts.get("CFBundleVersion", "")):
        yield "The Mac app has no build number"
    icon = facts.get("CFBundleIconFile", "")
    resources = contents / "Resources"
    if not ((icon and (resources / icon).with_suffix(".icns").is_file()) or
            (facts.get("CFBundleIconName") and (resources / "Assets.car").is_file())):
        yield "The Mac app has no icon"


def upload(command):
    delivery = None
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace") as tool:
        for line in tool.stdout:
            print(line, end="", flush=True)
            if match := re.search(r"\bDelivery UUID:\s*([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})\s*$", line, re.I):
                delivery = match[1]
    if tool.returncode:
        sys.exit("altool could not upload the build")
    if not delivery:
        sys.exit("altool gave no Delivery UUID for the upload.")
    return delivery


def send(system):
    suffix = "pkg" if system == "macos" else "ipa"
    packages = list((BUILD / system).glob(f"everyfin-*.{suffix}"))
    if len(packages) != 1:
        sys.exit(f"Expected one {system} package ending in .{suffix}, found {len(packages)}")
    [package] = packages
    platform = ["--platform", "macos"] if system == "macos" else []
    command = ["xcrun", "altool", "--upload-package", package, *platform,
               "--api-key", os.environ["KEY_ID"], "--api-issuer", os.environ["ISSUER"]]
    delivery = upload(command)
    if output := os.environ.get("GITHUB_OUTPUT"):
        with open(output, "a") as file:
            print(f"{system}={delivery}", file=file)


if __name__ == "__main__":
    if sys.argv[1] == "--send":
        send(sys.argv[2])
    else:
        app = pathlib.Path(sys.argv[1])
        if (app / "Contents").is_dir():
            faults = list(mac_faults(app / "Contents"))
        else:
            faults = [*find_faults(app, True), *(fault for part in sorted(app.glob("Frameworks/*.framework")) for fault in find_faults(part, False))]
        if faults:
            sys.exit("\n".join(faults))
