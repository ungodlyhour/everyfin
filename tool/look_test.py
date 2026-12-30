"""Read the same Unicode character maps that a TV sees in the subset."""
import re
import sys
import unittest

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

    def test_a_new_form_cannot_silently_disappear(self):
        with self.assertRaisesRegex(ValueError, "Palette"):
            list(look.fields("abstract final class Palette { static Color get black => something; }", "Palette"))
        with self.assertRaisesRegex(ValueError, "colour"):
            look.colour("Color.fromARGB(1, 2, 3, 4)", {})

    def test_both_outputs_follow_the_same_declarations(self):
        data = look.read()
        data["palette"]["focus"] = "#FEDCBA"
        self.assertIn('"focus": "#FEDCBA"', look.brs(data))
        self.assertIn("  --focus: #FEDCBA;", list(look.css(data)))


if __name__ == "__main__":
    unittest.main()
