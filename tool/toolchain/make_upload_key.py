#!/usr/bin/env python3
"""make_upload_key.py <folder>   Makes, once, the key that a bundle for Google Play is signed with. It only tells Google who sends the
bundle. What people install has the key of the app, which is another one, and of which Google has a copy.

The folder is outside of this repository, and is empty or does not exist yet. It gets what tool/build_android.sh wants of
ANDROID_UPLOAD_KEYS: upload.jks with the key, and key.properties with what opens it. upload_certificate.pem beside them is no secret, and
is for Google where it asks who will send. Nothing of the key is shown. docs/design.md says where the rest goes. A key that is lost costs
nothing: Google takes a new one, under "Request upload key reset"."""
import os, secrets, subprocess, sys

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import make_apple_keys
from make_apple_keys import TITLE, openssl

STORE, ACCESS, CERTIFICATE = MADE = ("upload.jks", "key.properties", "upload_certificate.pem")
ALIAS = "upload"
BITS = 4096
# Google wants one that is good for longer than 2033: https://developer.android.com/studio/publish/app-signing
DAYS = 10_000


def make(folder):
    key = openssl("genpkey", "-algorithm", "RSA", "-pkeyopt", f"rsa_keygen_bits:{BITS}")
    certificate = openssl("req", "-x509", "-new", "-key", "/dev/stdin", "-sha256", "-days", DAYS, "-subj", f"/CN={TITLE} upload", given=key)
    password = secrets.token_hex(24)
    store = subprocess.run(["openssl", "pkcs12", "-export", "-name", ALIAS, "-passout", "env:PASSWORD"], input=key + certificate, check=True,
                           capture_output=True, env={**os.environ, "PASSWORD": password}).stdout
    make_apple_keys.write_whole(folder / STORE, store)
    make_apple_keys.write_whole(folder / CERTIFICATE, certificate)
    # The last one, because a folder with it has a whole key.
    access = f"storeFile={STORE}\nkeyAlias={ALIAS}\nstorePassword={password}\nkeyPassword={password}\n"
    make_apple_keys.write_whole(folder / ACCESS, access.encode())


def main(words):
    folder = make_apple_keys.find_folder(words, __doc__)
    make_apple_keys.make_folder(folder, MADE.__contains__)
    with make_apple_keys.hold(folder):
        if (folder / ACCESS).exists():
            print("The key was made before, and stays as it is.")
        else:
            make(folder)
    fingerprint = openssl("x509", "-in", folder / CERTIFICATE, "-noout", "-fingerprint", "-sha256").decode().strip().partition("=")[2]
    print(f"{folder} has {', '.join(MADE)}.\nThe Play Console shows this for the upload key, once it knows it: {fingerprint}")


if __name__ == "__main__":
    main(sys.argv[1:])
