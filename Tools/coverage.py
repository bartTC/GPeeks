#!/usr/bin/env python3
"""
Prints how much of each source file the tests ran, from `llvm-cov export -summary-only` on stdin.

One narrow row per file, the least covered first, with a bar; the total last.
"""

import json
import sys
from pathlib import Path

BAR = 20


def row(name: str, count: int, covered: int) -> str:
    """Format one table line: name, lines, missed lines, coverage and bar."""
    share = covered / count if count else 1.0
    filled = round(share * BAR)
    bar = "█" * filled + "·" * (BAR - filled)
    return f"{name:<24} {count:>6} {count - covered:>6} {share * 100:>5.0f}%  {bar}"


def main() -> None:
    """Read the llvm-cov export from stdin and print the coverage table."""
    data = json.load(sys.stdin)["data"][0]
    files = [
        (
            Path(f["filename"]).name,
            f["summary"]["lines"]["count"],
            f["summary"]["lines"]["covered"],
        )
        for f in data["files"]
    ]
    files.sort(key=lambda f: (f[2] / f[1] if f[1] else 1.0, f[0]))
    print(f"{'File':<24} {'Lines':>6} {'Missed':>6} {'Cover':>6}")
    for name, count, covered in files:
        print(row(name, count, covered))
    total = data["totals"]["lines"]
    print("-" * (24 + 1 + 6 + 1 + 6 + 1 + 6 + 2 + BAR))
    print(row("Total", total["count"], total["covered"]))


main()
