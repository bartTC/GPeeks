"""Run python3 -I Tests/test_schema.py: the schemas in Documentation/schemas, held against the shared fixtures, what the skill writes and the tables of Documentation/file-format.md."""

import json
import re
import runpy
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import ClassVar
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SCHEMAS = ROOT / "Documentation/schemas"
SKILL = ROOT / "Contrib/Skills/gpeeks"
XSD = "{http://www.w3.org/2001/XMLSchema}"

type Edit = tuple[str | re.Pattern[str], str]
type Cases = dict[str, Edit]


def problems(*paths: Path) -> dict[str, list[str]]:
    """Return what Tools/validate-gpx.py finds wrong, by file. A file that passes is not in it."""
    command: list[str | Path] = [
        "uv",
        "run",
        "--quiet",
        "--script",
        ROOT / "Tools/validate-gpx.py",
        *paths,
    ]
    result = subprocess.run(command, check=False, capture_output=True, text=True)
    found: dict[str, list[str]] = {}
    for line in result.stdout.splitlines():
        if line.startswith("FAIL "):
            found[line[5:]] = []
        else:
            found[list(found)[-1]].append(line.strip())
    if result.returncode != (1 if found else 0) or result.stderr:
        message = f"validate-gpx.py ended with {result.returncode}: {result.stderr}"
        raise AssertionError(message)
    return found


# A plan with every element and every attribute a schema declares, and with what another
# program wrote beside them.
PLAN = """<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="Somebody else" xmlns="http://www.topografix.com/GPX/1/1">
  <metadata>
    <extensions>
      <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" start="2027-07-24T06:00:00+02:00" daynight="true"
          cutoff="2027-07-25T18:00:00Z" sport="cycling" power="150" mass="90.5" bike="gravel" maxspeed="45"
          pause="5" fatigue="1" offset="-1.5" profile="hammerhead_karoo" includehidden="true"/>
      <gpeeks:title xmlns:gpeeks="urn:gpeeks:gpx:1">Round the lakes</gpeeks:title>
      <gpeeks:notes xmlns:gpeeks="urn:gpeeks:gpx:1">Bring cash</gpeeks:notes>
      <gpeeks:surface xmlns:gpeeks="urn:gpeeks:gpx:1" unit="m" track="0123abcd">
        <gpeeks:span from="0" to="100" kind="asphalt"/>
        <gpeeks:span from="100" to="2224" kind="dirt"/>
      </gpeeks:surface>
      <gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" lat="47.265400" lon="11.392800" ele="574.0"
          name="Hotel Post" desc="back entrance" kind="lodging" cutoff="2027-07-24T22:00:00+02:00" stop="240"
          distance="1500.00" stage="false" sym="Hotel" xml="PHdwdC8+"/>
      <other:tag xmlns:other="urn:other" kind="anything">kept</other:tag>
      <gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1" createdWith="GPeeks 1.3"
          minReader="2" minWriter="2"/>
    </extensions>
  </metadata>
  <wpt lat="0" lon="0.01">
    <name>Tea</name>
    <extensions>
      <gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" kind="food" name="Tea" desc=""
          cutoff="2027-07-24T12:00:00+02:00" stop="75" hidden="true" distance="1111.95" stage="true"
          sym="Cafe" label=" · 12:00"/>
      <other:tag xmlns:other="urn:other" stop="never"/>
    </extensions>
  </wpt>
  <trk><trkseg><trkpt lat="0" lon="0"/><trkpt lat="0" lon="0.02"/></trkseg></trk>
</gpx>
"""

