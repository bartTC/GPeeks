"""Check the downloadable GPeeks skill and exercise both scripts as a user would."""

import hashlib
import json
import re
import runpy
import subprocess
import sys
import xml.etree.ElementTree as ET
from collections import Counter
from datetime import date
from pathlib import Path
from typing import TypedDict
from zipfile import ZipFile

import pytest


class Manifest(TypedDict):
    """The release record that Tools/skill-zip.py writes as manifest.json."""

    version: int
    updated: str
    files: dict[str, str]


class Waypoint(TypedDict, total=False):
    """One waypoint as the tests give it to add_waypoints.py."""

    name: str
    km: float
    lat: float
    lon: float
    kind: str
    stop: int
    note: str
    cutoff: str
    stage: bool
    hidden: bool


ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "Contrib/Skills/gpeeks"
PACK = ROOT / "Tools/skill-zip.py"
package_markdown = runpy.run_path(str(PACK))["package_markdown"]


def run_script(
    script: Path, *args: str | Path, check: bool = True
) -> subprocess.CompletedProcess[str]:
    """Run a skill script with the current Python in isolated mode."""
    return subprocess.run(
        [sys.executable, "-I", script, *args],
        capture_output=True,
        text=True,
        check=check,
    )


# The package that the skill is downloaded as


def field(key: str) -> str:
    """Return a value from the front matter of the packaged SKILL.md."""
    with ZipFile(SKILL.with_suffix(".zip")) as archive:
        header = archive.read("gpeeks/SKILL.md").decode().split("---\n", 2)[1]
    match = re.search(rf"^{key}: (.+)$", header, re.MULTILINE)
    assert match is not None, key
    return match[1]


def test_description_fits_claude() -> None:
    """The packaged description is 1 to 1024 characters long."""
    assert len(field("description")) in range(1, 1025)


def test_name_matches_folder() -> None:
    """The packaged name is the folder name and a valid slug."""
    name = field("name")
    assert name == SKILL.name
    assert re.search(r"^[a-z0-9-]{1,64}$", name)


def test_public_skill_does_not_name_the_author() -> None:
    """The public skill files do not name the author."""
    for name in ("SKILL.md", "add_waypoints.py", "set_settings.py"):
        assert "Martin" not in (SKILL / name).read_text(), name


def test_download_matches_sources_and_manifest() -> None:
    """The ZIP holds exactly the source files, and the manifest hashes each of them."""
    files = {
        file.relative_to(SKILL).as_posix(): file.read_bytes()
        for file in SKILL.rglob("*")
        if file.is_file()
        and not any(
            part.startswith(".") or part == "__pycache__"
            for part in file.relative_to(SKILL).parts
        )
    }
    files["SKILL.md"] = package_markdown(files["SKILL.md"])
    with ZipFile(SKILL.with_suffix(".zip")) as archive:
        assert sorted(archive.namelist()) == sorted(f"gpeeks/{name}" for name in files)
        for name, data in files.items():
            assert archive.read(f"gpeeks/{name}") == data, name
    manifest = json.loads(files.pop("manifest.json"))
    assert manifest["files"] == {
        name: hashlib.sha256(data).hexdigest() for name, data in files.items()
    }


# How Tools/skill-zip.py packs a SKILL.md into the download


@pytest.fixture
def source(tmp_path: Path) -> Path:
    """Return the path of the SKILL.md in an empty skill folder named gpeeks."""
    folder = tmp_path / "gpeeks"
    folder.mkdir()
    return folder / "SKILL.md"


def pack(source: Path, text: str) -> tuple[str, Manifest]:
    """Pack the given SKILL.md text and return the packed text and manifest."""
    original = text.encode("utf-8")
    source.write_bytes(original)
    run_script(PACK, source.parent.parent)
    assert source.read_bytes() == original
    data = source.with_name("manifest.json").read_bytes()
    with ZipFile(source.parent.with_suffix(".zip")) as package:
        assert package.read("gpeeks/manifest.json") == data
        markdown = package.read("gpeeks/SKILL.md")
    manifest: Manifest = json.loads(data)
    assert manifest["files"]["SKILL.md"] == hashlib.sha256(markdown).hexdigest()
    return markdown.decode("utf-8"), manifest


