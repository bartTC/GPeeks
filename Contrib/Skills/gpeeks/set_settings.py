#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Set the settings GPeeks keeps in a GPX file: the planned start and what the time estimate assumes,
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
"""
import argparse, math, re, sys
from datetime import datetime
from pathlib import Path
from runpy import run_path
from html import unescape
from xml.parsers import expat

# In isolated mode (-I) Python excludes the script directory from imports.
Metadata = run_path(str(Path(__file__).with_name("compatibility.py")))["Metadata"]

NAMESPACE = "urn:gpeeks:gpx:1"
# Drag area in m² and rolling resistance on asphalt, as in RideModel.swift.
ROLLING = {"compacted": 1.3, "gravel": 1.7, "cobbles": 1.8, "dirt": 2.5}
ON_FOOT = {"gravel": 0.95, "dirt": 0.90}
BIKES = {"road": (0.32, 0.005), "gravel": (0.38, 0.007), "loaded": (0.50, 0.008), "mountain": (0.48, 0.012)}
# What GPeeks assumes when neither the file nor the user has said anything, for each sport.
DEFAULTS = {
    "cycling": {"power": 150.0, "mass": 90.0, "bike": "gravel", "maxspeed": 45.0, "pause": 0.0, "fatigue": 1.0, "offset": 0.0},
    "hiking": {"flatspeed": 4.5, "climbrate": 300.0, "pause": 0.0, "fatigue": 1.0, "offset": 0.0},
    "running": {"flatspeed": 10.0, "climbrate": 600.0, "pause": 0.0, "fatigue": 1.0, "offset": 0.0},
}
# What time in motion is called.
MOVING = {"cycling": "riding", "hiking": "walking", "running": "running"}
ORDER = ["start", "daynight", "cutoff", "sport", "power", "mass", "bike", "maxspeed", "flatspeed", "climbrate", "pause", "fatigue", "offset"]
OWN = re.compile(r"[ \t]*<[A-Za-z0-9_]+:settings\b[^>]*" + re.escape(NAMESPACE) + r"[^>]*/>[ \t]*\r?\n?")
# The notes on the route: an element of GPeeks' own with the text as its content.
NOTES = re.compile(r"[ \t]*<([A-Za-z0-9_]+):notes\b[^>]*" + re.escape(NAMESPACE) + r"[^>]*>(.*?)</\1:notes\s*>[ \t]*\r?\n?", re.S)


def haversine(a, b):
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 6371000 * 2 * math.asin(min(1, math.sqrt(h)))


def measured_track(text):
    """Read the same valid segments, heights and optional surface as GPXLoader."""
    tracks, routes, path, spans = [], [], [], []
    point_paths = (["gpx", "trk", "trkseg", "trkpt"], ["gpx", "rte", "rtept"])
    point = surface = prefix = None
    invalid = False
    height = []
    parser = expat.ParserCreate()

    def start(name, attrs):
        nonlocal point, surface, prefix, invalid
        path.append(name)
        if path == ["gpx", "trk", "trkseg"]:
            tracks.append([])
        elif path == ["gpx", "rte"]:
            routes.append([])
        elif path in point_paths:
            point = None
            try:
                lat, lon = float(attrs["lat"]), float(attrs["lon"])
            except (ValueError, KeyError):
                return
            if abs(lat) <= 90 and abs(lon) <= 180:
                point = [lat, lon, None]
                (tracks if name == "trkpt" else routes)[-1].append(point)
        elif name == "ele" and point is not None and path[:-1] in point_paths:
            height.clear()
        elif path == ["gpx", "metadata", "extensions", name]:
            tag, _, local = name.partition(":")
            if local == "surface" and attrs.get("xmlns:" + tag) == NAMESPACE:
                if surface is not None or attrs.get("unit") != "m":
                    invalid = True
                surface, prefix = attrs.get("track", ""), tag
        elif prefix and not invalid:
            if (len(path) != 5 or name != prefix + ":span" or len(spans) >= 20000
                    or attrs.get("xmlns:" + prefix, NAMESPACE) != NAMESPACE):
                invalid = True
            else:
                spans.append(attrs)

    def end(name):
        nonlocal point, prefix
        if name == "ele" and point is not None and path[:-1] in point_paths:
            try:
                value = float("".join(height))
                point[2] = value if -500 <= value <= 9000 else None
            except ValueError:
                point[2] = None
        if path in point_paths:
            point = None
        if len(path) == 4:
            prefix = None
        path.pop()

    # Metadata has already checked the XML and rejected document type declarations.
    parser.StartElementHandler = start
    parser.EndElementHandler = end
    parser.CharacterDataHandler = lambda data: height.append(data) if point and path[-1] == "ele" else None
    parser.Parse(text, True)
    segments = [s for s in (tracks if any(tracks) else routes) if s]
    result, distance = [], 0.0
    for segment in segments:
        previous = None
        for place in segment:
            if previous:
                distance += haversine(previous, place)
            previous = place
            result.append((distance, place))
    kinds = saved_surface(segments, distance, surface, spans) if surface and not invalid else []
    return result, kinds


def profile(text):
    points, kinds = measured_track(text)
    return [(metres, place[2]) for metres, place in points], kinds


def saved_surface(segments, distance, track_id, spans):
    """Match GPXSurface.swift. Reject the entire block on a gap, overlap or stale geometry."""
    if not spans or distance <= 0:
        return []
    value = 2166136261
    for segment in segments:
        value = ((value ^ len(segment)) * 16777619) & 0xffffffff
        for lat, lon, _ in segment:
            for coordinate in (lat, lon):
                value = ((value ^ math.floor(coordinate * 1e6 + 0.5)) * 16777619) & 0xffffffff
    if track_id != f"{value:08x}":
        return []
    count = max(1, min(20000, int(distance / 100)))
    step = distance / count
    result, end = [], 0
    for span in spans:
        if not all(re.fullmatch(r"[0-9]{1,15}", span.get(k, "")) for k in ("from", "to")):
            return []
        kind = span.get("kind")
        if kind not in ("unknown", "asphalt", "gravel", "compacted", "cobbles", "dirt"):
            return []
        if int(span["from"]) != end or int(span["to"]) <= end:
            return []
        end = int(span["to"])
        while len(result) < count and (len(result) + 0.5) * step < end:
            result.append(kind)
    return result if end == max(1, math.floor(distance + 0.5)) and any(k != "unknown" for k in result) else []


def grades(points):
    """Gradient in per cent of every stretch of about 100 m, as GPeeks cuts the track up."""
    total = points[-1][0]
    known = [(d, e) for d, e in points if e is not None]
    if len(known) < 2 or total <= 0:
        return [], 0.0
    count = max(1, min(20000, int(total / 100)))
    step = total / count
    index = 0

    def elevation(distance):
        nonlocal index
        while index < len(known) - 2 and known[index + 1][0] < distance:
            index += 1
        (d1, e1), (d2, e2) = known[index], known[index + 1]
        if d2 <= d1:
            return e1
        return e1 + (e2 - e1) * min(1, max(0, (distance - d1) / (d2 - d1)))

    result, before = [], elevation(0)
    for i in range(count):
        after = elevation((i + 1) * step)
        result.append((after - before) / step * 100)
        before = after
    return result, step


def ascent(points, threshold=3):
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


def speed(grade, power, s, ground):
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
        if drag * v ** 3 + resist * v - power < 0:
            lo = v
        else:
            hi = v
    # The athlete's own correction comes last, on top of what the model and its limits give.
    offset = s.get("offset", 0.0) / 3.6
    if grade >= 0:
        return max(1.0, lo + offset)
    return max(1.0, min(lo, s["maxspeed"] / 3.6 * (0.7 if grade < -8 else 1)) + offset)


def foot_speed(grade, share, s, ground):
    """Metres per second on foot, as in GPeeks (FootModel in RideModel.swift): the speed on the
    flat times the shape of Tobler's hiking function, which is fastest at 5 % downhill; uphill
    no more than the height gained in an hour (climbrate, metres) allows."""
    factor = math.exp(-3.5 * abs(grade / 100 + 0.05)) / math.exp(-3.5 * 0.05)
    v = s["flatspeed"] / 3.6 * share * factor * ON_FOOT.get(ground, 1)
    if grade > 0:
        v = min(v, s["climbrate"] / 3600 * share / (grade / 100))
    return max(0.25, v + s.get("offset", 0.0) / 3.6)


def moving_seconds(stretches, step, s):
    """Seconds in motion. Fatigue takes a share of the power on a bike, of the speed on foot."""
    seconds = 0.0
    for grade, ground in stretches:
        left = max(0.6, 1 - s["fatigue"] / 100 * seconds / 3600)
        if s["sport"] == "cycling":
            seconds += step / speed(grade, s["power"] * left, s, ground)
        else:
            seconds += step / foot_speed(grade, left, s, ground)
    return seconds


def hours(seconds):
    minutes = int(round(seconds / 60))
    return "%d:%02d h" % (minutes // 60, minutes % 60)


def number(value):
    return str(int(value)) if value == int(value) else ("%.3f" % value).rstrip("0")


def pace(kmh):
    seconds = int(round(3600 / kmh))
    return "%d:%02d min/km" % (seconds // 60, seconds % 60)


def put(text, element, old=OWN):
    """Replace the previous settings or notes, preserving unrelated XML."""
    text = old.sub("", text)
    return Metadata(text).append([element]) if element else text


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("route")
    parser.add_argument("--out", help="write a copy there and leave the route as it is")
    parser.add_argument("--start", help="planned start, ISO 8601 with UTC offset")
    parser.add_argument("--daynight", choices=["on", "off"], help="show day and night (needs a start)")
    parser.add_argument("--cutoff", help="when the finish closes, ISO 8601 with UTC offset; none takes it out")
    parser.add_argument("--sport", choices=sorted(DEFAULTS), help="what the route is for")
    parser.add_argument("--power", type=float, help="average power while riding, in watts")
    parser.add_argument("--flatspeed", type=float, help="on foot: speed on flat, firm ground, in km/h")
    parser.add_argument("--climbrate", type=float, help="on foot: the most height gained in an hour, in metres")
    parser.add_argument("--pace", help="on foot: the time a kilometre takes on flat, firm ground, as M:SS; written as flatspeed")
    parser.add_argument("--speed", type=float,
                        help="expected average while moving, in km/h: the power, or on foot the speed on the flat, is worked out")
    parser.add_argument("--mass", type=float, help="rider, bike and luggage, in kg")
    parser.add_argument("--bike", choices=sorted(BIKES))
    parser.add_argument("--maxspeed", type=float, help="fastest downhill, in km/h")
    parser.add_argument("--pause", type=float, help="minutes stopped per hour in motion")
    parser.add_argument("--fatigue", type=float, help="per cent of the power, on foot of the speed, lost per hour in motion")
    parser.add_argument("--offset", type=float, help="km/h added to the speed on every stretch; may be negative")
    parser.add_argument("--notes", help="the notes on the route as a whole, plain text; none takes them out")
    args = parser.parse_args()
    if args.power is not None and args.speed is not None:
        sys.exit("give --power or --speed, not both")
    if args.pace is not None:
        found = re.fullmatch(r"(\d+):([0-5]\d)", args.pace)
        seconds = int(found.group(1)) * 60 + int(found.group(2)) if found else 0
        if seconds <= 0:
            sys.exit("--pace is minutes and seconds for a kilometre, e.g. 5:30")
        if args.flatspeed is not None:
            sys.exit("give --flatspeed or --pace, not both")
        args.flatspeed = round(3600 / seconds, 3)
    if args.flatspeed is not None and args.speed is not None:
        sys.exit("give --flatspeed, --pace or --speed, not more than one")
    for name, least in (("power", 1), ("speed", 1), ("flatspeed", 0.1), ("climbrate", 1), ("mass", 1), ("maxspeed", 1), ("pause", 0), ("fatigue", 0)):
        value = getattr(args, name)
        if value is not None and value < least:
            sys.exit("--%s must be at least %s" % (name, number(least)))

    with open(args.route, encoding="utf-8") as f:
        text = f.read()
    metadata = Metadata(text)
    points, surface = profile(text)
    if len(points) < 2:
        sys.exit("no track in %s" % args.route)

    # What the file says now.
    found = OWN.search(text)
    stored = dict(re.findall(r'\b([A-Za-z]+)="([^"]*)"', found.group(0))) if found else {}
    stored = {k: v for k, v in stored.items() if k != "gpeeks"}
    new = dict(stored)

    # The sport: the one asked for, else the file's; a file that names none, or one GPeeks
    # does not know, is a route for a bike.
    before = stored.get("sport") if stored.get("sport") in DEFAULTS else "cycling"
    sport = args.sport or before
    for name in ("power", "mass", "bike", "maxspeed") if sport != "cycling" else ("flatspeed", "climbrate"):
        if getattr(args, name, None) is not None:
            sys.exit("--%s is not a setting of %s: give --sport too, or leave it out" % (name, sport))
    if sport != before:
        # The numbers in the file are those of the other sport.
        for name in ("power", "mass", "bike", "maxspeed", "flatspeed", "climbrate", "pause", "fatigue", "offset"):
            new.pop(name, None)
    if args.sport:
        new["sport"] = sport

    if args.start:
        when = datetime.fromisoformat(args.start.replace("Z", "+00:00"))
        if when.tzinfo is None:
            sys.exit("--start needs a UTC offset, e.g. 2027-07-23T06:00:00+02:00")
        new["start"] = when.replace(microsecond=0).isoformat().replace("+00:00", "Z")
        new["daynight"] = "true"
    if args.cutoff == "none":
        new.pop("cutoff", None)
    elif args.cutoff:
        when = datetime.fromisoformat(args.cutoff.replace("Z", "+00:00"))
        if when.tzinfo is None:
            sys.exit("--cutoff needs a UTC offset, e.g. 2027-07-24T12:00:00+02:00")
        new["cutoff"] = when.replace(microsecond=0).isoformat().replace("+00:00", "Z")
    if args.daynight:
        if args.daynight == "on" and "start" not in new:
            sys.exit("--daynight on needs a start: give --start")
        new["daynight"] = "true" if args.daynight == "on" else "false"
    for name in ("power", "mass", "maxspeed", "flatspeed", "climbrate", "pause", "fatigue", "offset"):
        if getattr(args, name) is not None:
            new[name] = number(getattr(args, name))
    if args.bike:
        new["bike"] = args.bike

    # The numbers the estimate runs on: the file's, else GPeeks' defaults.
    assumed = []
    ride = {"sport": sport}
    defaults = DEFAULTS[sport]
    for name, fallback in defaults.items():
        if name in new:
            ride[name] = new[name] if name == "bike" else float(new[name])
        else:
            ride[name] = fallback
            assumed.append(name)
    if sport == "cycling" and ride["bike"] not in BIKES:
        sys.exit("unknown bike %r in the file; one of: %s" % (ride["bike"], ", ".join(sorted(BIKES))))

    total = points[-1][0]
    slopes, step = grades(points)
    stretches = list(zip(slopes, surface or ["unknown"] * len(slopes)))
    if surface:
        print("surface   using saved matches")
    print("track     %.1f km, %d m of climbing" % (total / 1000, round(ascent(points))))

    if args.speed is not None:
        if not stretches:
            sys.exit("the track has no elevation data: nothing can be worked out from a speed")
        # What is looked for, and between which values.
        wanted, lo, hi = ("power", 20.0, 1500.0) if sport == "cycling" else ("flatspeed", 0.5, 40.0)

        def average(value):
            return total / moving_seconds(stretches, step, dict(ride, **{wanted: value})) * 3.6

        if average(hi) < args.speed:
            sys.exit("%.1f km/h is out of reach on this route with these settings (%.1f km/h at most): %s"
                     % (args.speed, average(hi), "raise --maxspeed or lower --fatigue" if sport == "cycling" else "raise --climbrate or lower --fatigue"))
        if average(lo) > args.speed:
            sys.exit("%.1f km/h is slower than the least this script looks at gives on this route (%.1f km/h)"
                     % (args.speed, average(lo)))
        for _ in range(50):
            mid = (lo + hi) / 2
            if average(mid) < args.speed:
                lo = mid
            else:
                hi = mid
        ride[wanted] = float(round(hi)) if sport == "cycling" else math.ceil(hi * 100) / 100
        # A worked-out number only means something with the numbers it was worked out for: all are written.
        new["sport"] = sport
        for name in defaults:
            new[name] = ride[name] if name == "bike" else number(ride[name])
        assumed = []

    print("settings  " + ", ".join(
        ["sport %s" % sport]
        + ["%s %s%s" % (name, ride[name] if name == "bike" else number(ride[name]), " (GPeeks default)" if name in assumed else "")
           for name in defaults]))
    if "start" in new:
        print("start     %s, day and night %s" % (new["start"], "on" if new.get("daynight") == "true" else "off"))
    if "cutoff" in new:
        print("cutoff    %s at the finish" % new["cutoff"])
    if stretches:
        seconds = moving_seconds(stretches, step, ride)
        print("estimate  %s %s, %.1f km/h on average; %s with the breaks of the settings (stops at waypoints not counted)"
              % (hours(seconds), MOVING[sport], total / seconds * 3.6, hours(seconds * (1 + ride["pause"] / 60))))
        if sport == "cycling":
            print("          %.2f W/kg at the start" % (ride["power"] / ride["mass"]))
        else:
            print("          %s on the flat at the start" % pace(ride["flatspeed"]))
    else:
        print("estimate  none: the track has no elevation data")
    if assumed:
        print("note      not in the file: %s. GPeeks uses what the app has set for these, which may differ from its defaults."
              % ", ".join(assumed))

    # The notes on the route: those of the file, or the ones given in their place.
    had = NOTES.search(text)
    before = unescape(had.group(2)) if had else ""
    notes = before if args.notes is None else "" if args.notes == "none" else args.notes
    if not notes.strip():
        notes = ""
    if notes:
        print("notes     " + notes.replace("\n", "\n          "))

    if new == stored and notes == before:
        print("nothing to write")
        return
    text = metadata.for_edit()
    if new != stored:
        names = [n for n in ORDER if n in new] + [n for n in new if n not in ORDER]
        element = '<gpeeks:settings xmlns:gpeeks="%s" ' % NAMESPACE + " ".join('%s="%s"' % (n, new[n]) for n in names) + "/>"
        text = put(text, element)
    if notes != before:
        escaped = notes.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\r", "&#13;")
        text = put(text, '<gpeeks:notes xmlns:gpeeks="%s">%s</gpeeks:notes>' % (NAMESPACE, escaped) if notes else None, NOTES)
    out = args.out or args.route
    Metadata.save(out, text)
    print("wrote the %s to %s" % (" and the ".join(w for w, changed in (("settings", new != stored), ("notes", notes != before)) if changed), out))


if __name__ == "__main__":
    main()