# Each changes one thing in PLAN that the schemas must refuse.
MISTAKES: dict[str, Edit] = {
    "attribute in another spelling": ('maxspeed="45"', 'maxSpeed="45"'),
    "attribute of another element": (' sym="Cafe"', ' sym="Cafe" bike="road"'),
    "kind of waypoint nobody knows": ('kind="food"', 'kind="pub"'),
    "kind of hidden waypoint nobody knows": ('kind="lodging"', 'kind="hotel"'),
    "waypoint without a kind": ('kind="food" ', ""),
    "hidden waypoint without a name": (' name="Hotel Post"', ""),
    "hidden waypoint off the Earth": ('lat="47.265400"', 'lat="90.5"'),
    "height above every mountain": ('ele="574.0"', 'ele="9000.5"'),
    "original that is no Base64": ('xml="PHdwdC8+"', 'xml="&lt;wpt/&gt;"'),
    "time without an offset": (
        'cutoff="2027-07-24T12:00:00+02:00"',
        'cutoff="2027-07-24T12:00:00"',
    ),
    "time with fractions of a second": (
        'start="2027-07-24T06:00:00+02:00"',
        'start="2027-07-24T06:00:00.5+02:00"',
    ),
    "stop of no length": ('stop="75"', 'stop="0"'),
    "stop in parts of a minute": ('stop="240"', 'stop="240.5"'),
    "distance before the start": ('distance="1111.95"', 'distance="-1"'),
    "stage that is no yes or no": ('stage="true"', 'stage="yes"'),
    "shown waypoint marked with false": (' hidden="true"', ' hidden="false"'),
    "day and night as a number": ('daynight="true"', 'daynight="1"'),
    "hidden waypoints left out with false": (
        'includehidden="true"',
        'includehidden="false"',
    ),
    "sport nobody knows": ('sport="cycling"', 'sport="swimming"'),
    "bike nobody knows": ('bike="gravel"', 'bike="tandem"'),
    "device nobody knows": ('profile="hammerhead_karoo"', 'profile="wahoo_elemnt"'),
    "no power": ('power="150"', 'power="0"'),
    "pause below zero": ('pause="5"', 'pause="-5"'),
    "offset that is no number": ('offset="-1.5"', 'offset="slower"'),
    "surface in kilometres": ('unit="m"', 'unit="km"'),
    "checksum in capitals": ('track="0123abcd"', 'track="0123ABCD"'),
    "checksum of seven digits": ('track="0123abcd"', 'track="0123abc"'),
    "boundary between two metres": ('to="2224"', 'to="2224.5"'),
    "ground nobody knows": ('kind="dirt"', 'kind="mud"'),
    "span without its end": (' to="100"', ""),
    "surface without a span": (re.compile(r"\s*<gpeeks:span[^>]*/>"), ""),
    "level with a leading zero": ('minReader="2"', 'minReader="02"'),
    "level of ten digits": ('minWriter="2"', 'minWriter="1000000000"'),
    "declaration without a writer level": (' minWriter="2"', ""),
    "element of the plan nobody knows": (
        "<gpeeks:title",
        '<gpeeks:stage xmlns:gpeeks="urn:gpeeks:gpx:1" km="5"/><gpeeks:title',
    ),
    "element beside the declaration nobody knows": (
        "<gpeeks:title",
        '<c:needs xmlns:c="urn:gpeeks:compatibility:1"/><gpeeks:title',
    ),
    "element inside the settings": (
        'includehidden="true"/>',
        'includehidden="true"><gpeeks:title>Lakes</gpeeks:title></gpeeks:settings>',
    ),
    "document type": (
        "<gpx ",
        '<!DOCTYPE gpx [<!ENTITY file SYSTEM "file:///etc/hosts">]><gpx ',
    ),
}