@pytest.mark.parametrize(
    "value",
    [
        "\n  Plan a ride\n  with café stops.",
        " Plan a ride\n  with café stops.",
        " >-\n  Plan a ride\n  with café stops.",
        " Plan a ride with café stops.",
    ],
    ids=["below the key", "wrapped", "folded", "one line"],
)
def test_wrapped_description_is_one_line_in_the_download(
    source: Path, value: str
) -> None:
    """A description wrapped over several lines is packed as one line."""
    template = "---\nname: gpeeks\ndescription:{}\nlicense: MIT\n---\n\nBody\ndescription: example\n"
    markdown, manifest = pack(source, template.format(value))
    assert markdown == template.format(" Plan a ride with café stops.")
    assert manifest["version"] == 1


def test_limit_applies_to_the_complete_description_before_writing(
    source: Path, subtests: pytest.Subtests
) -> None:
    """A description is measured after its lines are joined, and a rejected source writes nothing."""
    first, last = "a" * 512, "b" * 511
    text = f"---\nname: gpeeks\ndescription: {first}\n  {last}\n---\n"
    markdown, _ = pack(source, text)
    assert f"description: {first} {last}\n" in markdown
    outputs = [source.parent.with_suffix(".zip"), source.with_name("manifest.json")]
    before = [file.read_bytes() for file in outputs]
    for invalid in (
        text.replace(last, last + "x"),
        "---\nname: gpeeks\ndescription:   \n---\n",
        "---\nname: gpeeks\n---\ndescription: only in the body\n",
    ):
        with subtests.test(invalid=invalid[:45]):
            source.write_text(invalid)
            result = run_script(PACK, source.parent.parent, check=False)
            assert result.returncode != 0
            assert "1 to 1024" in result.stderr
            assert [file.read_bytes() for file in outputs] == before


def test_only_changed_files_advance_the_version(source: Path) -> None:
    """The version advances only when a packed file changes."""
    archive = source.parent.with_suffix(".zip")
    text = "---\nname: gpeeks\ndescription: A test skill\n---\n"
    _, first = pack(source, text)
    assert first["version"] == 1
    date.fromisoformat(first["updated"])
    original = archive.read_bytes()
    _, repeated = pack(source, text)
    assert repeated == first
    assert archive.read_bytes() == original
    _, changed = pack(source, text + "Updated instructions.\n")
    assert changed["version"] == 2
    assert archive.read_bytes() != original


# Each hundredth of a degree along the equator is about 1.112 km.
TRACK = """<trk><trkseg>
<trkpt lat="0" lon="0"><ele>10</ele></trkpt>
<trkpt lat="0" lon="0.01"><ele>10</ele></trkpt>
<trkpt lat="0" lon="0.02"><ele>10</ele></trkpt>
</trkseg></trk>"""
ROUTE = f'<gpx xmlns="http://www.topografix.com/GPX/1/1" version="1.1" creator="test">{TRACK}</gpx>'
NS = {"": "http://www.topografix.com/GPX/1/1", "g": "urn:gpeeks:gpx:1"}
META = "metadata/extensions/"


# The skill scripts, run on a route, and the GPX they write


@pytest.fixture
def route(tmp_path: Path) -> Path:
    """Return a route file in the test folder."""
    route = tmp_path / "route.gpx"
    route.write_text(ROUTE)
    return route


@pytest.fixture
def copy(route: Path) -> Path:
    """Return the path beside the route that a script writes to with --out."""
    return route.with_name("copy.gpx")


def add_waypoints(
    route: Path, points: list[Waypoint], *args: str | Path, check: bool = True
) -> subprocess.CompletedProcess[str]:
    """Run add_waypoints.py on the route with the given waypoints and options."""
    data = route.with_suffix(".json")
    data.write_text(json.dumps(points))
    return run_script(SKILL / "add_waypoints.py", route, data, *args, check=check)


