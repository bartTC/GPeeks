"""Build the downloadable skill and its manifest together, including on a fresh checkout."""

import hashlib
import json
import sys
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


def package_markdown(source):
    """Fold a wrapped description into one line in the downloadable SKILL.md."""
    lines = source.decode("utf-8").splitlines(keepends=True)
    error = "The skill needs a description of 1 to 1024 characters in SKILL.md."
    if not lines or lines[0].rstrip() != "---":
        sys.exit(error)
    end = next((i for i in range(1, len(lines)) if lines[i].rstrip() == "---"), None)
    if end is None:
        sys.exit(error)

    # Oxfmt may move the entire value below the key or wrap only its tail.
    # Only indented lines belong to it. Leave the other fields and body intact.
    start = next((i for i in range(1, end) if lines[i].startswith("description:")), None)
    if start is None:
        sys.exit(error)
    first = lines[start].partition(":")[2].strip()
    parts = [] if first in ("", ">", ">-", ">+") else [first]
    stop = start + 1
    while stop < end and lines[stop].startswith((" ", "\t")):
        parts.append(lines[stop].strip())
        stop += 1
    description = " ".join(part for part in parts if part)
    if not 1 <= len(description) <= 1024:
        sys.exit(error)
    newline = "\r\n" if lines[start].endswith("\r\n") else "\n"
    lines[start:stop] = [f"description: {description}{newline}"]
    return "".join(lines).encode("utf-8")


def pack(root):
    folder = root / "gpeeks"
    manifest = folder / "manifest.json"
    files = {
        path.relative_to(folder).as_posix(): path.read_bytes()
        for path in sorted(folder.rglob("*"))
        if path.is_file() and path != manifest
        and not any(part.startswith(".") or part == "__pycache__" for part in path.relative_to(folder).parts)
    }

    # Hash exactly what goes into the ZIP. Rewrapping alone keeps the version.
    files["SKILL.md"] = package_markdown(files["SKILL.md"])

    previous = json.loads(manifest.read_text()) if manifest.exists() else {}
    hashes = {name: hashlib.sha256(data).hexdigest() for name, data in files.items()}
    if previous.get("files") == hashes:
        release = previous
    else:
        release = {"version": previous.get("version", 0) + 1, "updated": date.today().isoformat(), "files": hashes}
    files[manifest.name] = (json.dumps(release, indent=2) + "\n").encode()

    # Use the release date for every entry so checkout timestamps do not change the ZIP.
    stamp = date.fromisoformat(release["updated"]).timetuple()[:6]
    with TemporaryDirectory(dir=root) as work:
        archive = Path(work) / "gpeeks.zip"
        with ZipFile(archive, "w") as package:
            for name, data in files.items():
                entry = ZipInfo(f"gpeeks/{name}", stamp)
                entry.external_attr = (0o100755 if name.endswith(".py") else 0o100644) << 16
                package.writestr(entry, data, compress_type=ZIP_DEFLATED)
        metadata = Path(work) / manifest.name
        metadata.write_bytes(files[manifest.name])
        for source, target in [(archive, root / archive.name), (metadata, manifest)]:
            if not target.exists() or source.read_bytes() != target.read_bytes():
                source.replace(target)
    print(f"gpeeks.zip version {release['version']} ({release['updated']})")


if __name__ == "__main__":
    pack(Path(sys.argv[1]))
