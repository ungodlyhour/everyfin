#!/usr/bin/env python3
"""Finds what would only fail once somebody uses it in a browser. The compiler takes all of it without a word.

  tool/web_code.py [file.dart]...

Goes through the given files and whatever of ours they import, by default all that the web app is made of. In there may be
- none of the libraries that only devices have, such as dart:io. Each platform brings what stands on them.
- no whole number that JavaScript cannot hold: there one is exact up to 53 bits, shifts and masks keep 32 of them, and what
  reads or writes 64 at once throws. packages/core/lib/src/wide_numbers.dart has what to use instead.
- no method of an extension or extension type whose named parameters are in another order than that of the alphabet. The
  compiler for WebAssembly (Dart 3.14.4) mixes them up as soon as somebody holds such a method as a value: with
  `final get = api.getArtists`, `get(parentId: ...)` arrives as another parameter, or ends the page.
"""
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
packages = {"core": root / "packages/core/lib", "cast": root / "packages/cast/lib", "jellyfin_api": root / "packages/jellyfin_api/lib", "client": root / "apps/client/lib"}
starts = [
    root / "packages/core/lib/core.dart",
    root / "packages/jellyfin_api/lib/jellyfin_api.dart",
    root / "apps/client/lib/main_web.dart",
]

only_devices = {"dart:io", "dart:isolate", "dart:ffi", "dart:mirrors", "dart:cli"}
directive = re.compile(r"^(?:import|export|part)\s+'([^']+)'((?:\s*if\s*\([^)]*\)\s*'[^']+')*)", re.M)
choice = re.compile(r"if\s*\(\s*dart\.library\.(\w+)[^)]*\)\s*'([^']+)'")
in_browsers = {"js_interop", "js_interop_unsafe", "html", "js_util", "ui_web"}

exact = 2**53
word = 2**32
number = r"0x[0-9a-fA-F_]+|\d[\d_]*"
wide = [
    (re.compile(r"\b[gs]etU?[iI]nt64\b|\b(?:Ui|I)nt64List\b"), "reads or writes 64 bits at once"),
    (re.compile(r"\bto(?:Uns|S)igned\((?:3[3-9]|[4-9]\d|\d{3,})\)"), "keeps more than 32 bits"),
    (re.compile(r"(?:<<|>>>?)=?\s*(?:3[2-9]|[4-9]\d|\d{3,})\b"), "shifts by 32 or more"),
]
shifted = re.compile(rf"(?<![\w.])({number})\s*<<\s*(\d+)\b")
literal = re.compile(rf"(?<![\w.$])({number})(?![\w.]*\.\d|\.\d|e)")
masked = re.compile(rf"[&|^]\s*({number})\b|(?<![\w.])({number})\s*[&|^](?![&|])")


def value(text):
    return int(text.replace("_", ""), 0) if text.startswith("0x") else int(text.replace("_", ""))


def without_words(code):
    """The same places, with nothing in comments and in texts. What is worked out inside of a text goes with it."""
    parts = re.compile(r"//[^\n]*|/\*.*?\*/|r?'''.*?'''|r?\"\"\".*?\"\"\"|r'[^'\n]*'|r\"[^\"\n]*\"|'(?:\\.|[^'\\\n])*'|\"(?:\\.|[^\"\\\n])*\"", re.S)
    return parts.sub(lambda found: re.sub(r"[^\n]", " ", found[0]), code)


def faults_of(code):
    """What is wrong in [code], with its line."""
    found = []
    for number_of_line, line in enumerate(without_words(code).split("\n"), 1):
        reasons = [reason for pattern, reason in wide if pattern.search(line)]
        reasons += ["makes a number of more than 32 bits with a shift" for a, by in shifted.findall(line) if int(by) < 32 and value(a) << int(by) >= word]
        reasons += ["has a number of more than 53 bits" for text in literal.findall(line) if value(text) > exact]
        reasons += ["masks with more than 32 bits" for pair in masked.findall(line) if value(pair[0] or pair[1]) >= word]
        found += [(number_of_line, reason) for reason in dict.fromkeys(reasons)]
    return found