def set_settings(
    route: Path, *args: str | Path, check: bool = True
) -> subprocess.CompletedProcess[str]:
    """Run set_settings.py on the route with the given options."""
    return run_script(SKILL / "set_settings.py", route, *args, check=check)


def parse_route(route: Path) -> ET.Element:
    """Parse the route file as it is on disk."""
    return ET.parse(route).getroot()  # noqa: S314


def read_route(route: Path) -> ET.Element:
    """Parse the edited GPX and check that the track in it is unchanged."""
    text = route.read_text()
    assert TRACK in text
    return ET.fromstring(text)  # noqa: S314


def read_copy(route: Path) -> ET.Element:
    """Parse the copy written beside the route and check that the route itself is unchanged."""
    assert route.read_text() == ROUTE
    return read_route(route.with_name("copy.gpx"))


def test_kilometre_skips_the_gap_between_segments(route: Path) -> None:
    """Kilometre marks do not count the gap between two track segments."""
    gap = '</trkseg><trkseg><trkpt lat="0" lon="1"/><trkpt lat="0" lon="1.01"/>'
    route.write_text(ROUTE.replace("</trkseg>", gap + "</trkseg>"))
    add_waypoints(route, [{"name": "Stop", "km": 3.335}])
    root = parse_route(route)
    assert root.find("wpt", NS).get("lon") == "1.010000"
    assert root.find("wpt/extensions/g:waypoint", NS).get("distance") == "3335.85"


@pytest.mark.parametrize("kind", ["shelter", "turnaround"])
def test_waypoint_kind_survives_later_edits(route: Path, kind: str) -> None:
    """Older writers would replace the kind with the Karoo's generic marker."""
    add_waypoints(route, [{"name": "Stop", "kind": kind, "lat": 0, "lon": 0.01}])
    root = read_route(route)
    assert root.findtext("wpt/sym", namespaces=NS) == "Generic"
    assert root.find("wpt/extensions/g:waypoint", NS).get("kind") == kind
    path = META + "{urn:gpeeks:compatibility:1}compatibility"
    assert root.find(path, NS).get("minWriter") == "3"
    assert root.find(path, NS).get("minReader") == "1"
    add_waypoints(route, [{"name": "Tap", "km": 1}])
    set_settings(route, "--power", "180")
    entry = read_route(route).find(path, NS)
    assert (entry.get("minReader"), entry.get("minWriter")) == ("2", "3")


def test_return_pass_survives_settings_edit(route: Path) -> None:
    """Distances of waypoints on a return pass are kept when the settings change."""
    route.write_text(
        ROUTE.replace(
            "</trkseg>",
            '<trkpt lat="0" lon="0.01"/><trkpt lat="0" lon="0"/></trkseg>',
        )
    )
    add_waypoints(
        route,
        [{"name": "Food", "km": 3.34}, {"name": "Rest", "km": 3.34, "hidden": True}],
    )
    set_settings(route, "--power", "180")
    root = parse_route(route)
    for path in ("wpt/extensions/g:waypoint", META + "g:hidden"):
        assert root.find(path, NS).get("distance") == "3335.85"
    entry = root.find(META + "{urn:gpeeks:compatibility:1}compatibility", NS)
    assert (entry.get("minReader"), entry.get("minWriter")) == ("2", "2")


@pytest.mark.parametrize("script", ["settings", "waypoints"])
@pytest.mark.parametrize(
    "name", ["future", "read-only", "invalid", "compatible", "foreign"]
)
def test_format_compatibility(route: Path, name: str, script: str) -> None:
    """Each compatibility fixture is refused or upgraded as its declaration says."""
    source = (ROOT / "Fixtures/compatibility" / f"{name}.gpx").read_bytes()
    route.write_bytes(source)
    if script == "settings":
        result = set_settings(route, "--power", "180", check=False)
    else:
        result = add_waypoints(route, [{"name": "Tea", "km": 0}], check=False)
    if name in ("future", "read-only", "invalid"):
        assert result.returncode != 0
        assert ("invalid" if name == "invalid" else "newer") in result.stderr.lower()
        assert route.read_bytes() == source
    else:
        assert result.returncode == 0, result.stderr
        root = parse_route(route)
        (entry,) = root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)
        assert entry.get("minReader") == ("2" if script == "waypoints" else "1")
        assert entry.get("minWriter") == ("2" if script == "waypoints" else "1")
        assert entry.get("createdWith", "").startswith("GPeeks skill ")
        if name == "foreign":
            assert root.find(META + "{urn:other}compatibility", NS) is not None


