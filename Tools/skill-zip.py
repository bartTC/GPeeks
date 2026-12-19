"""Build the downloadable skill and its manifest together, including on a fresh checkout."""

import hashlib
import json
import re
import sys
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


def pack(root):
    folder = root / "gpeeks"
    manifest = folder / "manifest.json"
    files = {
        path.relative_to(folder).as_posix(): path.read_bytes()
        for path in sorted(folder.rglob("*"))
        if path.is_file() and path != manifest
        and not any(part.startswith(".") or part == "__pycache__" for part in path.relative_to(folder).parts)
    }

    # Claude refuses longer descriptions. Check before changing either output.
    description = re.search(r"^description: (.+)$", files["SKILL.md"].decode(), re.MULTILINE)
    if not description or len(description[1]) > 1024:
        sys.exit("The skill needs a description of 1 to 1024 characters in SKILL.md.")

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
