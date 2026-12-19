"""After just test-app, run python3 Tests/test_screenshots.py on a Mac with a display."""

import json
import subprocess
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def ui(*args):
    return subprocess.check_output([ROOT / "Tools/uitest", *args], text=True)


class ScreenshotTests(unittest.TestCase):
    def test_map_center_and_scene_use_the_visible_window(self):
        ui("start", ROOT / "Screenshots/Iceland Ring Road.gpx", "en", "en_IE")
        self.addCleanup(ui, "stop")
        ui("window", "size", "1160", "770")
        ui("window", "front")
        ui("set", "showProfilePanel", "false")
        time.sleep(1)
        for kind in ("standard", "satellite", "hybrid", "osm", "cyclosm"):
            with self.subTest(kind=kind):
                ui("set", "mapKind", kind)
                time.sleep(0.5)
                ui("map", "center", "64.35000", "-17.96000", "7.000")
                time.sleep(0.5)
                # The app measures scale between two points inside the visible map.
                visible = json.loads(ui("state"))["map"]
                self.assertAlmostEqual(visible["level"], 7, delta=0.01)
                center = next(line for line in ui("scene").splitlines() if line.startswith("map center "))
                lat, lon, level = map(float, center.split()[2:])
                self.assertAlmostEqual(lat, 64.35, delta=0.002)
                self.assertAlmostEqual(lon, -17.96, delta=0.002)
                self.assertAlmostEqual(level, 7, delta=0.01)


if __name__ == "__main__":
    unittest.main()
