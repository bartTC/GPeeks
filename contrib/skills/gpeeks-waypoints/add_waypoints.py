#!/usr/bin/env python3
"""Add waypoints to a GPX file the way GPeeks writes them.

Usage: add_waypoints.py ROUTE.gpx WAYPOINTS.json [--out OUT.gpx | --in-place]
                        [--target karoo|plain] [--lang de|en]

WAYPOINTS.json is a list of objects:
  {"name": "Hotel Post", "kind": "lodging", "km": 282.0, "stop": 240}
  {"name": "CP1", "kind": "checkpoint", "lat": 47.26, "lon": 11.39,
   "cutoff": "2027-07-24T12:00:00+02:00", "note": "stamp at the bar"}
Give either km (distance along the track; the waypoint is put on the track there) or
lat and lon (kept as given). stop is in minutes. cutoff is ISO 8601 with a UTC offset.
"locked": true keeps the waypoint from being dragged to another place in GPeeks.
"hidden": true keeps it off the map and the elevation profile in GPeeks; it stays in the list.
"stage": true or false says whether a stage of GPeeks' table of stages ends there; without
it checkpoints, food and lodging end a stage and the other kinds do not. A hidden waypoint
ends no stage.

The track is not changed; the text of the file is copied and the <wpt> elements are
inserted before the first <trk> or <rte>. Only the standard library is used.
"""
import argparse, json, math, re, sys
from datetime import datetime
from xml.sax.saxutils import escape

NAMESPACE = "urn:gpeeks:gpx:1"
KINDS = ["food", "water", "shop", "toilet", "lodging", "camping", "checkpoint", "summit", "danger", "parking", "other"]
KAROO = {"food": "Food", "shop": "Food", "water": "Water", "lodging": "Lodging", "camping": "Camping",
         "summit": "Summit", "danger": "Danger", "parking": "Parking",
         "toilet": "Generic", "checkpoint": "Generic", "other": "Generic"}
PLAIN = {"food": "Food", "water": "Water", "shop": "Convenience Store", "toilet": "Restroom", "lodging": "Lodging",
         "camping": "Campground", "checkpoint": "Control", "summit": "Summit", "danger": "Danger",
         "parking": "Parking", "other": "Generic"}
DAYS = {"de": ["Mo.", "Di.", "Mi.", "Do.", "Fr.", "Sa.", "So."], "en": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]}
WORDS = {"de": ("bis %s", "Pause %s"), "en": ("by %s", "Stop %s")}
DOT = " · "


def haversine(a, b):
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 6371008.8 * 2 * math.asin(math.sqrt(h))


def track_points(text):
    points = []
    for tag in re.finditer(r"<(?:trkpt|rtept)\b([^>]*)>", text):
        lat = re.search(r'\blat="([^"]+)"', tag.group(1))
        lon = re.search(r'\blon="([^"]+)"', tag.group(1))
        if lat and lon:
            points.append((float(lat.group(1)), float(lon.group(1))))
    return points


def attribute(value):
    return escape(value, {'"': "&quot;"})