@pytest.mark.parametrize("script", ["settings", "waypoints"])
@pytest.mark.parametrize("name", ["future", "read-only", "invalid"])
def test_out_cannot_replace_a_protected_gpx(
    route: Path, copy: Path, name: str, script: str
) -> None:
    """With --out, a protected GPX file is never overwritten."""
    protected = (ROOT / "Fixtures/compatibility" / f"{name}.gpx").read_bytes()
    copy.write_bytes(protected)
    if script == "settings":
        result = set_settings(route, "--power", "180", "--out", copy, check=False)
    else:
        result = add_waypoints(
            route, [{"name": "Tea", "km": 0}], "--out", copy, check=False
        )
    assert result.returncode != 0
    assert copy.read_bytes() == protected
    assert route.read_text() == ROUTE


def test_explicit_closing_tag_is_replaced_with_the_declaration(route: Path) -> None:
    """An explicit closing tag of the declaration is replaced, leaving one declaration."""
    text = (ROOT / "Fixtures/compatibility/compatible.gpx").read_text()
    route.write_text(text.replace("/>", "></c:compatibility>", 1))
    set_settings(route, "--power", "150")
    root = parse_route(route)
    assert (
        len(root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)) == 1
    )


def test_read_only_estimate_and_repeated_edits(route: Path) -> None:
    """A read-only file is left alone, and repeated edits keep one declaration and the title."""
    data = (ROOT / "Fixtures/compatibility/read-only.gpx").read_bytes()
    route.write_bytes(data)
    set_settings(route)
    assert route.read_bytes() == data
    route.write_text(
        ROUTE.replace(
            TRACK, "<metadata><name>Café</name><extensions/></metadata>" + TRACK
        )
    )
    set_settings(route, "--power", "150")
    add_waypoints(route, [{"name": "Water", "km": 1}])
    root = read_route(route)
    assert root.findtext("metadata/name", namespaces=NS) == "Café"
    assert (
        len(root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)) == 1
    )


def test_karoo_waypoint_on_nearest_track_point(route: Path, copy: Path) -> None:
    """A Karoo waypoint sits on the nearest track point and carries its name, note and distance."""
    add_waypoints(
        route,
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
        copy,
    )
    root = read_copy(route)
    assert root[0].tag == "{http://www.topografix.com/GPX/1/1}metadata"
    (point,) = root.findall("wpt", NS)
    assert (float(point.get("lat")), float(point.get("lon"))) == (0, 0.01)
    prefix = "by Sat 12:00 · Stop 1:15 h"
    assert point.findtext("name", namespaces=NS) == "Tea & cake"
    assert (
        point.findtext("desc", namespaces=NS) == prefix + "\nBread & milk\nAt the pier"
    )
    assert point.findtext("sym", namespaces=NS) == "Food"
    assert point.find("extensions/g:waypoint", NS).attrib == {
        "kind": "food",
        "name": "Tea & cake",
        "cutoff": "2027-07-24T12:00:00+02:00",
        "stop": "75",
        "stage": "false",
        "desc": "Bread & milk\nAt the pier",
        "distance": "1111.95",
    }


def test_both_scripts_keep_the_original_names(route: Path) -> None:
    """Both scripts keep the route title and waypoint names with special characters intact."""
    route.write_text((ROOT / "Fixtures/waypoints/cut-names.gpx").read_text())
    set_settings(route, "--power", "180", "--notes", "Bring cash")
    add_waypoints(route, [{"name": 'Pier "3"', "km": 9}])
    root = parse_route(route)
    assert (
        root.findtext(META + "g:title", namespaces=NS)
        == "Harbour & Hills · 2027 edition"
    )
    names = [own.get("name") for own in root.findall("wpt/extensions/g:waypoint", NS)]
    assert names[0] == "Harbour Market"
    assert names[-1] == 'Pier "3"'


