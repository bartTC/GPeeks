"""Check the downloadable GPeeks skill and exercise both scripts as a user would."""

from collections import Counter
import hashlib
import json
import re
import runpy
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
package_markdown = runpy.run_path(str(PACK))["package_markdown"]


def run_script(script, *args, check=True):
    return subprocess.run([sys.executable, "-I", script, *args], capture_output=True, text=True, check=check)


class PackageTests(unittest.TestCase):
    def field(self, key):
        with ZipFile(SKILL.with_suffix(".zip")) as archive:
            header = archive.read("gpeeks/SKILL.md").decode().split("---\n", 2)[1]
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
        files["SKILL.md"] = package_markdown(files["SKILL.md"])
        with ZipFile(SKILL.with_suffix(".zip")) as archive:
            self.assertCountEqual(archive.namelist(), [f"gpeeks/{name}" for name in files])
            for name, data in files.items():
                self.assertEqual(archive.read(f"gpeeks/{name}"), data, name)
        manifest = json.loads(files.pop("manifest.json"))
        self.assertEqual(
            manifest["files"], {name: hashlib.sha256(data).hexdigest() for name, data in files.items()}
        )


class GeneratorTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        folder = self.work / "gpeeks"
        folder.mkdir()
        self.source = folder / "SKILL.md"
        self.manifest = folder / "manifest.json"
        self.archive = folder.with_suffix(".zip")

    def pack(self, text):
        original = text.encode("utf-8")
        self.source.write_bytes(original)
        run_script(PACK, self.work)
        self.assertEqual(self.source.read_bytes(), original)
        data = self.manifest.read_bytes()
        with ZipFile(self.archive) as package:
            self.assertEqual(package.read("gpeeks/manifest.json"), data)
            markdown = package.read("gpeeks/SKILL.md")
        manifest = json.loads(data)
        self.assertEqual(manifest["files"]["SKILL.md"], hashlib.sha256(markdown).hexdigest())
        return markdown.decode("utf-8"), manifest

    def test_wrapped_description_is_one_line_in_the_download(self):
        template = "---\nname: gpeeks\ndescription:{}\nlicense: MIT\n---\n\nBody\ndescription: example\n"
        expected = template.format(" Plan a ride with café stops.")
        for value in (
            "\n  Plan a ride\n  with café stops.",
            " Plan a ride\n  with café stops.",
            " >-\n  Plan a ride\n  with café stops.",
            " Plan a ride with café stops.",
        ):
            with self.subTest(value=value):
                markdown, manifest = self.pack(template.format(value))
                self.assertEqual(markdown, expected)
                self.assertEqual(manifest["version"], 1)

    def test_limit_applies_to_the_complete_description_before_writing(self):
        first, last = "a" * 512, "b" * 511
        text = f"---\nname: gpeeks\ndescription: {first}\n  {last}\n---\n"
        markdown, _ = self.pack(text)
        self.assertIn(f"description: {first} {last}\n", markdown)
        outputs = [self.archive, self.manifest]
        before = [file.read_bytes() for file in outputs]
        for invalid in (
            text.replace(last, last + "x"),
            "---\nname: gpeeks\ndescription:   \n---\n",
            "---\nname: gpeeks\n---\ndescription: only in the body\n",
        ):
            with self.subTest(invalid=invalid[:45]):
                self.source.write_text(invalid)
                result = run_script(PACK, self.work, check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("1 to 1024", result.stderr)
                self.assertEqual([file.read_bytes() for file in outputs], before)

    def test_only_changed_files_advance_the_version(self):
        text = "---\nname: gpeeks\ndescription: A test skill\n---\n"
        _, first = self.pack(text)
        self.assertEqual(first["version"], 1)
        date.fromisoformat(first["updated"])
        original = self.archive.read_bytes()
        _, repeated = self.pack(text)
        self.assertEqual(repeated, first)
        self.assertEqual(self.archive.read_bytes(), original)
        _, changed = self.pack(text + "Updated instructions.\n")
        self.assertEqual(changed["version"], 2)
        self.assertNotEqual(self.archive.read_bytes(), original)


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

    def test_kilometre_skips_the_gap_between_segments(self):
        gap = '</trkseg><trkseg><trkpt lat="0" lon="1"/><trkpt lat="0" lon="1.01"/>'
        self.route.write_text(ROUTE.replace("</trkseg>", gap + "</trkseg>"))
        self.add([{"name": "Stop", "km": 3.335}])
        root = ElementTree.parse(self.route).getroot()
        self.assertEqual(root.find("wpt", NS).get("lon"), "1.010000")
        self.assertEqual(root.find("wpt/extensions/g:waypoint", NS).get("distance"), "3335.85")

    def test_return_pass_survives_settings_edit(self):
        self.route.write_text(ROUTE.replace("</trkseg>", '<trkpt lat="0" lon="0.01"/><trkpt lat="0" lon="0"/></trkseg>'))
        self.add([{"name": "Food", "km": 3.34}, {"name": "Rest", "km": 3.34, "hidden": True}])
        self.settings("--power", "180")
        root = ElementTree.parse(self.route).getroot()
        for path in ("wpt/extensions/g:waypoint", META + "g:hidden"):
            self.assertEqual(root.find(path, NS).get("distance"), "3335.85")
        entry = root.find(META + "{urn:gpeeks:compatibility:1}compatibility", NS)
        self.assertEqual((entry.get("minReader"), entry.get("minWriter")), ("2", "2"))

    def test_format_compatibility(self):
        for name in ("future", "read-only", "invalid", "compatible", "foreign"):
            source = (ROOT / "Fixtures/compatibility" / f"{name}.gpx").read_bytes()
            for script in ("settings", "waypoints"):
                with self.subTest(name=name, script=script):
                    self.route.write_bytes(source)
                    if script == "settings":
                        result = self.settings("--power", "180", check=False)
                    else:
                        result = self.add([{"name": "Tea", "km": 0}], check=False)
                    if name in ("future", "read-only", "invalid"):
                        self.assertNotEqual(result.returncode, 0)
                        self.assertIn("invalid" if name == "invalid" else "newer", result.stderr.lower())
                        self.assertEqual(self.route.read_bytes(), source)
                    else:
                        self.assertEqual(result.returncode, 0, result.stderr)
                        root = ElementTree.parse(self.route).getroot()
                        (entry,) = root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)
                        self.assertEqual(entry.get("minReader"), "2" if script == "waypoints" else "1")
                        self.assertEqual(entry.get("minWriter"), "2" if script == "waypoints" else "1")
                        self.assertTrue(entry.get("createdWith", "").startswith("GPeeks skill "))
                        if name == "foreign":
                            self.assertIsNotNone(root.find(META + "{urn:other}compatibility", NS))

    def test_out_cannot_replace_a_protected_gpx(self):
        for name in ("future", "read-only", "invalid"):
            protected = (ROOT / "Fixtures/compatibility" / f"{name}.gpx").read_bytes()
            for script in ("settings", "waypoints"):
                with self.subTest(name=name, script=script):
                    self.copy.write_bytes(protected)
                    if script == "settings":
                        result = self.settings("--power", "180", "--out", self.copy, check=False)
                    else:
                        result = self.add([{"name": "Tea", "km": 0}], "--out", self.copy, check=False)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertEqual(self.copy.read_bytes(), protected)
                    self.assertEqual(self.route.read_text(), ROUTE)

    def test_explicit_closing_tag_is_replaced_with_the_declaration(self):
        text = (ROOT / "Fixtures/compatibility/compatible.gpx").read_text()
        self.route.write_text(text.replace("/>", "></c:compatibility>", 1))
        self.settings("--power", "150")
        root = ElementTree.parse(self.route).getroot()
        self.assertEqual(len(root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)), 1)

    def test_read_only_estimate_and_repeated_edits(self):
        data = (ROOT / "Fixtures/compatibility/read-only.gpx").read_bytes()
        self.route.write_bytes(data)
        self.settings()
        self.assertEqual(self.route.read_bytes(), data)
        self.route.write_text(ROUTE.replace(TRACK, '<metadata><name>Café</name><extensions/></metadata>' + TRACK))
        self.settings("--power", "150")
        self.add([{"name": "Water", "km": 1}])
        root = self.read_route()
        self.assertEqual(root.findtext("metadata/name", namespaces=NS), "Café")
        self.assertEqual(len(root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)), 1)

    def test_karoo_waypoint_on_nearest_track_point(self):
        self.add(
            [
                {
                    "name": "Tea & cake",
                    "kind": "food",
                    "km": 1,
                    "stop": 75,
                    "note": "Bread & milk\nAt the pier",
                    "cutoff": "2027-07-24T12:00:00+02:00",
                    "stage": False,
                }
            ],
            "--out",
            self.copy,
        )
        root = self.read_route(copy=True)
        self.assertEqual(root[0].tag, "{http://www.topografix.com/GPX/1/1}metadata")
        (point,) = root.findall("wpt", NS)
        self.assertEqual((float(point.get("lat")), float(point.get("lon"))), (0, 0.01))
        prefix = "by Sat 12:00 · Stop 1:15 h"
        self.assertEqual(point.findtext("name", namespaces=NS), "Tea & cake")
        self.assertEqual(point.findtext("desc", namespaces=NS), prefix + "\nBread & milk\nAt the pier")
        self.assertEqual(point.findtext("sym", namespaces=NS), "Food")
        self.assertEqual(
            point.find("extensions/g:waypoint", NS).attrib,
            {
                "kind": "food",
                "name": "Tea & cake",
                "cutoff": "2027-07-24T12:00:00+02:00",
                "stop": "75",
                "stage": "false",
                "desc": "Bread & milk\nAt the pier",
                "distance": "1111.95",
            },
        )

    def test_both_scripts_keep_the_original_names(self):
        self.route.write_text((ROOT / "Fixtures/waypoints/cut-names.gpx").read_text())
        self.settings("--power", "180", "--notes", "Bring cash")
        self.add([{"name": 'Pier "3"', "km": 9}])
        root = ElementTree.parse(self.route).getroot()
        self.assertEqual(root.findtext(META + "g:title", namespaces=NS), "Harbour & Hills · 2027 edition")
        names = [own.get("name") for own in root.findall("wpt/extensions/g:waypoint", NS)]
        self.assertEqual(names[0], "Harbour Market")
        self.assertEqual(names[-1], 'Pier "3"')

    def test_both_scripts_store_a_missing_route_title(self):
        def names(metadata, track):
            return ROUTE.replace("<trk>", f"<metadata>{metadata}</metadata><trk>{track}")

        cases = {
            # The name of the track goes before that of the metadata, as in GPeeks.
            "track": (names("<name>Export 7</name>", "<name> Tea &amp; &lt;Hills&gt; </name>"), "Tea & <Hills>"),
            "metadata": (names("<name>Lake round</name>", ""), "Lake round"),
            # GPeeks shows the name of the file for it, which is no title.
            "none": (ROUTE, None),
            "waypoint only": (ROUTE.replace("<trk>", '<wpt lat="0" lon="0"><name>Well</name></wpt><trk>'), None),
        }
        for case, (source, title) in cases.items():
            for script in ("settings", "waypoints"):
                with self.subTest(case=case, script=script):
                    self.route.write_text(source)
                    # Twice: the second edit finds the declaration and the title of the first.
                    for number in ("150", "160"):
                        if script == "settings":
                            self.settings("--power", number)
                        else:
                            self.add([{"name": f"Tea {number}", "km": 1}])
                    root = ElementTree.parse(self.route).getroot()
                    found = [element.text for element in root.findall(META + "g:title", NS)]
                    self.assertEqual(found, [title] if title else [])

    def test_a_declared_file_without_a_title_gets_one(self):
        self.route.write_text(ROUTE.replace("<trk>", "<trk><name>Lake round</name>"))
        self.settings("--power", "150")
        text = self.route.read_text()
        self.route.write_text(re.sub(r"\s*<gpeeks:title.*?</gpeeks:title>", "", text))
        self.settings("--power", "160")
        root = ElementTree.parse(self.route).getroot()
        self.assertEqual(root.findtext(META + "g:title", namespaces=NS), "Lake round")
        self.assertEqual(len(root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)), 1)

    def test_plain_coordinates_and_hidden_notes(self):
        note = 'Gate "A"\n<bridge> & café'
        self.add(
            [
                {"name": "Shop", "lat": 0.001, "lon": 0.012, "kind": "shop", "stop": 5, "note": note},
                {"name": "Private", "km": 0, "hidden": True, "note": note},
            ],
            "--profile",
            "generic",
        )
        root = self.read_route()
        (point,) = root.findall("wpt", NS)
        self.assertEqual((float(point.get("lat")), float(point.get("lon"))), (0.001, 0.012))
        self.assertEqual(point.findtext("name", namespaces=NS), "Shop")
        self.assertEqual(point.findtext("sym", namespaces=NS), "Convenience Store")
        self.assertEqual(point.find("extensions/g:waypoint", NS).get("desc"), note)
        self.assertEqual(point.findtext("desc", namespaces=NS), note)
        (hidden,) = root.findall(META + "g:hidden", NS)
        self.assertEqual((hidden.get("name"), hidden.get("desc")), ("Private", note))

    def test_waypoints_follow_the_device_of_the_file(self):
        def profile(name):
            text = re.sub(r' profile="[^"]*"', "", self.route.read_text())
            self.assertIn(" power=", text)
            self.route.write_text(text.replace(" power=", ' profile="%s" power=' % name))

        self.settings("--power", "200")
        profile("generic")
        self.add([{"name": "Shop", "km": 1, "kind": "shop", "stop": 5}])
        profile("hammerhead_karoo")
        self.add([{"name": "Kiosk", "km": 2, "kind": "shop", "stop": 5}])
        # Changing a setting leaves the device as the file has it.
        self.settings("--power", "210")
        root = self.read_route()
        self.assertEqual(root.find(META + "g:settings", NS).get("profile"), "hammerhead_karoo")
        points = {point.find("extensions/g:waypoint", NS).get("name"): point for point in root.findall("wpt", NS)}
        self.assertEqual(points["Shop"].findtext("name", namespaces=NS), "Shop")
        self.assertEqual(points["Shop"].findtext("sym", namespaces=NS), "Convenience Store")
        self.assertEqual(points["Kiosk"].findtext("name", namespaces=NS), "Kiosk")
        self.assertEqual(points["Kiosk"].findtext("desc", namespaces=NS), "Stop 5 min")
        for point in points.values():
            self.assertEqual(point.find("extensions/g:waypoint", NS).get("desc"), "")
        self.assertEqual(points["Kiosk"].findtext("sym", namespaces=NS), "Food")

    def test_a_device_of_a_later_version_gets_plain_names(self):
        self.settings("--power", "200")
        text = self.route.read_text()
        self.assertIn(" power=", text)
        self.route.write_text(text.replace(" power=", ' profile="some_later_device" power='))
        self.add([{"name": "Shop", "km": 1, "kind": "shop", "stop": 5}])
        (point,) = self.read_route().findall("wpt", NS)
        self.assertEqual(point.findtext("name", namespaces=NS), "Shop")
        self.assertEqual(point.findtext("sym", namespaces=NS), "Convenience Store")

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

    def test_surface_matches_the_shared_fixtures(self):
        model = runpy.run_path(str(SKILL / "set_settings.py"))
        for name, row in json.loads((ROOT / "Tests/GPXFixtures.json").read_text()).items():
            if "surface" in row or "surfaceCounts" in row:
                with self.subTest(name=name):
                    points, kinds = model["profile"]((ROOT / "Fixtures" / name).read_text())
                    self.assertEqual(len(points), row["points"])
                    if "surfaceCounts" in row:
                        self.assertEqual(Counter(kinds), row["surfaceCounts"])
                    else:
                        self.assertEqual(kinds, row["surface"])

    def test_saved_dirt_affects_speed_and_survives_both_editors(self):
        block = ('<g:surface xmlns:g="urn:gpeeks:gpx:1" unit="m" track="8c233272">'
                 '<g:span from="0" to="2224" kind="dirt"/></g:surface>')
        for sport in ("cycling", "hiking", "running"):
            with self.subTest(sport=sport):
                self.route.write_text(ROUTE.replace(TRACK, f"<metadata><extensions>{block}</extensions></metadata>" + TRACK))
                self.add([{"name": "First", "km": 0}])
                if sport == "cycling":
                    # 24 W drag plus 61.3125 W rolling, divided by 0.97.
                    self.settings("--speed", "18", "--mass", "100", "--bike", "road", "--fatigue", "0")
                    self.assertEqual(self.read_route().find(META + "g:settings", NS).get("power"), "88")
                else:
                    self.assertIn("9.0 km/h", self.settings("--sport", sport, "--flatspeed", "10", "--fatigue", "0").stdout)
                    self.settings("--speed", "4", "--sport", sport)
                    self.assertEqual(self.read_route().find(META + "g:settings", NS).get("flatspeed"), "4.45")
                self.assertEqual(self.route.read_text().count(block), 1)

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
