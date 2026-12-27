"""Convert a timed GPeeks cycling plan into a Garmin FIT course."""

import argparse
import math
import struct
import sys
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path

GPX = "{http://www.topografix.com/GPX/1/1}"
OWN = "{urn:gpeeks:gpx:1}"

# Connect exports Lodging as 93. A ferry uses transport, and a type without
# a known equivalent keeps its name and becomes a generic course point.
TYPES = {
    "summit": 1, "water": 3, "food": 4, "danger": 5, "camping": 27, "campground": 27,
    "checkpoint": 35, "control": 35, "toilet": 39, "restroom": 39, "shop": 48,
    "convenience store": 48, "transport": 51, "ground transportation": 51,
    "ferry": 51, "lodging": 93,
}


def fit_crc(data):
    value = 0
    for byte in data:
        value ^= byte
        for _ in range(8):
            value = value >> 1 ^ (0xA001 if value & 1 else 0)
    return struct.pack("<H", value)


def fit_definition(local, message, *fields):
    return struct.pack("<BBBHB", 0x40 | local, 0, 0, message, len(fields)) + b"".join(map(bytes, fields))


def semicircles(degrees):
    return round(degrees * 2**31 / 180)


def fit_timestamp(began):
    # FIT counts seconds from 1989-12-31 UTC.
    date = datetime.fromisoformat(began.replace("Z", "+00:00"))
    if date.tzinfo is None:
        raise ValueError(f"Missing UTC offset in {began}")
    return int(date.timestamp()) - 631_065_600


def fit_file(data):
    header = struct.pack("<BBHI4s", 14, 0x20, 2132, len(data), b".FIT")
    whole = header + fit_crc(header) + data
    return whole + fit_crc(whole)


def coordinate(point):
    return float(point.attrib["lat"]), float(point.attrib["lon"])


def metres(a, b):
    lat, lon = map(math.radians, a)
    other_lat, other_lon = map(math.radians, b)
    h = (math.sin((other_lat - lat) / 2) ** 2
         + math.cos(lat) * math.cos(other_lat) * math.sin((other_lon - lon) / 2) ** 2)
    return 2 * 6_371_000 * math.asin(min(1, math.sqrt(h)))


def deadline(value, start):
    duration = (fit_timestamp(value) - start) * 1000
    if not 0 <= duration < 0xFFFFFFFF:
        raise ValueError(f"Cut-off outside the FIT course duration range: {value}")
    return duration


