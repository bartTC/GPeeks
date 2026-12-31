"""After just mac build test, run Tools/pytest Tests/test_screenshots.py on a Mac with a display."""

import json
import os
import runpy
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import TYPE_CHECKING
from unittest.mock import patch

import pytest

if TYPE_CHECKING:
    from collections.abc import Iterator

ROOT = Path(__file__).resolve().parents[1]
TRACK = ROOT / "Fixtures/tracks/line-10km.gpx"


def ui(*args: str | Path) -> str:
    """Run the uitest helper with the given arguments and return what it prints."""
    return subprocess.check_output([ROOT / "Tools/uitest", *args], text=True)


def test_a_command_without_the_running_app_says_so(tmp_path: Path) -> None:
    """Fail with a message when a command is sent and no test app answers."""
    result = subprocess.run(
        [ROOT / "Tools/uitest", "help"],
        env=dict(os.environ, TMPDIR=str(tmp_path)),
        capture_output=True,
        text=True,
        check=False,
        timeout=10,
    )
    assert result.returncode == 1
    assert result.stdout == ""
    assert "start" in result.stderr


# The device and manual picture scripts, with the app calls faked


def test_device_picture_captures_only_the_export_panel(tmp_path: Path) -> None:
    """Capture the export panel of a device picture and nothing else."""
    take = runpy.run_path(str(ROOT / "Tools/screenshots"))["take"]
    out = tmp_path / "en/export.png"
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
        patch.dict(take.__globals__, FOLDER=tmp_path, stop=lambda: None),
        patch("time.sleep"),
        patch("subprocess.run", side_effect=respond),
    ):
        take("export", ["device karoo", "picture device"], ("en", "en_IE"), common)
    assert ["device", "karoo"] in commands
    assert commands[-1] == ["shot", str(out), "24"]


def test_manual_picture_leaves_the_english_window_open(tmp_path: Path) -> None:
    """Open the map window in English and leave it open without taking a picture."""
    # Exercise the script as in a fresh checkout, without any local screenshot routes.
    root = tmp_path.resolve()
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
            answer = next(" ".join(c) for c in commands if c[:2] == ["map", "center"])
        else:
            answer = '{"ok":true,"window":{"visible":true}}'
        return subprocess.CompletedProcess(args, 0, stdout=answer, stderr="")

    with (
        patch.object(sys, "argv", [str(script), "--open", "map"]),
        patch("time.sleep"),
        patch("subprocess.run", side_effect=respond),
    ):
        runpy.run_path(str(script), run_name="__main__")

    assert commands[0] == ["start", str(track), "en", "en_IE"]
    assert ["window", "size", "1160", "770"] in commands
    assert commands[-1] == ["activate"]
    assert not any(c[0] in ("stop", "screen", "picture") for c in commands)


# GPeeksTest.app, driven through the uitest helper


@pytest.fixture
def app(tmp_path: Path) -> Iterator[None]:
    """Run GPeeksTest.app in English on a copy of the track, and stop it after the test."""
    track = shutil.copyfile(TRACK, tmp_path / TRACK.name)
    ui("start", track, "en", "en_IE")
    yield
    ui("stop")


@pytest.mark.usefixtures("app")
def test_map_center_and_scene_use_the_visible_window(subtests: pytest.Subtests) -> None:
    """Read back the map centre and level as set, in every map style."""
    assert "track" in json.loads(ui("state"))
    ui("window", "size", "1160", "770")
    ui("window", "front")
    ui("set", "showProfilePanel", "false")
    time.sleep(1)
    for kind in ("dark", "light", "satellite", "hybrid", "osm", "cyclosm"):
        with subtests.test(kind=kind):
            ui("set", "mapKind", kind)
            time.sleep(0.5)
            ui("map", "center", "64.35000", "-17.96000", "7.000")
            time.sleep(0.5)
            # The app measures scale between two points inside the visible map.
            visible = json.loads(ui("state"))["map"]
            assert visible["level"] == pytest.approx(7, abs=0.01)
            center = next(
                line
                for line in ui("scene").splitlines()
                if line.startswith("map center ")
            )
            lat, lon, level = map(float, center.split()[2:])
            assert lat == pytest.approx(64.35, abs=0.002)
            assert lon == pytest.approx(-17.96, abs=0.002)
            assert level == pytest.approx(7, abs=0.01)
