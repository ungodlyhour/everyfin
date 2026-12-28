#!/usr/bin/env python3
"""Checks what is done for a build with Google's code for casting."""
import json, os, pathlib, re, struct, subprocess, tempfile, unittest, zipfile

import google_cast as sut

LIST = """<?xml version="1.0" encoding="UTF-8"?>
<verification-metadata xmlns="https://schema.gradle.org/dependency-verification">
   <configuration><verify-metadata>true</verify-metadata></configuration>
   <components>{}</components>
</verification-metadata>"""


def describe(name: str, *files: str) -> str:
    artifacts = "".join(f'<artifact name="{file}"><sha256 value="{file}-sum"/></artifact>' for file in files)
    return f'<component group="g" name="{name}" version="1">{artifacts}</component>'


class Checksums(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = pathlib.Path(folder.name)
        self.usual = self.write("usual", describe("core", "core.pom"), describe("player", "player.aar"))
        self.whole = self.write("whole", describe("cast", "cast.aar"), describe("core", "core.pom", "core.aar"), describe("player", "player.aar"))

    def write(self, name, *components):
        path = self.folder / name
        path.write_text(LIST.format("".join(components)))
        return path

    def read(self, path):
        return {dict(key)["name"]: sut.names(component) for key, component in sut.read(path)[1].items()}

    def test_takes_only_what_the_app_does_not_have(self):
        more = self.folder / "more"
        sut.take(self.whole, self.usual, more)
        self.assertEqual(self.read(more), {"cast": {"cast.aar"}, "core": {"core.aar"}})

    def test_adds_it_to_what_the_app_has(self):
        more = self.folder / "more"
        sut.take(self.whole, self.usual, more)
        sut.add(self.usual, more)
        self.assertEqual(self.read(self.usual), self.read(self.whole))

    def test_adds_nothing_twice(self):
        sut.add(self.usual, self.whole)
        sut.add(self.usual, self.whole)
        self.assertEqual(self.usual.read_text().count("core.pom-sum"), 1)


class Licences(unittest.TestCase):
    MODULE = pathlib.Path(__file__).parent.parent / "apps/client/android/cast"

    def test_names_everything_once_with_its_text(self):
        with tempfile.TemporaryDirectory() as folder:
            gradle = pathlib.Path(folder)
            for name, texts in {"cast-2.0": {"Letters": "Do as\nyou like.\n", "Äpfel": "Tell us."}, "base-1.0": {"Words": "\nDo as you like."}}.items():
                place = gradle / "caches/modules-2/files-2.1/com.google.android.gms" / name.split("-")[0] / name.split("-")[1] / "sum"
                place.mkdir(parents=True)
                whole, places = b"", {}
                for part, text in texts.items():
                    places[part] = {"start": len(whole), "length": len(text.encode())}
                    whole += text.encode()
                with zipfile.ZipFile(place / f"{name}.aar", "w") as file:
                    file.writestr("third_party_licenses.txt", whole)
                    file.writestr("third_party_licenses.json", json.dumps(places))
            sut.licences(gradle, gradle / "all.txt")
            self.assertEqual((gradle / "all.txt").read_text(), sut.HEAD.format("base-1.0, cast-2.0")
                + "\n\nLetters, Words\n\nDo as you like.\n\nÄpfel\n\nTell us.\n")

    def test_are_those_of_the_version_that_is_built_in(self):
        version = re.search(r'play-services-cast-framework:([\d.]+)', (self.MODULE / "build.gradle.kts").read_text())[1]
        text = (self.MODULE / "src/main/assets/flutter_assets/assets/licences/google_cast.txt").read_text()
        self.assertIn(f"play-services-cast-framework-{version},", text[:1000])


class Asleep(unittest.TestCase):
    def find(self, *parts, asked="org.everyfin.Beginnings", mapping="org.everyfin.Hand -> a0:\n"):
        with tempfile.TemporaryDirectory() as folder:
            files = [pathlib.Path(folder) / name for name in ("AndroidManifest.xml", "mapping.txt")]
            files[0].write_text(f"""<manifest xmlns:android="http://schemas.android.com/apk/res/android">
                <application android:appComponentFactory="{asked}">{"".join(parts)}</application></manifest>""")
            files[1].write_text(mapping)
            return sut.find_awake(*files)

    def test_takes_what_is_off_or_ours_or_only_read(self):
        self.assertEqual(self.find(
            '<service android:name="com.google.Sends" android:enabled="false"/>',
            '<service android:name="org.everyfin.PlayService"/>',
            '<meta-data android:name="com.google.android.gms.version" android:value="1"/>',
        ), [])

    def test_finds_what_android_could_start(self):
        self.assertEqual(self.find(
            '<provider android:name="com.google.Begins"/>',
            '<receiver android:name="com.google.Hears" android:enabled="true"/>',
            '<receiver android:name="androidx.mediarouter.Moves"/>',
        ), ["com.google.Begins", "com.google.Hears", "androidx.mediarouter.Moves"])

    def test_finds_that_android_asks_somebody_else(self):
        self.assertEqual(len(self.find(asked="androidx.core.app.CoreComponentFactory")), 1)

    def test_finds_classes_that_are_one(self):
        self.assertEqual(len(self.find(mapping="com.google.A -> a:\n    int $r8$classId -> a\n")), 1)


class Switch(unittest.TestCase):
    def ask(self, **wishes):
        usual = {name: value for name, value in os.environ.items() if name != "GOOGLE_CAST"}
        env = pathlib.Path(__file__).with_name("env.sh")
        return subprocess.check_output(["bash", "-euc", 'source "$1"; echo "$google_cast"', "ask", env], env=usual | wishes, text=True).strip()

    def test_is_off_until_google_has_published_our_page(self):
        self.assertEqual(self.ask(), "no")

    def test_can_be_turned_for_one_build_and_not_for_a_release(self):
        self.assertEqual([self.ask(GOOGLE_CAST=wish) for wish in ("yes", "no")], ["yes", "no"])
        self.assertRegex(pathlib.Path(__file__).with_name("release.sh").read_text(), r"\nunset .*\bGOOGLE_CAST\b")


class Loaded(unittest.TestCase):
    def test_names_those_of_google_as_they_are_in_the_code(self):
        def record(kind, body):
            return struct.pack(">BII", kind, 0, len(body)) + body

        names = {7: "a0", 8: "org.everyfin.cast.Reports", 9: "androidx.mediarouter.media.MediaRouter"}
        heap = b"JAVA PROFILE 1.0.3\0" + struct.pack(">IQ", 4, 0)
        heap += b"".join(record(1, struct.pack(">I", number) + name.encode()) for number, name in names.items())
        heap += record(12, b"what is in it")
        heap += b"".join(record(2, struct.pack(">IIII", 1, number + 100, 0, number)) for number in names)
        with tempfile.TemporaryDirectory() as folder:
            files = [pathlib.Path(folder) / name for name in ("heap", "mapping.txt")]
            files[0].write_bytes(heap)
            files[1].write_text("com.google.android.gms.cast.CastDevice -> a0:\n    int number -> a\norg.everyfin.Hand -> b1:\n")
            self.assertEqual(sut.find_loaded(*files), (3, [
                "androidx.mediarouter.media.MediaRouter", "com.google.android.gms.cast.CastDevice",
            ]))


if __name__ == "__main__":
    unittest.main()
