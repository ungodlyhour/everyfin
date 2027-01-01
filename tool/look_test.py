"""Read the same Unicode character maps that a TV sees in the subset."""
import re
import sys
import unittest
from urllib.parse import unquote
from xml.etree import ElementTree

sys.dont_write_bytecode = True
import look


class Theme(unittest.TestCase):
    def test_every_icon_the_pages_use_has_a_glyph(self):
        icons = look.read()["icons"]
        points = dict(look.cmap((look.FONTS / "icons.otf").read_bytes()))
        self.assertTrue(points)
        self.assertFalse(set(icons.values()) - points.keys())
        for path in (look.ROOT / "apps/roku/components").glob("*.brs"):
            for name in re.findall(r"m\.icons\.(\w+)", path.read_text()):
                self.assertIn(icons[name], points, name)

    def test_light_pages_use_the_clients_colours_measurements_and_icons(self):
        data = look.light(look.read())
        folder = look.ROOT / "apps/light"
        pages = "\n".join(path.read_text() for path in (folder / "web").glob("*.css"))
        code = "\n".join(path.read_text() for path in (folder / "lib").rglob("*.dart"))
        self.assertNotRegex(pages + code, r"#[0-9a-fA-F]{6}\b|\b[1-9]\d*px\b|\\[a-f0-9]{4}")
        css = "\n".join(look.css(data)) + pages
        used = set(re.findall(r"var\((--[\w-]+)\)", css + code))
        declared = set(re.findall(r"(--[\w-]+):", css))
        declared.update(re.findall(r"\.style\.setProperty\('(--[\w-]+)',", code))
        self.assertFalse(used - declared, used - declared)
        for name in re.findall(r"(?:delay|size|widthOf|heightOf)\('(\w+)'\)", code):
            self.assertIn(name, data["sizes"] | data["durations"])
        for name in re.findall(r"glyph (\w+)", code):
            self.assertIn(name, data["icons"])

    def test_no_name_is_given_to_two_values(self):
        root = "\n".join(look.css(look.light(look.read()))).partition("}")[0]
        names = re.findall(r"^  (--[\w-]+):", root, re.MULTILINE)
        self.assertEqual([name for name in set(names) if names.count(name) > 1], [])

    def test_every_style_sheet_of_the_light_app_is_in_its_build(self):
        build = (look.ROOT / "tool/build_light.sh").read_text()
        joined = re.search(r"cat web/\{(.+?)\}\.css", build)[1].split(",")
        self.assertEqual(sorted(joined), sorted(path.stem for path in (look.ROOT / "apps/light/web").glob("*.css")))

    def test_even_text_on_cards_without_pictures_can_be_measured(self):
        data = look.read()
        generated = look.brs(data)
        for style in data["styles"].values():
            weight = style["fontWeight"]
            if weight:
                self.assertIn(f'"{weight}": [', generated)

    def test_a_new_form_cannot_silently_disappear(self):
        with self.assertRaisesRegex(ValueError, "Palette"):
            list(look.fields("abstract final class Palette { static Color get black => something; }", "Palette"))
        with self.assertRaisesRegex(ValueError, "colour"):
            look.colour("Color.fromARGB(1, 2, 3, 4)", {})

    def test_the_three_fins_of_the_icon_light_up_on_a_page_too(self):
        picture = unquote(look.fins_picture(look.read()).partition(",")[2])
        fins = ElementTree.fromstring(picture).findall("{*}g/{*}path/{*}animate")
        self.assertEqual([len(fin.get("values").split(";")) for fin in fins], [37] * 3)

    def test_both_outputs_follow_the_same_declarations(self):
        data = look.read()
        self.assertIn("sign", data["sizes"])
        data["palette"]["focus"] = "#FEDCBA"
        self.assertIn('"focus": "#FEDCBA"', look.brs(data))
        self.assertIn("  --focus: #FEDCBA;", list(look.css(data)))


if __name__ == "__main__":
    unittest.main()
