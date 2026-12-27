#!/usr/bin/env python3
"""notarise.py <image>   Has Apple's notary service look through a signed disk image, and attaches the ticket that it gives for it. macOS
then opens the image and the app in it without a warning. It takes a Mac with Xcode.

KEY_ID, ISSUER and API_PRIVATE_KEYS_DIR are those of a team key, which has to be at least a Developer, as for apple_answer.py.

It ends badly only when somebody has to do something: Apple says no, or does not let the key in. When Apple is away or slow it says so
and leaves the image as it is. That one is signed, and macOS asks Apple for a ticket that is not attached. What Apple says of all this:
https://developer.apple.com/documentation/security/customizing-the-notarization-workflow"""
import json, os, pathlib, re, subprocess, sys, time

# In seconds, for all of it. Apple says that 98 of 100 are through after a quarter of an hour.
PATIENCE = 30 * 60
PAUSE = 30
# What both of its tools end with when they are asked for something that they never do.
WRONG_USE = 64
KIND = "Developer ID Application"
GIVEN = ("KEY_ID", "ISSUER", "API_PRIVATE_KEYS_DIR")
ANEW = "delete the draft and run this job again"


def say(text, mark=""):
    for name in GIVEN[:2]:
        if os.environ.get(name):
            text = text.replace(os.environ[name], "***")
    # GitHub shows what stands behind a mark on the page of the run, and takes only one line for it.
    print(f"::{mark}::{' '.join(text.split())}" if mark else text, flush=True)


def fail(reason):
    say(reason, "error")
    sys.exit(1)


def find_key():
    return pathlib.Path(os.environ["API_PRIVATE_KEYS_DIR"], f"AuthKey_{os.environ['KEY_ID']}.p8")


def read_answer(text):
    try:
        answer = json.loads(text)
    except ValueError:
        return {}
    return answer if isinstance(answer, dict) else {}


class Notary:
    def __init__(self):
        self.deadline = time.monotonic() + PATIENCE

    def is_over(self):
        return time.monotonic() >= self.deadline

    def run(self, *words):
        """What a tool of Apple says, or why it does not. A refusal of the key ends everything, because no waiting helps there."""
        left = max(1, self.deadline - time.monotonic())
        try:
            done = subprocess.run(["xcrun", *map(str, words)], capture_output=True, text=True, errors="replace", timeout=left + PAUSE)
        except subprocess.TimeoutExpired:
            return None, "It took too long."
        said = f"{done.stdout}\n{done.stderr}".strip()
        if done.returncode == WRONG_USE:
            fail(f"It does not take that: {said}")
        if done.returncode and re.search(r"HTTP status code: 40[13]", said):
            fail(f"Apple does not let the key in, or an agreement waits for the owner at https://developer.apple.com/account. It says: {said}")
        return done, said

    def ask(self, word, *words):
        who = ("--key", find_key(), "--key-id", os.environ["KEY_ID"], "--issuer", os.environ["ISSUER"])
        done, said = self.run("notarytool", word, *words, *who, *(() if word == "log" else ("--output-format", "json")))
        return read_answer(done.stdout if done else ""), said

    def repeat(self, do):
        """Until there is something, or time is up."""
        while True:
            found, said = do()
            if found:
                return found
            say(said)
            if self.is_over():
                return None
            time.sleep(PAUSE)

    def send(self, image):
        def do():
            answer, said = self.ask("submit", image, "--no-wait")
            return answer.get("id"), said

        return self.repeat(do)

    def wait(self, name):
        def do():
            left = max(1, round(self.deadline - time.monotonic()))
            answer, said = self.ask("wait", name, "--timeout", f"{left}s")
            status = answer.get("status")
            return None if status == "In Progress" else status, said

        return self.repeat(do)

    def attach(self, image):
        def do():
            for word in ("staple", "validate"):
                done, said = self.run("stapler", word, image)
                if not done or done.returncode:
                    return False, said
            return True, said

        return self.repeat(do)


def is_signed(image):
    done = subprocess.run(["codesign", "-dvv", image], capture_output=True, text=True)
    return f"Authority={KIND}" in done.stdout + done.stderr


def main(words):
    [image] = words
    if not is_signed(image):
        say(f'{pathlib.Path(image).name} is not signed with a "{KIND}", so there is nothing to send to Apple. macOS warns about it as before.', "warning")
        return
    if not all(map(os.environ.get, GIVEN)):
        fail(f"The image is signed, but {', '.join(GIVEN)} are not all there. See docs/apple.md")
    if subprocess.run(["openssl", "pkey", "-in", find_key(), "-noout"], capture_output=True).returncode:
        fail("The image is signed, but the key for asking Apple is missing or damaged. It has to be the whole file from Apple. See docs/apple.md")
    notary = Notary()
    name = notary.send(image)
    if not name:
        say(f"The image could not be sent to Apple within {PATIENCE // 60} minutes. It is signed, but macOS warns about it. When Apple is back, {ANEW}.",
            "warning")
        return
    say(f"Apple has the image as {name}")
    status = notary.wait(name)
    if not status:
        say(f"Apple has not said within {PATIENCE // 60} minutes what it thinks of the image, which it knows as {name}. It is signed, but macOS "
            f"warns about it until Apple says yes. Then it opens on every Mac that is online. For one with its ticket attached, {ANEW}.", "warning")
        return
    log, said = notary.ask("log", name)
    if status != "Accepted":
        say(json.dumps(log, indent=2) if log else said)
        fail(f"Apple turned the image down ({status}). Its reasons are above.")
    for issue in log.get("issues") or []:
        say(json.dumps(issue))
    if not notary.attach(image):
        say("Apple has said yes, but its ticket could not be attached. macOS opens the image without a warning while it is online.", "warning")
        return
    say("Apple has said yes, and the ticket is attached.")


if __name__ == "__main__":
    main(sys.argv[1:])
