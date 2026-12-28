#!/usr/bin/env python3
"""Checks what tool/webos_package.py finds in a package for LG TVs, with small ones that are made here as the packer makes them."""
import hashlib, io, json, pathlib, sys, tarfile, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import webos_package

INFO = {"id": "org.everyfin", "version": "0.2.0", "main": "everyfin", "requiredACG": ["time.query"]}
FILES = {"everyfin": b"program", "lib/libflutter_engine.so": b"engine", "data/flutter_assets/assets/licences/webos_protocols.txt": b"LG Electronics"}
ENGINE = hashlib.sha256(b"engine").hexdigest()


def pack(files, programs=()):
    packed = io.BytesIO()
    with tarfile.open(fileobj=packed, mode="w:gz") as tar:
        for name, content in files.items():
            member = tarfile.TarInfo(name)
            member.size, member.mode = len(content), 0o755 if name in programs else 0o644
            tar.addfile(member, io.BytesIO(content))
    return packed.getvalue()


def make_package(files=FILES, info={}, about={}, programs=("everyfin",)):
    """One that is as it should be, but for what is named."""
    info, about = INFO | info, {"Package": INFO["id"], "Version": INFO["version"], "Architecture": "arm"} | about
    app = f"usr/palm/applications/{INFO['id']}/"
    inside = {app + name: content for name, content in ({"appinfo.json": json.dumps(info).encode()} | files).items()}
    inside[f"usr/palm/packages/{INFO['id']}/packageinfo.json"] = b"{}"
    parts = {
        "debian-binary": b"2.0\n",
        "control.tar.gz": pack({"control": "".join(f"{name}: {value}\n" for name, value in about.items()).encode()}),
        "data.tar.gz": pack(inside, {app + name for name in programs}),
    }
    return b"!<arch>\n" + b"".join(
        f"{name:<16}{0:<12}{0:<6}{0:<6}{100644:<8}{len(content):<10}`\n".encode() + content + b"\n" * (len(content) % 2) for name, content in parts.items()
    )


class Package(unittest.TestCase):
    def read(self, data):
        with tempfile.TemporaryDirectory() as folder:
            file = pathlib.Path(folder) / "app.ipk"
            file.write_bytes(data)
            return webos_package.read(file)

    def find_faults(self, **changes):
        return webos_package.find_faults(self.read(make_package(**changes)), INFO, "0.2.0", ENGINE)

    def test_is_told_with_its_files_and_with_what_it_may_ask(self):
        self.assertEqual(webos_package.describe(self.read(make_package())), sorted(["appinfo.json", *FILES, "time.query"]))

    def test_that_is_as_it_should_be_has_no_faults(self):
        self.assertEqual(self.find_faults(), [])

    def test_of_another_app_or_version_or_for_another_processor_has_a_fault(self):
        for changes, fault in (
            ({"info": {"id": "org.everyfin.dev"}}, "The ID is org.everyfin or org.everyfin.dev, and should be org.everyfin"),
            ({"info": {"version": "0.1.0"}, "about": {"Version": "0.1.0"}}, "The version is 0.1.0, and should be 0.2.0"),
            ({"about": {"Architecture": "all"}}, "The processor is all, and should be arm"),
        ):
            with self.subTest(changes):
                self.assertEqual(self.find_faults(**changes), [fault])

    def test_whose_program_may_not_be_started_has_a_fault(self):
        self.assertEqual(self.find_faults(programs=()), ["The TV cannot start everyfin"])

    def test_with_another_engine_or_none_has_a_fault(self):
        for files in (FILES | {webos_package.ENGINE: b"another"}, {"everyfin": b"program"}):
            with self.subTest(files):
                (fault,) = self.find_faults(files=files)
                self.assertIn("is not the engine", fault)

    def test_with_anything_of_lg_in_it_has_a_fault(self):
        for name, content in (
            ("lib/libflutter_webos_media.so", b""),
            ("lib/libapp.so", b"opens libflutter_common.so"),
            ("flutter-conf.json", b"{}"),
            ("lib/libapp.so", b"webOS OSE (LG Electronics), LG Electronics"),
        ):
            with self.subTest(name, content=content):
                (fault,) = self.find_faults(files=FILES | {name: content})
                self.assertIn(f"{name} has something of LG's in it", fault)

    def test_may_say_whose_the_open_parts_are(self):
        self.assertEqual(self.find_faults(files=FILES | {"lib/libapp.so": webos_package.LICENCE_NAME}), [])

    def test_that_is_none_is_refused(self):
        with self.assertRaisesRegex(ValueError, "no package"):
            self.read(b"PK\x03\x04")
        with self.assertRaisesRegex(ValueError, "no app of that name"):
            self.read(make_package(about={"Package": "org.example"}))


if __name__ == "__main__":
    unittest.main()
