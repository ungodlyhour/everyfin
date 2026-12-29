#!/usr/bin/env python3
"""The mount table quotes names, whereas the environment and open descriptors give them as they are."""
import os, pathlib, sys, tempfile, unittest
from unittest.mock import Mock, patch

sys.dont_write_bytecode = True
import appimage_update as trial


class Mount(unittest.TestCase):
    def test_one_mount_with_the_name_from_appdir(self):
        app = Mock(pid=42)
        app.poll.return_value = None
        for plain, quoted in [
            ("Our films", r"Our\040films"),
            ("a\tb\nc", r"a\011b\012c"),
            (r"one\040two", r"one\134040two"),
        ]:
            with self.subTest(plain=plain):
                mount = f"/work/.mount_{plain}"
                table = f"disk / ext4 rw 0 0\nimage /work/.mount_{quoted} fuse.AppImage ro 0 0\n"
                with patch.object(pathlib.Path, "read_bytes", return_value=os.fsencode(f"APPDIR={mount}\0")), \
                     patch.object(pathlib.Path, "read_text", return_value=table) as read:
                    self.assertEqual(trial.running_mount(app), pathlib.Path(mount))
                    read.return_value = table + "image /work/.mount_other fuse ro 0 0\n"
                    with self.assertRaises(AssertionError):
                        trial.running_mount(app)

    @unittest.skipUnless(sys.platform == "linux", "Linux descriptors")
    def test_old_handles_include_a_deleted_mount_and_a_renamed_image(self):
        with tempfile.TemporaryDirectory() as folder:
            root = pathlib.Path(folder)
            image = root / "Our films"
            image.touch()
            before = image.stat()
            mount = root / ".mount_Our films"
            mount.mkdir()
            # Only the descriptors opened by this test.
            handles = []
            with patch.object(pathlib.Path, "glob", return_value=handles):
                with image.open() as handle:
                    image.rename(root / "previous")
                    handles.append(pathlib.Path(f"/proc/self/fd/{handle.fileno()}"))
                    with self.assertRaises(AssertionError):
                        trial.check_closed(mount, before)
                fd = os.open(mount, os.O_DIRECTORY)
                try:
                    handles[:] = [pathlib.Path(f"/proc/self/fd/{fd}")]
                    mount.rmdir()
                    with self.assertRaises(AssertionError):
                        trial.check_closed(mount, before)
                finally:
                    os.close(fd)
                trial.check_closed(mount, before)


if __name__ == "__main__":
    unittest.main()
