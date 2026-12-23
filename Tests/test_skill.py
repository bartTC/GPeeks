"""Check the downloadable GPeeks skill and exercise both scripts as a user would."""

import hashlib
import json
import re
import subprocess
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "Contrib/Skills/gpeeks"
PACK = ROOT / "Tools/skill-zip.py"


def run_script(script, *args, check=True):
    return subprocess.run([sys.executable, "-I", script, *args], capture_output=True, text=True, check=check)


class PackageTests(unittest.TestCase):
    def field(self, key):
        header = (SKILL / "SKILL.md").read_text().split("---\n", 2)[1]
        match = re.search(rf"^{key}: (.+)$", header, re.MULTILINE)
        self.assertIsNotNone(match, key)
        return match[1]

    def test_description_fits_claude(self):
        self.assertIn(len(self.field("description")), range(1, 1025))

    def test_name_matches_folder(self):
        name = self.field("name")
        self.assertEqual(name, SKILL.name)
        self.assertRegex(name, r"^[a-z0-9-]{1,64}$")

    def test_public_skill_does_not_name_the_author(self):
        for name in ("SKILL.md", "add_waypoints.py", "set_settings.py"):
            self.assertNotIn("Martin", (SKILL / name).read_text(), name)

    def test_download_matches_sources_and_manifest(self):
        files = {
            file.relative_to(SKILL).as_posix(): file.read_bytes()
            for file in SKILL.rglob("*")
            if file.is_file()
            and not any(
                part.startswith(".") or part == "__pycache__" for part in file.relative_to(SKILL).parts
            )
        }
        with ZipFile(SKILL.with_suffix(".zip")) as archive:
            self.assertCountEqual(archive.namelist(), [f"gpeeks/{name}" for name in files])
            for name, data in files.items():
                self.assertEqual(archive.read(f"gpeeks/{name}"), data, name)
        manifest = json.loads(files.pop("manifest.json"))
        self.assertEqual(
            manifest["files"], {name: hashlib.sha256(data).hexdigest() for name, data in files.items()}
        )

    def test_only_changed_files_advance_the_version(self):
        with tempfile.TemporaryDirectory() as work:
            folder = Path(work) / "gpeeks"
            folder.mkdir()
            source = folder / "SKILL.md"
            archive = folder.with_suffix(".zip")

            def pack():
                run_script(PACK, work)
                data = (folder / "manifest.json").read_bytes()
                with ZipFile(archive) as package:
                    self.assertEqual(package.read("gpeeks/manifest.json"), data)
                return json.loads(data)

            text = "---\nname: gpeeks\ndescription: A test skill\n---\n"
            source.write_text(text)
            first = pack()
            self.assertEqual(first["version"], 1)
            date.fromisoformat(first["updated"])
            original = archive.read_bytes()
            self.assertEqual(pack(), first)
            self.assertEqual(archive.read_bytes(), original)
            source.write_text(text + "Updated instructions.\n")
            self.assertEqual(pack()["version"], 2)
            self.assertNotEqual(archive.read_bytes(), original)


# Each hundredth of a degree along the equator is about 1.112 km.
TRACK = """<trk><trkseg>
<trkpt lat="0" lon="0"><ele>10</ele></trkpt>
<trkpt lat="0" lon="0.01"><ele>10</ele></trkpt>
<trkpt lat="0" lon="0.02"><ele>10</ele></trkpt>
</trkseg></trk>"""
ROUTE = f'<gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="test">{TRACK}</gpx>'
NS = {"": "http://www.topografix.com/GPX/1/1", "g": "urn:gpeeks:gpx:1"}
META = "metadata/extensions/"


class ScriptTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.route = Path(temp.name) / "route.gpx"
        self.route.write_text(ROUTE)
        self.copy = self.route.with_name("copy.gpx")

    def add(self, points, *args, check=True):
        data = self.route.with_suffix(".json")
        data.write_text(json.dumps(points))
        return run_script(SKILL / "add_waypoints.py", self.route, data, *args, check=check)

    def settings(self, *args, check=True):
        return run_script(SKILL / "set_settings.py", self.route, *args, check=check)

    def read_route(self, copy=False):
        if copy:
            self.assertEqual(self.route.read_text(), ROUTE)
        text = (self.copy if copy else self.route).read_text()
        self.assertIn(TRACK, text)
        return ElementTree.fromstring(text)

    def test_karoo_waypoint_on_nearest_track_point(self):
        self.add(
            [
                {
                    "name": "Tea & cake",
                    "kind": "food",
                    "km": 1,
                    "stop": 75,
                    "cutoff": "2027-07-24T12:00:00+02:00",
                    "stage": False,
                }
            ],
            "--out",
            self.copy,
        )
        root = self.read_route(copy=True)
        self.assertEqual(root[0].tag, "{http://www.topografix.com/GPX/1/1}wpt")
        point = root[0]
        self.assertEqual((float(point.get("lat")), float(point.get("lon"))), (0, 0.01))
        label = " · by Sat 12:00 · Stop 1:15 h"
        self.assertEqual(point.findtext("name", namespaces=NS), "Tea & cake" + label)
        self.assertEqual(point.findtext("sym", namespaces=NS), "Food")
        self.assertEqual(
            point.find("extensions/g:waypoint", NS).attrib,
            {
                "kind": "food",
                "cutoff": "2027-07-24T12:00:00+02:00",
                "stop": "75",
                "stage": "false",
                "label": label,
            },
        )

    def test_plain_coordinates_and_hidden_notes(self):
        note = 'Gate "A"\n<bridge> & café'
        self.add(
            [
                {"name": "Shop", "lat": 0.001, "lon": 0.012, "kind": "shop", "stop": 5},
                {"name": "Private", "km": 0, "hidden": True, "note": note},
            ],
            "--target",
            "plain",
        )
        root = self.read_route()
        (point,) = root.findall("wpt", NS)
        self.assertEqual((float(point.get("lat")), float(point.get("lon"))), (0.001, 0.012))
        self.assertEqual(point.findtext("name", namespaces=NS), "Shop")
        self.assertEqual(point.findtext("sym", namespaces=NS), "Convenience Store")
        (hidden,) = root.findall(META + "g:hidden", NS)
        self.assertEqual((hidden.get("name"), hidden.get("desc")), ("Private", note))

    def test_invalid_second_waypoint_leaves_file_intact(self):
        for fields, error in [
            ({"km": 3}, "not on the track"),
            ({"km": 1, "kind": "bad"}, "unknown kind"),
            ({"km": 1, "cutoff": "2027-07-24T12:00"}, "UTC offset"),
        ]:
            with self.subTest(fields=fields):
                result = self.add([{"name": "Start", "km": 0}, {"name": "End", **fields}], check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(error, result.stderr)
                self.assertEqual(self.route.read_text(), ROUTE)

    def test_settings_copy_round_trip_and_sport_change(self):
        note = "Food & water\n<refill>"
        self.settings(
            "--start",
            "2027-07-24T06:00Z",
            "--cutoff",
            "2027-07-24T20:00Z",
            "--power",
            "200",
            "--notes",
            note,
            "--out",
            self.copy,
        )
        root = self.read_route(copy=True)
        self.assertEqual(root.find(META + "g:notes", NS).text, note)
        self.assertEqual(root.find(META + "g:settings", NS).get("power"), "200")
        self.route.write_bytes(self.copy.read_bytes())
        self.settings("--sport", "running", "--pace", "5:00", "--cutoff", "none", "--notes", "none")
        root = self.read_route()
        (settings,) = root.findall(META + "g:settings", NS)
        self.assertEqual(
            settings.attrib,
            {
                "start": "2027-07-24T06:00:00Z",
                "daynight": "true",
                "sport": "running",
                "flatspeed": "12",
            },
        )
        self.assertIsNone(root.find(META + "g:notes", NS))
        before = self.route.read_bytes()
        self.assertIn("5:00 min/km", self.settings().stdout)
        self.assertEqual(self.route.read_bytes(), before)

    def test_flat_road_speed_sets_cycling_power(self):
        # At 5 m/s, drag takes 24 W and rolling resistance 24.525 W.
        # With 97% drivetrain efficiency the rider supplies 50 W, rounded.
        self.settings("--speed", "18", "--mass", "100", "--bike", "road", "--fatigue", "0")
        settings = self.read_route().find(META + "g:settings", NS)
        self.assertEqual(settings.get("power"), "50")
        self.assertEqual(settings.get("sport"), "cycling")

    def test_settings_preserve_waypoints_and_foreign_data(self):
        hidden = (
            '<gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" xml="PHdwdC8+" name="Saved" lat="0" lon="0"/>'
        )
        foreign = '<vendor:id xmlns:vendor="urn:vendor">123</vendor:id>'
        metadata = f"<metadata><extensions>{hidden}{foreign}</extensions></metadata>"
        self.route.write_text(ROUTE.replace(TRACK, metadata + TRACK))
        self.add([{"name": "Water", "km": 0, "kind": "water"}])
        self.settings("--bike", "road", "--notes", "Refill")
        root = self.read_route()
        self.assertEqual(root.findtext("wpt/name", namespaces=NS), "Water")
        self.assertIn(hidden + foreign, self.route.read_text())

    def test_rejected_settings_leave_file_intact(self):
        for args, error in [
            (["--sport", "hiking", "--power", "100"], "not a setting"),
            (["--start", "2027-07-24T06:00"], "UTC offset"),
            (["--speed", "20", "--power", "150"], "not both"),
            (["--daynight", "on"], "needs a start"),
        ]:
            with self.subTest(args=args):
                result = self.settings(*args, check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(error, result.stderr)
                self.assertEqual(self.route.read_text(), ROUTE)


if __name__ == "__main__":
    unittest.main()
