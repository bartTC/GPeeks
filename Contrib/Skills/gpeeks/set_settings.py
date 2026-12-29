#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# The docstring is the --help text: a blank line after its first line would change the output.
"""
Set the settings GPeeks keeps in a GPX file: the planned start and what the time estimate assumes,
and the user's notes on the route.

Existing gpeeks:hidden elements may carry an opaque xml attribute (UTF-8 Base64 of the
original waypoint). Leave it intact: GPeeks uses it to restore foreign waypoint fields.

Usage: set_settings.py ROUTE.gpx [--out COPY.gpx]
                       [--start 2027-07-23T06:00:00+02:00] [--daynight on|off]
                       [--cutoff 2027-07-24T12:00:00+02:00|none]
                       [--sport cycling|hiking|running]
                       [--pause MINUTES] [--fatigue PERCENT] [--offset KMH]
                       [--notes TEXT|none]
          cycling:     [--power WATTS | --speed KMH] [--mass KG] [--bike road|gravel|loaded|mountain]
                       [--maxspeed KMH]
          on foot:     [--flatspeed KMH | --pace M:SS | --speed KMH] [--climbrate METRES]

Without any of the settings it only prints what the file has and the time in motion that gives.

--sport says what the route is for; a file that does not say is one for a bike. Each sport has
numbers of its own: a change of sport takes those of the other sport out of the file.

--speed is the average speed while moving (stops not counted) that the user expects. For a
bike the script then finds the power that gives this average on this route, with the mass,
bike and the other settings as given, and writes that power. On foot it finds the speed on the
flat (--flatspeed) that gives it. --pace is --flatspeed said as the time a kilometre takes on the
flat, as runners say it: 6:00 is 10 km/h. Both estimates and --speed use the saved surface.
Without matches the model assumes asphalt on a bike and firm ground on foot.

--notes is the text the user has written down about the route as a whole, plain text with its line
breaks; it takes the place of the notes the file has, and none takes them out. No device shows them.

The settings are written into ROUTE.gpx itself; with --out into a copy, and ROUTE.gpx is left
alone. The track and the waypoints are not changed; only GPeeks' own elements in <metadata> are written.
Only the standard library is used.
"""  # noqa: D205

from __future__ import annotations

import argparse
import math
import re
import sys
from datetime import datetime
from html import unescape
from pathlib import Path
from runpy import run_path
from typing import TYPE_CHECKING, NamedTuple, TypedDict
from xml.parsers import expat

if TYPE_CHECKING:
    from collections.abc import Sequence

# In isolated mode (-I) Python excludes the script directory from imports.
Metadata = run_path(str(Path(__file__).with_name("compatibility.py")))["Metadata"]

NAMESPACE = "urn:gpeeks:gpx:1"
# Drag area in m² and rolling resistance on asphalt, as in RideModel.swift.
ROLLING = {"compacted": 1.3, "gravel": 1.7, "cobbles": 1.8, "dirt": 2.5}
ON_FOOT = {"gravel": 0.95, "dirt": 0.90}
BIKES = {
    "road": (0.32, 0.005),
    "gravel": (0.38, 0.007),
    "loaded": (0.50, 0.008),
    "mountain": (0.48, 0.012),
}
# What GPeeks assumes when neither the file nor the user has said anything, for each sport.
DEFAULTS = {
    "cycling": {
        "power": 150.0,
        "mass": 90.0,
        "bike": "gravel",
        "maxspeed": 45.0,
        "pause": 0.0,
        "fatigue": 1.0,
        "offset": 0.0,
    },
    "hiking": {
        "flatspeed": 4.5,
        "climbrate": 300.0,
        "pause": 0.0,
        "fatigue": 1.0,
        "offset": 0.0,
    },
    "running": {
        "flatspeed": 10.0,
        "climbrate": 600.0,
        "pause": 0.0,
        "fatigue": 1.0,
        "offset": 0.0,
    },
}
# What time in motion is called.
MOVING = {"cycling": "riding", "hiking": "walking", "running": "running"}
ORDER = [
    "start",
    "daynight",
    "cutoff",
    "sport",
    "power",
    "mass",
    "bike",
    "maxspeed",
    "flatspeed",
    "climbrate",
    "pause",
    "fatigue",
    "offset",
]
OWN = re.compile(
    r"[ \t]*<[A-Za-z0-9_]+:settings\b[^>]*"
    + re.escape(NAMESPACE)
    + r"[^>]*/>[ \t]*\r?\n?"
)
# The notes on the route: an element of GPeeks' own with the text as its content.
NOTES = re.compile(
    r"[ \t]*<([A-Za-z0-9_]+):notes\b[^>]*"
    + re.escape(NAMESPACE)
    + r"[^>]*>(.*?)</\1:notes\s*>[ \t]*\r?\n?",
    re.DOTALL,
)
# Limits on what a GPX text may hold: coordinates and heights outside them are not used, and
# the number of stretches and surface spans read is capped, which bounds the work on a bad file.
MAX_LATITUDE = 90
MAX_LONGITUDE = 180
LOWEST_ELEVATION = -500
HIGHEST_ELEVATION = 9000
MAX_SPANS = 20000
MAX_STRETCHES = 20000
# Depth of GPeeks' surface span elements and of its surface element below the root.
SPAN_ELEMENT_DEPTH = 5
SURFACE_ELEMENT_DEPTH = 4
SURFACE_KINDS = ("unknown", "asphalt", "gravel", "compacted", "cobbles", "dirt")
# Element paths of the points of a track and of a route, as GPXLoader reads them.
TRACK_SEGMENT_PATH = ["gpx", "trk", "trkseg"]
ROUTE_PATH = ["gpx", "rte"]
POINT_PATHS = (["gpx", "trk", "trkseg", "trkpt"], ["gpx", "rte", "rtept"])
MIN_TRACK_POINTS = 2
# A gradient needs two known heights to be read from.
MIN_KNOWN_HEIGHTS = 2
# Gradient in per cent below which a downhill is steep enough to cut the speed limit.
STEEP_DESCENT = -8