def course(source):
    """Use the track timestamps for pacing and the GPeeks start for absolute deadlines."""
    root = ET.parse(source).getroot()
    settings = root.find(f"{GPX}metadata/{GPX}extensions/{OWN}settings")
    if settings is None or not settings.get("start") or settings.get("sport", "cycling") != "cycling":
        raise ValueError("A GPeeks cycling plan with a start time is required")
    segments = root.findall(f"{GPX}trk/{GPX}trkseg")
    if len(segments) != 1:
        raise ValueError("Expected one continuous track")
    track = segments[0].findall(GPX + "trkpt")
    if len(track) < 2:
        raise ValueError("At least two track points are required")
    title = root.findtext(f"{GPX}trk/{GPX}name") or root.findtext(f"{GPX}metadata/{GPX}name") or "Course"
    coords = list(map(coordinate, track))
    distances = [0.0]
    for a, b in zip(coords, coords[1:]):
        distances.append(distances[-1] + metres(a, b))

    start = fit_timestamp(settings.attrib["start"])
    times = [point.findtext(GPX + "time") for point in track]
    if not all(times):
        raise ValueError("Each track point needs a timestamp for the reference pace")
    first = fit_timestamp(times[0])
    stamps = [start + fit_timestamp(t) - first for t in times]
    if any(b <= a for a, b in zip(stamps, stamps[1:])):
        raise ValueError("Track timestamps must increase by at least one second")

    # Several markers can share a track record. Keep their GPX coordinates
    # even when the device uses the record's distance for navigation.
    visits = {}
    for point in root.findall(GPX + "wpt"):
        own = point.find(f"{GPX}extensions/{OWN}waypoint")
        attrs = own.attrib if own is not None else {}
        if attrs.get("hidden") == "true":
            continue
        xy = coordinate(point)
        if "distance" in attrs:
            selected = float(attrs["distance"])
            index = min(range(len(track)), key=lambda i: abs(distances[i] - selected))
            if abs(distances[index] - selected) > 0.005 or metres(coords[index], xy) > 0.1:
                raise ValueError("Selected visit must match a track record")
        else:
            index = min(range(len(track)), key=lambda i: metres(coords[i], xy))
        name = point.findtext(GPX + "name", "").removesuffix(attrs.get("label", ""))
        kind = attrs.get("kind") or point.findtext(GPX + "sym") or point.findtext(GPX + "type") or "generic"
        timers = {}
        # Connect stores course point cut-offs and breaks in milliseconds.
        if "cutoff" in attrs:
            timers[13] = deadline(attrs["cutoff"], start)
        if "stop" in attrs:
            timers[15] = int(attrs["stop"]) * 60_000
        visits.setdefault(index, []).append((name, TYPES.get(kind.lower(), 0), xy, timers))

    # File ID, cycling course, one lap. The automatic finish uses Course field 9.
    data = bytearray(fit_definition(0, 0, (0, 1, 0), (1, 2, 0x84), (2, 2, 0x84), (3, 4, 0x8C), (4, 4, 0x86)))
    data += struct.pack("<BBHHII", 0, 6, 255, 1, 1, start)
    title_bytes = title.encode() + b"\0"
    finish = settings.get("cutoff")
    data += fit_definition(1, 31, (5, len(title_bytes), 7), (4, 1, 0), (7, 1, 0), *([(9, 4, 0x86)] if finish else []))
    data += b"\x01" + title_bytes + bytes([2, 7])
    if finish:
        data += struct.pack("<I", deadline(finish, start))
    duration = (stamps[-1] - start) * 1000
    data += fit_definition(2, 19, (2, 4, 0x86), (253, 4, 0x86), (3, 4, 0x85), (4, 4, 0x85),
                           (5, 4, 0x85), (6, 4, 0x85), (7, 4, 0x86), (8, 4, 0x86), (9, 4, 0x86), (254, 2, 0x84))
    data += struct.pack("<BIIiiiiIIIH", 2, start, stamps[-1], *map(semicircles, coords[0] + coords[-1]),
                        duration, duration, round(distances[-1] * 100), 0)
    data += fit_definition(3, 21, (253, 4, 0x86), (0, 1, 0), (1, 1, 0))
    data += struct.pack("<BIBB", 3, start, 0, 0)
    data += fit_definition(4, 20, (0, 4, 0x85), (1, 4, 0x85), (253, 4, 0x86), (2, 2, 0x84), (5, 4, 0x86))
    number = 0
    for i, point in enumerate(track):
        height = point.findtext(GPX + "ele")
        altitude = 0xFFFF if height is None else round((float(height) + 500) * 5)
        cm = round(distances[i] * 100)
        # Connect exports course points before the record with the same timestamp.
        for name, kind, xy, timers in visits.get(i, []):
            text = name.encode() + b"\0"
            data += fit_definition(5, 32, (254, 2, 0x84), (1, 4, 0x86), (5, 1, 0), (2, 4, 0x85),
                                   (3, 4, 0x85), (4, 4, 0x86), (6, len(text), 7),
                                   *((field, 4, 0x86) for field in timers))
            data += struct.pack("<BHIBiiI", 5, number, stamps[i], kind, *map(semicircles, xy), cm) + text
            for value in timers.values():
                data += struct.pack("<I", value)
            number += 1
        data += struct.pack("<BiiIHI", 4, *map(semicircles, coords[i]), stamps[i], altitude, cm)
    data += struct.pack("<BIBB", 3, stamps[-1], 0, 9)
    return fit_file(data)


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
