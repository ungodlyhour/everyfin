#!/usr/bin/env python3
"""tool/packages.py <version> <release folder> stages everything in <folder>/packages/<version>.

Use the final, signed downloads. Pass the ASCII-armoured signing key in EVERYFIN_SIGNING_KEY.
Only the build of the toolbox needs the network. The key goes to the isolated container on stdin.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
RECIPES = ROOT / "packaging"
GITHUB = "https://github.com/ungodlyhour/everyfin"
SITE = "https://everyfin.org"
WORK = Path("/work")


def run(*args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def read(*args, **kwargs):
    return subprocess.check_output(args, text=True, **kwargs)


def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def render(source, values):
    return re.sub(r"@(\w+)@", lambda field: values[field[1]], (RECIPES / source).read_text())


def desktops(folder, out, version):
    stem = f"everyfin-{version}"
    image = folder / f"{stem}-x86_64.AppImage"
    windows = folder / f"{stem}-windows-x64.zip"
    mac = folder / f"{stem}.dmg"
    # If the catalogue already exists, never mix files from different builds.
    sums = {file.name: sha(file) for file in (image, windows, mac)}
    catalogue = folder / "newest.json"
    if catalogue.exists():
        release = json.loads(catalogue.read_text())
        if release["version"] != version or any(release["files"][name]["sha256"] != value for name, value in sums.items()):
            raise ValueError("The files do not match newest.json")
    with zipfile.ZipFile(windows) as archive:
        archive.getinfo("Everyfin/everyfin.exe")
    run(ROOT / "tool/toolchain/aur.sh", version, sums[image.name], out / "aur")
    # Use the working tap and bucket as templates, just as aur.sh uses the working PKGBUILD.
    shutil.copytree(RECIPES / "homebrew", out / "homebrew")
    cask = out / "homebrew/Casks/everyfin.rb"
    text = re.sub(r'(?m)^  version ".*"$', f'  version "{version}"', cask.read_text())
    cask.write_text(re.sub(r'(?m)^  sha256 ".*"$', f'  sha256 "{sums[mac.name]}"', text))

    bucket = Path("scoop/bucket/everyfin.json")
    manifest = json.loads((RECIPES / bucket).read_text())
    manifest["version"] = version
    url = manifest["autoupdate"]["architecture"]["64bit"]["url"].replace("$version", version)
    manifest["architecture"]["64bit"] = dict(url=url, hash=sums[windows.name])
    (out / bucket).parent.mkdir(parents=True)
    (out / bucket).write_text(json.dumps(manifest, indent=4) + "\n")
    return image


def unpack(image, out):
    # Read squashfs without executing any code from a download in the signing container.
    data = image.read_bytes()
    offset = next(match.start() for match in re.finditer(b"hsqs", data) if data[match.start()+28:match.start()+32] == b"\x04\0\0\0")
    run("unsquashfs", "-no-progress", "-offset", str(offset), image)
    # The same tree, launcher, desktop file and marker as on Arch. Only there a name says that nothing was built from source.
    run("bash", "-euc", 'CARCH=x86_64; source "$1"; pkgname=everyfin; pkgdir=$PWD/payload; package', "package", out / "aur/PKGBUILD")
    return Path.cwd() / "payload"


def deb(tree, version, release):
    name = f"everyfin_{version}-1_amd64.deb"
    docs = tree / "usr/share/doc/everyfin"
    docs.mkdir(parents=True)
    shutil.copyfile(ROOT / "LICENSE", docs / "copyright")
    control = tree / "DEBIAN"
    control.mkdir()
    (control / "control").write_text(render("deb/control", dict(version=version)))
    run("dpkg-deb", "--root-owner-group", "--build", tree, release / name)
    return name


def rpm(tree, version, release, key):
    # Both distributions provide these sonames, although they give the packages different names.
    app = tree / "usr/lib/everyfin"
    libs = list((app / "lib").glob("*.so*"))
    needed = read("readelf", "-d", app / "everyfin", *libs)
    system = set(re.findall(r"\(NEEDED\).*?\[(.*?)\]", needed)) - {file.name for file in libs}
    requires = "\n".join(f"Requires: {lib}()(64bit)" for lib in sorted(system))
    spec = Path("everyfin.spec")
    spec.write_text(render("rpm/everyfin.spec", dict(version=version, requires=requires)))
    run("rpmbuild", "-bb", "--quiet", "--define", f"_topdir {Path.cwd()}", "--define", "_buildhost everyfin.org", spec)
    package, = Path("RPMS/x86_64").glob("*.rpm")
    run("rpmsign", "--define", "__gpg /usr/bin/gpg", "--define", f"_gpg_name {key}",
        "--define", "_gpg_digest_algo sha256", "--addsign", package)
    shutil.copyfile(package, release / package.name)


def arch(version, out, release, key):
    # The recipe of the AUR, which finds here what it would have fetched and unpacked.
    work = Path("arch")
    (work / "src").mkdir(parents=True)
    Path("squashfs-root").rename(work / "src/squashfs-root")
    recipe = (out / "aur/PKGBUILD").read_text()
    (work / "PKGBUILD").write_text(f"{recipe}\npkgname=everyfin\nprovides=()\nconflicts=()\nsource=()\nnoextract=()\nsha256sums=()\n")
    run("makepkg", "--noextract", "--nodeps", "--sign", "--key", key, cwd=work,
        env=dict(os.environ, CARCH="x86_64", PACKAGER="Everyfin <hello@everyfin.org>", PKGDEST=str(release), PKGEXT=".pkg.tar.zst"))


def sign(file, key, output):
    run("gpg", "--batch", "--local-user", key, "--digest-algo", "SHA256", "--armor", "--output", output,
        "--clearsign" if output.name == "InRelease" else "--detach-sign", file)


def indexes(site, release, version, deb_name, key, github, origin):
    apt = site / "apt"
    apt.mkdir(parents=True)
    public = read("gpg", "--armor", "--export", key)
    # deb822 supports a key scoped to just this repository, including on Ubuntu 22.04.
    inline = "\n".join(" " + (line or ".") for line in public.splitlines())
    (site / "everyfin.sources").write_text(
        f"Types: deb\nURIs: {origin}/linux/apt/\nSuites: ./\nArchitectures: amd64\nSigned-By:\n{inline}\n")
    packages = read("apt-ftparchive", "packages", deb_name, cwd=release)
    (apt / "Packages").write_text(packages.replace("Filename: ", f"Filename: pool/v{version}/"))
    (apt / "Release").write_text(read("apt-ftparchive", "-o", "APT::FTPArchive::Release::Origin=Everyfin", "release", ".", cwd=apt))
    sign(apt / "Release", key, apt / "InRelease")
    sign(apt / "Release", key, apt / "Release.gpg")

    repo = site / "rpm"
    repo.mkdir()
    # dnf follows xml:base. zypper resolves the same href against the site, which redirects it.
    pool = Path("pool") / f"v{version}"
    pool.mkdir(parents=True)
    package, = release.glob("*.rpm")
    shutil.copyfile(package, pool / package.name)
    run("createrepo_c", "--quiet", "--no-database", "--baseurl", f"{github}/releases/download/",
        "--outputdir", repo, pool.parent)
    index = repo / "repodata/repomd.xml"
    sign(index, key, index.with_suffix(".xml.asc"))
    index.with_suffix(".xml.key").write_text(public)
    (site / "everyfin.repo").write_text(
        f"[everyfin]\nname=Everyfin\nbaseurl={origin}/linux/rpm/\nenabled=1\nautorefresh=1\n"
        f"gpgcheck=1\nrepo_gpgcheck=1\ngpgkey={origin}/linux/rpm/repodata/repomd.xml.key\n")

    arch = site / "arch"
    arch.mkdir()
    package, = release.glob("*.pkg.tar.zst")
    run("repo-add", "--quiet", "--sign", "--key", key, arch / "everyfin.db.tar.gz", package)
    # pacman asks for the short names, which are links here. The site only has files.
    for file in arch.glob("*.tar.gz*"):
        file.replace(arch / file.name.replace(".tar.gz", ""))
    (site / "everyfin.asc").write_text(public)
    if any(file.stat().st_size >= 25_000_000 for file in site.rglob("*")):
        raise ValueError("Only indexes and public keys belong on the site")


def build(folder, version, out, key, github, origin):
    image = desktops(folder, out, version)
    release = out / "release"
    release.mkdir()
    tree = unpack(image, out)
    rpm(tree, version, release, key)
    arch(version, out, release, key)
    package = deb(tree, version, release)
    indexes(out / "site/public/linux", release, version, package, key, github, origin)


def inside(versions, test):
    if test:
        run("gpg", "--batch", "--passphrase", "", "--quick-gen-key", "Everyfin test", "rsa3072", "sign", "1d")
    else:
        run("gpg", "--batch", "--import")
    keys = read("gpg", "--with-colons", "--list-secret-keys")
    if keys.count("sec:") != 1:
        raise ValueError("Use one signing key for all repositories")
    key = next(line.split(":")[9] for line in keys.splitlines() if line.startswith("fpr:"))
    for version in versions:
        with tempfile.TemporaryDirectory(dir=WORK) as work, tempfile.TemporaryDirectory(dir="/out") as staging:
            os.chdir(work)
            build(Path("/release"), version, Path(staging), key,
                  "http://127.0.0.1:8765" if test else GITHUB, "http://127.0.0.1:8765" if test else SITE)
            os.chdir(WORK)
            Path(staging).rename(Path("/out") / version)


def version_number(value):
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", value):
        raise argparse.ArgumentTypeError("Expected a version like 0.6.1")
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version", type=version_number)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--test-upgrade-from", type=version_number)
    args = parser.parse_args()
    versions = [args.version]
    folder = args.folder.resolve(strict=True)
    secret = os.environ.pop("EVERYFIN_SIGNING_KEY", "")
    output = folder / "packages"
    if args.test_upgrade_from:
        versions.insert(0, args.test_upgrade_from)
        output = folder / "test-packages"
        secret = ""
    elif not secret:
        parser.error("Set EVERYFIN_SIGNING_KEY to the ASCII-armoured repository signing key")
    for version in versions:
        if (output / version).exists():
            parser.error(f"{output / version} already exists. Use a fresh release folder.")
    output.mkdir(exist_ok=True)
    image = read("docker", "build", "-q", "-", stdin=(RECIPES / "Dockerfile").open())
    run("docker", "run", "--rm", "-i", "--network=none", "--user", f"{os.getuid()}:{os.getgid()}",
        "-v", f"{ROOT}:/code:ro", "-v", f"{folder}:/release:ro", "-v", f"{output}:/out", "-e", "AUR_MAINTAINER",
        image.strip(), "python3", "/code/tool/packages.py", "--inside", "test" if args.test_upgrade_from else "release",
        *versions, input=secret.encode())


if __name__ == "__main__":
    if sys.argv[1:2] == ["--inside"]:
        inside(sys.argv[3:], sys.argv[2] == "test")
    else:
        main()
