#!/usr/bin/env python3
"""Checks what tool/describe_release.py writes about a release."""
import pathlib, re, sys, tempfile, unittest

sys.dont_write_bytecode = True  # Keeps the source folder clean.
import describe_release

TEXT = """# What is new

## 0.10.0

Films start sooner.
Channels too.

## 0.1.0

The first one.
"""


class News(unittest.TestCase):
    def test_is_what_stands_below_the_version_in_one_line(self):
        self.assertEqual(describe_release.find_news(TEXT, "0.10.0"), "Films start sooner. Channels too.")
        self.assertEqual(describe_release.find_news(TEXT, "0.1.0"), "The first one.")

    def test_is_nothing_for_a_version_that_is_not_there(self):
        self.assertEqual(describe_release.find_news(TEXT, "0.1"), "")

    def test_is_refused_when_nobody_would_read_all_of_it(self):
        with self.assertRaisesRegex(ValueError, "281 letters"):
            describe_release.find_news("## 1.0.0\n" + "a" * 281, "1.0.0")

    def test_of_this_repository_can_be_read(self):
        text = describe_release.NEWS.read_text()
        versions = [line[3:] for line in text.splitlines() if line.startswith("## ")]

        self.assertTrue(all(describe_release.find_news(text, version) for version in versions))


class Description(unittest.TestCase):
    def test_has_every_package_of_the_version_and_nothing_else(self):
        with tempfile.TemporaryDirectory() as folder:
            folder = pathlib.Path(folder)
            for name in ("everyfin-0.2.0.apk", "everyfin-0.2.0-x86_64.AppImage", "everyfin-0.1.0.apk", "everyfin.apk"):
                (folder / name).write_bytes(b"abc")

            self.assertEqual(
                describe_release.describe(folder, "0.2.0", "News."),
                {
                    "version": "0.2.0",
                    "news": "News.",
                    "files": {
                        name: {"size": 3, "sha256": "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"}
                        for name in ("everyfin-0.2.0-x86_64.AppImage", "everyfin-0.2.0.apk")
                    },
                },
            )

    def test_is_refused_without_packages(self):
        with tempfile.TemporaryDirectory() as folder, self.assertRaisesRegex(ValueError, "No package"):
            describe_release.describe(pathlib.Path(folder), "0.2.0", "")


class Notes(unittest.TestCase):
    def test_say_what_is_new_and_who_the_package_for_cars_is_for(self):
        both = ["everyfin-0.2.0.apk", "everyfin-0.2.0-car.apk"]
        for news, files, notes in [
            ("Films start sooner.", both, f"Films start sooner.\n\n{describe_release.CAR}\n"),
            ("", both, f"{describe_release.CAR}\n"),
            ("Films start sooner.", both[:1], "Films start sooner.\n"),
        ]:
            with self.subTest(news=news, files=files):
                self.assertEqual(describe_release.write_notes(news, files), notes)

    def test_say_who_the_package_for_servers_is_for(self):
        for files, notes in [
            (["everyfin-0.2.0-jellyfin.zip", "everyfin-0.2.0-car.apk"], f"News.\n\n{describe_release.SERVERS}\n\n{describe_release.CAR}\n"),
            (["everyfin-0.2.0-windows-x64.zip"], "News.\n"),
        ]:
            with self.subTest(files=files):
                self.assertEqual(describe_release.write_notes("News.", files), notes)

    def test_say_who_the_package_for_lg_tvs_is_for(self):
        files = ["everyfin-0.2.0-car.apk", "everyfin-0.2.0.ipk"]

        self.assertEqual(describe_release.write_notes("News.", files), f"News.\n\n{describe_release.LG}\n\n{describe_release.CAR}\n")

    def test_have_one_line_for_each_that_leads_to_what_is_written_about_it(self):
        for line in (describe_release.LG, describe_release.CAR, describe_release.SERVERS):
            [file, part] = re.search(r"/blob/main/([^#)]+)#([^)]+)", line).groups()
            headings = re.findall(r"^#+ (.+)$", (describe_release.NEWS.parent.parent / file).read_text(), re.MULTILINE)
            with self.subTest(file=file):
                self.assertNotIn("\n", line)
                self.assertIn(part, [re.sub(r"[^\w -]", "", heading.lower()).replace(" ", "-") for heading in headings])

    def test_give_the_address_that_the_plugin_says_itself(self):
        address = re.search(r"`(https://[^`]+/manifest\.json)`", describe_release.SERVERS)[1]

        self.assertIn(f"   {address}\n", (describe_release.NEWS.parent.parent / "plugin/README.md").read_text())


class Workflow(unittest.TestCase):
    TEXT = (describe_release.NEWS.parent.parent / ".github/workflows/release.yml").read_text()

    def test_has_every_package_in_the_draft_that_a_job_makes(self):
        jobs = dict(re.findall(r"^  ([\w-]+):\n(.*?)(?=^  [\w#]|\Z)", self.TEXT.split("\njobs:\n")[1], re.MULTILINE | re.DOTALL))
        kept = re.compile(r"upload-artifact@.*\n +with:\n +name: ([\w-]+)\n +path: (?:\|\n)?((?:.*\n)*?) +if-no-files-found")
        packages = {name: job for job, steps in jobs.items() for name, path in kept.findall(steps) if "/everyfin-" in path}
        self.assertIn("lg-tv", packages)

        self.assertEqual(set(re.search(r"needs: \[(.+)\]", jobs["draft"])[1].split(", ")), set(packages.values()))
        self.assertEqual(set(re.search(r"pattern: '\{(.+)\}'", jobs["draft"])[1].split(",")), set(packages))

    def test_makes_no_draft_without_a_package_but_for_the_apple_tv(self):
        jobs = re.findall(r"^  ([\w-]+):\n(?:    .*\n|\n)*?    continue-on-error: true$", self.TEXT, re.MULTILINE)

        self.assertEqual(jobs, ["apple-tv"])


if __name__ == "__main__":
    unittest.main()