class Ride(TypedDict, total=False):
    """The numbers one estimate runs on: the file's settings, else GPeeks' defaults."""

    sport: str
    power: float
    mass: float
    bike: str
    maxspeed: float
    flatspeed: float
    climbrate: float
    pause: float
    fatigue: float
    offset: float


class _Route(NamedTuple):
    stretches: list[tuple[float, str]]
    step: float
    total: float


def haversine(a: Sequence[float], b: Sequence[float]) -> float:
    """Return the great-circle distance in metres between two places."""
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = (
        math.sin((lat2 - lat1) / 2) ** 2
        + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    )
    return 6371000 * 2 * math.asin(min(1, math.sqrt(h)))


class _TrackReader:
    def __init__(self) -> None:
        self.tracks: list[list[list[float | None]]] = []
        self.routes: list[list[list[float | None]]] = []
        self.path: list[str] = []
        self.spans: list[dict[str, str]] = []
        self.point: list[float | None] | None = None
        self.surface: str | None = None
        self.prefix: str | None = None
        self.invalid = False
        self.height: list[str] = []

    def start(self, name: str, attrs: dict[str, str]) -> None:
        self.path.append(name)
        if self.path == TRACK_SEGMENT_PATH:
            self.tracks.append([])
        elif self.path == ROUTE_PATH:
            self.routes.append([])
        elif self.path in POINT_PATHS:
            self._start_point(name, attrs)
        elif name == "ele" and self.point is not None and self.path[:-1] in POINT_PATHS:
            self.height.clear()
        elif self.path == ["gpx", "metadata", "extensions", name]:
            self._start_surface(name, attrs)
        elif self.prefix and not self.invalid:
            self._start_span(name, attrs, self.prefix)

    def end(self, name: str) -> None:
        if name == "ele" and self.point is not None and self.path[:-1] in POINT_PATHS:
            self._finish_height(self.point)
        if self.path in POINT_PATHS:
            self.point = None
        if len(self.path) == SURFACE_ELEMENT_DEPTH:
            self.prefix = None
        self.path.pop()

    def characters(self, data: str) -> None:
        if self.point is not None and self.path[-1] == "ele":
            self.height.append(data)

    def _start_point(self, name: str, attrs: dict[str, str]) -> None:
        self.point = None
        try:
            lat, lon = float(attrs["lat"]), float(attrs["lon"])
        except (ValueError, KeyError):
            return
        if abs(lat) <= MAX_LATITUDE and abs(lon) <= MAX_LONGITUDE:
            self.point = [lat, lon, None]
            (self.tracks if name == "trkpt" else self.routes)[-1].append(self.point)

    def _start_surface(self, name: str, attrs: dict[str, str]) -> None:
        tag, _, local = name.partition(":")
        if local == "surface" and attrs.get("xmlns:" + tag) == NAMESPACE:
            if self.surface is not None or attrs.get("unit") != "m":
                self.invalid = True
            self.surface, self.prefix = attrs.get("track", ""), tag

    def _start_span(self, name: str, attrs: dict[str, str], prefix: str) -> None:
        if (
            len(self.path) != SPAN_ELEMENT_DEPTH
            or name != prefix + ":span"
            or len(self.spans) >= MAX_SPANS
            or attrs.get("xmlns:" + prefix, NAMESPACE) != NAMESPACE
        ):
            self.invalid = True
        else:
            self.spans.append(attrs)

    def _finish_height(self, point: list[float | None]) -> None:
        try:
            value = float("".join(self.height))
            point[2] = value if LOWEST_ELEVATION <= value <= HIGHEST_ELEVATION else None
        except ValueError:
            point[2] = None


