import json
from pathlib import Path
import tempfile
import unittest
import zipfile

from pack_windows import package, MANIFEST


class WindowsBundleTest(unittest.TestCase):
    def test_patch_includes_only_changed_files(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source = root / "app"
            (source / "data").mkdir(parents=True)
            (source / "device_stream.exe").write_bytes(b"exe")
            (source / "data/app.so").write_bytes(b"version one")
            (source / "runtime.dll").write_bytes(bytes(range(256)) * 1000)
            (source / "obsolete.dll").write_bytes(b"old")
            package(source, root / "old", 36)
            (source / "data/app.so").write_bytes(b"version two")
            (source / "obsolete.dll").unlink()
            package(source, root / "new", 37,
                    root / "old/DeviceStream-Windows.zip", 36)
            with zipfile.ZipFile(root / "new/DeviceStream-Windows-from-36.zip") as patch:
                self.assertEqual(set(patch.namelist()), {"data/app.so", MANIFEST})
                manifest = json.loads(patch.read(MANIFEST))
                self.assertEqual(manifest["patch"]["removed"], ["obsolete.dll"])
                self.assertEqual(manifest["patch"]["unchanged"],
                                 ["device_stream.exe", "runtime.dll"])
                self.assertEqual(manifest["build"], 37)
            with zipfile.ZipFile(root / "new/DeviceStream-Windows.zip") as full:
                self.assertIn("runtime.dll", full.namelist())


if __name__ == "__main__":
    unittest.main()
