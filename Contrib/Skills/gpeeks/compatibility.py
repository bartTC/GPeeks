"""Read the stable GPeeks requirements before a script touches a route.

Use the XML parser's UTF-8 offsets to patch the original text. Serialising a
tree would change unrelated extensions, prefixes, comments and formatting.
"""
import json
import re
import sys
from pathlib import Path
from xml.parsers import expat

NAMESPACE = "urn:gpeeks:compatibility:1"
READER = WRITER = 2
OPENING = re.compile(rb"""<(?:[^"'>]|"[^"]*"|'[^']*')*>""")


class Metadata:
    def __init__(self, text):
        self.data = text.encode("utf-8")
        self.entry = None
        self.reader = self.writer = 1
        self.containers = {}
        parser = expat.ParserCreate()
        path = []

        def start(name, attrs):
            path.append(name)
            if path == ["gpx", "metadata", "extensions", name]:
                prefix, _, local = name.partition(":")
                if local == "compatibility" and attrs.get("xmlns:" + prefix) == NAMESPACE:
                    if self.entry is not None:
                        sys.exit("Invalid GPeeks compatibility information: duplicate declaration.")
                    reader, writer = (attrs.get(key, "") for key in ("minReader", "minWriter"))
                    if not all(re.fullmatch(r"[1-9][0-9]{0,8}", value) for value in (reader, writer)):
                        sys.exit("Invalid GPeeks compatibility information.")
                    if int(reader) > READER:
                        sys.exit("This file requires a newer GPeeks skill to read it.")
                    self.reader, self.writer = int(reader), int(writer)
                    self.entry = parser.CurrentByteIndex
            if len(path) <= 3 and path == ["gpx", "metadata", "extensions"][:len(path)]:
                if name in self.containers:
                    sys.exit("Duplicate GPX metadata container.")
                self.containers[name] = parser.CurrentByteIndex

        def end(name):
            if len(path) == 4 and isinstance(self.entry, int):
                at = parser.CurrentByteIndex
                if not OPENING.match(self.data, self.entry).group().endswith(b"/>"):
                    at = self.data.index(b">", at) + 1
                self.entry = (self.entry, at)
            if len(path) <= 3 and path == ["gpx", "metadata", "extensions"][:len(path)]:
                self.containers[name] = (self.containers[name], parser.CurrentByteIndex)
            path.pop()

        def reject_doctype(*_):
            sys.exit("Cannot edit a GPX with a document type declaration.")

        parser.StartElementHandler = start
        parser.EndElementHandler = end
        parser.StartDoctypeDeclHandler = reject_doctype
        try:
            parser.Parse(text, True)
        except expat.ExpatError as error:
            sys.exit(f"Invalid GPX XML: {error}")
        if "gpx" not in self.containers:
            sys.exit("Not a GPX document.")

    @staticmethod
    def save(path, text):
        target = Path(path)
        if target.is_file() and target.stat().st_size:
            Metadata(target.read_text(encoding="utf-8")).require_writer()
        target.write_text(text, encoding="utf-8")

    def require_writer(self):
        if self.writer > WRITER:
            sys.exit("This file requires a newer GPeeks skill to save changes.")

    def for_edit(self, selected=False):
        self.require_writer()
        reader, writer = (2, 2) if selected else (self.reader, self.writer)
        version = json.loads(Path(__file__).with_name("manifest.json").read_text())["version"]
        entry = (f'<gpeeks:compatibility xmlns:gpeeks="{NAMESPACE}" '
                 f'createdWith="GPeeks skill {version}" minReader="{reader}" minWriter="{writer}"/>').encode()
        if self.entry:
            start, end = self.entry
            return (self.data[:start] + entry + self.data[end:]).decode()
        return self.append([entry.decode()])

    def append(self, elements):
        entries = "".join("      " + item + "\n" for item in elements).encode()
        if "extensions" in self.containers:
            return self.insert("extensions", entries)
        block = b"    <extensions>\n" + entries + b"    </extensions>\n"
        if "metadata" in self.containers:
            return self.insert("metadata", block)
        return self.insert("gpx", b"  <metadata>\n" + block + b"  </metadata>\n")

    def insert(self, name, block):
        """Extensions go last in metadata. Metadata goes first in the root."""
        start, at = self.containers[name]
        data = self.data
        opening = OPENING.match(data, start)
        if name == "gpx":
            at = opening.end()
        if opening.group().endswith(b"/>"):
            return (data[:at - 2] + b">\n" + block + b"</" + name.encode() + b">" + data[at:]).decode()
        if name != "gpx":
            while at > start and data[at - 1:at] in (b" ", b"\t"):
                at -= 1
        newline = b"" if data[at - 1:at] == b"\n" else b"\n"
        return (data[:at] + newline + block + data[at:]).decode()
