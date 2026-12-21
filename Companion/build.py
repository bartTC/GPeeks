"""Assemble the standalone Companion and stamp its offline asset list."""

import base64
import hashlib
import html
import json
import os
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
OUTPUT = ROOT / ".build/companion"


def build(output=OUTPUT, source=HERE / "src", *, map_token=""):
    files = {
        name: (source / name).read_bytes()
        for name in (
            "index.html", "app.css", "app.js", "gpx.js", "track.js", "waypoints.js",
            "cycling.js", "forecast.js", "position.js", "location.js", "storage.js",
            "map.js", "map.css", "manifest.webmanifest", "icon-192.png", "icon-512.png",
        )
    }
    if map_token:
        files["index.html"] = files["index.html"].replace(
            b'name="apple-maps-token" content=""',
            f'name="apple-maps-token" content="{html.escape(map_token)}"'.encode(),
        )
    files["apple-touch-icon.png"] = (ROOT / "Website/public/apple-touch-icon.png").read_bytes()
    contours = ROOT / "Design/AppIcon.icon/Assets/GPeeks-Icon-Contours 2.svg"
    files["contours.svg"] = contours.read_bytes()

    assets = {
        name: "sha256-" + base64.b64encode(hashlib.sha256(data).digest()).decode()
        for name, data in files.items()
    }
    template = (source / "sw.js").read_text()
    worker = template.replace("__ASSETS__", json.dumps(assets, indent=2))
    version = hashlib.sha256(worker.encode()).hexdigest()[:16]
    files["sw.js"] = worker.replace("__VERSION__", version).encode()

    output.mkdir(parents=True, exist_ok=True)
    for name, data in files.items():
        (output / name).write_bytes(data)
    return version


if __name__ == "__main__":
    version = build(map_token=os.environ.get("GPEEKS_MAPKIT_TOKEN", "").strip())
    print(f"GPeeks Companion {version} → {OUTPUT}")
