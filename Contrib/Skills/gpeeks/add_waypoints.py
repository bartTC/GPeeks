#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""
Add waypoints to a GPX file the way GPeeks writes them.

Existing gpeeks:hidden elements may carry an opaque xml attribute (UTF-8 Base64 of the
original waypoint). Leave it intact: GPeeks uses it to restore foreign waypoint fields.

Usage: add_waypoints.py ROUTE.gpx WAYPOINTS.json [--out COPY.gpx]
                        [--profile hammerhead_karoo|generic|garmin_edge_1050]

The waypoints are written for the device the file names in the profile attribute of
gpeeks:settings, as GPeeks writes them on its next save: for hammerhead_karoo with the
Karoo's types and with cut-off and stop before the note, for any other profile with plain
types and the note alone. A file that names no device is written for the Karoo. --profile
writes for another device than the file's, and leaves the file's settings as they are.

WAYPOINTS.json is a list of objects:
  {"name": "Hotel Post", "kind": "lodging", "km": 282.0, "stop": 240}
  {"name": "CP1", "kind": "checkpoint", "lat": 47.26, "lon": 11.39,
   "cutoff": "2027-07-24T12:00:00+02:00", "note": "stamp at the bar"}
Give either km (distance along the track; the waypoint is put on the track there) or
lat and lon (kept as given). stop is in minutes. cutoff is ISO 8601 with a UTC offset.
"hidden": true keeps it off the map and the elevation profile in GPeeks, and off any device:
it stays in GPeeks' list, but is written as an element of GPeeks' own in <metadata>, not as a <wpt>.
"stage": true or false says whether a stage of GPeeks' table of stages ends there; without
it checkpoints, food, lodging, camping, ferries and transport end a stage and the other kinds do not. A hidden waypoint
ends no stage.

The waypoints are written into ROUTE.gpx itself; with --out into a copy, and ROUTE.gpx is
left alone. The track is not changed; the text of the file is kept and the <wpt> elements are
inserted before the first <trk> or <rte>, the hidden waypoints into the <extensions> of
<metadata>. Only the standard library is used.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import datetime
from pathlib import Path
from runpy import run_path
from typing import TypedDict
from xml.sax.saxutils import escape

# In isolated mode (-I) Python excludes the script directory from imports.
settings = run_path(str(Path(__file__).with_name("set_settings.py")))
Metadata = settings["Metadata"]
haversine = settings["haversine"]

NAMESPACE = "urn:gpeeks:gpx:1"
KINDS = [
    "food",
    "water",
    "shop",
    "toilet",
    "lodging",
    "shelter",
    "turnaround",
    "camping",
    "checkpoint",
    "summit",
    "danger",
    "parking",
    "ferry",
    "transport",
    "fuel",
    "other",
]
KAROO = {
    "food": "Food",
    "shop": "Food",
    "fuel": "Food",
    "water": "Water",
    "lodging": "Lodging",
    "shelter": "Generic",
    "turnaround": "Generic",
    "camping": "Camping",
    "summit": "Summit",
    "danger": "Danger",
    "parking": "Parking",
    "toilet": "Generic",
    "checkpoint": "Generic",
    "ferry": "Generic",
    "transport": "Generic",
    "other": "Generic",
}
PLAIN = {
    "food": "Food",
    "water": "Water",
    "shop": "Convenience Store",
    "toilet": "Restroom",
    "lodging": "Lodging",
    "shelter": "Shelter",
    "turnaround": "Turnaround",
    "camping": "Campground",
    "checkpoint": "Control",
    "summit": "Summit",
    "danger": "Danger",
    "parking": "Parking",
    "ferry": "Ferry",
    "transport": "Ground Transportation",
    "fuel": "Gas Station",
    "other": "Generic",
}
PROFILES = {
    "hammerhead_karoo": "karoo",
    "generic": "plain",
    "garmin_edge_1050": "plain",
}
DAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
DOT = " · "
METRES_PER_KM = 1000
MINUTES_PER_HOUR = 60
# A track with fewer points has no length to put a waypoint on.
MIN_TRACK_POINTS = 2
# Distance from the track above which a waypoint gets a note.
OFF_TRACK_METRES = 100
FAR_OFF_TRACK_METRES = 1000
Point = tuple[float, float]


class WayPoint(TypedDict, total=False):
    """One object of the waypoints JSON file; only the keys the object has are present."""

    name: str
    kind: str
    km: float
    lat: float
    lon: float
    cutoff: str
    stop: float
    note: str
    hidden: bool
    stage: bool


