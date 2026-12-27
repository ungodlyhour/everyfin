#!/usr/bin/env python3
"""make_mac_certificate.py <folder>   Makes what the app for Macs is signed with, in two runs. The first makes a key and the request
that goes to Apple. Between the two the owner of the account uploads the request and downloads the certificate, because Apple gives one
of this kind to nobody else, and to no key of its API either. The second run makes the two files of it that sign_apple.sh wants.

The folder is outside of this repository, and is empty or does not exist yet. It takes no Mac. The key stays in the folder. Neither the
request nor the certificate is a secret. docs/apple.md says where the rest goes afterwards."""
import sys

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import make_apple_keys
from make_apple_keys import KEY, TITLE, fail, openssl

KIND = "Developer ID Application"
WHERE = "https://developer.apple.com/account/resources/certificates/add"
# The other one that Apple still offers ends on 1 February 2027:
# https://developer.apple.com/help/account/certificates/replace-developer-id-certificates
BETWEEN = "https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer"
CHOICE = "G2 Sub-CA (Xcode 11.4.1 or later)"
# Apple's page takes only a file that ends like this.
REQUEST = f"{TITLE}.certSigningRequest"
FROM_APPLE = ".cer"
MADE = ("distribution.p12", "password")


def ask_owner(folder):
    file = folder / REQUEST
    if not file.exists():
        make_apple_keys.write_whole(file, make_apple_keys.make_request(folder))
    print(f'1. As the owner of the account, open {WHERE}, choose "{KIND}" under Software, and press Continue.\n'
          f'2. Where it asks for an intermediary, take "{CHOICE}". Upload {file}, and press Continue.\n'
          f"3. Press Download, put the file ({FROM_APPLE}) into {folder}, and run this again with the same folder.")


def read_certificate(file):
    content = file.read_bytes()
    return openssl("x509", "-outform", "der", given=content) if b"BEGIN" in content else content


def find_ours(folder, files):
    public = openssl("pkey", "-in", folder / KEY, "-pubout")
    for file in files:
        certificate = read_certificate(file)
        if openssl("x509", "-inform", "der", "-noout", "-pubkey", given=certificate) == public:
            return certificate
    fail(f"{', '.join(file.name for file in files)} was not made with the key in {folder}. Upload {folder / REQUEST}, and no other request.")


def take(folder, files):
    certificate = find_ours(folder, files)
    who = openssl("x509", "-inform", "der", "-noout", "-subject", given=certificate).decode()
    if KIND not in who:
        fail(f'Apple was asked for another kind than "{KIND}": {who.strip()}\nDelete that file, and make another certificate with the same request.')
    between = make_apple_keys.fetch_between(BETWEEN)
    if not make_apple_keys.is_signed_by(certificate, between):
        fail(f'This certificate ends on 1 February 2027, because another intermediary than "{CHOICE}" was chosen. Delete that file, and make\n'
             "another certificate with the same request. Nothing is lost: an account can have five.")
    make_apple_keys.pack(folder, certificate, between)
    end = openssl("x509", "-inform", "der", "-noout", "-enddate", given=certificate).decode().strip().partition("=")[2]
    print(f"The certificate is good until {end}.\n{folder} has {' and '.join(MADE)}. docs/apple.md says where they go. Then delete the folder.")


def main(words):
    folder = make_apple_keys.find_folder(words, __doc__)
    make_apple_keys.make_folder(folder, lambda name: name in (KEY, REQUEST, *MADE) or name.endswith(FROM_APPLE))
    with make_apple_keys.hold(folder):
        files = sorted(folder.glob(f"*{FROM_APPLE}"))
        if files:
            take(folder, files)
        else:
            ask_owner(folder)


if __name__ == "__main__":
    main(sys.argv[1:])
