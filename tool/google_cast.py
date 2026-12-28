#!/usr/bin/env python3
"""For a build of the app for Android that has Google's code for casting in it.

Usage: google_cast.py add <list> <more>            puts the checksums of what that brings along into the <list> of the app
       google_cast.py take <list> <usual> <more>   writes down as <more> what is in the <list> and not among the <usual>
       google_cast.py licences <gradle> <file>     writes down the licences of what is in the code that <gradle> has fetched
       google_cast.py asleep <manifest> <mapping>  fails when something of Google's in it can begin before anybody casts
       google_cast.py loaded <heap> <mapping>      names what is loaded of it in a program, whose heap Android has written down.
                                                   See `google` in tool/device/android.sh
"""
import json, pathlib, re, struct, sys, zipfile
import xml.etree.ElementTree as xml

SPACE = "https://schema.gradle.org/dependency-verification"
COMPONENTS, ARTIFACT = f"{{{SPACE}}}components", f"{{{SPACE}}}artifact"
ANDROID = "{http://schemas.android.com/apk/res/android}"
# Reports.kt speaks with Android alone, also where Google's code is of no use.
GOOGLES = re.compile(r"com\.google\.(android\.(gms|datatransport)|firebase)\.|androidx\.mediarouter\.|org\.everyfin\.cast\.(?!Reports)")
HEAD = """Google Cast SDK for Android

Copyright Google LLC. This is Google's software and not open source. What Google allows is at

https://developer.android.com/studio/terms

https://developers.google.com/cast/docs/terms

{}

What is open source in it, as Google names it, with the licence of each:"""
BEGINNINGS = "org.everyfin.Beginnings"
PARTS = {"activity", "activity-alias", "provider", "receiver", "service"}

xml.register_namespace("", SPACE)


def read(path: pathlib.Path) -> tuple[xml.ElementTree, dict[tuple, xml.Element]]:
    tree = xml.parse(path)
    return tree, {tuple(sorted(component.items())): component for component in tree.getroot().find(COMPONENTS)}


def names(component: xml.Element | None) -> set[str]:
    return set() if component is None else {artifact.get("name") for artifact in component.iter(ARTIFACT)}


def write(tree: xml.ElementTree, path: pathlib.Path) -> None:
    xml.indent(tree, "   ")
    tree.write(path, encoding="UTF-8", xml_declaration=True)


def add(path: pathlib.Path, more: pathlib.Path) -> None:
    tree, known = read(path)
    for key, component in read(more)[1].items():
        if key in known:
            known[key].extend(artifact for artifact in component if artifact.get("name") not in names(known[key]))
        else:
            tree.getroot().find(COMPONENTS).append(component)
    write(tree, path)


def take(path: pathlib.Path, usual: pathlib.Path, more: pathlib.Path) -> None:
    tree, there = read(path)
    known = read(usual)[1]
    for key, component in there.items():
        for artifact in [artifact for artifact in component if artifact.get("name") in names(known.get(key))]:
            component.remove(artifact)
        if not len(component):
            tree.getroot().find(COMPONENTS).remove(component)
    write(tree, more)


def find_licences(gradle: pathlib.Path) -> tuple[list[str], dict[str, set[str]]]:
    """The parts of Google's code with their versions, and each licence in there with the names of what has it."""
    files = sorted(gradle.glob("caches/modules-2/files-2.1/com.google.android.gms/*/*/*/*.aar"))
    texts = {}
    for file in files:
        with zipfile.ZipFile(file) as part:
            whole = part.read("third_party_licenses.txt")
            for name, place in json.loads(part.read("third_party_licenses.json")).items():
                text = whole[place["start"]:place["start"] + place["length"]].decode("utf-8", "replace")
                # Many have the same one, and only the lines are broken in another way.
                texts.setdefault(" ".join(text.split()), (text.strip("\n"), set()))[1].add(name)
    return [file.stem for file in files], dict(texts.values())


def licences(gradle: pathlib.Path, file: pathlib.Path) -> None:
    parts, texts = find_licences(gradle)
    texts = sorted((sorted(names, key=str.lower), text) for text, names in texts.items())
    file.write_text("\n\n".join([HEAD.format(", ".join(parts)), *(f"{', '.join(names)}\n\n{text}" for names, text in texts)]) + "\n")


def find_awake(manifest: pathlib.Path, mapping: pathlib.Path) -> list[str]:
    """What Android could start in the <manifest>, also because it does not ask us, and what stands in the <mapping> of the
    compiler where it has made one class of several. Android loads all of such a class for any of them."""
    app = xml.parse(manifest).getroot().find("application")
    awake = [part.get(f"{ANDROID}name") for part in app if part.tag in PARTS and part.get(f"{ANDROID}enabled") != "false"]
    awake = [name for name in awake if name.startswith(("com.google.", "androidx.mediarouter."))]
    if (asked := app.get(f"{ANDROID}appComponentFactory")) != BEGINNINGS:
        awake.append(f"what {asked} lets begin in place of {BEGINNINGS}")
    return awake + (["classes that are one with those of others"] if "$r8$classId" in mapping.read_text() else [])


def asleep(manifest: pathlib.Path, mapping: pathlib.Path) -> None:
    if awake := find_awake(manifest, mapping):
        sys.exit("Of Google's code for casting, this can begin before anybody casts: " + ", ".join(awake))


def find_loaded(heap: pathlib.Path, mapping: pathlib.Path) -> tuple[int, list[str]]:
    """How many classes there are in the <heap>, and which of them are Google's or only there for those."""
    data = heap.read_bytes()
    at = data.index(b"\0") + 1
    size, = struct.unpack_from(">I", data, at)
    at += 12
    texts, classes = {}, []
    while at < len(data):
        kind, _, length = struct.unpack_from(">BII", data, at)
        body, at = at + 9, at + 9 + length
        if kind == 1:  # A text, by its number.
            texts[data[body:body + size]] = data[body + size:at].decode("utf-8", "replace")
        elif kind == 2:  # A class that is loaded, with the number of its name.
            classes.append(data[body + 8 + size:body + 8 + 2 * size])
    real = dict(match.groups()[::-1] for match in re.finditer(r"^(\S+) -> (\S+):$", mapping.read_text(), re.M))
    names = [texts[name].replace("/", ".") for name in classes]
    return len(names), sorted(name for name in (real.get(name, name) for name in names) if GOOGLES.match(name))


def loaded(heap: pathlib.Path, mapping: pathlib.Path) -> None:
    number, googles = find_loaded(heap, mapping)
    print(*googles, f"{len(googles)} of {number} classes are Google's for casting", sep="\n")


if __name__ == "__main__":
    {"add": add, "take": take, "licences": licences, "asleep": asleep, "loaded": loaded}[sys.argv[1]](*map(pathlib.Path, sys.argv[2:]))
