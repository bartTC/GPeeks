"""
Read the stable GPeeks requirements before a script touches a route.

Use the XML parser's UTF-8 offsets to patch the original text. Serialising a
tree would change unrelated extensions, prefixes, comments and formatting.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import NoReturn
from xml.parsers import expat
from xml.sax.saxutils import escape

NAMESPACE = "urn:gpeeks:compatibility:1"
PLAN = "urn:gpeeks:gpx:1"
# Where a file names its route. A track or route goes before the metadata, as in GPXLoader.
NAMES = (["gpx", "metadata", "name"], ["gpx", "trk", "name"], ["gpx", "rte", "name"])
# The declaration of GPeeks goes into the extensions of the metadata.
EXTENSIONS_PATH = ["gpx", "metadata", "extensions"]
READER = 2
WRITER = 3
OPENING = re.compile(rb"""<(?:[^"'>]|"[^"]*"|'[^']*')*>""")


class Metadata:
    """
    A GPX document, read for its route name and its GPeeks compatibility declaration.

    The byte offsets of the declaration and of the containers let the text be
    patched without rewriting it.
    """

    def __init__(self, text: str) -> None:
        """Parse the GPX text, exiting with a message if it is invalid or cannot be edited."""
        self.data = text.encode("utf-8")
        self.entry: tuple[int, int] | None = None
        self.reader = self.writer = 1
        self.containers: dict[str, tuple[int, int]] = {}
        self.titled = False
        self._entry_start: int | None = None
        self._open_containers: dict[str, int] = {}
        self._path: list[str] = []
        self._names: dict[str, str] = {}
        self._text_of_name: list[str] = []
        self._parser = expat.ParserCreate()
        self._parser.StartElementHandler = self._start
        self._parser.EndElementHandler = self._end
        self._parser.CharacterDataHandler = self._characters
        self._parser.StartDoctypeDeclHandler = self._reject_doctype
        try:
            self._parser.Parse(text, True)
        except expat.ExpatError as error:
            sys.exit(f"Invalid GPX XML: {error}")
        if "gpx" not in self.containers:
            sys.exit("Not a GPX document.")
        self.name = self._names.get("route", self._names.get("metadata", "")).strip()

    def _start(self, name: str, attrs: dict[str, str]) -> None:
        self._path.append(name)
        if self._path == [*EXTENSIONS_PATH, name]:
            self._start_extension(name, attrs)
        if self._is_on_extensions_path():
            if name in self._open_containers or name in self.containers:
                sys.exit("Duplicate GPX metadata container.")
            self._open_containers[name] = self._parser.CurrentByteIndex

    def _start_extension(self, name: str, attrs: dict[str, str]) -> None:
        prefix, _, local = name.partition(":")
        if local == "title" and attrs.get("xmlns:" + prefix) == PLAN:
            self.titled = True
        if local == "compatibility" and attrs.get("xmlns:" + prefix) == NAMESPACE:
            self._start_declaration(attrs)

    def _start_declaration(self, attrs: dict[str, str]) -> None:
        if self._entry_start is not None:
            sys.exit("Invalid GPeeks compatibility information: duplicate declaration.")
        reader, writer = (attrs.get(key, "") for key in ("minReader", "minWriter"))
        if not all(
            re.fullmatch(r"[1-9][0-9]{0,8}", value) for value in (reader, writer)
        ):
            sys.exit("Invalid GPeeks compatibility information.")
        if int(reader) > READER:
            sys.exit("This file requires a newer GPeeks skill to read it.")
        self.reader, self.writer = int(reader), int(writer)
        self._entry_start = self._parser.CurrentByteIndex

    def _end(self, name: str) -> None:
        if self._path in NAMES:
            self._finish_name()
        if (
            len(self._path) == len(EXTENSIONS_PATH) + 1
            and self._entry_start is not None
            and self.entry is None
        ):
            self._finish_declaration(self._entry_start)
        if self._is_on_extensions_path():
            self.containers[name] = (
                self._open_containers.pop(name),
                self._parser.CurrentByteIndex,
            )
        self._path.pop()

    def _finish_name(self) -> None:
        value = "".join(self._text_of_name)
        self._text_of_name.clear()
        if self._path[1] == "metadata":
            self._names.setdefault("metadata", value)
        else:
            self._names["route"] = value

    def _finish_declaration(self, start: int) -> None:
        at = self._parser.CurrentByteIndex
        if not OPENING.match(self.data, start).group().endswith(b"/>"):
            at = self.data.index(b">", at) + 1
        self.entry = (start, at)

    def _is_on_extensions_path(self) -> bool:
        depth = len(self._path)
        return depth <= len(EXTENSIONS_PATH) and self._path == EXTENSIONS_PATH[:depth]

    def _characters(self, data: str) -> None:
        if self._path in NAMES:
            self._text_of_name.append(data)

    @staticmethod
    def _reject_doctype(*_: object) -> NoReturn:
        sys.exit("Cannot edit a GPX with a document type declaration.")

    @staticmethod
    def save(path: str, text: str) -> None:
        """Write the text, unless the file at the path needs a newer GPeeks skill to be saved."""
        target = Path(path)
        if target.is_file() and target.stat().st_size:
            Metadata(target.read_text(encoding="utf-8")).require_writer()
        target.write_text(text, encoding="utf-8")

    def require_writer(self) -> None:
        """Exit if a newer GPeeks skill is needed to save changes to this document."""
        if self.writer > WRITER:
            sys.exit("This file requires a newer GPeeks skill to save changes.")

    def for_edit(self, selected: bool = False, min_writer: int = 1) -> str:
        """
        Return the text with the declaration of this edit, and with the title of the route in GPeeks' own element if it is not there yet.

        A device can cut the <name>, which is why the title is repeated there.
        """
        self.require_writer()
        reader = 2 if selected else self.reader
        writer = max(self.writer, min_writer, 2 if selected else 1)
        version = json.loads(Path(__file__).with_name("manifest.json").read_text())[
            "version"
        ]
        entry = (
            f'<gpeeks:compatibility xmlns:gpeeks="{NAMESPACE}" '
            f'createdWith="GPeeks skill {version}" minReader="{reader}" minWriter="{writer}"/>'
        ).encode()
        title: list[str] = []
        if self.name and not self.titled:
            title = [
                f'<gpeeks:title xmlns:gpeeks="{PLAN}">{escape(self.name, {chr(13): "&#13;"})}</gpeeks:title>'
            ]
        if self.entry:
            start, end = self.entry
            text = (self.data[:start] + entry + self.data[end:]).decode()
            return Metadata(text).append(title) if title else text
        return self.append([*title, entry.decode()])

    def append(self, elements: list[str]) -> str:
        """Add the elements to the extensions, creating the containers they need."""
        entries = "".join("      " + item + "\n" for item in elements).encode()
        if "extensions" in self.containers:
            return self.insert("extensions", entries)
        block = b"    <extensions>\n" + entries + b"    </extensions>\n"
        if "metadata" in self.containers:
            return self.insert("metadata", block)
        return self.insert("gpx", b"  <metadata>\n" + block + b"  </metadata>\n")

    def insert(self, name: str, block: bytes) -> str:
        """Extensions go last in metadata. Metadata goes first in the root."""
        start, at = self.containers[name]
        data = self.data
        opening = OPENING.match(data, start)
        if name == "gpx":
            at = opening.end()
        if opening.group().endswith(b"/>"):
            return (
                data[: at - 2]
                + b">\n"
                + block
                + b"</"
                + name.encode()
                + b">"
                + data[at:]
            ).decode()
        if name != "gpx":
            while at > start and data[at - 1 : at] in (b" ", b"\t"):
                at -= 1
        newline = b"" if data[at - 1 : at] == b"\n" else b"\n"
        return (data[:at] + newline + block + data[at:]).decode()