def attribute(value: str) -> str:
    """Return the value escaped for a double-quoted attribute."""
    # A line break written as it is would be read back as a space.
    return escape(value, {'"': "&quot;", "\n": "&#10;", "\r": "&#13;", "\t": "&#9;"})


def times(wp: WayPoint) -> tuple[str | None, datetime | None, int]:
    """Return the cut-off as text and as a time, and the stop in minutes."""
    cutoff = wp.get("cutoff")
    when: datetime | None = None
    if cutoff:
        when = datetime.fromisoformat(cutoff.replace("Z", "+00:00"))
        if when.tzinfo is None:
            sys.exit(f"cutoff needs a UTC offset: {cutoff}")
        cutoff = when.replace(microsecond=0).isoformat().replace("+00:00", "Z")
    return cutoff, when, round(wp.get("stop") or 0)


def gpeeks_attributes(
    wp: WayPoint, cutoff: str | None, stop: int, distance: float | None
) -> str:
    """Return the cut-off, stop, distance and stage attributes, each with a leading space."""
    own = ""
    if cutoff:
        own += f' cutoff="{cutoff}"'
    if stop > 0:
        own += f' stop="{stop}"'
    if distance is not None:
        own += f' distance="{distance:.2f}"'
    if isinstance(wp.get("stage"), bool):
        stage = "true" if wp["stage"] else "false"
        own += f' stage="{stage}"'
    return own


def hidden_element(wp: WayPoint, lat: float, lon: float, distance: float | None) -> str:
    """Return a hidden waypoint: no <wpt>, which a device would show, but one element with all of it in attributes."""
    cutoff, _, stop = times(wp)
    kind = wp.get("kind", "other")
    own = f'<gpeeks:hidden xmlns:gpeeks="{NAMESPACE}" lat="{lat:.6f}" lon="{lon:.6f}" name="{attribute(wp["name"])}"'
    if wp.get("note"):
        own += f' desc="{attribute(wp["note"])}"'
    own += f' kind="{kind}"'
    return own + gpeeks_attributes(wp, cutoff, stop, distance) + "/>"


def target_of(text: str, asked: str | None) -> str:
    """Which names to write: those asked for, else those of the device the file names."""
    if asked:
        return PROFILES[asked]
    own = settings["OWN"].search(text)
    named = re.search(r'\bprofile="([^"]*)"', own.group(0)) if own else None
    if not named:
        return "karoo"
    # A profile this script does not know is of a later GPeeks, which reads plain names.
    return PROFILES.get(named.group(1), "plain")


def stop_text(minutes: int) -> str:
    """Return a stop as minutes below an hour, else as hours and minutes."""
    if minutes < MINUTES_PER_HOUR:
        return f"{minutes} min"
    return f"{minutes // MINUTES_PER_HOUR}:{minutes % MINUTES_PER_HOUR:02d} h"


def timing_text(when: datetime | None, stop: int) -> str:
    """Return the cut-off and the stop as the line the Karoo shows in the description."""
    parts = []
    if when is not None:
        parts.append(f"by {DAYS[when.weekday()]} {when:%H:%M}")
    if stop > 0:
        parts.append(f"Stop {stop_text(stop)}")
    return DOT.join(parts)


def cutoff_comment(cutoff: str | None, stop: int) -> str:
    """Return the cut-off and the stop as the text of <cmt>."""
    comment = []
    if cutoff:
        comment.append("Cut-off " + cutoff)
    if stop > 0:
        comment.append(f"Stop {stop} min")
    return "; ".join(comment)


def element(
    wp: WayPoint, lat: float, lon: float, target: str, distance: float | None
) -> str:
    """Return the <wpt> of a waypoint that devices show, with GPeeks' own copy in its extensions."""
    kind = wp.get("kind", "other")
    cutoff, when, stop = times(wp)
    timing = timing_text(when, stop) if target == "karoo" else ""

    lines = [
        f'<wpt lat="{lat:.6f}" lon="{lon:.6f}">',
        f"    <name>{escape(wp['name'])}</name>",
    ]
    comment = cutoff_comment(cutoff, stop)
    if comment:
        lines.append(f"    <cmt>{comment}</cmt>")
    description = "\n".join(filter(None, [timing, wp.get("note")]))
    if description:
        lines.append(f"    <desc>{escape(description)}</desc>")
    symbol = (KAROO if target == "karoo" else PLAIN)[kind]
    lines.append(f"    <sym>{symbol}</sym>")
    lines.append(f"    <type>{symbol}</type>")
    own = (
        f'<gpeeks:waypoint xmlns:gpeeks="{NAMESPACE}" kind="{kind}" name="{attribute(wp["name"])}"'
        + gpeeks_attributes(wp, cutoff, stop, distance)
        + f' desc="{attribute(wp.get("note") or "")}"'
    )
    lines += [
        "    <extensions>",
        "      " + own + "/>",
        "    </extensions>",
        "  </wpt>",
    ]
    return "\n".join(lines)


