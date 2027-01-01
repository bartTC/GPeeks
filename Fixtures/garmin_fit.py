"""Convert a timed GPeeks cycling plan into a Garmin FIT course."""

import argparse
import itertools
import math
import struct
import sys
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path
from typing import BinaryIO, NamedTuple

GPX = "{http://www.topografix.com/GPX/1/1}"
OWN = "{urn:gpeeks:gpx:1}"
MIN_TRACK_POINTS = 2
# FIT reserves the largest uint32 value as invalid, so durations stay below it.
FIT_UINT32_INVALID = 0xFFFFFFFF
# The distance attribute of a waypoint is written in metres with two decimals.
SELECTED_DISTANCE_TOLERANCE_METRES = 0.005
VISIT_POSITION_TOLERANCE_METRES = 0.1

# Connect exports Lodging as 93. A ferry uses transport, and a type without
# a known equivalent keeps its name and becomes a generic course point.
TYPES = {
    "summit": 1,
    "water": 3,
    "food": 4,
    "danger": 5,
    "turnaround": 23,
    "u-turn": 23,
    "camping": 27,
    "campground": 27,
    "checkpoint": 35,
    "control": 35,
    "shelter": 36,
    "toilet": 39,
    "restroom": 39,
    "shop": 48,
    "convenience store": 48,
    "transport": 51,
    "ground transportation": 51,
    "ferry": 51,
    "lodging": 93,
}


class CoursePoint(NamedTuple):
    """A waypoint placed on a track record, as written to the course file."""

    name: str
    kind: int
    xy: tuple[float, float]
    timers: dict[int, int]


def fit_crc(data: bytes | bytearray) -> bytes:
    """Return the FIT CRC-16 of data as two little-endian bytes."""
    value = 0
    for byte in data:
        value ^= byte
        for _ in range(8):
            value = value >> 1 ^ (0xA001 if value & 1 else 0)
    return struct.pack("<H", value)


def fit_definition(local: int, message: int, *fields: tuple[int, ...]) -> bytes:
    """Return the definition message that describes local message type local."""
    return struct.pack("<BBBHB", 0x40 | local, 0, 0, message, len(fields)) + b"".join(
        map(bytes, fields)
    )


def semicircles(degrees: float) -> int:
    """Convert degrees to FIT semicircles."""
    return round(degrees * 2**31 / 180)


def fit_timestamp(began: str) -> int:
    """Return the FIT timestamp of an ISO 8601 time with a UTC offset."""
    # FIT counts seconds from 1989-12-31 UTC.
    date = datetime.fromisoformat(began)
    if date.tzinfo is None:
        msg = f"Missing UTC offset in {began}"
        raise ValueError(msg)
    return int(date.timestamp()) - 631_065_600


def fit_file(data: bytes | bytearray) -> bytes:
    """Wrap data in a FIT file with a header and a trailing CRC."""
    header = struct.pack("<BBHI4s", 14, 0x20, 2132, len(data), b".FIT")
    whole = header + fit_crc(header) + data
    return whole + fit_crc(whole)


def coordinate(point: ET.Element) -> tuple[float, float]:
    """Return the latitude and longitude of a GPX point."""
    return float(point.attrib["lat"]), float(point.attrib["lon"])


def metres(a: tuple[float, float], b: tuple[float, float]) -> float:
    """Return the great-circle distance in metres between two latitude-longitude pairs."""
    lat, lon = map(math.radians, a)
    other_lat, other_lon = map(math.radians, b)
    h = (
        math.sin((other_lat - lat) / 2) ** 2
        + math.cos(lat) * math.cos(other_lat) * math.sin((other_lon - lon) / 2) ** 2
    )
    return 2 * 6_371_000 * math.asin(min(1, math.sqrt(h)))


def deadline(value: str, start: int) -> int:
    """Return the milliseconds from the course start to the cut-off time value."""
    duration = (fit_timestamp(value) - start) * 1000
    if not 0 <= duration < FIT_UINT32_INVALID:
        msg = f"Cut-off outside the FIT course duration range: {value}"
        raise ValueError(msg)
    return duration