def measured_track(
    text: str,
) -> tuple[list[tuple[float, list[float | None]]], list[str]]:
    """Read the same valid segments, heights and optional surface as GPXLoader."""
    reader = _TrackReader()
    parser = expat.ParserCreate()
    # Metadata has already checked the XML and rejected document type declarations.
    parser.StartElementHandler = reader.start
    parser.EndElementHandler = reader.end
    parser.CharacterDataHandler = reader.characters
    parser.Parse(text, True)
    segments = [
        s for s in (reader.tracks if any(reader.tracks) else reader.routes) if s
    ]
    result: list[tuple[float, list[float | None]]] = []
    distance = 0.0
    for segment in segments:
        previous: list[float | None] | None = None
        for place in segment:
            if previous:
                distance += haversine(previous, place)
            previous = place
            result.append((distance, place))
    kinds = (
        saved_surface(segments, distance, reader.surface, reader.spans)
        if reader.surface and not reader.invalid
        else []
    )
    return result, kinds


def profile(text: str) -> tuple[list[tuple[float, float | None]], list[str]]:
    """Return the height at each distance along the track of a GPX text, and its surface kinds."""
    points, kinds = measured_track(text)
    return [(metres, place[2]) for metres, place in points], kinds


def saved_surface(
    segments: list[list[list[float | None]]],
    distance: float,
    track_id: str,
    spans: list[dict[str, str]],
) -> list[str]:
    """Match GPXSurface.swift. Reject the entire block on a gap, overlap or stale geometry."""
    if not spans or distance <= 0:
        return []
    if track_id != _track_fingerprint(segments):
        return []
    ranges = _span_ranges(spans)
    if ranges is None:
        return []
    count = max(1, min(MAX_STRETCHES, int(distance / 100)))
    step = distance / count
    result: list[str] = []
    for end, kind in ranges:
        while len(result) < count and (len(result) + 0.5) * step < end:
            result.append(kind)
    return (
        result
        if ranges[-1][0] == max(1, math.floor(distance + 0.5))
        and any(k != "unknown" for k in result)
        else []
    )


def _track_fingerprint(segments: list[list[list[float | None]]]) -> str:
    # FNV-1a over the segment sizes and the rounded coordinates, in the order GPXSurface.swift uses.
    value = 2166136261
    for segment in segments:
        value = ((value ^ len(segment)) * 16777619) & 0xFFFFFFFF
        for lat, lon, _ in segment:
            for coordinate in (lat, lon):
                value = (
                    (value ^ math.floor(coordinate * 1e6 + 0.5)) * 16777619
                ) & 0xFFFFFFFF
    return f"{value:08x}"


def _span_ranges(spans: list[dict[str, str]]) -> list[tuple[int, str]] | None:
    # Each span must start where the one before it ended, and the spans must cover the track
    # without a gap or an overlap. Returns the end and kind of each span, or None when invalid.
    ranges: list[tuple[int, str]] = []
    end = 0
    for span in spans:
        if not all(
            re.fullmatch(r"[0-9]{1,15}", span.get(k, "")) for k in ("from", "to")
        ):
            return None
        kind = span.get("kind", "")
        if kind not in SURFACE_KINDS:
            return None
        if int(span["from"]) != end or int(span["to"]) <= end:
            return None
        end = int(span["to"])
        ranges.append((end, kind))
    return ranges