def check_waypoint(wp: WayPoint) -> None:
    """Exit with a message when GPeeks cannot write a waypoint of the JSON file."""
    if not wp.get("name"):
        sys.exit(f"a waypoint has no name: {wp!r}")
    if wp.get("kind", "other") not in KINDS:
        sys.exit(f"unknown kind {wp.get('kind')!r}; one of: {', '.join(KINDS)}")
    if not isinstance(wp.get("hidden", False), bool):
        sys.exit(f"{wp['name']}: hidden is true or false")
    if not isinstance(wp.get("stage", False), bool):
        sys.exit(f"{wp['name']}: stage is true or false")


def locate(
    wp: WayPoint, along: list[float], points: list[Point]
) -> tuple[float, float, int, float]:
    """Return latitude, longitude, track index and distance from the track in metres."""
    if "km" in wp:
        metres = wp["km"] * METRES_PER_KM
        if not 0 <= metres <= along[-1] + 1:
            sys.exit(
                f"{wp['name']}: km {wp['km']:.1f} is not on the track "
                f"({along[-1] / METRES_PER_KM:.1f} km long)"
            )
        index = min(range(len(along)), key=lambda i: abs(along[i] - metres))
        lat, lon = points[index]
        return lat, lon, index, 0.0
    if "lat" in wp and "lon" in wp:
        lat, lon = float(wp["lat"]), float(wp["lon"])
        index = min(range(len(points)), key=lambda i: haversine(points[i], (lat, lon)))
        return lat, lon, index, haversine(points[index], (lat, lon))
    sys.exit(f"{wp['name']}: give km, or lat and lon")


def off_track_note(off: float) -> str:
    """Return the note printed for a waypoint that lies off the track."""
    if off > FAR_OFF_TRACK_METRES:
        return "  MORE THAN 1 km OFF THE TRACK: GPeeks lists it without a distance"
    if off > OFF_TRACK_METRES:
        return f"  {int(off)} m off the track"
    return ""


def main() -> None:
    """Add the waypoints from the command line to the route file."""
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("route")
    parser.add_argument("waypoints")
    parser.add_argument("--out", help="write a copy there and leave the route as it is")
    parser.add_argument(
        "--profile",
        choices=list(PROFILES),
        help="write for this device, not for the one the file names",
    )
    args = parser.parse_args()

    with Path(args.route).open(encoding="utf-8") as f:
        text = f.read()
    target = target_of(text, args.profile)
    metadata = Metadata(text)
    with Path(args.waypoints).open(encoding="utf-8") as f:
        wanted = json.load(f)
    measured, _ = settings["measured_track"](text)
    points = [place[:2] for _, place in measured]
    if len(points) < MIN_TRACK_POINTS:
        sys.exit(f"no track in {args.route}")
    along = [metres for metres, _ in measured]

    blocks, hidden = [], []
    for wp in wanted:
        check_waypoint(wp)
        lat, lon, index, off = locate(wp, along, points)
        note = off_track_note(off)
        distance = along[index] if "km" in wp else None
        if wp.get("hidden") is True:
            note += "  hidden"
            hidden.append(hidden_element(wp, lat, lon, distance))
        else:
            blocks.append("  " + element(wp, lat, lon, target, distance) + "\n")
        name = wp["name"][:34]
        print(f"{name:<34} km {along[index] / METRES_PER_KM:7.1f}{note}")

    text = metadata.for_edit(
        selected=any("km" in wp for wp in wanted),
        min_writer=3
        if any(wp.get("kind") in ("shelter", "turnaround") for wp in wanted)
        else 1,
    )
    if hidden:
        text = Metadata(text).append(hidden)
    anchor = re.search(r"[ \t]*<(trk|rte)\b", text)
    at = anchor.start() if anchor else text.rfind("</gpx")
    if at < 0:
        sys.exit("not a GPX document")
    out = args.out or args.route
    Metadata.save(out, text[:at] + "".join(blocks) + text[at:])
    print(f"wrote {len(blocks) + len(hidden)} waypoints to {out}")


if __name__ == "__main__":
    main()