# Each changes PLAN into another plan the schemas must take.
VARIANTS: dict[str, Edit] = {
    "on foot": (
        'sport="cycling" power="150" mass="90.5" bike="gravel" maxspeed="45"',
        'sport="hiking" flatspeed="0.1" climbrate="300"',
    ),
    "settings without a word": (
        re.compile(r"<gpeeks:settings[^>]*/>"),
        '<gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1"/>',
    ),
    "limits": (
        'lat="47.265400" lon="11.392800" ele="574.0"',
        'lat="-90" lon="180" ele="-500"',
    ),
    "stop of a minute": ('stop="75"', 'stop="1"'),
    "highest level": ('minReader="2"', 'minReader="999999999"'),
    "declaration without a name": (' createdWith="GPeeks 1.3"', ""),
    "texts left empty": ("Round the lakes", ""),
    "another prefix": (re.compile(r"(</?|xmlns:)gpeeks"), r"\1g"),
}


def changed(old: str | re.Pattern[str], new: str) -> str:
    """Return PLAN with every match of old replaced by new, which must change it."""
    text = old.sub(new, PLAN) if isinstance(old, re.Pattern) else PLAN.replace(old, new)
    assert text != PLAN, old
    return text


class ValidatorTests(unittest.TestCase):
    """Run the validator on whole plans and on plans with one change each."""

    def setUp(self) -> None:
        """Give each test a temporary folder, removed after the test."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def files(self, cases: Cases) -> dict[str, Path]:
        """Write each changed plan to a file of its own and return the paths by case."""
        paths = {}
        for index, (case, (old, new)) in enumerate(cases.items()):
            paths[case] = self.folder / f"{index}.gpx"
            paths[case].write_text(changed(old, new))
        return paths

    def test_a_whole_plan_and_its_variants_pass(self) -> None:
        """The plan and each of its variants pass the validator."""
        whole = self.folder / "plan.gpx"
        whole.write_text(PLAN)
        paths = self.files(VARIANTS)
        self.assertEqual(problems(whole, *paths.values()), {})

    def test_each_mistake_is_found_once(self) -> None:
        """Each mistake is reported once, in the file that holds it."""
        paths = self.files(MISTAKES)
        found = problems(*paths.values())
        for case, path in paths.items():
            with self.subTest(case=case):
                self.assertEqual(len(found.get(str(path), [])), 1, found.get(str(path)))

    def test_the_example_of_the_article_passes(self) -> None:
        """The complete example of the article passes the validator."""
        article = (ROOT / "Documentation/file-format.md").read_text()
        example = re.search(
            r"## A complete file\n.*?```xml\n(.*?)```", article, re.DOTALL
        ).group(1)
        path = self.folder / "example.gpx"
        path.write_text(example)
        self.assertEqual(problems(path), {})


class FixtureTests(unittest.TestCase):
    """Check the findings of the validator on the shared fixtures."""

    # No XML: nothing in these can be checked.
    BROKEN: ClassVar[list[str]] = [
        "binary",
        "empty",
        "html",
        "json",
        "mismatched-tags",
        "not-xml",
        "truncated",
    ]
    # How many values of each a reader has to pass over, counted in Fixtures/make.py.
    INVALID: ClassVar[dict[str, int]] = {
        "compatibility/invalid.gpx": 1,
        # GPX 1.0, whose root the schemas do not take.
        "files/gpx-1.0.gpx": 1,
        "files/settings-odd.gpx": 7,
        "files/start-unreadable.gpx": 1,
        "surface/invalid-number.gpx": 1,
        "surface/missing.gpx": 1,
        "surface/other-kind.gpx": 1,
        "waypoints/cutoffs-unreadable.gpx": 3,
        "waypoints/odd-values.gpx": 4,
        # Written by hand with a stop alone: gpeeks:waypoint has no kind, which every writer gives.
        "timing/hiking-fatigue.gpx": 1,
        "timing/hiking-midnight.gpx": 2,
        "timing/running-fatigue.gpx": 1,
        "timing/running-midnight.gpx": 2,
    }

    def test_only_the_deliberately_wrong_fixtures_fail(self) -> None:
        """Only the deliberately wrong fixtures are reported, each with its number of findings."""
        fixtures = ROOT / "Fixtures"
        expected = {f"broken/{name}.gpx": 1 for name in self.BROKEN} | self.INVALID
        # Fixtures/large is not in the repository.
        names = sorted(
            name for name in json.loads((ROOT / "Tests/GPXFixtures.json").read_text())
        )
        self.assertGreater(len(names), 100)
        found = problems(*(fixtures / name for name in names))
        counted = {
            str(Path(path).relative_to(fixtures)): len(lines)
            for path, lines in found.items()
        }
        self.assertEqual(counted, expected)


class SkillTests(unittest.TestCase):
    """Check the routes that the skill's scripts write."""

    # About 2.2 km along the equator, with heights for the estimate.
    ROUTE = (
        '<gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="test"><trk><name>Lakes</name><trkseg>'
        '<trkpt lat="0" lon="0"><ele>10</ele></trkpt><trkpt lat="0" lon="0.01"><ele>20</ele></trkpt>'
        '<trkpt lat="0" lon="0.02"><ele>10</ele></trkpt></trkseg></trk></gpx>'
    )

    def run_script(self, name: str, *args: str | Path) -> None:
        """Run one of the skill's scripts with this Python, failing on an error exit."""
        subprocess.run(
            [sys.executable, "-I", SKILL / name, *args],
            capture_output=True,
            text=True,
            check=True,
        )

    def test_what_the_skill_writes_passes(self) -> None:
        """The routes the skill writes pass the validator."""
        waypoints = runpy.run_path(str(SKILL / "add_waypoints.py"))
        settings = runpy.run_path(str(SKILL / "set_settings.py"))
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        # Every kind twice, shown and hidden, with all a waypoint can have.
        points = [
            {
                "name": f"{kind} {index}",
                "kind": kind,
                "km": index * 0.15,
                "hidden": hidden,
                "stop": 20,
                "note": 'Gate "A"\n<bridge> & café',
                "cutoff": "2027-07-24T12:00:00+02:00",
                "stage": index % 2 == 0,
            }
            for index, kind in enumerate(waypoints["KINDS"])
            for hidden in (False, True)
        ]
        points.append({"name": "Plain", "lat": 0.001, "lon": 0.012})
        data = Path(folder.name) / "points.json"
        data.write_text(json.dumps(points))
        cases = [
            (sport, bike)
            for sport in settings["DEFAULTS"]
            for bike in (settings["BIKES"] if sport == "cycling" else [None])
        ]
        written = []
        for index, (sport, bike) in enumerate(cases):
            profile = list(waypoints["PROFILES"])[index % len(waypoints["PROFILES"])]
            route = Path(folder.name) / f"{sport}-{bike}-{profile}.gpx"
            route.write_text(self.ROUTE)
            own = (
                ["--power", "180.5", "--mass", "85", "--bike", bike, "--maxspeed", "50"]
                if bike
                else ["--flatspeed", "5.5", "--climbrate", "400"]
            )
            self.run_script(
                "set_settings.py",
                route,
                "--sport",
                sport,
                *own,
                "--start",
                "2027-07-24T06:00Z",
                "--cutoff",
                "2027-07-24T20:00:00+02:00",
                "--pause",
                "5",
                "--fatigue",
                "1.5",
                "--offset",
                "-0.5",
                "--notes",
                "Bring <cash> & a lamp",
            )
            self.run_script("add_waypoints.py", route, data, "--profile", profile)
            text = route.read_text()
            self.assertEqual(
                text.count("<gpeeks:waypoint "), len(waypoints["KINDS"]) + 1
            )
            self.assertEqual(text.count("<gpeeks:hidden "), len(waypoints["KINDS"]))
            written.append(route)
        self.assertEqual(
            set(waypoints["PROFILES"]),
            {path.stem.rsplit("-", 1)[1] for path in written},
        )
        self.assertEqual(problems(*written), {})


