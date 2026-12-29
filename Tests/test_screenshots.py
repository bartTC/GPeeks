"""After just mac build test, run python3 Tests/test_screenshots.py on a Mac with a display."""

import json
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
TRACK = ROOT / "Fixtures/tracks/line-10km.gpx"


def ui(*args: str | Path) -> str:
    """Run the uitest helper with the given arguments and return what it prints."""
    return subprocess.check_output([ROOT / "Tools/uitest", *args], text=True)


class PreviewTests(unittest.TestCase):
    """Tests for the device and manual picture scripts, with the app calls faked."""

    def test_device_picture_captures_only_the_export_panel(self) -> None:
        """Capture the export panel of a device picture and nothing else."""
        take = runpy.run_path(str(ROOT / "Tools/screenshots"))["take"]
        with tempfile.TemporaryDirectory() as folder:
            out = Path(folder) / "en/export.png"
            commands = []

            def respond(
                args: list[str | Path], **_kwargs: object
            ) -> subprocess.CompletedProcess[str]:
                command = [str(value) for value in args[1:]]
                commands.append(command)
                if command[0] == "shot":
                    out.touch()
                answer = {"ok": True, "window": {"visible": True}, "numbers": "11 24"}
                return subprocess.CompletedProcess(
                    args, 0, stdout=json.dumps(answer), stderr=""
                )

            common = {"file": TRACK, "size": None, "settle": 0}
            with (
                patch.dict(take.__globals__, FOLDER=Path(folder), stop=lambda: None),
                patch("time.sleep"),
                patch("subprocess.run", side_effect=respond),
            ):
                take(
                    "export", ["device karoo", "picture device"], "en", "en_IE", common
                )
            self.assertIn(["device", "karoo"], commands)
            self.assertEqual(commands[-1], ["shot", str(out), "24"])

    def test_manual_picture_leaves_the_english_window_open(self) -> None:
        """Open the map window in English and leave it open without taking a picture."""
        # Exercise the script as in a fresh checkout, without any local screenshot routes.
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name).resolve()
        (root / "Tools").mkdir()
        script = shutil.copyfile(ROOT / "Tools/screenshots", root / "Tools/screenshots")
        pictures = root / "Screenshots"
        pictures.mkdir()
        track = shutil.copyfile(TRACK, pictures / TRACK.name)
        (pictures / "scenes.txt").write_text(
            f"languages en=en_IE\nscene map\nfile {track.name}\nwindow size 1160 770\nmap center 54.27 13.09 7\n"
        )
        commands = []

        def respond(
            args: list[str | Path], **_kwargs: object
        ) -> subprocess.CompletedProcess[str]:
            command = [str(value) for value in args[1:]]
            commands.append(command)
            if command == ["scene"]:
                answer = next(
                    " ".join(c) for c in commands if c[:2] == ["map", "center"]
                )
            else:
                answer = '{"ok":true,"window":{"visible":true}}'
            return subprocess.CompletedProcess(args, 0, stdout=answer, stderr="")

        with (
            patch.object(sys, "argv", [str(script), "--open", "map"]),
            patch("time.sleep"),
            patch("subprocess.run", side_effect=respond),
        ):
            runpy.run_path(str(script), run_name="__main__")

        self.assertEqual(commands[0], ["start", str(track), "en", "en_IE"])
        self.assertIn(["window", "size", "1160", "770"], commands)
        self.assertEqual(commands[-1], ["activate"])
        self.assertFalse(any(c[0] in ("stop", "screen", "picture") for c in commands))


class ScreenshotTests(unittest.TestCase):
    """Tests that drive GPeeksTest.app through the uitest helper."""

    def test_map_center_and_scene_use_the_visible_window(self) -> None:
        """Read back the map centre and level as set, in every map style."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        track = shutil.copyfile(TRACK, Path(folder.name) / TRACK.name)
        ui("start", track, "en", "en_IE")
        self.addCleanup(ui, "stop")
        self.assertIn("track", json.loads(ui("state")))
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
                center = next(
                    line
                    for line in ui("scene").splitlines()
                    if line.startswith("map center ")
                )
                lat, lon, level = map(float, center.split()[2:])
                self.assertAlmostEqual(lat, 64.35, delta=0.002)
                self.assertAlmostEqual(lon, -17.96, delta=0.002)
                self.assertAlmostEqual(level, 7, delta=0.01)


if __name__ == "__main__":
    unittest.main()
