"""Build isolated copies with the same Vite config as the shipped PWA."""

import os
import subprocess
from pathlib import Path

APP = Path(__file__).resolve().parents[1] / "Companion"


def build(output, source=None, *, map_token="", demo=False):
    command = [APP / "node_modules/.bin/vite", "build"]
    if demo:
        command.extend(["--mode", "demo"])
    if source:
        command.append(source)
    result = subprocess.run(
        [*command, "--config", APP / "vite.config.js", "--outDir", output],
        cwd=APP,
        env={**os.environ, "GPEEKS_MAPKIT_TOKEN": map_token},
        capture_output=True,
        check=False,
        text=True,
    )
    if result.returncode:
        raise RuntimeError(result.stdout + result.stderr)