extension = re.compile(r"^extension\b(?:\s+type)?(?:\s+const)?\s*(\w*)[^{]*\{", re.M)


def end_of(code, at):
    """The place of what closes the bracket at [at]."""
    depth = 0
    for place in range(at, len(code)):
        depth += (code[place] in "({[") - (code[place] in ")}]")
        if depth == 0:
            return place
    return len(code)


def parts_of(text, ends):
    """[text] cut at each of [ends] that is in no bracket, as pairs of a place and what stands from there on."""
    at = start = 0
    while at < len(text):
        if text[at] in "({[":
            at = end_of(text, at)
        elif text[at] in ends:
            yield start, text[start:at]
            start = at + 1
        at += 1
    yield start, text[start:]


def members_of(code):
    """What the extensions in [code] have, each with its place. One with a body in brackets begins the next one."""
    for start in extension.finditer(code):
        first = start.end()
        for at, member in parts_of(code[first : end_of(code, first - 1)], ";"):
            while member:
                opened = re.match(r"[^({=]*\(", member)
                body = member.find("{", end_of(member, opened.end() - 1)) if opened else member.find("{")
                arrow = member.find("=", end_of(member, opened.end() - 1)) if opened else member.find("=")
                size = end_of(member, body) + 1 if body >= 0 and not 0 <= arrow < body else len(member)
                yield start[1], first + at, member[:size]
                at, member = at + size, member[size:]


def mixed_up(code):
    """The methods whose named parameters WebAssembly may mix up, with their lines. Those of a type itself are safe."""
    code, found = without_words(code), []
    for whose, at, member in members_of(code):
        opened = re.match(r"[^({=]*?([\w.]+)\s*(?:<[^(){}]*>)?\s*\(", member)
        if not opened or opened[1].split(".")[0] in ("Function", whose) or re.match(r"\s*(?:static|factory)\b", member):
            continue
        parameters = member[opened.end() : end_of(member, opened.end() - 1)]
        while parameters != (plain := re.sub(r"<[^<>=;]*>", "", parameters)):
            parameters = plain
        brackets = [part for _, part in parts_of(parameters, ",") if part.lstrip().startswith("{")]
        parts = [part for _, part in parts_of(brackets[0].strip()[1:-1], ",") if part.strip()] if brackets else []
        names = [re.match(r".*?(\w+)\s*(?:=.*)?$", part, re.S)[1] for part in parts]
        if names != sorted(names):
            line = code.count("\n", 0, at + opened.start(1)) + 1
            found.append((line, f"{opened[1]} has named parameters in another order than that of the alphabet"))
    return found


def imports_of(code, file):
    """The files and libraries that a browser gets with [file]."""
    for target, others in directive.findall(code):
        target = next((other for library, other in choice.findall(others) if library in in_browsers), target)
        if target.startswith("package:"):
            name, _, path = target[len("package:"):].partition("/")
            if name in packages:
                yield packages[name] / path
        elif target.startswith("dart:"):
            yield target
        else:
            yield (file.parent / target).resolve()


def check(files):
    faults, seen, waiting = [], set(), [(file.resolve(), None) for file in files]
    while waiting:
        file, whose = waiting.pop()
        if file in seen:
            continue
        seen.add(file)
        code = file.read_text()
        faults += [(file, line, reason) for line, reason in ([] if file.name.endswith(".g.dart") else faults_of(code)) + mixed_up(code)]
        for target in imports_of(code, file):
            if isinstance(target, Path):
                waiting.append((target, file))
            elif target in only_devices:
                faults.append((file, 1, f"imports {target}, which no browser has" + (f". It comes in through {whose.name}" if whose else "")))
    return faults, seen


if __name__ == "__main__":
    faults, seen = check([Path(name) for name in sys.argv[1:]] or starts)
    for file, line, reason in sorted(faults, key=lambda fault: (str(fault[0]), fault[1])):
        print(f"{file.relative_to(root) if file.is_relative_to(root) else file}:{line} {reason}")
    print(f"{len(seen)} files, {len(faults)} faults")
    sys.exit(1 if faults else 0)
