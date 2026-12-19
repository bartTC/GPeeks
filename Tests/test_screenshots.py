"""After just test-app, run python3 Tests/test_screenshots.py on a Mac with a display."""

import json
import runpy
import subprocess
import sys
import time
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


def ui(*args):
    return subprocess.check_output([ROOT / "Tools/uitest", *args], text=True)


class PreviewTests(unittest.TestCase):
    def test_manual_picture_leaves_the_english_window_open(self):
        script = ROOT / "Tools/screenshots"
        commands = []

        def respond(args, **kwargs):
            command = [str(value) for value in args[1:]]
            commands.append(command)
            if command == ["scene"]:
                answer = next(" ".join(c) for c in commands if c[:2] == ["map", "center"])
            else:
                answer = '{"ok":true,"window":{"visible":true}}'
            return subprocess.CompletedProcess(args, 0, stdout=answer, stderr="")

        with patch.object(sys, "argv", [str(script), "--open", "map"]), patch("time.sleep"), patch(
            "subprocess.run", side_effect=respond
        ):
            runpy.run_path(str(script), run_name="__main__")

        self.assertEqual(commands[0], ["start", str(ROOT / "Screenshots/Iceland Ring Road.gpx"), "en", "en_IE"])
        self.assertIn(["window", "size", "1160", "770"], commands)
        self.assertEqual(commands[-1], ["activate"])
        self.assertFalse(any(c[0] in ("stop", "screen", "picture") for c in commands))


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
