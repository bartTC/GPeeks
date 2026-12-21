"""Checks the static Companion build without installing a browser or Node."""

import base64
import hashlib
import json
from pathlib import Path
import re
import runpy
import shutil
import struct
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]


class CompanionTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.output = Path(folder.name) / "app"
        self.build = runpy.run_path(ROOT / "Companion/build.py")["build"]
        self.build(self.output)

    def test_installable_app_has_only_its_own_files(self):
        manifest = json.loads((self.output / "manifest.webmanifest").read_text())
        self.assertEqual(manifest["start_url"], "./")
        self.assertEqual(manifest["scope"], "./")
        self.assertEqual(manifest["display"], "standalone")
        self.assertEqual(manifest["orientation"], "portrait")
        sizes = set()
        for icon in manifest["icons"]:
            data = (self.output / icon["src"]).read_bytes()
            width, height = struct.unpack(">II", data[16:24])
            self.assertEqual(icon["sizes"], f"{width}x{height}")
            sizes.add(width)
        self.assertTrue({192, 512} <= sizes)
        html = (self.output / "index.html").read_text()
        self.assertIn('rel="manifest"', html)
        self.assertIn('rel="apple-touch-icon"', html)
        self.assertIn("Open GPX", html)
        self.assertNotIn("CONCEPT", html)
        for path in re.findall(r'(?:src|href)="([^"]+)"', html):
            self.assertTrue(path.startswith("./"), path)
            self.assertTrue((self.output / path).is_file(), path)

    def test_offline_list_covers_all_app_files(self):
        worker = (self.output / "sw.js").read_text()
        assets = json.loads(worker.split("const assets = ", 1)[1].split(";", 1)[0])
        self.assertEqual(set(assets), {p.name for p in self.output.iterdir()} - {"sw.js"})
        for name, integrity in assets.items():
            data = (self.output / name).read_bytes()
            digest = base64.b64encode(hashlib.sha256(data).digest()).decode()
            self.assertEqual(integrity, "sha256-" + digest)

    def test_cache_version_tracks_content(self):
        worker = self.output / "sw.js"
        before = worker.read_text()
        self.build(self.output)
        self.assertEqual(before, worker.read_text())
        with TemporaryDirectory() as tmp:
            source = Path(tmp) / "src"
            shutil.copytree(ROOT / "Companion/src", source)
            for name in ("app.css", "sw.js"):
                path = source / name
                path.write_text(path.read_text() + "\n/* changed */\n")
                self.build(self.output, source)
                after = worker.read_text()
                self.assertNotEqual(before.splitlines()[0], after.splitlines()[0])
                before = after


if __name__ == "__main__":
    unittest.main()
