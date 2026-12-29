#!/usr/bin/env python3
"""
Measure route calculations in the isolated release test app, using a generated large plan.

The temporary plan has 20,001 points over roughly 2,000 km and 1,000 five-minute stops.
It is a stress case, not a representative route or a pass/fail performance threshold.
"""

import json
import math
import subprocess
import tempfile
from pathlib import Path


def plan(path: Path) -> tuple[int, int]:
    """Write a generated plan GPX to path and return its point and stop counts."""
    points, stops = 20_001, 1_000

    def place(index: int) -> tuple[float, float]:
        return 53.6 + index * 0.0009, 13.2 + 0.02 * math.sin(index / 100)

    with path.open("w", encoding="utf-8") as out:
        out.write(
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            '<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">\n'
            '<metadata><extensions><gpeeks:settings xmlns:gpeeks="urn:gpeeks:gpx:1" '
            'sport="cycling" start="2027-07-23T06:00:00+02:00" daynight="true" '
            'power="150" mass="90" bike="gravel" maxspeed="45" pause="5" fatigue="1"/>'
            "</extensions></metadata>\n"
        )
        for number in range(stops):
            latitude, longitude = place((number + 1) * 20)
            out.write(
                f'<wpt lat="{latitude:.7f}" lon="{longitude:.7f}"><name>Stop {number + 1}</name>'
                '<extensions><gpeeks:waypoint xmlns:gpeeks="urn:gpeeks:gpx:1" '
                'kind="water" stop="5"/></extensions></wpt>\n'
            )
        out.write("<trk><name>Calculation stress case</name><trkseg>\n")
        for index in range(points):
            latitude, longitude = place(index)
            height = 300 + 200 * math.sin(index / 100)
            out.write(
                f'<trkpt lat="{latitude:.7f}" lon="{longitude:.7f}"><ele>{height:.1f}</ele></trkpt>\n'
            )
        out.write("</trkseg></trk></gpx>\n")
    return points, stops


def main() -> None:
    """Run the plan benchmark in the release test app and print its timings."""
    with tempfile.TemporaryDirectory(prefix="GPeeks-plan-benchmark-") as folder:
        path = Path(folder) / "plan.gpx"
        points, stops = plan(path)
        subprocess.run(["Tools/uitest", "start"], check=True, stdout=subprocess.DEVNULL)
        try:
            subprocess.run(
                ["Tools/uitest", "open", str(path)],
                check=True,
                stdout=subprocess.DEVNULL,
            )
            output = subprocess.check_output(["Tools/uitest", "timings"], text=True)
            result = json.loads(output)
            if (
                not result.get("ok")
                or result.get("points") != points
                or result.get("waypoints") != stops
            ):
                msg = f"The benchmark did not load the expected plan: {result}"
                raise RuntimeError(msg)
            print(json.dumps(result, indent=2, sort_keys=True))
        finally:
            subprocess.run(
                ["Tools/uitest", "stop"], check=True, stdout=subprocess.DEVNULL
            )


if __name__ == "__main__":
    main()