def stop_text(minutes):
    return "%d min" % minutes if minutes < 60 else "%d:%02d h" % (minutes // 60, minutes % 60)


def element(wp, lat, lon, target, lang):
    kind = wp.get("kind", "other")
    cutoff = wp.get("cutoff")
    stop = int(round(wp.get("stop") or 0))
    parts = []
    if cutoff:
        when = datetime.fromisoformat(cutoff.replace("Z", "+00:00"))
        if when.tzinfo is None:
            sys.exit("cutoff needs a UTC offset: %s" % cutoff)
        cutoff = when.replace(microsecond=0).isoformat().replace("+00:00", "Z")
        parts.append(WORDS[lang][0] % ("%s %s" % (DAYS[lang][when.weekday()], when.strftime("%H:%M"))))
    if stop > 0:
        parts.append(WORDS[lang][1] % stop_text(stop))
    # The Karoo shows nothing of a waypoint but its name, so cut-off and stop go there too.
    label = DOT + DOT.join(parts) if parts and target == "karoo" else ""

    lines = ['<wpt lat="%.6f" lon="%.6f">' % (lat, lon)]
    lines.append("    <name>%s</name>" % escape(wp["name"] + label))
    comment = []
    if cutoff:
        comment.append("Cut-off " + cutoff)
    if stop > 0:
        comment.append("Stop %d min" % stop)
    if comment:
        lines.append("    <cmt>%s</cmt>" % "; ".join(comment))
    if wp.get("note"):
        lines.append("    <desc>%s</desc>" % escape(wp["note"]))
    symbol = (KAROO if target == "karoo" else PLAIN)[kind]
    lines.append("    <sym>%s</sym>" % symbol)
    lines.append("    <type>%s</type>" % symbol)
    own = '<gpeeks:waypoint xmlns:gpeeks="%s" kind="%s"' % (NAMESPACE, kind)
    if cutoff:
        own += ' cutoff="%s"' % cutoff
    if stop > 0:
        own += ' stop="%d"' % stop
    if wp.get("locked") is True:
        own += ' locked="true"'
    if wp.get("hidden") is True:
        own += ' hidden="true"'
    if isinstance(wp.get("stage"), bool):
        own += ' stage="%s"' % ("true" if wp["stage"] else "false")
    if label:
        own += ' label="%s"' % attribute(label)
    lines += ["    <extensions>", "      " + own + "/>", "    </extensions>", "  </wpt>"]
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("route")
    parser.add_argument("waypoints")
    parser.add_argument("--out")
    parser.add_argument("--in-place", action="store_true")
    parser.add_argument("--target", choices=["karoo", "plain"], default="karoo")
    parser.add_argument("--lang", choices=["de", "en"], default="de")
    args = parser.parse_args()

    with open(args.route, encoding="utf-8") as f:
        text = f.read()
    with open(args.waypoints, encoding="utf-8") as f:
        wanted = json.load(f)
    points = track_points(text)
    if len(points) < 2:
        sys.exit("no track in %s" % args.route)
    along = [0.0]
    for a, b in zip(points, points[1:]):
        along.append(along[-1] + haversine(a, b))

    blocks = []
    for wp in wanted:
        if not wp.get("name"):
            sys.exit("a waypoint has no name: %r" % wp)
        if wp.get("kind", "other") not in KINDS:
            sys.exit("unknown kind %r; one of: %s" % (wp.get("kind"), ", ".join(KINDS)))
        if not isinstance(wp.get("locked", False), bool):
            sys.exit("%s: locked is true or false" % wp["name"])
        if not isinstance(wp.get("hidden", False), bool):
            sys.exit("%s: hidden is true or false" % wp["name"])
        if not isinstance(wp.get("stage", False), bool):
            sys.exit("%s: stage is true or false" % wp["name"])
        if "km" in wp:
            metres = wp["km"] * 1000
            if not 0 <= metres <= along[-1] + 1:
                sys.exit("%s: km %.1f is not on the track (%.1f km long)" % (wp["name"], wp["km"], along[-1] / 1000))
            index = min(range(len(along)), key=lambda i: abs(along[i] - metres))
            lat, lon = points[index]
            off = 0.0
        elif "lat" in wp and "lon" in wp:
            lat, lon = float(wp["lat"]), float(wp["lon"])
            index = min(range(len(points)), key=lambda i: haversine(points[i], (lat, lon)))
            off = haversine(points[index], (lat, lon))
        else:
            sys.exit("%s: give km, or lat and lon" % wp["name"])
        note = ""
        if off > 1000:
            note = "  MORE THAN 1 km OFF THE TRACK: GPeeks lists it without a distance"
        elif off > 100:
            note = "  %d m off the track" % off
        print("%-34s km %7.1f%s" % (wp["name"][:34], along[index] / 1000, note))
        blocks.append("  " + element(wp, lat, lon, args.target, args.lang) + "\n")

    anchor = re.search(r"[ \t]*<(trk|rte)\b", text)
    at = anchor.start() if anchor else text.rfind("</gpx")
    if at < 0:
        sys.exit("not a GPX document")
    out = args.route if args.in_place else (args.out or re.sub(r"\.gpx$", "", args.route, flags=re.I) + "-waypoints.gpx")
    with open(out, "w", encoding="utf-8") as f:
        f.write(text[:at] + "".join(blocks) + text[at:])
    print("wrote %d waypoints to %s" % (len(blocks), out))


if __name__ == "__main__":
    main()
