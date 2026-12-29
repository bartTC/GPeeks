#!/usr/bin/env -S uv run --quiet --script
# /// script
# requires-python = ">=3.11"
# dependencies = ["xmlschema==4.3.2"]
# ///
"""Check the GPeeks elements of GPX files against the schemas in Documentation/schemas.

Tools/validate-gpx.py route.gpx [more.gpx ...]

Prints nothing for a file that passes. For one that does not, prints FAIL and its path, then
each problem on a line of its own, indented, and exits with 1. Exits with 2 without a file.

Only what GPeeks adds to a GPX 1.1 file is checked, and of that only what a schema can say:
the names of elements and attributes and the values they take. Documentation/file-format.md
has the rules beyond that.
"""

import sys
from pathlib import Path
from xml.etree import ElementTree

import xmlschema

SCHEMAS = Path(__file__).resolve().parent.parent / "Documentation/schemas"
XSD = "{http://www.w3.org/2001/XMLSchema}"


def declared():
    """The names of the elements each GPeeks schema declares, by namespace."""
    names = {}
    for entry in ElementTree.parse(SCHEMAS / "gpx-file.xsd").getroot().iter(XSD + "import"):
        root = ElementTree.parse(SCHEMAS / entry.get("schemaLocation")).getroot()
        names[root.get("targetNamespace")] = {element.get("name") for element in root.iter(XSD + "element")}
    return names


def problems(schema, names, path):
    def short(text):
        for namespace in names:
            text = text.replace("{%s}" % namespace, "gpeeks:")
        return text

    try:
        # A document type is refused: no GPX file needs one, and its entities can name other files.
        document = xmlschema.XMLResource(path, defuse="always")
        found = [short(f"{error.path}: {error.reason}") for error in schema.iter_errors(document)]
    except (xmlschema.XMLSchemaException, ElementTree.ParseError, OSError) as error:
        return [str(error).strip().splitlines()[0]]
    # gpx-file.xsd lets an element pass that no schema declares, so that everything another
    # program wrote into the file passes. In a namespace of GPeeks such an element is a mistake.
    for element in document.root.iter():
        namespace, brace, name = str(element.tag).rpartition("}")
        if brace and namespace[1:] in names and name not in names[namespace[1:]]:
            found.append(f"gpeeks:{name}: no element of this name in {namespace[1:]}")
    return found


def main(paths):
    if not paths:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    schema = xmlschema.XMLSchema10(SCHEMAS / "gpx-file.xsd")
    names = declared()
    failed = False
    for path in paths:
        found = problems(schema, names, path)
        if found:
            failed = True
            print("FAIL", path)
            for line in found:
                print("  " + line)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
