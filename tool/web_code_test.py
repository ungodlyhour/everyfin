#!/usr/bin/env python3
"""Checks that tool/web_code.py finds what fails in a browser, and nothing else."""
import pathlib, sys, tempfile, unittest

sys.dont_write_bytecode = True
import web_code


class Faults(unittest.TestCase):
    def test_finds_numbers_that_javascript_cannot_hold(self):
        for line in [
            "final size = data.getUint64(8);",
            "data.setInt64(0, size, Endian.little);",
            "final all = Uint64List(4);",
            "final name = random.nextInt(1 << 32);",
            "final low = 3 << 31;",
            "final high = place >>> 32;",
            "place >>= 40;",
            "final hash = seed.toUnsigned(48);",
            "final hash = 0xcbf29ce484222325;",
            "final most = 9007199254740993;",
            "final low = place & 0xffffffffffff;",
            "final both = 0x100000000 | low;",
        ]:
            with self.subTest(line):
                self.assertEqual([at for at, _ in web_code.faults_of(f"\n{line}")], [2])

    def test_leaves_the_rest_alone(self):
        for line in [
            "final color = alpha << 24 | red << 16 & 0xffffffff;",
            "const most = 0x1fffffffffffff;",
            "final size = data.getWide(8) + value.toSigned(32);",
            "final top = 1 << 31;",
            "// Not getUint64, and no 1 << 40.",
            "final text = 'getUint64 and 1 << 40';",
            "final share = 0.12345678901234567890;",
            "Future<List<Map<String, List<int>>>> all;",
        ]:
            with self.subTest(line):
                self.assertEqual(web_code.faults_of(line), [])


class Orders(unittest.TestCase):
    def test_finds_what_webassembly_mixes_up(self):
        for code in [
            "extension type const Api(Client _client) {\n  Future<List<A>> get({int? limit, List<Map<String, int>>? fields}) async {\n    return f(b: 1, a: 2);\n  }\n}",
            "extension on Page {\n  void open(String name, {required void Function({int b, int a})? onEnd, bool isOn = f(1, 2)}) => 1;\n}",
            "extension Listing<T> on List<T> {\n  R pick<R>({\n    int from = 0,\n    int? at,\n  }) {}\n}",
        ]:
            with self.subTest(code):
                self.assertEqual([at for at, _ in web_code.mixed_up(code)], [2])

    def test_leaves_what_cannot_be_mixed_up(self):
        for code in [
            "class Api {\n  void get({int? limit, int? fields}) {}\n}",
            "extension on Page {\n  void open({Map<String, List<int>>? a, void Function({int b, int a})? b, int? c}) => f(d: 1, c: () { g({2, 1}); });\n  A get e => A(b: 1, a: {'b': 1});\n}",
            "extension type A(int b) {\n  A.made({int? b, int? a}) : this(f(c: {1: 2}));\n  factory A.found({int? b, int? a}) => A(1);\n  static int kept({int? b, int? a}) => 1;\n  void one({int? b}) {}\n  void none() {\n    void inner({int? b, int? a}) {}\n  }\n}",
        ]:
            with self.subTest(code):
                self.assertEqual(web_code.mixed_up(code), [])


class Imports(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = pathlib.Path(folder.name)

    def check(self, **files):
        for name, code in files.items():
            (self.folder / f"{name}.dart").write_text(code)
        faults, seen = web_code.check([self.folder / "main.dart"])
        return [(file.stem, reason) for file, _, reason in faults], {file.stem for file in seen}

    def test_follows_what_comes_in_through_others(self):
        faults, seen = self.check(main="import 'a.dart';", a="export 'b.dart';", b="part 'c.dart';", c="import 'dart:io';", other="import 'dart:ffi';")

        self.assertEqual(faults, [("c", "imports dart:io, which no browser has. It comes in through b.dart")])
        self.assertEqual(seen, {"main", "a", "b", "c"})

    def test_takes_what_a_browser_would(self):
        faults, seen = self.check(main="import 'devices.dart'\n    if (dart.library.js_interop) 'browser.dart';", devices="import 'dart:io';", browser="import 'dart:js_interop';")

        self.assertEqual(faults, [])
        self.assertEqual(seen, {"main", "browser"})


if __name__ == "__main__":
    unittest.main()