def declared() -> dict[str, dict[str, list[str] | None]]:
    """Of each element a schema declares: its attributes, with the values of one that takes a fixed set."""
    elements = {}
    for file in ("gpeeks-gpx-1.xsd", "gpeeks-compatibility-1.xsd"):
        # The schemas are this repository's own files, and the tests run with python3 -I and no packages.
        root = ET.parse(SCHEMAS / file).getroot()  # noqa: S314
        sets = {
            kind.get("name"): [
                value.get("value") for value in kind.iter(XSD + "enumeration")
            ]
            for kind in root.findall(XSD + "simpleType")
        }
        for element in root.iter(XSD + "element"):
            elements[element.get("name")] = {
                attribute.get("name"): [attribute.get("fixed")]
                if attribute.get("fixed")
                else sets.get(attribute.get("type")) or None
                for attribute in element.findall(f"{XSD}complexType/{XSD}attribute")
            }
    return elements


type Table = tuple[str | None, list[str], list[list[str]]]


def tables() -> list[Table]:
    """Return the tables of the article: the heading each stands under, its column titles and its rows."""
    found: list[Table] = []
    heading: str | None = None
    table: Table | None = None
    for line in (ROOT / "Documentation/file-format.md").read_text().splitlines():
        if line.startswith("|"):
            cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
            if table is None:
                table = (heading, cells, [])
                found.append(table)
            elif not set(line) <= set("|-: "):
                table[2].append(cells)
        else:
            table = None
            if line.startswith("#"):
                heading = line.lstrip("# ").strip()
    return found


