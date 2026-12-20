"""After just site-build, run python3 Website/tests/metadata.py."""

import json
import plistlib
import subprocess
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlsplit
from xml.etree import ElementTree


def jpeg_size(path):
    """The width and height in the frame header of a JPEG file."""
    data = path.read_bytes()
    index = 2
    while index < len(data):
        marker, length = data[index + 1], int.from_bytes(data[index + 2 : index + 4])
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            return int.from_bytes(data[index + 7 : index + 9]), int.from_bytes(data[index + 5 : index + 7])
        index += 2 + length
    raise ValueError(f"{path} has no frame header")


class Head(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.meta = {}
        self.links = {}
        self.graph = []
        self.in_json = False
        self.feed(path.read_text().split("</head>")[0])

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if tag == "meta":
            self.meta[values.get("property") or values.get("name")] = values.get("content")
        elif tag == "link":
            self.links[values["rel"]] = values["href"]
        elif tag == "script":
            self.in_json = values.get("type") == "application/ld+json"

    def handle_endtag(self, tag):
        if tag == "script":
            self.in_json = False

    def handle_data(self, data):
        if self.in_json:
            self.graph.extend(json.loads(data)["@graph"])


root = Path(__file__).resolve().parents[2]


def git(*args):
    return subprocess.run(["git", *args], cwd=root, capture_output=True, text=True, check=True).stdout.strip()


dist = root / "Website/dist"
product = json.loads((root / "Product.json").read_text())
info = plistlib.loads((root / "Info.plist").read_bytes())
site = product["website"].rstrip("/") + "/"
assert product["name"] == info["CFBundleDisplayName"]
assert f"Sitemap: {site}sitemap-index.xml" in (dist / "robots.txt").read_text()


def locations(path):
    return [node.text for node in ElementTree.parse(path).findall("./*/{*}loc")]


urls = []
for sitemap in locations(dist / "sitemap-index.xml"):
    assert sitemap.startswith(site)
    urls.extend(locations(dist / sitemap.removeprefix(site)))

pages = {urljoin(site, path.relative_to(dist).as_posix().removesuffix("index.html")): path
         for path in dist.rglob("index.html")}
assert sorted(urls) == sorted(pages)
assert not (dist / "styleguide").exists()
error = Head(dist / "404.html")
assert not error.graph and "canonical" not in error.links
for url, path in pages.items():
    head = Head(path)
    assert head.links["canonical"] == head.meta["og:url"] == url
    assert urljoin(url, head.links["sitemap"]) == site + "sitemap-index.xml"
    # A large preview: 1200 by 630 px, small enough that a messenger loads it.
    preview = dist / urlsplit(head.meta["og:image"]).path.lstrip("/")
    assert head.meta["og:image"].startswith(site + "social/") and preview.suffix == ".jpg"
    assert jpeg_size(preview) == (int(head.meta["og:image:width"]), int(head.meta["og:image:height"])) == (1200, 630)
    assert preview.stat().st_size < 300_000
    assert head.meta["og:image:type"] == "image/jpeg" and head.meta["og:image:alt"]
    assert head.meta["twitter:card"] == "summary_large_image"
    # An article shows the picture of the documentation, and each section its own.
    if url.startswith(site + "docs/"):
        assert preview.name == "docs.jpg"
    else:
        assert preview.stem == (url.removeprefix(site).strip("/") or "home")
    node = head.graph[0]
    assert node["url"] == url and node["name"]
    assert node["description"] == head.meta["description"] == head.meta["og:description"]
    if url == site:
        website, app = head.graph
        assert website["@type"] == "WebSite" and app["@type"] == "SoftwareApplication"
        assert app["name"] == product["name"] and app["description"] == product["description"]
        assert app["sameAs"] == product["repository"]
        assert app["isAccessibleForFree"] is product["isFree"]
        assert app["offers"] == {"@type": "Offer", "price": "0", "priceCurrency": "EUR"}
        assert app["inLanguage"] == sorted(p.stem for p in (root / "Resources").glob("*.lproj"))
        assert app["featureList"] == site + "features/" and site + "features/" in pages
        # One screenshot for each shared picture, each a file of the site.
        assert len(app["screenshot"]) == len(list((dist / "social").glob("*.jpg"))) == 4
        for shot in app["screenshot"]:
            assert shot["@type"] == "ImageObject" and shot["caption"] and shot["width"] == 1600
            assert (dist / urlsplit(shot["contentUrl"]).path.lstrip("/")).is_file()
        assert app["operatingSystem"] == f'macOS {info["LSMinimumSystemVersion"].removesuffix(".0")} or later'
    elif url == site + "docs/":
        assert node["@type"] == "CollectionPage"
    elif url.startswith(site + "docs/"):
        assert node["@type"] == "TechArticle" and node["headline"] == node["name"]
        # The date of the last commit that changed the document, the same in the page and in
        # Open Graph; none from a shallow clone.
        name = url.removeprefix(site + "docs/").strip("/")
        source = next(p for p in [*root.glob("Documentation/*.md"), root / "CONTRIBUTING.md"]
                      if p.stem.lower() == name)
        if git("rev-parse", "--is-shallow-repository") == "false":
            changed = git("log", "-1", "--format=%cI", "--", source.relative_to(root).as_posix())
            assert node["dateModified"] == head.meta["article:modified_time"] == changed
        else:
            assert "dateModified" not in node
    else:
        assert node["@type"] == "WebPage"
    if url != site:
        # GPeeks, then Documentation above an article, then the page itself.
        trail = [(item["position"], item["name"], item["item"]) for item in node["breadcrumb"]["itemListElement"]]
        above = [(product["name"], site)] + ([("Documentation", site + "docs/")] if url.startswith(site + "docs/") and url != site + "docs/" else [])
        assert node["breadcrumb"]["@type"] == "BreadcrumbList"
        assert trail == [(index + 1, name, item) for index, (name, item) in enumerate([*above, (node["name"], url)])]