def grades(points: list[tuple[float, float | None]]) -> tuple[list[float], float]:
    """Gradient in per cent of every stretch of about 100 m, as GPeeks cuts the track up."""
    total = points[-1][0]
    known = [(d, e) for d, e in points if e is not None]
    if len(known) < MIN_KNOWN_HEIGHTS or total <= 0:
        return [], 0.0
    count = max(1, min(MAX_STRETCHES, int(total / 100)))
    step = total / count
    index = 0

    def elevation(distance: float) -> float:
        nonlocal index
        while index < len(known) - 2 and known[index + 1][0] < distance:
            index += 1
        (d1, e1), (d2, e2) = known[index], known[index + 1]
        if d2 <= d1:
            return e1
        return e1 + (e2 - e1) * min(1, max(0, (distance - d1) / (d2 - d1)))

    result: list[float] = []
    before = elevation(0)
    for i in range(count):
        after = elevation((i + 1) * step)
        result.append((after - before) / step * 100)
        before = after
    return result, step


def ascent(points: list[tuple[float, float | None]], threshold: float = 3) -> float:
    """Return the metres climbed, ignoring changes in height smaller than threshold metres."""
    heights = [e for _, e in points if e is not None]
    if not heights:
        return 0.0
    up, reference = 0.0, heights[0]
    for e in heights:
        if abs(e - reference) >= threshold:
            if e > reference:
                up += e - reference
            reference = e
    return up


def speed(grade: float, power: float, s: Ride, ground: str) -> float:
    """Metres per second on a gradient: where the power balances gravity, rolling and air."""
    area, rolling = BIKES[s["bike"]]
    rolling *= ROLLING.get(ground, 1)
    slope = grade / 100
    drag = 0.5 * 1.2 * area
    resist = s["mass"] * 9.81 * (slope + rolling) / math.sqrt(1 + slope * slope)
    power *= 0.97
    lo, hi = 0.0, 40.0
    for _ in range(40):
        v = (lo + hi) / 2
        if drag * v**3 + resist * v - power < 0:
            lo = v
        else:
            hi = v
    # The athlete's own correction comes last, on top of what the model and its limits give.
    offset = s.get("offset", 0.0) / 3.6
    if grade >= 0:
        return max(1.0, lo + offset)
    return max(
        1.0,
        min(lo, s["maxspeed"] / 3.6 * (0.7 if grade < STEEP_DESCENT else 1)) + offset,
    )


def foot_speed(grade: float, share: float, s: Ride, ground: str) -> float:
    """
    Metres per second on foot, as in GPeeks (FootModel in RideModel.swift).

    It is the speed on the flat times the shape of Tobler's hiking function, which is fastest at
    5 % downhill; uphill no more than the height gained in an hour (climbrate, metres) allows.
    """
    factor = math.exp(-3.5 * abs(grade / 100 + 0.05)) / math.exp(-3.5 * 0.05)
    v = s["flatspeed"] / 3.6 * share * factor * ON_FOOT.get(ground, 1)
    if grade > 0:
        v = min(v, s["climbrate"] / 3600 * share / (grade / 100))
    return max(0.25, v + s.get("offset", 0.0) / 3.6)


def moving_seconds(stretches: list[tuple[float, str]], step: float, s: Ride) -> float:
    """Seconds in motion. Fatigue takes a share of the power on a bike, of the speed on foot."""
    seconds = 0.0
    for grade, ground in stretches:
        left = max(0.6, 1 - s["fatigue"] / 100 * seconds / 3600)
        if s["sport"] == "cycling":
            seconds += step / speed(grade, s["power"] * left, s, ground)
        else:
            seconds += step / foot_speed(grade, left, s, ground)
    return seconds


def hours(seconds: float) -> str:
    """Format seconds as hours and minutes, rounded to the nearest minute."""
    minutes = round(seconds / 60)
    return f"{minutes // 60:d}:{minutes % 60:02d} h"


def number(value: float) -> str:
    """Format value as an integer when whole, else with up to three decimals."""
    return str(int(value)) if value == int(value) else f"{value:.3f}".rstrip("0")


def pace(kmh: float) -> str:
    """Format a speed in km/h as the minutes and seconds a kilometre takes."""
    seconds = round(3600 / kmh)
    return f"{seconds // 60:d}:{seconds % 60:02d} min/km"


def put(text: str, element: str | None, old: re.Pattern[str] = OWN) -> str:
    """Replace the previous settings or notes, preserving unrelated XML."""
    text = old.sub("", text)
    return Metadata(text).append([element]) if element else text


