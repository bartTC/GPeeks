#!/usr/bin/env python3
"""
Generates the fixtures and their index. The compatibility GPX is a maintained input.

    just gpx generate

Every file is made up: no real ride, no real place of anybody. The tracks end in Stralsund, at
the Alter Markt, wherever their purpose does not put them elsewhere (Fiji, New Zealand). A file is described once, here,
and the description goes into README.md and into the file's own <metadata><desc>. To add a
file, add it here, run this, and say in Tests/GPeeksTests/FixtureFilesTests.swift what GPeeks
is to make of it.
"""

import math
import random
import struct
from itertools import pairwise
from pathlib import Path
from typing import TYPE_CHECKING, NamedTuple, TypedDict, Unpack

from garmin_fit import course, fit_definition, fit_file, fit_timestamp, semicircles

if TYPE_CHECKING:
    from collections.abc import Callable, Sequence

HERE = Path(__file__).parent
NS = 'xmlns="http://www.topografix.com/GPX/1/1"'
OWN = 'xmlns:gpeeks="urn:gpeeks:gpx:1"'
DECLARATION = '<?xml version="1.0" encoding="UTF-8"?>'
# 100 m of latitude, in degrees.
STEP = 0.0009
# Stralsund, Alter Markt: where every track ends that is not somewhere else on purpose.
HOME, LON = 54.3155, 13.09

type Point = tuple[float, float, float | None]


class Entry(NamedTuple):
    """The folder and file name of a fixture, with what it is and what to look at."""

    folder: str
    name: str
    about: str
    look: str


class GpxOptions(TypedDict, total=False):
    """Settings of a GPX file that are not part of the text of its description."""

    creator: str


class WaypointFields(TypedDict, total=False):
    """Optional fields of one waypoint, each written only when it is given."""

    own: str | None  # attributes of the gpeeks:waypoint extension
    inner: str  # XML written as it is, before the symbol
    ele: float
    cmt: str
    desc: str | None


class TimingOptions(TypedDict, total=False):
    """Stops and spacing of a time estimate fixture, both optional."""

    stops: Sequence[str | None]
    spacing: int


def start(count: int) -> float:
    """Return the latitude at which a line of that many points due north starts, to end in Stralsund."""
    return HOME - (count - 1) * STEP


# Where the 10 km line starts.
LAT = start(101)

files: list[
    tuple[str, str, str, str, bytes | None]
] = []  # (folder, name, what it is, what to look at, bytes)


def esc(text: str) -> str:
    """Escape the ampersand and the angle brackets of text for XML."""
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def add(entry: Entry, content: str | bytes | None, encoding: str = "utf-8") -> None:
    """Keep a fixture to be written at the end, as text in encoding or as bytes."""
    data = content.encode(encoding) if isinstance(content, str) else content
    files.append((*entry, data))


def north(
    count: int,
    height: Callable[[int], float] | None = None,
    lat: float | None = None,
    lon: float = LON,
    step: float = STEP,
) -> list[Point]:
    """
    Points due north, 100 m apart, the last in Stralsund unless lat says where the first is.

    height gives the metres of each, or None for no <ele>.
    """
    lat = start(count) if lat is None else lat
    return [
        (lat + index * step, lon, None if height is None else height(index))
        for index in range(count)
    ]


def trkpt(point: Point, tag: str = "trkpt", extra: str = "") -> str:
    """Write one point of a track, or with another tag such as rtept for a route."""
    lat, lon, ele = point
    inner = ("" if ele is None else f"<ele>{ele:g}</ele>") + extra
    return f'      <{tag} lat="{lat:.5f}" lon="{lon:.5f}">{inner}</{tag}>\n'


def track(points: Sequence[Point], name: str = "Track") -> str:
    """Write a track with one segment through these points."""
    return (
        f"  <trk>\n    <name>{esc(name)}</name>\n    <trkseg>\n"
        + "".join(map(trkpt, points))
        + "    </trkseg>\n  </trk>\n"
    )


def wpt(
    lat: float,
    lon: float,
    name: str | None,
    sym: str | None = None,
    **extra: Unpack[WaypointFields],
) -> str:
    """Write one waypoint with the optional fields it is given."""
    ele = extra.get("ele")
    cmt = extra.get("cmt")
    desc = extra.get("desc")
    inner = extra.get("inner", "")
    own = extra.get("own")
    text = f'  <wpt lat="{lat:.6f}" lon="{lon:.6f}">\n'
    if ele is not None:
        text += f"    <ele>{ele:g}</ele>\n"
    if name is not None:
        text += f"    <name>{esc(name)}</name>\n"
    if cmt:
        text += f"    <cmt>{esc(cmt)}</cmt>\n"
    if desc:
        text += f"    <desc>{esc(desc)}</desc>\n"
    text += inner
    if sym:
        text += f"    <sym>{esc(sym)}</sym>\n    <type>{esc(sym)}</type>\n"
    if own:
        text += f"    <extensions>\n      <gpeeks:waypoint {OWN} {own}/>\n    </extensions>\n"
    return text + "  </wpt>\n"


def along(metres: float, east: float = 0.0, count: int = 101) -> tuple[float, float]:
    """Return the place that many metres up a line of count points, and that many metres east of it."""
    return start(count) + metres / 100 * STEP, LON + east / (
        111_195 * math.cos(math.radians(HOME))
    )


def gpx(
    name: str,
    about: str,
    body: str,
    waypoints: str = "",
    metadata: str = "",
    **options: Unpack[GpxOptions],
) -> str:
    """Write a GPX file with this title, description, body and metadata."""
    head = DECLARATION + "\n"
    creator = options.get("creator", "GPeeks fixtures")
    return (
        f'{head}<gpx version="1.1" creator="{creator}" {NS}>\n'
        f"  <metadata>\n    <name>{esc(name)}</name>\n    <desc>{esc(about)}</desc>\n{metadata}  </metadata>\n"
        f"{waypoints}{body}</gpx>\n"
    )


FLAT_LAST = 20  # the 2 km flat at 100 m ends at this point
CLIMB_LAST = 70  # the 8 % climb ends at this point, and the descent begins


def hill(index: int) -> int:
    """2 km flat at 100 m, 5 km up at 8 % to 500 m, 3 km down at 5 % to 350 m."""
    return (
        100
        if index <= FLAT_LAST
        else 100 + (index - FLAT_LAST) * 8
        if index <= CLIMB_LAST
        else 500 - (index - CLIMB_LAST) * 5
    )


def surface(track_id: str, spans: Sequence[tuple[int, int, str]]) -> str:
    """Write the saved surfaces of a track as one span per stretch of ground."""
    rows = "".join(
        f'        <gpeeks:span from="{a}" to="{b}" kind="{kind}"/>\n'
        for a, b, kind in spans
    )
    return f'      <gpeeks:surface {OWN} unit="m" track="{track_id}">\n{rows}      </gpeeks:surface>\n'


def simple(
    entry: Entry,
    points: Sequence[Point],
    waypoints: str = "",
    metadata: str = "",
    **more: Unpack[GpxOptions],
) -> None:
    """Add a file of a track, titled after its file name."""
    title = entry.name.replace(".gpx", "").replace("-", " ").capitalize()
    add(
        entry,
        gpx(title, entry.about, track(points, title), waypoints, metadata, **more),
    )


LINE = north(101, hill)

# ---------------------------------------------------------------- tracks