def course(source: Path | BinaryIO) -> bytes:
    """Use the track timestamps for pacing and the GPeeks start for absolute deadlines."""
    # The plans are the repository's own GPX, read with the standard library
    # because these scripts run with python3 -I and no third-party packages.
    root = ET.parse(source).getroot()  # noqa: S314
    settings = _cycling_settings(root)
    track = _single_track(root)
    title = (
        root.findtext(f"{GPX}trk/{GPX}name")
        or root.findtext(f"{GPX}metadata/{GPX}name")
        or "Course"
    )
    coords, distances = _track_geometry(track)
    start = fit_timestamp(settings.attrib["start"])
    stamps = _track_stamps(track, start)
    visits = _visits_by_track_index(root, coords, distances, start)

    data = bytearray(_file_id_and_course(title, settings, start))
    data += _session_and_lap(start, stamps[-1], coords, distances)
    data += _track_records(track, coords, distances, stamps, visits)
    data += struct.pack("<BIBB", 3, stamps[-1], 0, 9)
    return fit_file(data)


def _cycling_settings(root: ET.Element) -> ET.Element:
    settings = root.find(f"{GPX}metadata/{GPX}extensions/{OWN}settings")
    if (
        settings is None
        or not settings.get("start")
        or settings.get("sport", "cycling") != "cycling"
    ):
        msg = "A GPeeks cycling plan with a start time is required"
        raise ValueError(msg)
    return settings


def _single_track(root: ET.Element) -> list[ET.Element]:
    segments = root.findall(f"{GPX}trk/{GPX}trkseg")
    if len(segments) != 1:
        msg = "Expected one continuous track"
        raise ValueError(msg)
    track = segments[0].findall(GPX + "trkpt")
    if len(track) < MIN_TRACK_POINTS:
        msg = "At least two track points are required"
        raise ValueError(msg)
    return track


def _track_geometry(
    track: list[ET.Element],
) -> tuple[list[tuple[float, float]], list[float]]:
    coords = list(map(coordinate, track))
    distances = [0.0]
    for a, b in itertools.pairwise(coords):
        distances.append(distances[-1] + metres(a, b))
    return coords, distances


def _track_stamps(track: list[ET.Element], start: int) -> list[int]:
    times = [point.findtext(GPX + "time", "") for point in track]
    if not all(times):
        msg = "Each track point needs a timestamp for the reference pace"
        raise ValueError(msg)
    first = fit_timestamp(times[0])
    stamps = [start + fit_timestamp(t) - first for t in times]
    if any(b <= a for a, b in itertools.pairwise(stamps)):
        msg = "Track timestamps must increase by at least one second"
        raise ValueError(msg)
    return stamps


def _visits_by_track_index(
    root: ET.Element,
    coords: list[tuple[float, float]],
    distances: list[float],
    start: int,
) -> dict[int, list[CoursePoint]]:
    # Several markers can share a track record. Keep their GPX coordinates
    # even when the device uses the record's distance for navigation.
    visits: dict[int, list[CoursePoint]] = {}
    for point in root.findall(GPX + "wpt"):
        own = point.find(f"{GPX}extensions/{OWN}waypoint")
        attrs = own.attrib if own is not None else {}
        if attrs.get("hidden") == "true":
            continue
        xy = coordinate(point)
        index = _track_index(attrs, xy, coords, distances)
        visits.setdefault(index, []).append(_course_point(point, attrs, xy, start))
    return visits


def _track_index(
    attrs: dict[str, str],
    xy: tuple[float, float],
    coords: list[tuple[float, float]],
    distances: list[float],
) -> int:
    if "distance" not in attrs:
        return min(range(len(coords)), key=lambda i: metres(coords[i], xy))
    selected = float(attrs["distance"])
    index = min(range(len(distances)), key=lambda i: abs(distances[i] - selected))
    if (
        abs(distances[index] - selected) > SELECTED_DISTANCE_TOLERANCE_METRES
        or metres(coords[index], xy) > VISIT_POSITION_TOLERANCE_METRES
    ):
        msg = "Selected visit must match a track record"
        raise ValueError(msg)
    return index


def _course_point(
    point: ET.Element, attrs: dict[str, str], xy: tuple[float, float], start: int
) -> CoursePoint:
    name = point.findtext(GPX + "name", "").removesuffix(attrs.get("label", ""))
    kind = (
        attrs.get("kind")
        or point.findtext(GPX + "sym")
        or point.findtext(GPX + "type")
        or "generic"
    )
    timers: dict[int, int] = {}
    # Connect stores course point cut-offs and breaks in milliseconds.
    if "cutoff" in attrs:
        timers[13] = deadline(attrs["cutoff"], start)
    if "stop" in attrs:
        timers[15] = int(attrs["stop"]) * 60_000
    return CoursePoint(name, TYPES.get(kind.lower(), 0), xy, timers)


