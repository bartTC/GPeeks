#!/usr/bin/env python3
"""
Draws the picture behind the window of GPeeks.dmg, as SVG: dmg-background.py 2 for twice the pixels.

The ink and the contour lines of the dark bands of the website and of the dashboard of the app
(Website/src/contours.ts, ContourBackground in Sources/GPeeks/Dashboard.swift): the same landscape,
the same levels, the same two weights of line. Between the places of the two icons, the arrow that
the home page of the website has between the app and the bike computer (Pair.astro).

Tools/dmg-window.sh makes Shared/Mac/dmg/background.tiff of it and has the Finder arrange the window; the
places of the icons there and the places of the arrow and the boxes here belong together.
"""

import math
import sys

WIDTH, HEIGHT = 600, 400
# Two crossings of a cell's edges make one segment of a contour; four mean the contour passes the cell twice.
CROSSINGS_PER_SEGMENT = 2
SADDLE_CROSSINGS = 4
INK = "#151314"
# White at 5.5 % and at 11 % on the ink, as the website draws the lines, written as plain colours: sips,
# which makes the picture of this, knows no stroke-opacity.
THIN, THICK = "#222021", "#2f2d2e"
TRACK = "#ff3b30"
CELL = 8
INTERVAL = 0.16
# The arrow of Pair.astro, 224 by 120, and where it lies here: between the icons, at half its size.
ARROW = "M 14 92 C 60 34, 120 26, 168 52 L 176 28 L 212 84 L 146 96 L 156 74 C 118 56, 76 62, 40 104 Z"
ARROW_SCALE = 0.5
ARROW_CENTRE = (300, 178)
# Where the Finder writes the names of the two icons, at the places and the text size DS_Store gives
# them: the Finder writes them in black on a Mac in light mode, which cannot be read on the ink. A
# rounded box lies behind each, wide enough for "GPeeks.app" and for "Applications".
LABELS = ((150, 268.5), (450, 268.5))
LABEL_SIZE = (104, 22)
LABEL_COLOUR = "#fff"


def landscape(x: float, y: float) -> float:
    """Return the height of the landscape at the point (x, y)."""
    return (
        math.sin(x / 190 + 1.3) * math.cos(y / 230 - 0.4)
        + 0.6 * math.sin((x + y) / 310 + 2.1)
        + 0.5 * math.cos((x - 1.7 * y) / 270)
        + 0.3 * math.sin(x / 97) * math.sin(y / 113 + 1)
    )


def contours() -> tuple[str, str]:
    """Marching squares, as in contours.ts: the thin lines and every fifth, thicker one, each as a path."""
    thin: list[list[tuple[float, float]]] = []
    thick: list[list[tuple[float, float]]] = []
    for row in range(math.ceil(HEIGHT / CELL)):
        for column in range(math.ceil(WIDTH / CELL)):
            x, y = column * CELL, row * CELL
            a, b = landscape(x, y), landscape(x + CELL, y)
            c, e = landscape(x + CELL, y + CELL), landscape(x, y + CELL)
            first = math.ceil(min(a, b, c, e) / INTERVAL)
            last = math.floor(max(a, b, c, e) / INTERVAL)
            for step in range(first, last + 1):
                level = step * INTERVAL
                crossings = []
                for start, end, p, q in (
                    (a, b, (x, y), (x + CELL, y)),
                    (b, c, (x + CELL, y), (x + CELL, y + CELL)),
                    (e, c, (x, y + CELL), (x + CELL, y + CELL)),
                    (a, e, (x, y), (x, y + CELL)),
                ):
                    if (start < level) == (end < level):
                        continue
                    t = (level - start) / (end - start)
                    crossings.append(
                        (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
                    )
                if len(crossings) < CROSSINGS_PER_SEGMENT:
                    continue
                lines = thick if step % 5 == 0 else thin
                lines.append(crossings[:CROSSINGS_PER_SEGMENT])
                if len(crossings) == SADDLE_CROSSINGS:
                    lines.append(crossings[2:])

    def path(lines: list[list[tuple[float, float]]]) -> str:
        return "".join(
            f"M{p[0]:.1f} {p[1]:.1f}L{q[0]:.1f} {q[1]:.1f}" for p, q in lines
        )

    return path(thin), path(thick)


def main() -> None:
    """Write the picture as SVG to standard output, scaled by the first argument."""
    scale = int(sys.argv[1]) if len(sys.argv) > 1 else 1
    thin, thick = contours()
    left = ARROW_CENTRE[0] - 224 * ARROW_SCALE / 2
    top = ARROW_CENTRE[1] - 120 * ARROW_SCALE / 2
    w, h = LABEL_SIZE
    boxes = "\n".join(
        f'<rect x="{x - w / 2:g}" y="{y - h / 2:g}" width="{w}" height="{h}" rx="{h / 2:g}" fill="{LABEL_COLOUR}"/>'
        for x, y in LABELS
    )
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH * scale}" height="{HEIGHT * scale}" viewBox="0 0 {WIDTH} {HEIGHT}">
<rect width="{WIDTH}" height="{HEIGHT}" fill="{INK}"/>
<g fill="none" stroke-linecap="round" stroke-linejoin="round">
<path stroke="{THIN}" stroke-width="1" d="{thin}"/>
<path stroke="{THICK}" stroke-width="1.2" d="{thick}"/>
</g>
{boxes}
<path transform="translate({left:g} {top:g}) scale({ARROW_SCALE})" d="{ARROW}" fill="{TRACK}" stroke="#fff" stroke-width="6" stroke-linejoin="round" paint-order="stroke"/>
</svg>
"""
    sys.stdout.write(svg)


if __name__ == "__main__":
    main()