simple(
    Entry(
        "tracks",
        "line-10km.gpx",
        "10 km due north: 2 km flat, 5 km up at 8 %, 3 km down at 5 %.",
        "The plain case: one climb, one descent, every number easy to check.",
    ),
    LINE,
)
simple(
    Entry(
        "tracks",
        "no-elevation.gpx",
        "The same 10 km without any <ele>.",
        "No profile, no climbs, no time estimate; the offer to fetch heights.",
    ),
    north(101),
)
simple(
    Entry(
        "tracks",
        "partial-elevation.gpx",
        "The same 10 km; every third point has no <ele>.",
        "The profile has no gaps or spikes where heights are missing.",
    ),
    [(lat, lon, None if i % 3 == 1 else ele) for i, (lat, lon, ele) in enumerate(LINE)],
)
simple(
    Entry(
        "tracks",
        "flat-20km.gpx",
        "20 km at 5 m above the sea, without a single metre of climbing.",
        "No climbs, an empty list of climbs, a profile that is a line.",
    ),
    north(201, lambda _: 5),
)
random.seed(7)
simple(
    Entry(
        "tracks",
        "noisy-flat-20km.gpx",
        "20 km flat, with heights that jump by up to 2 m as a GPS records them.",
        "The ascent stays near 0 m: the noise is not counted as climbing.",
    ),
    north(201, lambda _: 50 + round(random.uniform(-2, 2), 1)),  # noqa: S311
)
# Heights at each kilometre; between them the road is straight.
RAMPS = [0, 250, 250, 0, 150, 450, 450]
simple(
    Entry(
        "tracks",
        "steep.gpx",
        "6 km: 1 km up at 25 %, 1 km flat, 1 km down at 25 %, 1 km up at 15 %, 1 km up at 30 %, 1 km flat.",
        "Colours beyond the end of the palette (20+ %), speed on very steep ground both ways.",
    ),
    north(
        61,
        lambda i: (
            RAMPS[i // 10]
            + (RAMPS[min(6, i // 10 + 1)] - RAMPS[i // 10]) * (i % 10) / 10
        ),
    ),
)


def mountains(i: int) -> float:
    """Return the height in metres at point i, a tenth of a kilometre along the road."""
    km = i / 10
    return (
        900
        + 500 * math.sin(km / 9)
        + 250 * math.sin(km / 3.1 + 1)
        + 60 * math.sin(km / 0.9)
    )


simple(
    Entry(
        "tracks",
        "mountains-120km.gpx",
        "120 km of rolling mountains: long climbs with short ones on them.",
        "Many climbs and descents of different size; labels on the map and numbers in the profile that crowd.",
    ),
    [
        (
            HOME - (1200 - i) * STEP * 0.6,
            LON - (1200 - i) * STEP * 0.8 / math.cos(math.radians(HOME - 0.3)),
            round(mountains(i), 1),
        )
        for i in range(1201)
    ],
)
UP = north(51, lambda i: 200 + i * 7)
simple(
    Entry(
        "tracks",
        "same-climb-twice.gpx",
        "5 km up at 7 %, back down the same road, and up it again.",
        "One label on the map for both times up, both in the list; a waypoint on the road has one place.",
    ),
    UP + UP[::-1][1:] + UP[1:],
)
add(
    Entry(
        "tracks",
        "two-segments.gpx",
        "One track in two <trkseg>, with 2 km missing between them.",
        "No line across the gap; distance does not count it. The heights jump by 160 m at the gap.",
    ),
    gpx(
        "Two segments",
        "One track in two <trkseg>, with 2 km missing between them.",
        "  <trk>\n    <name>Two segments</name>\n    <trkseg>\n"
        + "".join(map(trkpt, LINE[:41]))
        + "    </trkseg>\n    <trkseg>\n"
        + "".join(map(trkpt, LINE[60:]))
        + "    </trkseg>\n  </trk>\n",
    ),
)
add(
    Entry(
        "tracks",
        "two-segments-apart.gpx",
        "One track in two <trkseg>, the second 3 km east of where the first ends.",
        "Plain, coloured by gradient or by surface: only a dashed curve across the gap, leaving and arriving northwards.",
    ),
    gpx(
        "Two segments apart",
        "One track in two <trkseg>, the second 3 km east of where the first ends.",
        "  <trk>\n    <name>Two segments apart</name>\n    <trkseg>\n"
        + "".join(map(trkpt, LINE[:41]))
        + "    </trkseg>\n    <trkseg>\n"
        + "".join(trkpt((lat, along(0, 3000)[1], ele)) for lat, lon, ele in LINE[60:])
        + "    </trkseg>\n  </trk>\n",
    ),
)
add(
    Entry(
        "tracks",
        "track-and-route.gpx",
        "A <rte> of 3 points it was planned from, then the <trk> of the 10 km line, as TomTom MyDrive writes it.",
        "Only the track: 10 km, no straight lines between the 3 points of the route, no dashed curve.",
    ),
    gpx(
        "Track and route",
        "A <rte> of 3 points it was planned from, then the <trk> of the 10 km line, as TomTom MyDrive writes it.",
        "  <rte>\n    <name>Track and route</name>\n"
        + trkpt(LINE[0], "rtept")
        + trkpt((LINE[50][0], along(0, 2000)[1], LINE[50][2]), "rtept")
        + trkpt(LINE[100], "rtept")
        + "  </rte>\n"
        + track(LINE, "Track and route"),
        creator="TomTom MyDrive",
    ),
)
add(
    Entry(
        "tracks",
        "two-tracks.gpx",
        "Two <trk> in one file: 4 km, and 4 km further north and east.",
        "Both are shown as one route, one after the other.",
    ),
    gpx(
        "Two tracks",
        "Two <trk> in one file: 4 km, and 4 km further north and east.",
        track([(lat, lon - 0.02, ele) for lat, lon, ele in LINE[:41]], "First")
        + track(LINE[60:], "Second"),
    ),
)
add(
    Entry(
        "tracks",
        "route.gpx",
        "A <rte> with <rtept> instead of a track, a point every kilometre.",
        "A route is read like a track.",
    ),
    gpx(
        "Route",
        "A <rte> with <rtept> instead of a track, a point every kilometre.",
        "  <rte>\n    <name>Route</name>\n"
        + "".join(trkpt(p, "rtept") for p in LINE[::10])
        + "  </rte>\n",
    ),
)
simple(
    Entry(
        "tracks",
        "one-point.gpx",
        "A track of a single point.",
        "Opens without a crash; there is nothing to show.",
    ),
    LINE[-1:],
)
simple(
    Entry(
        "tracks",
        "two-points.gpx",
        "Two points 15 km apart, as a route planner writes a straight line.",
        "A 15 km line; no heights between its ends.",
    ),
    [(HOME - 0.135, LON, 100), (HOME, LON, 400)],
)
simple(
    Entry(
        "tracks",
        "standing-still.gpx",
        "50 points at the same place: a recording that never moved.",
        "A track of 0 km: nothing divides by its length.",
    ),
    [(HOME, LON, 100)] * 50,
)
ANTIMERIDIAN = 180  # longitude in degrees east where the date line runs
simple(
    Entry(
        "tracks",
        "antimeridian.gpx",
        "20 km eastwards across 180° of longitude, on Taveuni in Fiji.",
        "The map shows the track in one piece, not a line around the world.",
    ),
    [
        (
            -16.8,
            179.9 + i * 0.001 - (360 if 179.9 + i * 0.001 > ANTIMERIDIAN else 0),
            20 + i % 30,
        )
        for i in range(201)
    ],
)
simple(
    Entry(
        "tracks",
        "southern-hemisphere.gpx",
        "30 km in New Zealand, far from the time zone of the Mac, with a start time.",
        "Times of day in the zone of the track; the night where it is night there.",
    ),
    north(301, lambda i: round(300 + 200 * math.sin(i / 40), 1), lat=-43.5, lon=171.2),
    metadata=f'    <extensions>\n      <gpeeks:settings {OWN} start="2027-07-23T16:00:00+12:00" daynight="true" power="150" mass="90" bike="gravel" maxspeed="45" pause="0" fatigue="1"/>\n    </extensions>\n',
)
simple(
    Entry(
        "tracks",
        "long-600km.gpx",
        "600 km with 6000 points and steady rolling hills.",
        "Speed: opening, zooming and scrolling stay smooth; kilometre marks at every zoom.",
    ),
    north(6001, lambda i: round(400 + 300 * math.sin(i / 180) + 80 * math.sin(i / 23))),
)
add(
    Entry(
        "tracks",
        "recorded-ride.gpx",
        "A ride as a bike computer records it: a time, heart rate and temperature at every point.",
        "What GPeeks does not read is left alone, and is still there after saving.",
    ),
    gpx(
        "Recorded ride",
        "A ride as a bike computer records it: a time, heart rate and temperature at every point.",
        "  <trk>\n    <name>Recorded ride</name>\n    <type>cycling</type>\n    <trkseg>\n"
        + "".join(
            trkpt(
                p,
                extra=f"<time>2026-05-01T08:{i // 4:02d}:{i % 4 * 15:02d}Z</time><extensions><gpxtpx:TrackPointExtension "
                f'xmlns:gpxtpx="http://www.garmin.com/xmlschemas/TrackPointExtension/v1"><gpxtpx:atemp>{14 + i // 30}</gpxtpx:atemp>'
                f"<gpxtpx:hr>{120 + i % 40}</gpxtpx:hr></gpxtpx:TrackPointExtension></extensions>",
            )
            for i, p in enumerate(LINE)
        )
        + "    </trkseg>\n  </trk>\n",
        creator="Garmin Connect",
    ),
)

# ---------------------------------------------------------------- waypoints

KINDS = [
    ("food", "Food"),
    ("water", "Water"),
    ("shop", "Food"),
    ("toilet", "Generic"),
    ("lodging", "Lodging"),
    ("camping", "Camping"),
    ("checkpoint", "Generic"),
    ("summit", "Summit"),
    ("danger", "Danger"),
    ("parking", "Parking"),
    ("ferry", "Generic"),
    ("transport", "Generic"),
    ("fuel", "Generic"),
    ("shelter", "Generic"),
    ("turnaround", "Generic"),
    ("other", "Generic"),
]
simple(
    Entry(
        "waypoints",
        "all-kinds.gpx",
        "One waypoint of every kind, as GPeeks writes them, 600 m apart.",
        "Every symbol and colour, on the map, in the profile and in the list.",
    ),
    LINE,
    "".join(
        wpt(*along(500 + i * 600), kind.capitalize(), sym, own=f'kind="{kind}"')
        for i, (kind, sym) in enumerate(KINDS)
    ),
    '    <extensions>\n      <gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1" minReader="1" minWriter="3"/>\n    </extensions>\n',
)
FOREIGN = [
    ("Aid station 1", "aid_station"),
    ("Fountain", "Drinking Water"),
    ("Summit", "Summit"),
    ("Left", "Left"),
    ("Tesco", "Convenience Store"),
    ("Hotel Post", "Lodging"),
    ("CAUTION \u2013 ROAD CROSSING", "stop"),
    ("Control 2", "Control"),
    ("WC", "Restroom"),
    ("Shell", "Gas Station"),
    ("Ferry to the island", "Ferry"),
    ("Nice view", "Flag, Blue"),
    ("Bivvy", "Shelter"),
    ("Café Central", "Restaurant"),
    ("Train to the valley", "Train Station"),
    ("No type at all", None),
]
simple(
    Entry(
        "waypoints",
        "from-other-programs.gpx",
        "Waypoints as other programs write them: their own words in <sym> and <type>, links, times, extensions.",
        "The kind GPeeks guesses for each; after an edit and a save, links, times and extensions are still in the file.",
    ),
    LINE,
    "".join(
        wpt(
            *along(400 + i * 630),
            name,
            sym,
            inner="    <time>2026-05-01T10:00:00Z</time>\n" * (i % 2)
            + f'    <link href="https://example.org/{i}"><text>More</text></link>\n'
            * (i % 3 == 0)
            + (
                '    <extensions>\n      <other:tag xmlns:other="urn:other">kept</other:tag>\n    </extensions>\n'
                if i % 4 == 0
                else ""
            ),
        )
        for i, (name, sym) in enumerate(FOREIGN)
    ),
    creator="Somebody else",
)
simple(
    Entry(
        "waypoints",
        "overlapping.gpx",
        "Waypoints on top of each other: five at one spot, three within 20 m, two pairs side by side.",
        "Every marker can be seen and clicked; the mouse is on the one in front; markers step up, at most two steps.",
    ),
    LINE,
    "".join(
        wpt(*along(3000), f"Same spot {i + 1}", sym, own=f'kind="{kind}"')
        for i, (kind, sym) in enumerate(KINDS[:5])
    )
    + "".join(
        wpt(*along(5000 + i * 10), f"Close {i + 1}", "Water", own='kind="water"')
        for i in range(3)
    )
    + wpt(*along(7000), "Left of the road", "Food", own='kind="food"')
    + wpt(*along(7000, 15), "Right of the road", "Lodging", own='kind="lodging"')
    + wpt(
        *along(8000),
        "A long name that covers its neighbour",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T12:00:00+02:00"',
    )
    + wpt(
        *along(8050),
        "Another long name right beside it",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T12:30:00+02:00" stop="30"',
    ),
)
# The first DENSE_OUT waypoints of Out are 190 m apart, the rest 140 m apart from 7.2 km.
DENSE_OUT = 20
simple(
    Entry(
        "waypoints",
        "crowded.gpx",
        "80 waypoints on 10 km: 60 of them within 3 km, as in a town.",
        "Markers and their pills at every zoom; the symbols above the profile; the list scrolls.",
    ),
    LINE,
    "".join(
        wpt(
            *along(4000 + i * 50, (i % 5 - 2) * 30),
            f"Town {i + 1}",
            KINDS[i % 13][1],
            own=f'kind="{KINDS[i % 13][0]}"',
        )
        for i in range(60)
    )
    + "".join(
        wpt(
            *along(200 + i * 190 if i < DENSE_OUT else 7200 + (i - DENSE_OUT) * 140),
            f"Out {i + 1}",
            "Water",
            own='kind="water"',
        )
        for i in range(20)
    ),
)
simple(
    Entry(
        "waypoints",
        "many-500.gpx",
        "500 waypoints along 100 km.",
        "Speed with many markers: opening, zooming, hovering in the list, editing one.",
    ),
    north(1001, lambda i: round(300 + 200 * math.sin(i / 60), 1)),
    "".join(
        wpt(
            along(100 + i * 199, count=1001)[0],
            LON + (i % 3 - 1) * 0.0004,
            f"Point {i + 1}",
            KINDS[i % 13][1],
            own=f'kind="{KINDS[i % 13][0]}"',
        )
        for i in range(500)
    ),
)
simple(
    Entry(
        "waypoints",
        "off-track.gpx",
        "Waypoints 50 m, 200 m, 400 m, 900 m, 2 km and 50 km away from the track.",
        "Which of them have a place along the track, for each choice of the setting (100 to 1000 m); the rest come last.",
    ),
    LINE,
    "".join(
        wpt(*along(1000 + i * 1500, east), f"{label} off", "Water")
        for i, (east, label) in enumerate(
            [
                (50, "50 m"),
                (200, "200 m"),
                (400, "400 m"),
                (900, "900 m"),
                (2000, "2 km"),
                (50000, "50 km"),
            ]
        )
    ),
)
START = "2027-07-23T06:00:00+02:00"
SETTINGS = f'    <extensions>\n      <gpeeks:settings {OWN} start="{START}" daynight="true" power="150" mass="90" bike="gravel" maxspeed="45" pause="5" fatigue="1"/>\n    </extensions>\n'


def rolling(i: int) -> float:
    """Return the height in metres at point i of a rolling road."""
    return round(400 + 300 * math.sin(i / 90), 1)


LONG = north(2001, rolling)
simple(
    Entry(
        "waypoints",
        "cutoffs-and-stops.gpx",
        "200 km with a start time: checkpoints whose cut-off is easy, tight and missed, a meal and a night's sleep.",
        "The reserve at each checkpoint and its colour; stops shift every later time; the night in profile and stages.",
    ),
    LONG,
    wpt(
        *along(40000, count=2001),
        "CP1 easy",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T12:00:00+02:00"',
        cmt="Cut-off 2027-07-23T12:00:00+02:00",
    )
    + wpt(
        *along(70000, count=2001),
        "Lunch",
        "Food",
        own='kind="food" stop="45"',
        cmt="Stop 45 min",
    )
    + wpt(
        *along(100000, count=2001),
        "CP2 tight",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T11:25:00+02:00"',
    )
    + wpt(
        *along(140000, count=2001), "Hotel", "Lodging", own='kind="lodging" stop="480"'
    )
    + wpt(
        *along(170000, count=2001),
        "CP3 missed",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T10:00:00+02:00"',
    )
    + wpt(
        *along(200000, count=2001),
        "Finish",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-24T20:00:00+02:00"',
    ),
    SETTINGS,
)
EVENING_START = "2027-07-23T17:00:00+02:00"
# The simulator crosses different ground on each leg. At 160 W the mixed
# course keeps the original 22.9 km/h average and checkpoint times to the minute.
evening_spans = []
previous = 0
for first, last, kind in [
    (6, 11, "gravel"),
    (19, 23, "dirt"),
    (31, 39, "compacted"),
    (46, 52, "gravel"),
    (61, 69, "gravel"),
    (74, 76, "cobbles"),
    (83, 84, "unknown"),
    (91, 97, "dirt"),
    (105, 109, "gravel"),
    (120, 129, "compacted"),
    (132, 133, "cobbles"),
    (135, 139, "dirt"),
]:
    evening_spans.append((previous, first * 1000, "asphalt"))
    evening_spans.append((first * 1000, last * 1000, kind))
    previous = last * 1000
evening_spans.append((previous, 140106, "asphalt"))
evening_settings = (
    SETTINGS.replace(f'start="{START}"', f'start="{EVENING_START}"')
    .replace('pause="5"', 'pause="0"')
    .replace('power="150"', 'power="160"')
)
simple(
    Entry(
        "waypoints",
        "evening-ride.gpx",
        "140 km from 17:00 into the night with no planned stops: checkpoints whose cut-off is easy, tight and missed, water, and a finish after nightfall. No pause per hour, so the plan is the moving time.",
        "In the simulator, check the cut-off margins, sunset, nightfall and the clock against the plan. The overview shows five surfaces with a gap from km 83 to 84.",
    ),
    north(1401, rolling),
    wpt(
        *along(30000, count=1401),
        "CP1 easy",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T20:00:00+02:00"',
    )
    + wpt(*along(55000, count=1401), "Water", "Water", own='kind="water"')
    + wpt(
        *along(85000, count=1401),
        "CP2 tight",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T20:50:00+02:00"',
    )
    + wpt(
        *along(115000, count=1401),
        "CP3 missed",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T21:45:00+02:00"',
    )
    + wpt(
        *along(140000, count=1401),
        "Finish",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-24T00:30:00+02:00"',
    ),
    evening_settings.replace(
        "    </extensions>", surface("30ae0768", evening_spans) + "    </extensions>"
    ),
)
simple(
    Entry(
        "waypoints",
        "stages.gpx",
        "100 km with waypoints that end a stage by their kind, and some set by hand the other way.",
        "The table of stages: water set to end a stage does, a checkpoint set not to does not.",
    ),
    north(1001, rolling),
    wpt(
        *along(15000, count=1001),
        "Water, ends a stage",
        "Water",
        own='kind="water" stage="true"',
    )
    + wpt(*along(30000, count=1001), "Checkpoint", "Generic", own='kind="checkpoint"')
    + wpt(
        *along(45000, count=1001),
        "Checkpoint, ends none",
        "Generic",
        own='kind="checkpoint" stage="false"',
    )
    + wpt(*along(60000, count=1001), "Water", "Water", own='kind="water"')
    + wpt(
        *along(80000, count=1001), "Hotel", "Lodging", own='kind="lodging" stop="300"'
    ),
    SETTINGS,
)
simple(
    Entry(
        "waypoints",
        "finish-cutoff.gpx",
        "The 100 km of stages.gpx with a cut-off at the finish: it closes at 16:00, ten hours after the start at 6:00.",
        "The finish's cut-off: 16:00 in the finish's row of the list of waypoints and in its editor, with the 10:00 h since the start, and on the finish's label on the map; the reserve, about half an hour and tight, at the right end of the profile and in the last row of the table of stages. Moving the start to another day moves it by as many days; another time on the same day not at all.",
    ),
    north(1001, rolling),
    wpt(
        *along(15000, count=1001),
        "Water, ends a stage",
        "Water",
        own='kind="water" stage="true"',
    )
    + wpt(*along(30000, count=1001), "Checkpoint", "Generic", own='kind="checkpoint"')
    + wpt(
        *along(45000, count=1001),
        "Checkpoint, ends none",
        "Generic",
        own='kind="checkpoint" stage="false"',
    )
    + wpt(*along(60000, count=1001), "Water", "Water", own='kind="water"')
    + wpt(
        *along(80000, count=1001), "Hotel", "Lodging", own='kind="lodging" stop="300"'
    ),
    SETTINGS.replace(
        'daynight="true"', 'daynight="true" cutoff="2027-07-23T16:00:00+02:00"'
    ),
)
simple(
    Entry(
        "waypoints",
        "cutoffs-that-cannot-be.gpx",
        "10 km with a start at 6:00 and cut-offs that cannot be: one before the start, one after the finish closes at 8:30, one earlier than the one before it.",
        "Each is left as it is and said: in the waypoint's editor, in the finish's row (the finish closes before CP2's cut-off), and with a warning sign beside the buffer in the table of stages.",
    ),
    LINE,
    wpt(
        *along(3000),
        "CP1 before the start",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T05:00:00+02:00"',
    )
    + wpt(
        *along(6000),
        "CP2 after the finish",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T09:00:00+02:00"',
    )
    + wpt(
        *along(8000),
        "CP3 earlier than CP2",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T08:00:00+02:00"',
    ),
    SETTINGS.replace(
        'daynight="true"', 'daynight="true" cutoff="2027-07-23T08:30:00+02:00"'
    ),
)


def checkpoints(*cutoffs: str) -> str:
    """Checkpoints at 3, 6 and 8 km of LINE with these cut-offs, as the file writes them."""
    return "".join(
        wpt(
            *along(km * 1000),
            f"CP{i + 1}",
            "Generic",
            own=f'kind="checkpoint" cutoff="{cutoff}"',
        )
        for i, (km, cutoff) in enumerate(zip((3, 6, 8), cutoffs, strict=True))
    )


def settings(
    start: str | None = START, cutoff: str | None = None, daynight: str = "true"
) -> str:
    """Return SETTINGS with this start (None for none), finish cut-off and day and night."""
    text = SETTINGS.replace(
        f'start="{START}" ', "" if start is None else f'start="{start}" '
    )
    return text.replace(
        'daynight="true"',
        f'daynight="{daynight}"' + ("" if cutoff is None else f' cutoff="{cutoff}"'),
    )


PLAUSIBLE = (
    "2027-07-23T07:00:00+02:00",
    "2027-07-23T08:00:00+02:00",
    "2027-07-23T09:00:00+02:00",
)
simple(
    Entry(
        "waypoints",
        "cutoffs-plausible.gpx",
        "10 km with a start at 6:00, checkpoints closing at 7:00, 8:00 and 9:00 and a finish closing the next day at 6:00.",
        "Nothing to warn of: every cut-off with its reserve, no warning in the list of waypoints, the editors or the table of stages.",
    ),
    LINE,
    checkpoints(*PLAUSIBLE),
    settings(cutoff="2027-07-24T06:00:00+02:00"),
)
simple(
    Entry(
        "waypoints",
        "cutoffs-without-start.gpx",
        "The cut-offs of cutoffs-plausible.gpx, and no start.",
        "The cut-offs as times of day, with no reserve and no warning: without a start nothing is before it.",
    ),
    LINE,
    checkpoints(*PLAUSIBLE),
    settings(start=None, cutoff="2027-07-24T06:00:00+02:00", daynight="false"),
)
simple(
    Entry(
        "waypoints",
        "finish-before-start.gpx",
        "10 km with a start on 23 July at 6:00 and a finish that closes the day before at 16:00.",
        "The finish's cut-off is left as it is, with a warning in the finish's row of the list of waypoints and in the last row of the table of stages: before the start.",
    ),
    LINE,
    "",
    settings(cutoff="2027-07-22T16:00:00+02:00"),
)
simple(
    Entry(
        "waypoints",
        "cutoffs-last-year.gpx",
        "The checkpoints and finish of cutoffs-plausible.gpx a year early, as from last year's file, with this year's start.",
        "Every cut-off is before the start and said so, and none is changed.",
    ),
    LINE,
    checkpoints(*(c.replace("2027", "2026") for c in PLAUSIBLE)),
    settings(cutoff="2026-07-24T06:00:00+02:00"),
)
simple(
    Entry(
        "waypoints",
        "cutoffs-mixed-offsets.gpx",
        "The times of cutoffs-plausible.gpx written with other offsets: the start in UTC, the checkpoints at +02:00, -04:00 and UTC, the finish in UTC.",
        "The same as cutoffs-plausible.gpx: times are compared as moments, whatever offset they were written with.",
    ),
    LINE,
    checkpoints(
        "2027-07-23T07:00:00+02:00", "2027-07-23T02:00:00-04:00", "2027-07-23T07:00:00Z"
    ),
    settings(start="2027-07-23T04:00:00Z", cutoff="2027-07-24T04:00:00Z"),
)
simple(
    Entry(
        "waypoints",
        "cutoffs-unreadable.gpx",
        "Cut-offs as an agent or a person may write them: 'tomorrow morning' at CP1, a time without an offset at CP2, a good one at CP3, 'Sat noon' at the finish.",
        "The file opens; a cut-off that cannot be read counts as none and is said, in the rows of the list of waypoints, in the editor and in the table of stages, with the text the file has. Saving leaves them out.",
    ),
    LINE,
    checkpoints("tomorrow morning", "2027-07-23T08:00:00", "2027-07-23T09:00:00+02:00"),
    settings(cutoff="Sat noon"),
)
simple(
    Entry(
        "files",
        "start-unreadable.gpx",
        "Settings whose start is 'next Saturday at 6 am', with day and night on and a finish closing at 16:00.",
        "No start, no day and night, the finish's cut-off as a time of day; in the start's row of the list of waypoints a warning with the text the file has.",
    ),
    LINE,
    "",
    settings(start="next Saturday at 6 am", cutoff="2027-07-23T16:00:00+02:00"),
)
simple(
    Entry(
        "files",
        "daynight-without-start.gpx",
        "Settings with day and night on and no start.",
        "Day and night are off, as they need a start; nothing to warn of.",
    ),
    LINE,
    "",
    settings(start=None),
)
simple(
    Entry(
        "waypoints",
        "hidden.gpx",
        "Three waypoints to see and three hidden ones, which are kept in <metadata>.",
        "Hidden ones are greyed in the list and not on the map; showing one makes it a <wpt> again.",
    ),
    LINE,
    "".join(
        wpt(*along(1000 + i * 3000), f"Shown {i + 1}", "Water", own='kind="water"')
        for i in range(3)
    ),
    "    <extensions>\n"
    + "".join(
        f'      <gpeeks:hidden {OWN} lat="{along(2500 + i * 3000)[0]:.6f}" lon="{LON:.6f}" name="Hidden {i + 1}" desc="Out of sight" kind="food"/>\n'
        for i in range(3)
    )
    + "    </extensions>\n",
)
# Every kind of entry the side list has, on the road of same-climb-twice.gpx.
WAY = UP + UP[::-1][1:] + UP[1:]
simple(
    Entry(
        "waypoints",
        "side-panel.gpx",
        "15 km up at 7 %, down and up again, with a start time, and a waypoint of every kind the list shows.",
        "The side list in each of its states: climb 2 is the same as climb 1 (Cat. 2), a descent, and waypoints with a stop and a note, "
        "a cut-off met and one missed, one off the track, one of kind other with its own symbol and one without, one hidden.",
    ),
    WAY,
    wpt(
        *along(1500, count=51),
        "Spring",
        "Water",
        own='kind="water" stop="10"',
        desc="Tap behind the chapel",
    )
    + wpt(*along(3000, count=51), "Bench", "Mystery")
    + wpt(*along(4000, count=51), "Old oak")
    + wpt(
        *along(4800, count=51),
        "Pass",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T12:00:00+02:00"',
    )
    + wpt(
        *along(2500, 2000, count=51), "Farm shop", "Shopping Center", own='kind="shop"'
    )
    + wpt(
        *along(5000, count=51),
        "Top",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T06:10:00+02:00"',
    ),
    SETTINGS.replace(
        "    </extensions>\n",
        f'      <gpeeks:hidden {OWN} lat="{along(2000, count=51)[0]:.6f}" lon="{LON:.6f}" name="Hidden spring" kind="water"/>\n    </extensions>\n',
    ),
)
# Index in NAMES of the name whose waypoint has a note of two lines.
NOTED_NAME = 3
NAMES = [
    "",
    "   ",
    "A",
    "Ä Ö Ü ß é ñ ø",
    'Bakery <Müller> & Sons "on the corner"',
    "🚰 Water 💧",
    "مقهى",
    "東京駅",
    "Hut $1 \\0 100 %",
    "Line one\nLine two",
    "x" * 300,
    "A name that is rather long, as a road book would have it: Refugio de montaña Collado de las Nieves (2.130 m)",
]
simple(
    Entry(
        "waypoints",
        "names.gpx",
        "Names that are empty, long, in other scripts, with emoji, with signs that mean something to XML and to regular expressions.",
        "Pills and rows do not break the layout; each name is the same after a save.",
    ),
    LINE,
    "".join(
        wpt(
            *along(500 + i * 800),
            name,
            "Food",
            own='kind="food"',
            desc="A note\nof two lines" if i == NOTED_NAME else None,
        )
        for i, name in enumerate(NAMES)
    ),
)
TITLE = f"      <gpeeks:title {OWN}>Harbour &amp; Hills · 2027 edition</gpeeks:title>\n"
STOP = 'stop="10" label=" · Stop 10 min"'
add(
    Entry(
        "waypoints",
        "cut-names.gpx",
        "A route title and waypoint names that a device or another program has cut, dropped or changed, each beside the original.",
        "The title is “Harbour & Hills · 2027 edition”. A cut or missing name shows the original, a changed one stays changed.",
    ),
    gpx(
        "Harbour & Hills",
        "A route title and waypoint names that a device or another program has cut, dropped or changed, each beside the original.",
        track(LINE, "Harbour & Hills"),
        wpt(
            *along(1000), "Harbour Mar", "Food", own='kind="shop" name="Harbour Market"'
        )
        + wpt(
            *along(2000),
            "Old Mill · St",
            "Generic",
            own=f'kind="other" name="Old Mill" {STOP}',
        )
        + wpt(
            *along(3000), "Fish Market", "Food", own='kind="shop" name="Harbour Market"'
        )
        + wpt(
            *along(4000),
            "Fish Stall · Stop 10 min",
            "Food",
            own=f'kind="food" name="Old Mill" {STOP}',
        )
        + wpt(*along(5000), None, "Water", own='kind="water" name="Well"')
        + wpt(*along(6000), "Summit", "Summit", own='kind="summit"')
        + wpt(
            *along(7000),
            "Rest 👩",
            "Generic",
            own='kind="other" name="Rest 👩‍🚒 point"',
        )
        + wpt(
            *along(8000),
            'Café "Tide" & Co',
            "Food",
            own='kind="food" name="Café &quot;Tide&quot; &amp; Co"',
        ),
        f"    <extensions>\n{TITLE}    </extensions>\n",
    ),
)
simple(
    Entry(
        "waypoints",
        "karoo-descriptions.gpx",
        "A waypoint can carry the rider's note and a separate description for the device.",
        "The first two notes come from the extension, even if the device text differs. The third note stays empty. The fourth comes from the GPX description. The last note only exists in the extension.",
    ),
    LINE,
    wpt(
        *along(1000),
        "Harbour",
        "Food",
        own='kind="food" cutoff="2027-07-24T12:00:00+02:00" stop="15" desc="Tea &amp; cake&#10;At the pier"',
        desc="by Sat 12:00 · Stop 15 min\nTea & cake\nAt the pier",
    )
    + wpt(
        *along(2000),
        "Well",
        "Water",
        own='kind="water" desc="  Gate &quot;A&quot;&#10;Back door  "',
        desc="Shortened text",
    )
    + wpt(
        *along(3000),
        "Gate",
        "Generic",
        own='kind="other" stop="10" desc=""',
        desc="Text edited on the device",
    )
    + wpt(
        *along(4000), "Bakery", "Food", own='kind="food" stop="10"', desc="Stop 10 min"
    )
    + wpt(*along(5000), "Pass", "Summit", own='kind="summit" desc="Bring a jacket"'),
)
simple(
    Entry(
        "waypoints",
        "at-the-ends.gpx",
        "A waypoint exactly at the start, one exactly at the finish, and both again 30 m beside them.",
        "Markers and the Start/Finish flags do not cover each other; times at km 0 and at the end.",
    ),
    LINE,
    wpt(*along(0), "At the start", "Food", own='kind="food" stop="20"')
    + wpt(*along(0, 30), "Beside the start", "Parking", own='kind="parking"')
    + wpt(
        *along(10000),
        "At the finish",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T09:00:00+02:00"',
    )
    + wpt(*along(10000, 30), "Beside the finish", "Lodging", own='kind="lodging"'),
    SETTINGS,
)
simple(
    Entry(
        "waypoints",
        "finish-at-the-top.gpx",
        "10 km up at 5 % from 100 m to a finish at 600 m, the highest point, with a hotel there and a finish closing at 12:00.",
        "In the profile the hotel's symbol stands at the top right, where the finish's cut-off is: the cut-off stands a row higher, with its line going on up to it, and the symbol does not lie on it.",
    ),
    north(101, lambda i: 100 + i * 5),
    wpt(*along(10000), "Hotel at the top", "Lodging", own='kind="lodging"'),
    settings(cutoff="2027-07-23T12:00:00+02:00"),
)
NOTES = (
    "Ferry at Altefähr: the last one leaves at 18:30, cash only.\nTyres 40 mm at 2.5 bar & <no> mudguards\n\n"
    "- lights charged\n- spare tube\n# not a heading"
)
simple(
    Entry(
        "waypoints",
        "route-notes.gpx",
        "10 km with a start time, a well and a checkpoint, and notes on the route as a whole: four lines and an empty one, with signs of XML and of Markdown.",
        "The notes on the tab Route of the side panel, below what the estimate assumes; in the route plan below the figures, line by line; "
        "in the window of what the device shows, their row says that no device shows them.",
    ),
    LINE,
    wpt(*along(2000), "Well", "Water", own='kind="water"')
    + wpt(*along(7000), "CP1", "Generic", own='kind="checkpoint"'),
    SETTINGS.replace(
        "    </extensions>\n",
        f"      <gpeeks:notes {OWN}>{esc(NOTES)}</gpeeks:notes>\n    </extensions>\n",
    ),
)
FERRY_TITLE = "Ferry ride · Markdown demo"
FERRY_ABOUT = "10 km with Markdown in the route notes and four waypoint notes, including an unfinished draft."
FERRY_NOTES = """# Ferry crossing
**Last boat** at *18:30*. Bring cash.
[Open the route map](https://www.openstreetmap.org/#map=11/54.27/13.09)

## Before the start
- Charge both lights
- Pack a spare tube
  - Check the **valve** and *pressure*
  - Bring `2 \u00d7 16 g` cartridges

### Boarding
1. Follow the [pier signs][pier].
2. Show the ticket.
   > Bikes use the **lower deck**.
   > > Walk down the ramp.

~~South gate~~ **North gate** · 🚲 · Café & 水

[pier]: https://www.openstreetmap.org/#map=16/54.2885/13.09

[Companion guide](https://gpeeks.app/docs/companion/)

![GPeeks icon](https://gpeeks.app/apple-touch-icon.png)"""
FERRY_TICKET = """**Meet at the gate**
Bring the *printed* ticket.
Booking code: `FERRY-42`

| Ticket | Price |
| --- | ---: |
| Rider | €4 |
| Bike | €2 |

> Keep the ticket for the return crossing.

https://gpeeks.app/"""
FERRY_LANDING = r"""#### Return crossing
- [x] Keep the ticket
- [ ] Check the [weather](https://example.org/weather?wind=1&rain=1)

---

```text
Deck <2> & gate A
**Bring** [paper](ticket.pdf)
```

Literal \*stars\*, <b>sign</b> and a [local file](file:///ticket.pdf).

[![Landing stage](https://example.org/pier.jpg)](https://example.org/landing)"""
FERRY_DRAFT = """###### Draft · 東京 · مرحبا
*Check the **last boat** and [call the port](tel:+12025550123)*

Unfinished **notice and [map](https://
![Missing picture]() · [No destination]() · [Unknown][missing]

```
Waiting for the return time…"""
add(
    Entry(
        "waypoints",
        "markdown-notes.gpx",
        FERRY_ABOUT,
        "Compare the preview on the Mac with Companion. Check the route links and packing list, the plain text preview "
        "“Refill · Map” at the well and the ticket prices at the ferry. Check the literal code at the landing and the "
        "unfinished draft at the café. Only Companion loads the route image, after a tap.",
    ),
    gpx(
        FERRY_TITLE,
        FERRY_ABOUT,
        track(LINE, FERRY_TITLE),
        wpt(
            *along(2000),
            "Well",
            "Water",
            own='kind="water"',
            desc="**Refill** · [Map](https://www.openstreetmap.org/#map=16/54.2435/13.09)",
        )
        + wpt(
            *along(7000),
            "Ferry checkpoint",
            "Generic",
            own='kind="checkpoint"',
            desc=FERRY_TICKET,
        )
        + wpt(
            *along(8000), "Landing", "Generic", own='kind="ferry"', desc=FERRY_LANDING
        )
        + wpt(*along(9000), "Café", "Food", own='kind="food"', desc=FERRY_DRAFT),
        SETTINGS.replace(
            "    </extensions>\n",
            f"      <gpeeks:notes {OWN}>{esc(FERRY_NOTES)}</gpeeks:notes>\n    </extensions>\n",
        ),
    ),
)
simple(
    Entry(
        "waypoints",
        "odd-values.gpx",
        "Waypoints whose own values make no sense: an unknown kind, a negative stop, a cut-off that is no date, no name.",
        "Each is read as far as it makes sense; nothing crashes.",
    ),
    LINE,
    wpt(*along(1000), "Unknown kind", "Water", own='kind="spaceport"')
    + wpt(*along(2000), "Negative stop", "Food", own='kind="food" stop="-30"')
    + wpt(*along(3000), "Stop is a word", "Food", own='kind="food" stop="long"')
    + wpt(
        *along(4000),
        "Cut-off is a word",
        "Generic",
        own='kind="checkpoint" cutoff="tomorrow"',
    )
    + wpt(*along(5000), "Height is a word", "Water", inner="    <ele>high</ele>\n")
    + wpt(*along(6000), None, None),
)

# At the equator each 0.01 degree leg is 1111.949 m.
simple(
    Entry(
        "waypoints",
        "return-pass.gpx",
        "A food stop on the return along the same road.",
        "Water at 1.112 km, the turn at 2.224 km and food at 3.336 km. The hidden stop is at 3 km.",
    ),
    [(0, lon, 10) for lon in (0, 0.01, 0.02, 0.01, 0)],
    wpt(0, 0.01, "Food on return", own='kind="food" distance="3335.85" stop="20"')
    + wpt(0, 0.02, "Turn", own='kind="checkpoint"')
    + wpt(0, 0.01, "Water", own='kind="water"'),
    f'    <extensions>\n      <gpeeks:compatibility xmlns:gpeeks="urn:gpeeks:compatibility:1" minReader="2" minWriter="2"/>\n      <gpeeks:hidden {OWN} name="Rest" lat="0" lon="0.013020" kind="other" distance="3000"/>\n'
    "    </extensions>\n",
)

# The same one-kilometre line for all readers and both editing scripts.
for name, attrs, look in [
    (
        "compatible",
        'minReader="1" minWriter="1"',
        "Open and edit despite the newer writer.",
    ),
    (
        "read-only",
        'minReader="1" minWriter="4"',
        "Open in Companion and read-only on the Mac. Both scripts refuse edits.",
    ),
    (
        "future",
        'minReader="3" minWriter="3"',
        "Ask for an update. Keep the current ride and original file.",
    ),
    (
        "invalid",
        'minReader="1.5" minWriter="2"',
        "Report invalid requirements separately from a future format.",
    ),
    (
        "foreign",
        'minReader="9" minWriter="9"',
        "Ignore the foreign namespace and keep the extension on save.",
    ),
]:
    namespace = "urn:other" if name == "foreign" else "urn:gpeeks:compatibility:1"
    simple(
        Entry(
            "compatibility", name + ".gpx", "A later writer with " + attrs + ".", look
        ),
        north(11, hill),
        metadata=f'    <extensions><c:compatibility xmlns:c="{namespace}" createdWith="9.0" {attrs}/></extensions>\n',
    )


# ---------------------------------------------------------------- how the file is written

BASE = gpx(
    "Umlauts äöü",
    "PLACEHOLDER",
    track(LINE, "Umlauts äöü"),
    wpt(*along(2000), "Café Müller", "Food")
    + wpt(*along(7000), "Mountain Pass", "Summit"),
)
WPTS = BASE[BASE.index("  <wpt") : BASE.index("  <trk>")]


def written(
    name: str, about: str, look: str, content: str, encoding: str = "utf-8"
) -> None:
    """Add a file of the files folder, with the description put in place of PLACEHOLDER."""
    add(
        Entry("files", name, about, look),
        content.replace("PLACEHOLDER", esc(about)),
        encoding,
    )


written(
    "latin1.gpx",
    "Written in ISO-8859-1, as its declaration says, with umlauts in the names.",
    "The names remain correct after saving as UTF-8.",
    BASE.replace('encoding="UTF-8"', 'encoding="ISO-8859-1"'),
    "latin-1",
)
written(
    "utf8-bom.gpx",
    "UTF-8 with a byte order mark before the declaration.",
    "Opens and saves like any other.",
    "﻿" + BASE,
)
written(
    "utf16.gpx",
    "Written in UTF-16.",
    "Opens and saves as UTF-8 with the names intact.",
    BASE.replace('encoding="UTF-8"', 'encoding="UTF-16"'),
    "utf-16",
)
written(
    "crlf.gpx",
    "Windows line ends.",
    "After a save the line ends are as they were, also around the waypoints.",
    BASE.replace("\n", "\r\n"),
)
written(
    "no-declaration.gpx",
    "No <?xml …?> line at the start.",
    "Opens and saves.",
    BASE.split("\n", 1)[1],
)
written(
    "misleading-declaration.gpx",
    "No <?xml …?> line, but a comment at the start that names another encoding and quotes a declaration.",
    "Read as UTF-8: the names remain correct after saving, and the comment stays as it was.",
    '<!-- was encoding="ISO-8859-1", header <?xml version="1.0" encoding="ISO-8859-1"?> -->\n'
    + BASE.split("\n", 1)[1],
)
written(
    "one-line.gpx",
    "The whole file on one line, as some devices write it.",
    "Saving puts waypoints in without breaking it.",
    "".join(line.strip() for line in BASE.split("\n")),
)
written(
    "gpx-1.0.gpx",
    "GPX 1.0, the older format.",
    "Read like 1.1.",
    BASE.replace('version="1.1"', 'version="1.0"').replace("GPX/1/1", "GPX/1/0"),
)
written(
    "prefixed-namespace.gpx",
    "Every element carries a prefix (<gpx:trkpt>), which XML allows.",
    "Is read like a file without prefixes.",
    BASE.replace("</", "\0")
    .replace("<", "<gpx:")
    .replace("\0", "</gpx:")
    .replace("<gpx:?xml", "<?xml")
    .replace(NS, 'xmlns:gpx="http://www.topografix.com/GPX/1/1"'),
)
written(
    "cdata.gpx",
    "Names in <![CDATA[ … ]]>.",
    "The names read right and can be renamed, including angle brackets and ampersands.",
    BASE.replace(
        "<name>Café Müller</name>", "<name><![CDATA[Café <Müller> & Co]]></name>"
    ).replace("<name>Mountain Pass</name>", "<name><![CDATA[Mountain Pass]]></name>"),
)
written(
    "comments.gpx",
    "XML comments between and inside the elements, one of them with a <wpt> in it.",
    "What is commented out is no waypoint, and stays a comment after a save.",
    BASE.replace(
        "  <trk>",
        '  <!-- <wpt lat="53.65" lon="13.2"><name>Commented out</name></wpt> -->\n  <trk>',
    ).replace("<trkseg>", "<trkseg><!-- points -->"),
)
written(
    "xml-waypoint-boundaries.gpx",
    "Commented waypoint examples, a quoted greater-than sign and a foreign name.",
    "The comment and foreign name survive saving; the two real waypoints can be renamed and hidden without losing their attributes.",
    BASE.replace(
        "  <wpt",
        '  <!-- <wpt lat="1" lon="2"><name>Example only</name></wpt><trk>example</trk> -->\n  <wpt',
        1,
    )
    .replace("<wpt lat=", '<wpt custom="a > b" lat=', 1)
    .replace("<name>Café Müller</name>", "<name><![CDATA[Café </name> Müller]]></name>")
    .replace(
        "<sym>Food</sym>",
        '<sym>Food</sym><extensions><other:tag xmlns:other="urn:other"><name>Foreign name</name></other:tag></extensions>',
    ),
)
written(
    "xml-waypoint-fields.gpx",
    "Quoted coordinate-like text, commented fields and foreign waypoint fields.",
    "Move and rename a waypoint, change its note and save. Only its direct fields change; the comment, foreign fields and custom attribute survive.",
    BASE.replace("<wpt lat=", "<wpt custom=\"lat='1' lon='2' > example\" lat=", 1)
    .replace(
        "<name>Café Müller</name>",
        "<!-- <ele>888</ele><sym>Example symbol</sym><type>Example type</type> --><name>Café Müller</name>",
    )
    .replace(
        "<sym>Food</sym>",
        '<sym>Food</sym><extensions custom="a > b"><other:data xmlns:other="urn:other"><ele>999</ele><sym>Foreign symbol</sym><type>Foreign type</type><desc>Foreign note</desc><cmt>Cut-off 2027-01-15T08:00:00Z</cmt></other:data></extensions>',
    ),
)
written(
    "xml-metadata-boundaries.gpx",
    "Commented metadata examples and foreign settings-like extensions.",
    "Change the speed settings and hide a waypoint, then save. Real settings and hidden waypoints are stored in the real metadata; comments, foreign data and custom attributes survive.",
    BASE.replace(
        "  <metadata>",
        '<!-- <metadata><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" power="1"/></extensions></metadata> -->\n  <metadata custom="a > b">',
        1,
    ).replace(
        "  </metadata>",
        '<extensions custom="x > y"><other:settings xmlns:other="urn:other" note="urn:gpeeks:gpx:1" power="111"/><other:group xmlns:other="urn:other"><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" power="111"/></other:group><!-- <gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" power="1"/> --></extensions>\n  </metadata>',
        1,
    ),
)
written(
    "xml-route-names.gpx",
    "CDATA route names, commented examples and a nested foreign track name.",
    "Rename the route and save. Only actual metadata and track names change; the comment and nested foreign name remain intact.",
    BASE.replace(
        "<name>Umlauts äöü</name>",
        '<name custom="a > b"><![CDATA[Example </name> text]]></name>',
    )
    .replace(
        "  <metadata>",
        "<!-- <trk><name>Example route</name></trk> -->\n  <metadata>",
        1,
    )
    .replace(
        "<trkseg>",
        '<extensions><other:data xmlns:other="urn:other"><trk><name>Foreign route</name></trk></other:data></extensions><trkseg>',
        1,
    ),
)
written(
    "xml-height-boundaries.gpx",
    "Commented points, quoted attributes and foreign height/point data.",
    "Replace elevation data and save. Only actual points and their direct heights change; comments, custom attributes and nested foreign data survive.",
    BASE.replace("<trkpt lat=", "<trkpt custom=\"lat='1' lon='2' > example\" lat=", 1)
    .replace(
        "<ele>",
        '<extensions><other:data xmlns:other="urn:other"><ele>777</ele></other:data></extensions><ele>',
        1,
    )
    .replace(
        "<trkseg>", '<trkseg><!-- <trkpt lat="1" lon="2"><ele>999</ele></trkpt> -->', 1
    )
    .replace(
        "</gpx>",
        '<extensions><other:data xmlns:other="urn:other"><trkpt lat="1" lon="2"><ele>777</ele></trkpt></other:data></extensions></gpx>',
        1,
    ),
)
written(
    "settings.gpx",
    "The settings GPeeks keeps in a file: start, day and night, the sport (cycling), rider and bike.",
    "The panel shows them; another file opened after it does not take them over.",
    BASE.replace(
        "  </metadata>",
        f'    <extensions>\n      <gpeeks:settings {OWN} start="{START}" daynight="true" sport="cycling" power="210" mass="78.5" bike="road" maxspeed="60" pause="10" fatigue="2.5" offset="-1.5"/>\n    </extensions>\n  </metadata>',
    ),
)
written(
    "settings-hiking.gpx",
    "The settings of a route on foot: the sport is hiking, with a speed on the flat in place of rider and bike.",
    "The tab Route of the side panel shows hiking and its five numbers; the times are walking times, about 2:40 h for the 10 km.",
    BASE.replace(
        "  </metadata>",
        f'    <extensions>\n      <gpeeks:settings {OWN} start="{START}" daynight="true" sport="hiking" flatspeed="4.5" climbrate="350" pause="10" fatigue="1.5" offset="-0.2"/>\n    </extensions>\n  </metadata>',
    ),
)
written(
    "settings-running.gpx",
    "A run with a flat pace of 5 minutes per kilometre and a limit of 500 metres of ascent per hour.",
    "The route shows running, 5:00 min/km on the flat and 500 m/h uphill. The climb takes at least 48 minutes before pauses.",
    BASE.replace(
        "  </metadata>",
        f'    <extensions>\n      <gpeeks:settings {OWN} start="{START}" daynight="true" sport="running" flatspeed="12" climbrate="500" pause="5" fatigue="2" offset="-0.1"/>\n    </extensions>\n  </metadata>',
    ),
)
written(
    "settings-odd.gpx",
    "Settings that cannot be: no power, a bike that does not exist, a start that is no date.",
    "Each falls back to its default; day and night are off without a start.",
    BASE.replace(
        "  </metadata>",
        f'    <extensions>\n      <gpeeks:settings {OWN} start="soon" daynight="true" power="0" mass="-80" bike="unicycle" maxspeed="fast" pause="-5" fatigue="x"/>\n    </extensions>\n  </metadata>',
    ),
)
written(
    "waypoints-after-track.gpx",
    "The <wpt> elements stand after the track, where GPX does not want them but some programs put them.",
    "They are read; a save moves them before the track.",
    BASE.replace(WPTS, "").replace("</gpx>", WPTS + "</gpx>"),
)

# ---------------------------------------------------------------- what cannot be opened, or only in part


def broken(
    name: str, about: str, look: str, content: str | bytes, encoding: str = "utf-8"
) -> None:
    """Add a file of the broken folder, which GPeeks cannot open or only in part."""
    add(
        Entry("broken", name, about, look),
        content.replace("PLACEHOLDER", esc(about))
        if isinstance(content, str)
        else content,
        encoding,
    )


broken(
    "empty.gpx", "A file of 0 bytes.", "A message that the file could not be read.", b""
)
broken(
    "not-xml.gpx",
    "Plain text, not XML.",
    "A message that the file could not be read.",
    "This is not a GPX file.\nJust two lines of text.\n",
)
broken(
    "html.gpx",
    "A web page saved under the name of a GPX file, as a failed download leaves it.",
    "A message, no crash.",
    "<!DOCTYPE html>\n<html><head><title>404 Not Found</title></head><body><h1>Not Found</h1><p>The route is gone.<br></body></html>\n",
)
broken(
    "json.gpx",
    "JSON in place of XML.",
    "A message that the file could not be read.",
    '{"type": "FeatureCollection", "features": []}\n',
)
broken(
    "binary.gpx",
    "Bytes that are no text at all (the start of a PNG picture).",
    "A message that the file could not be read.",
    bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + bytes(range(256)) * 4,
)
broken(
    "truncated.gpx",
    "A good file cut off in the middle of the track, as an interrupted download leaves it.",
    "A message that the file could not be read; not half a track.",
    BASE[:3000],
)
broken(
    "mismatched-tags.gpx",
    "An element that is closed by another name.",
    "A message that the file could not be read.",
    BASE.replace("</trkseg>", "</trk>", 1),
)
broken(
    "no-points.gpx",
    "Well-formed GPX with nothing in it but its name.",
    "The message that the file has no track or route points.",
    gpx("Nothing", "PLACEHOLDER", ""),
)
broken(
    "waypoints-only.gpx",
    "Waypoints and no track: valid GPX, but nothing for GPeeks to show.",
    "The message that the file has no track or route points.",
    gpx("Waypoints only", "PLACEHOLDER", "", wpt(*along(1000), "Alone", "Water")),
)
broken(
    "empty-track.gpx",
    "A track with a segment and no point in it.",
    "The message that the file has no track or route points.",
    gpx(
        "Empty track",
        "PLACEHOLDER",
        "  <trk>\n    <name>Empty</name>\n    <trkseg>\n    </trkseg>\n  </trk>\n",
    ),
)
broken(
    "points-without-place.gpx",
    "Track points without lat and lon, or with words in them.",
    "The message that the file has no track or route points.",
    gpx(
        "No places",
        "PLACEHOLDER",
        '  <trk>\n    <trkseg>\n      <trkpt><ele>100</ele></trkpt>\n      <trkpt lat="north" lon="east"/>\n      <trkpt lat="54.3"/>\n    </trkseg>\n  </trk>\n',
    ),
)
broken(
    "some-points-without-place.gpx",
    "A good track of 101 points in which two have no place: one lacks lat and lon, one lacks lon.",
    "Opens with the 99 points that have a place.",
    gpx(
        "Some places missing",
        "PLACEHOLDER",
        track(LINE, "Some places missing")
        .replace(f' lat="{LINE[10][0]:.5f}" lon="{LON:.5f}"', "")
        .replace(
            f' lat="{LINE[20][0]:.5f}" lon="{LON:.5f}"', f' lat="{LINE[20][0]:.5f}"'
        ),
    ),
)
broken(
    "impossible-places.gpx",
    "Latitudes beyond 90° and longitudes beyond 180° among 40 good points, and a waypoint at 123° north.",
    "No crash on the map; the impossible points and the waypoint are left out.",
    gpx(
        "Impossible places",
        "PLACEHOLDER",
        track(
            [
                *LINE[:20],
                (95.0, LON, 100),
                (HOME, 200.0, 100),
                (-91.0, -181.0, 100),
                *LINE[20:40],
            ],
            "Impossible places",
        ),
        wpt(123.0, LON, "Nowhere", "Water") + wpt(*along(1000), "Somewhere", "Water"),
    ),
)
broken(
    "not-a-number.gpx",
    "Heights and places that say NaN and inf, which a faulty export can write, among 38 good points.",
    "No crash; such a height is no height, such a point is left out.",
    gpx(
        "Not a number",
        "PLACEHOLDER",
        "  <trk>\n    <trkseg>\n"
        + "".join(map(trkpt, LINE[:10]))
        + trkpt(LINE[10]).replace("<ele>100</ele>", "<ele>NaN</ele>")
        + trkpt(LINE[11]).replace("<ele>100</ele>", "<ele>inf</ele>")
        + f'      <trkpt lat="nan" lon="{LON:.5f}"><ele>100</ele></trkpt>\n'
        f'      <trkpt lat="{LINE[12][0]:.5f}" lon="inf"><ele>100</ele></trkpt>\n'
        + "".join(map(trkpt, LINE[12:40]))
        + "    </trkseg>\n  </trk>\n",
        wpt(*along(1000), "Height NaN", "Water", inner="    <ele>NaN</ele>\n"),
    ),
)
# Heights of a million metres, far below the sea floor and 1e300, by point index.
HUGE_HEIGHTS: dict[int, float] = {15: 1e6, 30: -1e5, 45: 1e300}
broken(
    "huge-numbers.gpx",
    "Heights of a million metres, far below the sea floor and 1e300 among good ones.",
    "No crash; the profile is whatever it is.",
    gpx(
        "Huge numbers",
        "PLACEHOLDER",
        track(
            [
                (
                    lat,
                    lon,
                    HUGE_HEIGHTS.get(i, ele),
                )
                for i, (lat, lon, ele) in enumerate(LINE)
            ],
            "Huge numbers",
        ),
    ),
)

# ---------------------------------------------------------------- replace


def replace(
    entry: Entry, points: Sequence[Point], waypoints: str = "", metadata: str = ""
) -> None:
    """Add a file of the replace folder, titled after its file name."""
    title = entry.name.replace(".gpx", "").replace("-", " ").capitalize()
    add(entry, gpx(title, entry.about, track(points, title), waypoints, metadata))


replace(
    Entry(
        "replace",
        "planned.gpx",
        "The 10 km line as GPeeks wrote it: a checkpoint with a cut-off at km 7, a meal of 45 minutes at km 4, water at km 2 with a height of its own, a hidden hotel at km 9, and settings.",
        "Open this one, then File > Replace Track… with one of the others.",
    ),
    LINE,
    wpt(*along(2000), "Water", "Water", own='kind="water"', ele=100)
    + wpt(*along(4000), "Lunch", "Food", own='kind="food" stop="45"', cmt="Stop 45 min")
    + wpt(
        *along(7000),
        "CP1",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T12:00:00+02:00"',
        cmt="Cut-off 2027-07-23T12:00:00+02:00",
    ),
    SETTINGS.replace(
        "    </extensions>",
        f'      <gpeeks:hidden {OWN} lat="{along(9000)[0]:.6f}" lon="{LON:.6f}" name="Hotel" kind="lodging"/>\n    </extensions>',
    ),
)
replace(
    Entry(
        "replace",
        "moved-30m.gpx",
        "The same line drawn 30 m further east, as after a change in a route planner, without waypoints.",
        "All four waypoints of planned.gpx are there, with cut-off, stop and settings; the hotel is still hidden.",
    ),
    [(lat, along(0, 30)[1], ele) for lat, lon, ele in LINE],
)
replace(
    Entry(
        "replace",
        "shortened-5km.gpx",
        "Only the first 5 km of the line.",
        "The checkpoint at km 7 and the hotel at km 9 stay in the list without a kilometre; a message says that two waypoints are far from the route.",
    ),
    LINE[:51],
)
replace(
    Entry(
        "replace",
        "no-elevation.gpx",
        "The line without any <ele>.",
        "The water keeps its height of 100 m; no profile until heights are loaded.",
    ),
    north(101),
)
replace(
    Entry(
        "replace",
        "with-waypoints.gpx",
        "The line with waypoints of its own, by another program: the water of planned.gpx again 20 m away, a shop at km 5, a summit at km 7.",
        "The water is there once, as planned.gpx had it; shop and summit are added; the summit and CP1 are two waypoints at one place.",
    ),
    LINE,
    wpt(*along(2020), "Water", "Water")
    + wpt(*along(5000), "Shop", "Shopping Center")
    + wpt(*along(7000), "Top", "Summit"),
)
replace(
    Entry(
        "replace",
        "other-gpeeks-file.gpx",
        "The line as another file of GPeeks: a checkpoint at km 1 with a cut-off, a hotel at km 8 with a stop of 6 hours, and settings with another start and 210 W.",
        "Its waypoints come with cut-off and stop; start time and power stay those of planned.gpx.",
    ),
    LINE,
    wpt(
        *along(1000),
        "CP0",
        "Generic",
        own='kind="checkpoint" cutoff="2027-07-23T08:00:00+02:00"',
    )
    + wpt(*along(8000), "Night", "Lodging", own='kind="lodging" stop="360"'),
    SETTINGS.replace(
        'start="2027-07-23T06:00:00+02:00"', 'start="2027-08-01T05:00:00+02:00"'
    ).replace('power="150"', 'power="210"'),
)

# ---------------------------------------------------------------- time estimates


# One step of 0.009 degrees north is 1,000.754 m on the sphere. Keeping just the
# corners of each profile also exercises interpolation between sparse heights.
def timing(
    sport: str,
    entry: Entry,
    heights: Sequence[float],
    settings: str,
    **options: Unpack[TimingOptions],
) -> None:
    """Add a file of a height profile, with one waypoint for each entry of stops."""
    spacing = options.get("spacing", 1)
    points = north(
        len(heights),
        heights.__getitem__,
        lat=HOME - (len(heights) - 1) * spacing * 0.009,
        step=spacing * 0.009,
    )
    waypoints = "".join(
        wpt(*points[i][:2], f"Km {i * spacing}", own=attributes)
        for i, attributes in enumerate(options.get("stops", ()), 1)
    )
    metadata = f'    <extensions>\n      <gpeeks:settings {OWN} sport="{sport}" {settings}/>\n    </extensions>\n'
    simple(entry, points, waypoints, metadata)


for sport, speed, rate, pause in [("hiking", 5, 200, 6), ("running", 12, 400, 12)]:
    profile = [300, 300, 250, 150, 350, 400, 200]
    legs = [None] * 5
    timing(
        sport,
        Entry(
            "timing",
            f"{sport}-grades.gpx",
            "Flat, then slopes near -5%, -10%, +20%, +5% and -20%. Flat speed and maximum ascent are omitted.",
            "With the initial settings, the first descent is fastest. The 200 m ascent takes 40 minutes hiking or 20 running.",
        ),
        profile,
        'fatigue="0" pause="0"',
        stops=legs,
    )

    fresh = f'flatspeed="{speed}" climbrate="{rate}" fatigue="0" pause="0"'
    timing(
        sport,
        Entry(
            "timing",
            f"{sport}-positive-offset.gpx",
            "The same gradients with a speed correction of +0.5 km/h.",
            "The correction applies after the ascent limit. The steep climb is faster than the limit alone would allow.",
        ),
        profile,
        fresh + ' offset="0.5"',
        stops=legs,
    )
    timing(
        sport,
        Entry(
            "timing",
            f"{sport}-negative-offset.gpx",
            "The same gradients with a speed correction of -1.5 km/h.",
            "The steep climb reaches the minimum speed of 0.9 km/h. The flat leg stays above it.",
        ),
        profile,
        fresh + ' offset="-1.5"',
        stops=legs,
    )

    pace = 5 if sport == "hiking" else 10
    ascent = 300 if sport == "hiking" else 600
    pace_settings = f'flatspeed="{pace}" climbrate="{ascent}" pause="{pause}"'
    timing(
        sport,
        Entry(
            "timing",
            f"{sport}-fatigue.gpx",
            "Ten flat kilometres, a 1,000 m climb and a flat finish. Fatigue is 40% per moving hour.",
            "Both the ascent rate and flat speed stay at 60% throughout the last two legs. The stop at km 5 adds no fatigue.",
        ),
        [100, 100, 100, 1100, 1100],
        pace_settings + f' start="{START}" fatigue="40"',
        stops=['stop="10"', None, None],
        spacing=5,
    )
    timing(
        sport,
        Entry(
            "timing",
            f"{sport}-midnight.gpx",
            "Three flat kilometres starting at 23:40, with regular pauses, two stops and cut-offs in two time zones.",
            "The second checkpoint closes 30 minutes after the start. Only the first stop counts there. Both count at the finish.",
        ),
        [100] * 4,
        pace_settings
        + ' start="2027-07-23T23:40:00+02:00" cutoff="2027-07-24T01:10:00+02:00" fatigue="0"',
        stops=[
            'stop="15" cutoff="2027-07-23T21:55:00Z"',
            'stop="5" cutoff="2027-07-24T00:10:00+02:00"',
        ],
    )


# ---------------------------------------------------------------- saved surfaces

# Three equatorial points, about 600.45 m. The six midpoints are near 50, 150, ... 550 m.
flat = [(0, x, 10) for x in (0, 0.0027, 0.0054)]
mixed = surface(
    "d4540506",
    [
        (i * 100, i * 100 + 100, kind)
        for i, kind in enumerate(
            ["asphalt", "compacted", "gravel", "cobbles", "dirt", "unknown"]
        )
    ],
)
checkpoint = wpt(
    0, 0.0027, "Water", own='kind="water" stop="2" cutoff="2027-07-23T09:00:00Z"'
)
for sport, pace in [
    ("cycling", 'power="150" mass="90" bike="road"'),
    ("hiking", 'flatspeed="4.5"'),
    ("running", 'flatspeed="10"'),
]:
    plan = (
        f'      <gpeeks:settings {OWN} sport="{sport}" {pace} fatigue="0" pause="5" '
        'start="2027-07-23T08:00:00Z" cutoff="2027-07-23T10:00:00Z"/>\n'
    )
    simple(
        Entry(
            "surface",
            sport + ".gpx",
            "Three points and six different surfaces on a flat track.",
            "Check the stop halfway and the slower gravel and dirt stretches without regional data.",
        ),
        flat,
        checkpoint,
        "    <extensions>\n" + plan + mixed + "    </extensions>\n",
    )

simple(
    Entry(
        "surface",
        "short.gpx",
        "A 50 m path without heights.",
        "One gravel stretch, no estimate.",
    ),
    [(0, 0, None), (0, 0.00045, None)],
    metadata="    <extensions>\n"
    + surface("5d5ef7af", [(0, 50, "gravel")])
    + "    </extensions>\n",
)
add(
    Entry(
        "surface",
        "segments.gpx",
        "Two 100 m segments separated by a gap.",
        "The second starts on dirt.",
    ),
    gpx(
        "Gap",
        "The gap adds no distance.",
        track([(0, 0, 10), (0, 0.0009, 10)])
        + track([(0, 0.0018, 10), (0, 0.0027, 10)]),
        metadata="    <extensions>\n"
        + surface("edab355d", [(0, 100, "asphalt"), (100, 200, "dirt")])
        + "    </extensions>\n",
    ),
)

for name, block in [
    ("gap", mixed.replace('from="100"', 'from="101"')),
    ("overlap", mixed.replace('from="100"', 'from="99"')),
    ("incomplete", mixed.replace('to="600"', 'to="599"')),
    ("invalid-number", mixed.replace('to="100"', 'to="NaN"')),
    ("missing", mixed.replace('kind="gravel"', "")),
    ("other-kind", mixed.replace('kind="gravel"', 'kind="other"')),
    ("duplicate", mixed + mixed),
    ("foreign", mixed.replace("urn:gpeeks:gpx:1", "urn:other")),
    ("stale", mixed.replace("d4540506", "00000000")),
    ("nested", "<other>" + mixed + "</other>"),
]:
    simple(
        Entry(
            "surface",
            name + ".gpx",
            "Unusable surface data (" + name + ").",
            "Read the entire route without using any saved surface.",
        ),
        flat,
        metadata="    <extensions>\n" + block + "    </extensions>\n",
    )


# A fictional mountain course. Only the approximate surface mix, number of
# runs and range of run lengths reflect a long mixed-terrain ride. All runs
# below are invented and measured in calculation stretches of about 100 m.
mountain_runs = [
    ("gravel", 2),
    ("asphalt", 24),
    ("cobbles", 3),
    ("asphalt", 42),
    ("cobbles", 2),
    ("asphalt", 55),
    ("gravel", 25),
    ("asphalt", 6),
    ("gravel", 28),
    ("asphalt", 10),
    ("gravel", 3),
    ("asphalt", 22),
    ("cobbles", 3),
    ("gravel", 16),
    ("compacted", 13),
    ("asphalt", 12),
    ("dirt", 4),
    ("asphalt", 8),
    ("dirt", 11),
    ("gravel", 49),
    ("asphalt", 1),
    ("dirt", 119),
    ("asphalt", 65),
    ("cobbles", 7),
    ("asphalt", 3),
    ("cobbles", 10),
    ("asphalt", 16),
    ("dirt", 16),
    ("gravel", 7),
    ("compacted", 11),
    ("cobbles", 12),
    ("asphalt", 32),
    ("dirt", 24),
    ("cobbles", 4),
    ("gravel", 38),
    ("asphalt", 26),
    ("gravel", 4),
    ("dirt", 20),
    ("asphalt", 5),
    ("dirt", 9),
    ("gravel", 9),
    ("dirt", 7),
    ("gravel", 26),
    ("asphalt", 14),
    ("cobbles", 3),
    ("asphalt", 34),
    ("gravel", 8),
    ("asphalt", 17),
    ("gravel", 1),
    ("asphalt", 10),
    ("gravel", 23),
    ("asphalt", 80),
    ("gravel", 14),
    ("asphalt", 16),
    ("dirt", 30),
    ("asphalt", 9),
    ("unknown", 1),
    ("gravel", 22),
    ("cobbles", 2),
    ("asphalt", 68),
    ("gravel", 11),
    ("asphalt", 1),
    ("gravel", 12),
    ("asphalt", 20),
    ("gravel", 43),
    ("asphalt", 4),
    ("gravel", 19),
    ("cobbles", 5),
    ("asphalt", 18),
    ("gravel", 73),
    ("cobbles", 2),
    ("gravel", 10),
    ("asphalt", 2),
    ("gravel", 58),
    ("cobbles", 2),
    ("gravel", 108),
    ("dirt", 40),
    ("asphalt", 36),
    ("gravel", 55),
    ("asphalt", 7),
    ("gravel", 21),
    ("asphalt", 13),
    ("gravel", 17),
    ("asphalt", 15),
    ("gravel", 33),
    ("asphalt", 23),
    ("gravel", 6),
    ("asphalt", 19),
    ("gravel", 15),
    ("asphalt", 6),
    ("gravel", 1),
    ("asphalt", 12),
    ("gravel", 20),
    ("asphalt", 30),
    ("gravel", 13),
    ("asphalt", 39),
    ("gravel", 30),
]

# Ten 20 km sections, each with a 370 m and a 170 m climb before scaling.
# The factors sum to 8, giving 4,320 m of ascent and descent. The 1 km
# spacing deliberately leaves most surface changes between recorded points.
relief = [
    0,
    0,
    70,
    190,
    350,
    370,
    310,
    200,
    50,
    0,
    0,
    35,
    110,
    170,
    140,
    80,
    20,
    0,
    0,
    0,
]
heights = [
    100 + h * scale // 100
    for scale in (100, 60, 120, 80, 40, 80, 120, 40, 60, 100)
    for h in relief
] + [100]
# On the equator 1.799 degrees give 200,039.67 m. Round the longitude
# explicitly to the precision of trkpt so the waypoint coordinates agree.
mountain = [(0, -((i * 8995 + 5) // 10) / 100000, h) for i, h in enumerate(heights)]
# The course is 200 km, measured in steps of 100 m.
MOUNTAIN_STEPS = 2000
spans = []
end = 0
for kind, count in mountain_runs:
    start_index = end
    end += count
    spans.append(
        (round(start_index * 200039.67 / 2000), round(end * 200039.67 / 2000), kind)
    )
if end != MOUNTAIN_STEPS:
    raise AssertionError(end)
terrain = surface("636f26cc", spans)

# Use the same input for each pair apart from the optional surface block.
for sport, pace, hours in [
    (
        "cycling",
        'power="165" mass="95" bike="gravel" maxspeed="45"',
        (2, 5, 8, 12, 16, 18),
    ),
    ("hiking", 'flatspeed="5" climbrate="300"', (7, 18, 30, 45, 59, 70)),
    ("running", 'flatspeed="10" climbrate="600"', (3, 8, 14, 21, 28, 32)),
]:

    def deadline(elapsed: int) -> str:
        """Return the UTC cut-off that is this many hours after the 18:00 UTC start."""
        day, hour = divmod(18 + elapsed, 24)
        return f"2027-07-{23 + day}T{hour:02}:00:00Z"

    # The sixth hour belongs to the finish, not to a station, so the zip is not strict.
    stops = "".join(
        wpt(
            *mountain[i][:2],
            f"Station {n}",
            own=f'kind="water" stop="{minutes}" cutoff="{deadline(hour)}"',
        )
        for n, (i, minutes, hour) in enumerate(
            zip((25, 65, 103, 145, 180), (5, 20, 10, 30, 5), hours, strict=False), 1
        )
    )
    mountain_settings = (
        f'      <gpeeks:settings {OWN} sport="{sport}" {pace} fatigue="2" pause="5" '
        f'start="2027-07-23T18:00:00Z" cutoff="{deadline(hours[-1])}"/>\n'
    )
    title = f"Mountain course ({sport})"
    about = "200 km with 4,320 m of climbing, five stops and an evening start."
    for suffix, block in [("", terrain), ("-plain", "")]:
        look = (
            "Check 97 surface spans and compare the five cut-off margins with the plain course."
            if block
            else "Same course and plan without saved surface matches."
        )
        add(
            Entry("surface", f"mountains-{sport}{suffix}.gpx", about, look),
            gpx(
                title,
                about,
                track(mountain, title),
                stops,
                "    <extensions>\n"
                + mountain_settings
                + block
                + "    </extensions>\n",
            ),
        )


# ---------------------------------------------------------------- replay

RIDE_LENGTH, RIDE_SPEED = 8000, 7  # metres, and metres a second
BLOCKS = [
    (1500, 50),
    (3500, 150),
    (5500, 400),
]  # (metres from the start, side of the square)


def eastwards(x: float, y: float) -> tuple[float, float]:
    """Return the place x m along the straight road, which ends in Stralsund, and y m north of it."""
    return HOME + y / 111_195, LON - (RIDE_LENGTH - x) / (
        111_195 * math.cos(math.radians(HOME))
    )


def around_blocks() -> list[Point]:
    """Return the road with a detour around three sides of each block, a point every 25 m."""
    corners = [(0, 0)]
    for x, side in BLOCKS:
        corners += [(x, 0), (x, side), (x + side, side), (x + side, 0)]
    corners.append((RIDE_LENGTH, 0))
    points = [(*eastwards(0, 0), 10)]
    for (x, y), (to_x, to_y) in pairwise(corners):
        steps = round(math.hypot(to_x - x, to_y - y) / 25)
        points += [
            (*eastwards(x + (to_x - x) * i / steps, y + (to_y - y) * i / steps), 10)
            for i in range(1, steps + 1)
        ]
    return points


def fit(began: str, places: Sequence[tuple[float, float]], speed: int) -> bytes:
    """Return a FIT activity with one GPS position a second at a steady speed in m/s."""
    first = fit_timestamp(began)
    # Each field is (number, size, base type). file_id: type, manufacturer, product, time created.
    data = fit_definition(0, 0, (0, 1, 0x00), (1, 2, 0x84), (2, 2, 0x84), (4, 4, 0x86))
    data += struct.pack("<BBHHI", 0, 4, 255, 0, first)
    # record: time, latitude, longitude, distance in cm, speed in mm/s, GPS accuracy in m.
    data += fit_definition(
        1,
        20,
        (253, 4, 0x86),
        (0, 4, 0x85),
        (1, 4, 0x85),
        (5, 4, 0x86),
        (6, 2, 0x84),
        (31, 1, 0x02),
    )
    for second, (lat, lon) in enumerate(places):
        data += struct.pack(
            "<BIiiIHB",
            1,
            first + second,
            semicircles(lat),
            semicircles(lon),
            second * speed * 100,
            speed * 1000,
            6,
        )
    return fit_file(data)


simple(
    Entry(
        "replay",
        "skipped-blocks.gpx",
        "A straight road of 8 km with detours around three square blocks of 50, 150 and 400 m. Each has a food stop of 10 minutes in the middle of its far side.",
        "9.2 km with stops at 1.575, 3.825 and 6.5 km. Replay it with skipped-blocks.fit.",
    ),
    around_blocks(),
    "".join(
        wpt(
            *eastwards(x + side / 2, side),
            f"Block {side} m",
            "Food",
            own='kind="food" stop="10"',
        )
        for x, side in BLOCKS
    ),
    SETTINGS.replace('pause="5"', 'pause="0"').replace(
        'daynight="true"', 'daynight="false"'
    ),
)
add(
    Entry(
        "replay",
        "skipped-blocks.fit",
        "The ride for skipped-blocks.gpx: straight on at 25.2 km/h past all three detours, a position every second for 19 minutes.",
        "The 50 m block counts as reached, as the ride comes within 100 m of its stop. At 150 m Companion stays on track and at 400 m it reports off track. "
        "After each block the next waypoint is the target, and the finish no longer includes the missed stop.",
    ),
    fit(
        START,
        [eastwards(x, 0) for x in range(0, RIDE_LENGTH + 1, RIDE_SPEED)],
        RIDE_SPEED,
    ),
)


# ---------------------------------------------------------------- device imports

device_source = HERE / "devices" / "GPeeks Compatibility Test.gpx"
device_description = (
    "A 15 km route with 17 symbol checks, three offsets and two visits to one location."
)
add(
    Entry(
        "devices",
        device_source.with_suffix(".fit").name,
        device_description,
        "OUT at 12.30 km with a 3 min break, BACK at 14.70 km with a 60 min cut-off and a 75 min finish cut-off.",
    ),
    course(device_source),
)
add(
    Entry(
        "devices",
        device_source.name,
        device_description,
        "Compare the three offsets at km 10. GPeeks keeps OUT and BACK on separate visits.",
    ),
    None,
)

# ---------------------------------------------------------------- write

TITLES = {
    "devices": (
        "Device tests",
        (
            "Edit ~devices/GPeeks Compatibility Test.gpx~ and run ~just gpx generate~ to rebuild the FIT download. "
            "~garmin_fit.py~ reads the saved GPX plan. The generator leaves the GPX untouched. "
            "For another timed cycling plan, run ~just gpx fit route.gpx route.fit~.\n\n"
            "The converter needs a planned start and a single track segment with increasing timestamps. "
            "Track times give the reference pace. A break is a separate timer. Selected visits must match a track record. "
            "The converter uses the start to turn each absolute deadline into a duration."
        ),
    ),
    "surface": (
        "Saved surface data",
        "Compare the three sports offline. Invalid matches leave the track intact.",
    ),
    "compatibility": (
        "GPeeks format compatibility",
        "The minimum reader and writer levels are independent of the app release.",
    ),
    "tracks": ("Tracks", "What the track itself can be like."),
    "timing": (
        "Time estimates on foot",
        "Compare hiking and running on the same profiles. Distances are approximate.",
    ),
    "waypoints": (
        "Waypoints",
        "What waypoints can be like, on the 10 km line unless it says otherwise.",
    ),
    "files": (
        "How the file is written",
        "The same route, a 10 km line with two waypoints, written in different ways.",
    ),
    "replace": (
        "Replace Track",
        "One file to open and others whose route takes the place of its own: what becomes of the waypoints and the settings.",
    ),
    "replay": (
        "Replay",
        "A planned route and a recorded ride to open together in the [Companion replay](https://gpeeks.app/docs/companion-replay/). The tests open only the route.",
    ),
    "broken": (
        "Broken files",
        "Files that cannot be opened, or that have something impossible in them.",
    ),
}

for folder in TITLES:
    (HERE / folder).mkdir(exist_ok=True)
    if folder == "devices":
        continue
    for old in [*(HERE / folder).glob("*.gpx"), *(HERE / folder).glob("*.fit")]:
        old.unlink()
for folder, name, *_, data in files:
    if data is not None:
        (HERE / folder / name).write_bytes(data)

readme = [
    "# Fixtures",
    "",
    "GPX and FIT files for manual checks and automated tests. The routes are made up. Most end at",
    "the Alter Markt in Stralsund. ~Tests/GPeeksTests/FixtureFilesTests.swift~ opens each GPX file",
    "and checks it against ~Tests/GPXFixtures.json~.",
    "",
    "Run ~just gpx list~ to list the fixtures and ~just gpx open overlapping~ to open a temporary",
    "copy of ~waypoints/overlapping.gpx~. Autosave writes to the copy.",
    "",
]
for folder, (title, about) in TITLES.items():
    readme += [
        f"## {title}",
        "",
        about,
        "",
        "| File | What it is | What to look at |",
        "| --- | --- | --- |",
    ]
    readme += [
        f"| ~{folder}/{name}~ | {esc(a)} | {esc(look)} |"
        for f, name, a, look, _ in files
        if f == folder
    ]
    readme.append("")
readme += [
    "## A large file",
    "",
    "~just gpx large~ writes ~large/monster.gpx~, a route far longer than anyone plans in one piece:",
    "3,262 km and 130,498 points from Geraardsbergen to Istanbul, starting with 15 laps of the same 20 km",
    "loop with one climb, then hills and high mountains, with 228 waypoints after the laps. It is for",
    "trying by hand how GPeeks copes with a large file (~just gpx open monster~ opens it). It is not in",
    "git, it is the same every time, and neither the tests nor ~just mac smoke~ open it; ~large.py~ makes it.",
    "",
]
readme += [
    "## Route plans",
    "",
    "~route-plans/~ has the route plan of some of the files above as Markdown, as GPeeks is to write it:",
    "~cutoffs-and-stops.md~, ~hidden.md~, ~names.md~ and ~route-notes.md~ for the files of these names in",
    "~waypoints/~.",
    "They are written by hand, not by ~make.py~: ~RoutePlanTests~ compares each with what GPeeks makes of",
    "its file, with numbers and days as in Britain and the words in English.",
    "",
]
(HERE / "README.md").write_text("\n".join(readme).replace("~", chr(96)))
print(f"wrote {sum(data is not None for *_, data in files)} files")