def _settings_element(new: dict[str, str]) -> str:
    names = [n for n in ORDER if n in new] + [n for n in new if n not in ORDER]
    attributes = " ".join(f'{n}="{new[n]}"' for n in names)
    return f'<gpeeks:settings xmlns:gpeeks="{NAMESPACE}" {attributes}/>'


def _notes_element(notes: str) -> str:
    escaped = (
        notes.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace("\r", "&#13;")
    )
    return f'<gpeeks:notes xmlns:gpeeks="{NAMESPACE}">{escaped}</gpeeks:notes>'


def _parse_arguments() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("route")
    parser.add_argument("--out", help="write a copy there and leave the route as it is")
    parser.add_argument("--start", help="planned start, ISO 8601 with UTC offset")
    parser.add_argument(
        "--daynight", choices=["on", "off"], help="show day and night (needs a start)"
    )
    parser.add_argument(
        "--cutoff",
        help="when the finish closes, ISO 8601 with UTC offset; none takes it out",
    )
    parser.add_argument(
        "--sport", choices=sorted(DEFAULTS), help="what the route is for"
    )
    parser.add_argument(
        "--power", type=float, help="average power while riding, in watts"
    )
    parser.add_argument(
        "--flatspeed", type=float, help="on foot: speed on flat, firm ground, in km/h"
    )
    parser.add_argument(
        "--climbrate",
        type=float,
        help="on foot: the most height gained in an hour, in metres",
    )
    parser.add_argument(
        "--pace",
        help="on foot: the time a kilometre takes on flat, firm ground, as M:SS; written as flatspeed",
    )
    parser.add_argument(
        "--speed",
        type=float,
        help="expected average while moving, in km/h: the power, or on foot the speed on the flat, is worked out",
    )
    parser.add_argument("--mass", type=float, help="rider, bike and luggage, in kg")
    parser.add_argument("--bike", choices=sorted(BIKES))
    parser.add_argument("--maxspeed", type=float, help="fastest downhill, in km/h")
    parser.add_argument(
        "--pause", type=float, help="minutes stopped per hour in motion"
    )
    parser.add_argument(
        "--fatigue",
        type=float,
        help="per cent of the power, on foot of the speed, lost per hour in motion",
    )
    parser.add_argument(
        "--offset",
        type=float,
        help="km/h added to the speed on every stretch; may be negative",
    )
    parser.add_argument(
        "--notes",
        help="the notes on the route as a whole, plain text; none takes them out",
    )
    return parser.parse_args()


def _check_arguments(args: argparse.Namespace) -> None:
    if args.power is not None and args.speed is not None:
        sys.exit("give --power or --speed, not both")
    if args.pace is not None:
        _convert_pace(args)
    if args.flatspeed is not None and args.speed is not None:
        sys.exit("give --flatspeed, --pace or --speed, not more than one")
    for name, least in (
        ("power", 1),
        ("speed", 1),
        ("flatspeed", 0.1),
        ("climbrate", 1),
        ("mass", 1),
        ("maxspeed", 1),
        ("pause", 0),
        ("fatigue", 0),
    ):
        value = getattr(args, name)
        if value is not None and value < least:
            sys.exit(f"--{name} must be at least {number(least)}")


def _convert_pace(args: argparse.Namespace) -> None:
    found = re.fullmatch(r"(\d+):([0-5]\d)", args.pace)
    seconds = int(found.group(1)) * 60 + int(found.group(2)) if found else 0
    if seconds <= 0:
        sys.exit("--pace is minutes and seconds for a kilometre, e.g. 5:30")
    if args.flatspeed is not None:
        sys.exit("give --flatspeed or --pace, not both")
    args.flatspeed = round(3600 / seconds, 3)


def _stored_settings(text: str) -> dict[str, str]:
    found = OWN.search(text)
    stored = (
        dict(re.findall(r'\b([A-Za-z]+)="([^"]*)"', found.group(0))) if found else {}
    )
    return {k: v for k, v in stored.items() if k != "gpeeks"}