def _file_id_and_course(title: str, settings: ET.Element, start: int) -> bytes:
    # File ID, cycling course, one lap. The automatic finish uses Course field 9.
    data = bytearray(
        fit_definition(
            0, 0, (0, 1, 0), (1, 2, 0x84), (2, 2, 0x84), (3, 4, 0x8C), (4, 4, 0x86)
        )
    )
    data += struct.pack("<BBHHII", 0, 6, 255, 1, 1, start)
    title_bytes = title.encode() + b"\0"
    finish = settings.get("cutoff")
    data += fit_definition(
        1,
        31,
        (5, len(title_bytes), 7),
        (4, 1, 0),
        (7, 1, 0),
        *([(9, 4, 0x86)] if finish else []),
    )
    data += b"\x01" + title_bytes + bytes([2, 7])
    if finish:
        data += struct.pack("<I", deadline(finish, start))
    return bytes(data)


def _session_and_lap(
    start: int, end: int, coords: list[tuple[float, float]], distances: list[float]
) -> bytes:
    duration = (end - start) * 1000
    data = fit_definition(
        2,
        19,
        (2, 4, 0x86),
        (253, 4, 0x86),
        (3, 4, 0x85),
        (4, 4, 0x85),
        (5, 4, 0x85),
        (6, 4, 0x85),
        (7, 4, 0x86),
        (8, 4, 0x86),
        (9, 4, 0x86),
        (254, 2, 0x84),
    )
    data += struct.pack(
        "<BIIiiiiIIIH",
        2,
        start,
        end,
        *map(semicircles, coords[0] + coords[-1]),
        duration,
        duration,
        round(distances[-1] * 100),
        0,
    )
    data += fit_definition(3, 21, (253, 4, 0x86), (0, 1, 0), (1, 1, 0))
    data += struct.pack("<BIBB", 3, start, 0, 0)
    return data


def _track_records(
    track: list[ET.Element],
    coords: list[tuple[float, float]],
    distances: list[float],
    stamps: list[int],
    visits: dict[int, list[CoursePoint]],
) -> bytes:
    data = bytearray(
        fit_definition(
            4,
            20,
            (0, 4, 0x85),
            (1, 4, 0x85),
            (253, 4, 0x86),
            (2, 2, 0x84),
            (5, 4, 0x86),
        )
    )
    number = 0
    for i, point in enumerate(track):
        height = point.findtext(GPX + "ele")
        altitude = 0xFFFF if height is None else round((float(height) + 500) * 5)
        cm = round(distances[i] * 100)
        # Connect exports course points before the record with the same timestamp.
        for visit in visits.get(i, []):
            data += _course_point_record(number, stamps[i], visit, cm)
            number += 1
        data += struct.pack(
            "<BiiIHI", 4, *map(semicircles, coords[i]), stamps[i], altitude, cm
        )
    return bytes(data)


def _course_point_record(number: int, stamp: int, visit: CoursePoint, cm: int) -> bytes:
    text = visit.name.encode() + b"\0"
    header = fit_definition(
        5,
        32,
        (254, 2, 0x84),
        (1, 4, 0x86),
        (5, 1, 0),
        (2, 4, 0x85),
        (3, 4, 0x85),
        (4, 4, 0x86),
        (6, len(text), 7),
        *((field, 4, 0x86) for field in visit.timers),
    )
    body = (
        struct.pack(
            "<BHIBiiI", 5, number, stamp, visit.kind, *map(semicircles, visit.xy), cm
        )
        + text
    )
    timer_values = b"".join(struct.pack("<I", value) for value in visit.timers.values())
    return header + body + timer_values


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="?", type=Path)
    parser.add_argument("output", nargs="?", type=Path)
    args = parser.parse_args()
    if args.output and args.output.suffix.lower() != ".fit":
        parser.error("Choose a .fit destination")
    try:
        result = course(args.source or sys.stdin.buffer)
        if args.output:
            args.output.write_bytes(result)
        else:
            sys.stdout.buffer.write(result)
    except (ValueError, OSError, ET.ParseError, struct.error) as error:
        parser.error(str(error))