def named(metadata: str, track: str) -> str:
    """Return the route with a name in its metadata, in its track or in both."""
    return ROUTE.replace("<trk>", f"<metadata>{metadata}</metadata><trk>{track}")


@pytest.mark.parametrize("script", ["settings", "waypoints"])
@pytest.mark.parametrize(
    ("source", "title"),
    [
        # The name of the track goes before that of the metadata, as in GPeeks.
        pytest.param(
            named("<name>Export 7</name>", "<name> Tea &amp; &lt;Hills&gt; </name>"),
            "Tea & <Hills>",
            id="track",
        ),
        pytest.param(named("<name>Lake round</name>", ""), "Lake round", id="metadata"),
        # GPeeks shows the name of the file for it, which is no title.
        pytest.param(ROUTE, None, id="none"),
        pytest.param(
            ROUTE.replace("<trk>", '<wpt lat="0" lon="0"><name>Well</name></wpt><trk>'),
            None,
            id="waypoint only",
        ),
    ],
)
def test_both_scripts_store_a_missing_route_title(
    route: Path, source: str, title: str | None, script: str
) -> None:
    """The route title comes from the track or metadata, or is absent, and repeated edits keep one title."""
    route.write_text(source)
    # Twice: the second edit finds the declaration and the title of the first.
    for number in ("150", "160"):
        if script == "settings":
            set_settings(route, "--power", number)
        else:
            add_waypoints(route, [{"name": f"Tea {number}", "km": 1}])
    root = parse_route(route)
    found = [element.text for element in root.findall(META + "g:title", NS)]
    assert found == ([title] if title else [])


def test_a_declared_file_without_a_title_gets_one(route: Path) -> None:
    """A file that declares compatibility but has no title gets the track name as its title."""
    route.write_text(ROUTE.replace("<trk>", "<trk><name>Lake round</name>"))
    set_settings(route, "--power", "150")
    text = route.read_text()
    route.write_text(re.sub(r"\s*<gpeeks:title.*?</gpeeks:title>", "", text))
    set_settings(route, "--power", "160")
    root = parse_route(route)
    assert root.findtext(META + "g:title", namespaces=NS) == "Lake round"
    assert (
        len(root.findall(META + "{urn:gpeeks:compatibility:1}compatibility", NS)) == 1
    )


def test_plain_coordinates_and_hidden_notes(route: Path) -> None:
    """Waypoints given by coordinates keep their notes, and hidden waypoints are stored apart."""
    note = 'Gate "A"\n<bridge> & café'
    add_waypoints(
        route,
        [
            {
                "name": "Shop",
                "lat": 0.001,
                "lon": 0.012,
                "kind": "shop",
                "stop": 5,
                "note": note,
            },
            {"name": "Private", "km": 0, "hidden": True, "note": note},
        ],
        "--profile",
        "generic",
    )
    root = read_route(route)
    (point,) = root.findall("wpt", NS)
    assert (float(point.get("lat")), float(point.get("lon"))) == (0.001, 0.012)
    assert point.findtext("name", namespaces=NS) == "Shop"
    assert point.findtext("sym", namespaces=NS) == "Convenience Store"
    assert point.find("extensions/g:waypoint", NS).get("desc") == note
    assert point.findtext("desc", namespaces=NS) == note
    (hidden,) = root.findall(META + "g:hidden", NS)
    assert (hidden.get("name"), hidden.get("desc")) == ("Private", note)


