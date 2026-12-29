#!/usr/bin/env python3
"""
Writes Fixtures/large/monster.gpx, a route far longer than anyone plans in one piece.

    just gpx large

For trying by hand how GPeeks copes with a large file: 3,262 km and 130,498 points from
Geraardsbergen to Istanbul, starting with 15 laps of the same 20 km loop with one climb of
500 m, then hills and, from about km 1,700, high mountains; 228 waypoints after the laps,
checkpoints with cut-offs among them. The random noise has a fixed seed, so the file is the
same every time. It is not in git, and the tests and `just mac smoke` leave it out.
"""

import math
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path

rng = random.Random(7)  # noqa: S311 seeded for a reproducible fixture, not for security
R = 6371000.0
STEP = 25.0
WAYPOINT_STEP_KM = 13
# Shares of one lap where the 500 m climb ends and the descent ends.
CLIMB_END_FRACTION = 0.3
DESCENT_END_FRACTION = 0.45
# Metres along the route where the high mountains start and end.
HIGH_MOUNTAINS_START = 1400e3
HIGH_MOUNTAINS_END = 2300e3
EXTRA_STOP_CHANCE = 0.5
type LatLon = tuple[float, float]


def move(lat: float, lon: float, bearing: float, d: float) -> LatLon:
    """Return the point that lies d metres from (lat, lon) along the bearing in degrees."""
    p1, l1, b = math.radians(lat), math.radians(lon), math.radians(bearing)
    p2 = math.asin(
        math.sin(p1) * math.cos(d / R) + math.cos(p1) * math.sin(d / R) * math.cos(b)
    )
    l2 = l1 + math.atan2(
        math.sin(b) * math.sin(d / R) * math.cos(p1),
        math.cos(d / R) - math.sin(p1) * math.sin(p2),
    )
    return math.degrees(p2), math.degrees(l2)


def bearing(a: LatLon, b: LatLon) -> float:
    """Return the initial bearing in degrees from point a to point b."""
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    dl = math.radians(b[1] - a[1])
    return math.degrees(
        math.atan2(
            math.sin(dl) * math.cos(p2),
            math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl),
        )
    )


def dist(a: LatLon, b: LatLon) -> float:
    """Return the great-circle distance in metres between points a and b."""
    p1, p2 = math.radians(a[0]), math.radians(b[0])
    h = (
        math.sin((p2 - p1) / 2) ** 2
        + math.cos(p1) * math.cos(p2) * math.sin(math.radians(b[1] - a[1]) / 2) ** 2
    )
    return 2 * R * math.asin(math.sqrt(h))


pts = []  # (lat, lon, ele)
start = (50.77, 3.88)
# 15 laps of a 20 km loop with one 500 m climb, the same coordinates each lap
radius = 20000 / (2 * math.pi)
centre = move(*start, 90, radius)
n = int(20000 / STEP)
for _lap in range(15):
    for i in range(n):
        a = 2 * math.pi * i / n
        lat, lon = move(*centre, 270 + math.degrees(a), radius)
        f = i / n
        if f < CLIMB_END_FRACTION:
            ele = 120 + 500 * (f / CLIMB_END_FRACTION)  # 6 km climb
        elif f < DESCENT_END_FRACTION:
            ele = 620 - 500 * ((f - CLIMB_END_FRACTION) / 0.15)  # 3 km descent
        else:
            ele = 120 + 15 * math.sin(f * 40)
        pts.append((lat, lon, ele))
# the long way to Thessaloniki
target = (41.01, 28.98)  # Istanbul
here = pts[-1][:2] if pts else start
d = 0.0
while dist(here, target) > 2 * STEP:
    b = bearing(here, target) + 55 * math.sin(d / 41000) + 25 * math.sin(d / 6800)
    here = move(*here, b, STEP)
    d += STEP
    ele = (
        380
        + 35 * math.sin(d / 2900)
        + 140 * math.sin(d / 8100)
        + 320 * math.sin(d / 23000 + 1)
        + 520 * math.sin(d / 61000 + 2)
    )
    if HIGH_MOUNTAINS_START < d < HIGH_MOUNTAINS_END:  # high mountains
        ele += (
            1500
            * math.sin(math.pi * (d - HIGH_MOUNTAINS_START) / 900e3) ** 2
            * (0.6 + 0.4 * math.sin(d / 9000))
        )
    blend = min(1.0, d / 8000)  # out of the loop's valley without a wall
    ele = 120 + (ele - 120) * blend
    pts.append((here[0], here[1], max(2.0, ele) + rng.uniform(-1.5, 1.5)))

cum = [0.0]
for i in range(1, len(pts)):
    cum.append(cum[-1] + dist(pts[i - 1][:2], pts[i][:2]))
total = cum[-1]

kinds = [
    "water",
    "food",
    "shop",
    "fuel",
    "toilet",
    "summit",
    "danger",
    "camping",
    "parking",
    "other",
]
names = {
    "water": "Well",
    "food": "Inn",
    "shop": "Supermarket",
    "fuel": "Petrol station",
    "toilet": "Toilet",
    "summit": "Pass",
    "danger": "Roadworks",
    "camping": "Campsite",
    "parking": "Car park",
    "other": "Note",
}
tz = timezone(timedelta(hours=2))
t0 = datetime(2027, 7, 23, 6, 0, tzinfo=tz)
wpts = []
j = 0
laps_end = cum[15 * n - 1] / 1000
for km in range(int(laps_end) + 7, int(total / 1000), WAYPOINT_STEP_KM):
    while cum[j] < km * 1000:
        j += 1
    lat, lon, ele = pts[j]
    if km % 400 < WAYPOINT_STEP_KM:
        cp = km // 400 + 1
        cutoff = (t0 + timedelta(hours=km / 400 * 30)).isoformat()
        wpts.append(
            (lat, lon, ele, f"CP{cp}", f'kind="checkpoint" cutoff="{cutoff}" stop="30"')
        )
    elif km % 550 < WAYPOINT_STEP_KM:
        wpts.append((lat, lon, ele, f"Hotel km {km}", 'kind="lodging" stop="300"'))
    else:
        k = rng.choice(kinds)
        extra = (
            ' stop="10"'
            if k in ("food", "shop") and rng.random() < EXTRA_STOP_CHANCE
            else ""
        )
        wpts.append((lat, lon, ele, f"{names[k]} km {km}", f'kind="{k}"{extra}'))

target_file = Path(__file__).parent / "large" / "monster.gpx"
target_file.parent.mkdir(exist_ok=True)
out = target_file.open("w", encoding="utf-8")
out.write(
    '<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="GPeeks stress test" '
    'xmlns="http://www.topografix.com/GPX/1/1">\n'
    '<metadata><name>Monster: 15 laps and a ride across Europe</name><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" '
    'sport="cycling" start="2027-07-23T06:00:00+02:00" daynight="true" power="150" mass="90" '
    'bike="gravel" maxspeed="45" pause="5" fatigue="1"/></extensions></metadata>\n'
)
for lat, lon, ele, name, attrs in wpts:
    out.write(
        f'<wpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.1f}</ele><name>{name}</name>'
        f'<extensions><gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" {attrs}/></extensions></wpt>\n'
    )
out.write("<trk><name>Monster: 15 laps and a ride across Europe</name><trkseg>\n")
for lat, lon, ele in pts:
    out.write(f'<trkpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.1f}</ele></trkpt>\n')
out.write("</trkseg></trk></gpx>\n")
out.close()
print(
    f"wrote {target_file}: {len(pts)} points, {total / 1000:.0f} km, {len(wpts)} waypoints"
)
