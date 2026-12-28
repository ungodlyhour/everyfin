#!/usr/bin/env python3
"""Looks into a package for LG TVs, as a TV gets it: tool/webos_package.py <package>

Says all that is in it and all that it may ask the TV, a line each. tool/toolchain/package_webos.txt has the same lines, which
tool/build_webos.sh compares. It fails when the app is not the one of this code, when a TV could not start it, and when it has another
engine than the one that was looked at, or anything of LG's kit, which nobody may hand on.
"""
import hashlib, io, json, os, pathlib, re, sys, tarfile, typing

ROOT = pathlib.Path(__file__).resolve().parent.parent
ENGINE = "lib/libflutter_engine.so"
LG = re.compile(rb"libflutter_common|libflutter_webos_media|flutter-conf\.json|lge\.com/|LG Electronics")
# What is open says whose it is: in the licences, and with the name that one of them has in the list of the app.
LICENCES = re.compile(r"/licences/|/NOTICES")
LICENCE_NAME = b"webOS OSE (LG Electronics)"


class Package(typing.NamedTuple):
    about: dict  # What the packer wrote down about it.
    info: dict  # appinfo.json, by which the TV knows it.
    files: dict
    programs: set  # Those that may be started.


def split(data):
    """The parts of the archive around it, by their names."""
    if data[:8] != b"!<arch>\n":
        raise ValueError("This is no package")
    at, parts = 8, {}
    while at + 60 <= len(data):
        name, size = data[at : at + 16].decode().strip().rstrip("/"), int(data[at + 48 : at + 58])
        parts[name] = data[at + 60 : at + 60 + size]
        at += 60 + size + size % 2
    return parts


def read(package):
    parts = split(pathlib.Path(package).read_bytes())
    with tarfile.open(fileobj=io.BytesIO(parts["control.tar.gz"])) as tar:
        control = tar.extractfile("control").read().decode()
    about = dict(re.findall(r"^([\w-]+): (.*)$", control, re.MULTILINE))
    with tarfile.open(fileobj=io.BytesIO(parts["data.tar.gz"])) as tar:
        app = f"usr/palm/applications/{about['Package']}/"
        members = {member.name.removeprefix("./").removeprefix(app): member for member in tar if not member.isdir()}
        files = {name: tar.extractfile(member).read() if member.isfile() else b"" for name, member in members.items()}
    # The packer adds this one.
    files.pop(f"usr/palm/packages/{about['Package']}/packageinfo.json", None)
    if "appinfo.json" not in files:
        raise ValueError(f"The package calls itself {about['Package']}, and has no app of that name")
    return Package(about, json.loads(files["appinfo.json"]), files, {name for name, member in members.items() if member.isfile() and member.mode & 0o111})


def find_faults(package, wanted, version, engine):
    """What nobody should get, in sentences."""
    about, info, files, programs = package
    faults = []
    for what, found, right in (
        ("ID", {about["Package"], info["id"]}, wanted["id"]),
        ("version", {about["Version"], info["version"]}, version),
        ("processor", {about["Architecture"]}, "arm"),
    ):
        if found != {right}:
            faults.append(f"The {what} is {' or '.join(sorted(found))}, and should be {right}")
    if info["main"] not in programs:
        faults.append(f"The TV cannot start {info['main']}")
    if hashlib.sha256(files.get(ENGINE, b"")).hexdigest() != engine:
        faults.append(f"{ENGINE} is not the engine that webos_engine.sha256 describes")
    for name, content in files.items():
        if not LICENCES.search(name) and (found := LG.search(content.replace(LICENCE_NAME, b"")) or LG.search(name.encode())):
            faults.append(f"{name} has something of LG's in it: {found[0].decode()}")
    return faults


def describe(package):
    return sorted([*package.files, *package.info.get("requiredACG", [])])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    package = read(sys.argv[1])
    wanted = json.loads((ROOT / "apps/client/webos/meta/appinfo.json").read_text())
    version = re.search(r"^version: (.+)$", (ROOT / "apps/client/pubspec.yaml").read_text(), re.MULTILINE)[1]
    # As for tool/build_webos.sh, which makes the package.
    engine = "webos_4_engine" if os.environ.get("FOR_WEBOS_4") == "yes" else "webos_engine"
    sums = dict(reversed(line.split()) for line in (ROOT / f"tool/toolchain/{engine}.sha256").read_text().splitlines())
    faults = find_faults(package, wanted, version, sums["engine/libflutter_engine.so"])
    print("\n".join(faults or describe(package)))
    sys.exit(bool(faults))