def test_waypoints_follow_the_device_of_the_file(route: Path) -> None:
    """Waypoints use the device names of the profile the file names, and settings keep that profile."""

    def profile(name: str) -> None:
        text = re.sub(r' profile="[^"]*"', "", route.read_text())
        assert " power=" in text
        route.write_text(text.replace(" power=", f' profile="{name}" power='))

    set_settings(route, "--power", "200")
    profile("generic")
    add_waypoints(route, [{"name": "Shop", "km": 1, "kind": "shop", "stop": 5}])
    profile("hammerhead_karoo")
    add_waypoints(route, [{"name": "Kiosk", "km": 2, "kind": "shop", "stop": 5}])
    # Changing a setting leaves the device as the file has it.
    set_settings(route, "--power", "210")
    root = read_route(route)
    assert root.find(META + "g:settings", NS).get("profile") == "hammerhead_karoo"
    points = {
        point.find("extensions/g:waypoint", NS).get("name"): point
        for point in root.findall("wpt", NS)
    }
    assert points["Shop"].findtext("name", namespaces=NS) == "Shop"
    assert points["Shop"].findtext("sym", namespaces=NS) == "Convenience Store"
    assert points["Kiosk"].findtext("name", namespaces=NS) == "Kiosk"
    assert points["Kiosk"].findtext("desc", namespaces=NS) == "Stop 5 min"
    for point in points.values():
        assert point.find("extensions/g:waypoint", NS).get("desc") == ""
    assert points["Kiosk"].findtext("sym", namespaces=NS) == "Food"


def test_a_device_of_a_later_version_gets_plain_names(route: Path) -> None:
    """An unknown device profile gets plain waypoint names and symbols."""
    set_settings(route, "--power", "200")
    text = route.read_text()
    assert " power=" in text
    route.write_text(text.replace(" power=", ' profile="some_later_device" power='))
    add_waypoints(route, [{"name": "Shop", "km": 1, "kind": "shop", "stop": 5}])
    (point,) = read_route(route).findall("wpt", NS)
    assert point.findtext("name", namespaces=NS) == "Shop"
    assert point.findtext("sym", namespaces=NS) == "Convenience Store"


@pytest.mark.parametrize(
    ("fields", "error"),
    [
        ({"km": 3}, "not on the track"),
        ({"km": 1, "kind": "bad"}, "unknown kind"),
        ({"km": 1, "cutoff": "2027-07-24T12:00"}, "UTC offset"),
    ],
)
def test_invalid_second_waypoint_leaves_file_intact(
    route: Path, fields: Waypoint, error: str
) -> None:
    """An invalid waypoint in a batch fails the run and leaves the route unchanged."""
    result = add_waypoints(
        route, [{"name": "Start", "km": 0}, {"name": "End", **fields}], check=False
    )
    assert result.returncode != 0
    assert error in result.stderr
    assert route.read_text() == ROUTE


def test_settings_copy_round_trip_and_sport_change(route: Path, copy: Path) -> None:
    """Settings written to a copy can be read back, and a later edit changes the sport and removes notes."""
    note = "Food & water\n<refill>"
    set_settings(
        route,
        "--start",
        "2027-07-24T06:00Z",
        "--cutoff",
        "2027-07-24T20:00Z",
        "--power",
        "200",
        "--notes",
        note,
        "--out",
        copy,
    )
    root = read_copy(route)
    assert root.find(META + "g:notes", NS).text == note
    assert root.find(META + "g:settings", NS).get("power") == "200"
    route.write_bytes(copy.read_bytes())
    set_settings(
        route,
        "--sport",
        "running",
        "--pace",
        "5:00",
        "--cutoff",
        "none",
        "--notes",
        "none",
    )
    root = read_route(route)
    (settings,) = root.findall(META + "g:settings", NS)
    assert settings.attrib == {
        "start": "2027-07-24T06:00:00Z",
        "daynight": "true",
        "sport": "running",
        "flatspeed": "12",
    }
    assert root.find(META + "g:notes", NS) is None
    before = route.read_bytes()
    assert "5:00 min/km" in set_settings(route).stdout
    assert route.read_bytes() == before