def _apply_sport(
    args: argparse.Namespace, stored: dict[str, str], new: dict[str, str]
) -> str:
    # The sport: the one asked for, else the file's; a file that names none, or one GPeeks
    # does not know, is a route for a bike.
    before = stored.get("sport") if stored.get("sport") in DEFAULTS else "cycling"
    sport = args.sport or before
    for name in (
        ("power", "mass", "bike", "maxspeed")
        if sport != "cycling"
        else ("flatspeed", "climbrate")
    ):
        if getattr(args, name, None) is not None:
            sys.exit(
                f"--{name} is not a setting of {sport}: give --sport too, or leave it out"
            )
    if sport != before:
        # The numbers in the file are those of the other sport.
        for name in (
            "power",
            "mass",
            "bike",
            "maxspeed",
            "flatspeed",
            "climbrate",
            "pause",
            "fatigue",
            "offset",
        ):
            new.pop(name, None)
    if args.sport:
        new["sport"] = sport
    return sport


def _utc_timestamp(value: str, message: str) -> str:
    when = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if when.tzinfo is None:
        sys.exit(message)
    return when.replace(microsecond=0).isoformat().replace("+00:00", "Z")


def _apply_timing(args: argparse.Namespace, new: dict[str, str]) -> None:
    if args.start:
        new["start"] = _utc_timestamp(
            args.start, "--start needs a UTC offset, e.g. 2027-07-23T06:00:00+02:00"
        )
        new["daynight"] = "true"
    if args.cutoff == "none":
        new.pop("cutoff", None)
    elif args.cutoff:
        new["cutoff"] = _utc_timestamp(
            args.cutoff, "--cutoff needs a UTC offset, e.g. 2027-07-24T12:00:00+02:00"
        )
    if args.daynight:
        if args.daynight == "on" and "start" not in new:
            sys.exit("--daynight on needs a start: give --start")
        new["daynight"] = "true" if args.daynight == "on" else "false"


def _apply_values(args: argparse.Namespace, new: dict[str, str]) -> None:
    for name in (
        "power",
        "mass",
        "maxspeed",
        "flatspeed",
        "climbrate",
        "pause",
        "fatigue",
        "offset",
    ):
        if getattr(args, name) is not None:
            new[name] = number(getattr(args, name))
    if args.bike:
        new["bike"] = args.bike


def _ride_numbers(sport: str, new: dict[str, str]) -> tuple[Ride, list[str]]:
    ride: Ride = {"sport": sport}
    assumed: list[str] = []
    for name, fallback in DEFAULTS[sport].items():
        if name in new:
            ride[name] = new[name] if name == "bike" else float(new[name])
        else:
            ride[name] = fallback
            assumed.append(name)
    if sport == "cycling" and ride["bike"] not in BIKES:
        bikes = ", ".join(sorted(BIKES))
        sys.exit(f"unknown bike {ride['bike']!r} in the file; one of: {bikes}")
    return ride, assumed


def _route(points: list[tuple[float, float | None]], surface: list[str]) -> _Route:
    slopes, step = grades(points)
    stretches = list(zip(slopes, surface or ["unknown"] * len(slopes)))
    return _Route(stretches, step, points[-1][0])


def _fit_speed(
    wanted_speed: float, sport: str, ride: Ride, route: _Route
) -> tuple[str, float]:
    # What is looked for, and between which values.
    wanted, lo, hi = (
        ("power", 20.0, 1500.0) if sport == "cycling" else ("flatspeed", 0.5, 40.0)
    )

    def average(value: float) -> float:
        return (
            route.total
            / moving_seconds(route.stretches, route.step, dict(ride, **{wanted: value}))
            * 3.6
        )

    if average(hi) < wanted_speed:
        advice = (
            "raise --maxspeed or lower --fatigue"
            if sport == "cycling"
            else "raise --climbrate or lower --fatigue"
        )
        sys.exit(
            f"{wanted_speed:.1f} km/h is out of reach on this route with these settings "
            f"({average(hi):.1f} km/h at most): {advice}"
        )
    if average(lo) > wanted_speed:
        sys.exit(
            f"{wanted_speed:.1f} km/h is slower than the least this script looks at gives "
            f"on this route ({average(lo):.1f} km/h)"
        )
    for _ in range(50):
        mid = (lo + hi) / 2
        if average(mid) < wanted_speed:
            lo = mid
        else:
            hi = mid
    value = float(round(hi)) if sport == "cycling" else math.ceil(hi * 100) / 100
    return wanted, value


def _apply_speed(
    args: argparse.Namespace,
    sport: str,
    ride: Ride,
    route: _Route,
    new: dict[str, str],
) -> list[str]:
    if not route.stretches:
        sys.exit(
            "the track has no elevation data: nothing can be worked out from a speed"
        )
    wanted, value = _fit_speed(args.speed, sport, ride, route)
    ride[wanted] = value
    # A worked-out number only means something with the numbers it was worked out for: all are written.
    new["sport"] = sport
    for name in DEFAULTS[sport]:
        new[name] = ride[name] if name == "bike" else number(ride[name])
    return []


