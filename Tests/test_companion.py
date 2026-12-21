"""Checks the static Companion build without installing a browser."""

import base64
import hashlib
import json
import re
import shutil
import struct
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from companion_build import APP, build


class CompanionTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.output = Path(folder.name) / "app"
        build(self.output)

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
        self.assertIn("Open GPX", next(self.output.glob("index-*.js")).read_text())
        self.assertNotIn("CONCEPT", html)
        for path in re.findall(r'(?:src|href)="([^"]+)"', html):
            self.assertTrue(path.startswith("./"), path)
            self.assertTrue((self.output / path).is_file(), path)

    def test_bundles_and_home_screen_artwork(self):
        html = (self.output / "index.html").read_text()
        self.assertRegex(html, r'src="\./index-[^"]+\.js"')
        self.assertRegex(html, r'href="\./index-[^"]+\.css"')
        bundle = next(path for path in self.output.glob("*.js") if path.name != "sw.js")
        self.assertNotIn("rideTest", bundle.read_text())
        self.assertFalse((self.output / "app.js").exists())
        for name in ("apple-touch-icon.png", "favicon.svg", "favicon.ico"):
            self.assertIn(f'href="./{name}"', html)
            self.assertEqual(
                (self.output / name).read_bytes(), (APP.parent / "Website/public" / name).read_bytes()
            )
        touch_icon = (self.output / "apple-touch-icon.png").read_bytes()
        self.assertEqual(struct.unpack(">II", touch_icon[16:24]), (180, 180))

    def test_demo_build_keeps_the_device_and_test_route_separate(self):
        demo = self.output.parent / "demo"
        build(demo, demo=True, map_token="production-token-marker")
        self.assertFalse((demo / "sw.js").exists())
        self.assertNotIn('rel="manifest"', (demo / "index.html").read_text())
        self.assertTrue((self.output / "sw.js").is_file())
        script = "".join(path.read_text() for path in demo.glob("*.js"))
        self.assertIn("Cutoffs and stops", script)
        self.assertIn("sim-panel", script)
        self.assertNotIn("production-token-marker", script)
        self.assertNotIn("rideTest", script)
        for api in ("navigator.geolocation", "navigator.serviceWorker", "indexedDB.open"):
            self.assertNotIn(api, script)
        for path in self.output.glob("*.js"):
            self.assertNotIn("Cutoffs and stops", path.read_text())
            self.assertNotIn("sim-panel", path.read_text())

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
        build(self.output)
        self.assertEqual(before, worker.read_text())
        with TemporaryDirectory(dir=APP) as tmp:
            source = Path(tmp) / "src"
            shutil.copytree(APP / "src", source)
            for name, change in (
                ("app.css", "body { outline: 1px solid red }"),
                ("sw.js", "/* changed */"),
            ):
                path = source / name
                path.write_text(path.read_text() + "\n" + change + "\n")
                build(self.output, source)
                after = worker.read_text()
                self.assertNotEqual(before.splitlines()[0], after.splitlines()[0])
                before = after


if __name__ == "__main__":
    unittest.main()