def test_surface_matches_the_shared_fixtures(subtests: pytest.Subtests) -> None:
    """The surface profile of each shared fixture matches its expected counts."""
    model = runpy.run_path(str(SKILL / "set_settings.py"))
    for name, row in json.loads((ROOT / "Tests/GPXFixtures.json").read_text()).items():
        if "surface" in row or "surfaceCounts" in row:
            with subtests.test(name=name):
                points, kinds = model["profile"]((ROOT / "Fixtures" / name).read_text())
                assert len(points) == row["points"]
                if "surfaceCounts" in row:
                    assert Counter(kinds) == row["surfaceCounts"]
                else:
                    assert kinds == row["surface"]


@pytest.mark.parametrize("sport", ["cycling", "hiking", "running"])
def test_saved_dirt_affects_speed_and_survives_both_editors(
    route: Path, sport: str
) -> None:
    """Saved dirt changes the estimated speed and survives the edits of both scripts."""
    block = (
        '<g:surface xmlns:g="urn:gpeeks:gpx:1" unit="m" track="8c233272">'
        '<g:span from="0" to="2224" kind="dirt"/></g:surface>'
    )
    route.write_text(
        ROUTE.replace(
            TRACK, f"<metadata><extensions>{block}</extensions></metadata>" + TRACK
        )
    )
    add_waypoints(route, [{"name": "First", "km": 0}])
    if sport == "cycling":
        # 24 W drag plus 61.3125 W rolling, divided by 0.97.
        set_settings(
            route, "--speed", "18", "--mass", "100", "--bike", "road", "--fatigue", "0"
        )
        assert read_route(route).find(META + "g:settings", NS).get("power") == "88"
    else:
        assert (
            "9.0 km/h"
            in set_settings(
                route, "--sport", sport, "--flatspeed", "10", "--fatigue", "0"
            ).stdout
        )
        set_settings(route, "--speed", "4", "--sport", sport)
        assert (
            read_route(route).find(META + "g:settings", NS).get("flatspeed") == "4.45"
        )
    assert route.read_text().count(block) == 1


def test_flat_road_speed_sets_cycling_power(route: Path) -> None:
    """A flat road speed on a road bike gives the power that sustains it."""
    # At 5 m/s, drag takes 24 W and rolling resistance 24.525 W.
    # With 97% drivetrain efficiency the rider supplies 50 W, rounded.
    set_settings(
        route, "--speed", "18", "--mass", "100", "--bike", "road", "--fatigue", "0"
    )
    settings = read_route(route).find(META + "g:settings", NS)
    assert settings.get("power") == "50"
    assert settings.get("sport") == "cycling"


def test_settings_preserve_waypoints_and_foreign_data(route: Path) -> None:
    """Settings edits keep saved waypoints and foreign metadata extensions."""
    hidden = '<gpeeks:hidden xmlns:gpeeks="urn:gpeeks:gpx:1" xml="PHdwdC8+" name="Saved" lat="0" lon="0"/>'
    foreign = '<vendor:id xmlns:vendor="urn:vendor">123</vendor:id>'
    metadata = f"<metadata><extensions>{hidden}{foreign}</extensions></metadata>"
    route.write_text(ROUTE.replace(TRACK, metadata + TRACK))
    add_waypoints(route, [{"name": "Water", "km": 0, "kind": "water"}])
    set_settings(route, "--bike", "road", "--notes", "Refill")
    root = read_route(route)
    assert root.findtext("wpt/name", namespaces=NS) == "Water"
    assert hidden + foreign in route.read_text()


@pytest.mark.parametrize(
    ("args", "error"),
    [
        (["--sport", "hiking", "--power", "100"], "not a setting"),
        (["--start", "2027-07-24T06:00"], "UTC offset"),
        (["--speed", "20", "--power", "150"], "not both"),
        (["--daynight", "on"], "needs a start"),
    ],
)
def test_rejected_settings_leave_file_intact(
    route: Path, args: list[str], error: str
) -> None:
    """Rejected settings fail with a reason and leave the route unchanged."""
    result = set_settings(route, *args, check=False)
    assert result.returncode != 0
    assert error in result.stderr
    assert route.read_text() == ROUTE