def _print_track(
    points: list[tuple[float, float | None]], surface: list[str], route: _Route
) -> None:
    if surface:
        print("surface   using saved matches")
    print(
        f"track     {route.total / 1000:.1f} km, {round(ascent(points)):d} m of climbing"
    )


def _print_settings(sport: str, ride: Ride, assumed: list[str]) -> None:
    parts = [f"sport {sport}"]
    for name in DEFAULTS[sport]:
        value = ride[name] if name == "bike" else number(ride[name])
        suffix = " (GPeeks default)" if name in assumed else ""
        parts.append(f"{name} {value}{suffix}")
    print("settings  " + ", ".join(parts))


def _print_estimate(sport: str, ride: Ride, route: _Route) -> None:
    seconds = moving_seconds(route.stretches, route.step, ride)
    pause = ride["pause"]
    print(
        f"estimate  {hours(seconds)} {MOVING[sport]}, {route.total / seconds * 3.6:.1f} km/h on average; "
        f"{hours(seconds * (1 + pause / 60))} with the breaks of the settings "
        "(stops at waypoints not counted)"
    )
    if sport == "cycling":
        print(f"          {ride['power'] / ride['mass']:.2f} W/kg at the start")
    else:
        print(f"          {pace(ride['flatspeed'])} on the flat at the start")


def _report(
    sport: str,
    ride: Ride,
    assumed: list[str],
    new: dict[str, str],
    route: _Route,
) -> None:
    _print_settings(sport, ride, assumed)
    if "start" in new:
        day_and_night = "on" if new.get("daynight") == "true" else "off"
        print(f"start     {new['start']}, day and night {day_and_night}")
    if "cutoff" in new:
        print(f"cutoff    {new['cutoff']} at the finish")
    if route.stretches:
        _print_estimate(sport, ride, route)
    else:
        print("estimate  none: the track has no elevation data")
    if assumed:
        names = ", ".join(assumed)
        print(
            f"note      not in the file: {names}. GPeeks uses what the app has set for these, which may differ from its defaults."
        )


def _notes_to_write(args: argparse.Namespace, text: str) -> tuple[str, str]:
    had = NOTES.search(text)
    before = unescape(had.group(2)) if had else ""
    notes = before if args.notes is None else "" if args.notes == "none" else args.notes
    if not notes.strip():
        notes = ""
    return before, notes


def _edited_text(
    metadata: Metadata,
    new: dict[str, str],
    stored: dict[str, str],
    notes: str,
    before: str,
) -> str:
    text = metadata.for_edit()
    if new != stored:
        text = put(text, _settings_element(new))
    if notes != before:
        text = put(text, _notes_element(notes) if notes else None, NOTES)
    return text


def main() -> None:
    """Run the command line: read the route, apply the given settings and notes, and write them."""
    args = _parse_arguments()
    _check_arguments(args)
    with Path(args.route).open(encoding="utf-8") as f:
        text = f.read()
    metadata = Metadata(text)
    points, surface = profile(text)
    if len(points) < MIN_TRACK_POINTS:
        sys.exit(f"no track in {args.route}")

    # What the file says now.
    stored = _stored_settings(text)
    new = dict(stored)
    sport = _apply_sport(args, stored, new)
    _apply_timing(args, new)
    _apply_values(args, new)
    # The numbers the estimate runs on: the file's, else GPeeks' defaults.
    ride, assumed = _ride_numbers(sport, new)
    route = _route(points, surface)
    _print_track(points, surface, route)
    if args.speed is not None:
        assumed = _apply_speed(args, sport, ride, route, new)
    _report(sport, ride, assumed, new, route)

    # The notes on the route: those of the file, or the ones given in their place.
    before, notes = _notes_to_write(args, text)
    if notes:
        print("notes     " + notes.replace("\n", "\n          "))
    if new == stored and notes == before:
        print("nothing to write")
        return
    out = args.out or args.route
    Metadata.save(out, _edited_text(metadata, new, stored, notes, before))
    written = " and the ".join(
        what
        for what, changed in (("settings", new != stored), ("notes", notes != before))
        if changed
    )
    print(f"wrote the {written} to {out}")


if __name__ == "__main__":
    main()