def quoted(cell: str) -> list[str]:
    """Return the code spans of a table cell, without their backticks."""
    return re.findall(r"`([^`]+)`", cell)


class ArticleTests(unittest.TestCase):
    """Check the tables of Documentation/file-format.md against the schemas."""

    # The tables of attributes in Documentation/file-format.md, by heading: the elements they describe, in order.
    DESCRIBED: ClassVar[dict[str, list[str]]] = {
        "File compatibility": ["compatibility"],
        "The settings of the route": ["settings"],
        "Saved surface": ["surface", "span"],
        "`gpeeks:waypoint`": ["waypoint"],
        "A hidden waypoint": ["hidden"],
    }

    def test_the_overview_names_every_element(self) -> None:
        """The overview lists every element the schemas declare, except span."""
        (overview,) = [
            rows
            for heading, titles, rows in tables()
            if titles[0] == "Element" and heading == "A complete file"
        ]
        named = {quoted(row[0])[0].removeprefix("gpeeks:") for row in overview}
        self.assertEqual(named, set(declared()) - {"span"})

    def test_each_table_of_attributes_matches_its_element(self) -> None:
        """Each table of attributes lists the attributes its element declares."""
        elements = declared()
        kinds = [
            quoted(row[0])[0]
            for heading, _, rows in tables()
            if heading == "The kinds"
            for row in rows
        ]
        described: dict[str | None, list[list[list[str]]]] = {}
        for heading, titles, rows in tables():
            if titles[0] == "Attribute":
                described.setdefault(heading, []).append(rows)
        self.assertEqual(
            {heading: len(found) for heading, found in described.items()},
            {heading: len(names) for heading, names in self.DESCRIBED.items()},
        )
        for heading, names in self.DESCRIBED.items():
            for name, rows in zip(names, described[heading], strict=True):
                with self.subTest(element=name):
                    self.assertEqual(
                        sorted(quoted(row[0])[0] for row in rows),
                        sorted(elements[name]),
                    )
                    for row in rows:
                        values = elements[name][quoted(row[0])[0]]
                        if values:
                            given = (
                                kinds if "(#the-kinds)" in row[1] else quoted(row[1])
                            )
                            self.assertEqual(sorted(given), sorted(values), row[0])
        with_attributes = {name for name, attributes in elements.items() if attributes}
        self.assertEqual(
            with_attributes,
            {name for names in self.DESCRIBED.values() for name in names},
        )


if __name__ == "__main__":
    unittest.main()
